// SPDX-License-Identifier: GPL-3.0-or-later

import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { audio } from '@kit.AudioKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { media } from '@kit.MediaKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  InkLibrary,
  RecordingInfo,
  RecordingStart,
  RecordingStatus
} from 'libinkstead_ohos.so';
import { LiveRecordings } from '../common/LiveRecordings';
import { lowPower } from '../speech/SpeechCenter';
import { downsample48to16 } from '../speech/SpeechModel';
import { peakOf } from './AudioModel';

// The recording side of AUD-01 and AUD-04. The core owns the clock, the chunk file names and the
// metadata; this class owns the microphone and the AAC encoder. Audio Kit captures PCM (48 kHz
// mono) for the level meter and the interrupt event, and AVRecorder encodes AAC-LC to ADTS and
// writes the core's chunk file. A continuous task keeps the recording going when the app is in
// the background. For "Ask during the recording" (AUD-25) the same PCM can feed the core's live
// transcript at 16 kHz, as for a voice note (AUD-08 step 8); it only hears what is recorded, so a
// pause pauses it too.

const TAG = 'Inkstead';
/** Samples read per level tick: 3200 bytes of S16LE mono is about 33 ms at 48 kHz. */
const LEVEL_READ_BYTES = 3200;
/** 2400 samples of S16LE mono, 50 ms at 48 kHz, a multiple of three for the 16 kHz step. */
const LIVE_READ_BYTES = 4800;

function wait(ms: number): Promise<void> {
  return new Promise<void>((resolve: () => void) => {
    setTimeout(resolve, ms);
  });
}

function describe(e: Object): string {
  return e instanceof Error ? e.message : JSON.stringify(e);
}

/** One stretch of recording the app drives; the core's `RecordingStart` tells it where to write. */
interface ActiveRecording {
  start: RecordingStart;
  notebookId: string;
  bitrate: number;
  pageId: string;
  fd: number;
  paused: boolean;
  /** The elapsed time at which the next chunk starts; drives chunk rotation. */
  nextRotateAt: number;
}

/** Creates the wantAgent the continuous task needs to keep the app alive. */
async function recordingWantAgent(context: common.UIAbilityContext): Promise<WantAgent> {
  const info: wantAgent.WantAgentInfo = {
    wants: [
      {
        bundleName: 'org.inkstead.app',
        abilityName: 'EntryAbility'
      }
    ],
    operationType: wantAgent.OperationType.START_ABILITY,
    requestCode: 0,
    wantAgentFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
  };
  return wantAgent.getWantAgent(info);
}

/**
 * Records one notebook's audio. The notebook editor owns one instance while it is open; the level,
 * the elapsed time and the paused state are read by the capsule and the panel. Every core call is
 * caught so a failing call never takes the editor down.
 */
export class AudioRecorder {
  /** Recording state changed: level, paused, elapsed, or a recording ended. */
  onState: () => void = () => {
  };
  /** An error worth showing as a toast. */
  onError: (message: string) => void = () => {
  };
  /** The recording stopped (not cancelled); `info` is the finished recording. */
  onStopped: (info: RecordingInfo) => void = () => {
  };

  private library: InkLibrary;
  private context: common.UIAbilityContext;
  private capturer: audio.AudioCapturer | undefined = undefined;
  private recorder: media.AVRecorder | undefined = undefined;
  private active: ActiveRecording | undefined = undefined;
  private levelTimer: number = -1;
  private elapsedTimer: number = -1;
  private reading: boolean = false;
  private running: boolean = false;
  private liveTimer: number = -1;
  private liveBusy: boolean = false;

  /** AUD-25: the core's live transcript runs for this recording. */
  liveOn: boolean = false;
  /** Where in the recording the live transcript started: its times count from there. */
  liveOffsetMs: number = 0;

  /** Current input level 0..1, for the capsule's meter. */
  level: number = 0;
  /** Elapsed recording time, pauses left out, in milliseconds. */
  elapsedMs: number = 0;
  paused: boolean = false;

  constructor(library: InkLibrary, context: common.UIAbilityContext) {
    this.library = library;
    this.context = context;
  }

  /** True while a recording is live (recording or paused). */
  isRecording(): boolean {
    return this.active !== undefined;
  }

  /** The recording's id, or '' when none is running. */
  recordingId(): string {
    return this.active === undefined ? '' : this.active.start.id;
  }

  /**
   * Starts (or resumes) a recording in `notebookId`, writing the chunk the core names. With `liveLang` the live
   * transcript runs too (Ask during the recording).
   */
  async start(notebookId: string, title: string, bitrate: number, pageId: string,
    liveLang: string | null = null): Promise<boolean> {
    if (this.active !== undefined) {
      return false;
    }
    try {
      const start: RecordingStart = this.library.startRecording(notebookId, title, bitrate,
        pageId.length > 0 ? pageId : null);
      const fd = this.openChunk(start.chunkPath);
      const recorder = await this.prepareRecorder(fd, bitrate);
      await recorder.start();
      this.recorder = recorder;
      LiveRecordings.started(this);
      this.active = {
        start: start,
        notebookId: notebookId,
        bitrate: bitrate,
        pageId: pageId,
        fd: fd,
        paused: false,
        nextRotateAt: start.chunkMs
      };
      this.paused = false;
      this.elapsedMs = 0;
      await this.startCapturer();
      this.startBackground();
      this.startTimers();
      if (liveLang !== null) {
        this.startLive(liveLang);
      }
      this.onState();
      return true;
    } catch (e) {
      LiveRecordings.ended(this);
      this.teardownDevices();
      try {
        this.library.cancelRecording();
      } catch (cancelErr) {
        // The recording never started; nothing to cancel.
      }
      hilog.error(0x0000, TAG, 'start recording failed: %{public}s', describe(e));
      this.onError('Could not start recording');
      return false;
    }
  }

  pause(): void {
    if (this.active === undefined || this.active.paused) {
      return;
    }
    this.active.paused = true;
    this.paused = true;
    this.library.pauseRecording();
    this.recorder?.pause().catch((e: Error) => this.report(e));
    this.onState();
  }

  resume(): void {
    if (this.active === undefined || !this.active.paused) {
      return;
    }
    this.active.paused = false;
    this.paused = false;
    this.library.resumeRecording();
    this.recorder?.resume().catch((e: Error) => this.report(e));
    this.onState();
  }

  /** "Mark moment": the core records a marker at the current time. */
  mark(label: string): void {
    if (this.active === undefined) {
      return;
    }
    try {
      this.library.markRecording(label);
    } catch (e) {
      this.report(e);
    }
  }

  /** A page turn while recording logs a `page` event (AUD-01 step 5). */
  pageTurned(pageId: string): void {
    if (this.active === undefined || pageId.length === 0) {
      return;
    }
    try {
      this.library.recordingPage(pageId);
    } catch (e) {
      this.report(e);
    }
  }

  /** Finishes the recording: stops the devices, closes the chunk, lets the core join it. */
  async stop(): Promise<void> {
    const active = this.active;
    if (active === undefined) {
      return;
    }
    this.active = undefined;
    LiveRecordings.ended(this);
    this.stopLive();
    this.stopTimers();
    this.stopBackground();
    await this.teardownDevices();
    try {
      const info = this.library.stopRecording();
      this.onStopped(info);
    } catch (e) {
      this.report(e);
    }
    this.onState();
  }

  /** Drops the recording without keeping it. */
  async cancel(): Promise<void> {
    if (this.active === undefined) {
      return;
    }
    this.active = undefined;
    LiveRecordings.ended(this);
    this.stopLive();
    this.stopTimers();
    this.stopBackground();
    await this.teardownDevices();
    try {
      this.library.cancelRecording();
    } catch (e) {
      this.report(e);
    }
    this.onState();
  }

  /** Another app or a call took the microphone: the core pauses and logs it (AUD-04 step 4). */
  private onInterrupt(begin: boolean): void {
    if (this.active === undefined) {
      return;
    }
    if (begin) {
      if (!this.active.paused) {
        this.pause();
        try {
          this.library.interruptRecording('call');
        } catch (e) {
          this.report(e);
        }
      }
    } else if (this.active.paused) {
      // Resume automatically after an interruption (AUD-04 default).
      this.resume();
    }
  }

  // Live transcript (AUD-25)

  /**
   * The core's live transcript for "Ask during the recording", from now on: true when it runs. Quietly false
   * without a speech model, a core without it, or no microphone PCM.
   */
  startLive(lang: string): boolean {
    const capturer = this.capturer;
    if (this.liveOn) {
      return true;
    }
    if (this.active === undefined || capturer === undefined ||
      typeof this.library.startLiveTranscript !== 'function') {
      return false;
    }
    try {
      this.library.startLiveTranscript(lang, 16000);
    } catch (e) {
      // No speech model is installed.
      this.report(e);
      return false;
    }
    this.liveOn = true;
    this.liveOffsetMs = this.elapsedMs;
    this.liveLoop(capturer);
    this.liveTimer = setInterval(() => {
      if (this.liveBusy || !this.liveOn) {
        return;
      }
      this.liveBusy = true;
      this.library.setLiveLowPower(lowPower());
      this.library.stepLiveTranscript().then(() => {
        this.liveBusy = false;
      }).catch((e: Error) => {
        // The model did not load: no live text this time.
        this.liveBusy = false;
        this.report(e);
        this.stopLive();
      });
    }, 1000);
    return true;
  }

  private stopLive(): void {
    if (this.liveTimer >= 0) {
      clearInterval(this.liveTimer);
      this.liveTimer = -1;
    }
    if (!this.liveOn) {
      return;
    }
    this.liveOn = false;
    try {
      this.library.stopLiveTranscript();
    } catch (e) {
      // Already stopped.
    }
  }

  /** Reads all of the microphone's PCM while the live transcript runs; the level meter reads from it too. */
  private async liveLoop(capturer: audio.AudioCapturer): Promise<void> {
    while (this.capturer === capturer && this.liveOn) {
      if (this.reading) {
        // A level read is still out.
        await wait(10);
        continue;
      }
      try {
        const buffer = await capturer.read(LIVE_READ_BYTES, true);
        const samples = new Int16Array(buffer);
        this.level = peakOf(samples);
        if (!this.paused && this.liveOn) {
          const out = downsample48to16(samples);
          this.library.pushLiveAudio(new Uint8Array(out.buffer), 16000);
        }
      } catch (e) {
        break;
      }
    }
  }

  // Chunk rotation

  /** Rotates to the next chunk once the core's chunk length of audio has been written. */
  private maybeRotate(): void {
    const active = this.active;
    if (active === undefined || this.recorder === undefined || active.paused || this.running) {
      return;
    }
    if (this.elapsedMs < active.nextRotateAt) {
      return;
    }
    this.rotate();
  }

  private async rotate(): Promise<void> {
    const active = this.active;
    if (active === undefined) {
      return;
    }
    this.running = true;
    try {
      const next = this.library.nextRecordingChunk();
      await this.recorder?.stop();
      await this.recorder?.release();
      this.recorder = undefined;
      if (active.fd >= 0) {
        fs.closeSync(active.fd);
        active.fd = -1;
      }
      active.fd = this.openChunk(next);
      const recorder = await this.prepareRecorder(active.fd, active.bitrate);
      await recorder.start();
      this.recorder = recorder;
      active.nextRotateAt += active.start.chunkMs;
    } catch (e) {
      this.report(e);
    } finally {
      this.running = false;
    }
  }

  // Devices

  private openChunk(path: string): number {
    return fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC).fd;
  }

  private async prepareRecorder(fd: number, bitrate: number): Promise<media.AVRecorder> {
    const recorder = await media.createAVRecorder();
    recorder.on('error', (err: Object) => {
      hilog.warn(0x0000, TAG, 'recorder error: %{public}s', describe(err));
      this.report(err);
    });
    const profile: media.AVRecorderProfile = {
      audioCodec: media.CodecMimeType.AUDIO_AAC,
      audioBitrate: bitrate,
      audioSampleRate: 48000,
      audioChannels: 1,
      // The AAC profile defaults to AAC-LC, so it is left unset.
      fileFormat: media.ContainerFormatType.CFT_AAC
    };
    const config: media.AVRecorderConfig = {
      audioSourceType: media.AudioSourceType.AUDIO_SOURCE_TYPE_MIC,
      profile: profile,
      url: `fd://${fd}`
    };
    await recorder.prepare(config);
    return recorder;
  }

  private async startCapturer(): Promise<void> {
    try {
      const options: audio.AudioCapturerOptions = {
        streamInfo: {
          samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_48000,
          channels: audio.AudioChannel.CHANNEL_1,
          sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
          encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
        },
        capturerInfo: {
          source: audio.SourceType.SOURCE_TYPE_MIC,
          capturerFlags: 0
        }
      };
      const capturer = await audio.createAudioCapturer(options);
      capturer.on('audioInterrupt', (event: audio.InterruptEvent) => {
        const begin = event.eventType === audio.InterruptType.INTERRUPT_TYPE_BEGIN;
        this.onInterrupt(begin);
      });
      await capturer.start();
      this.capturer = capturer;
    } catch (e) {
      // The level meter and interrupt event are best effort; the recording still runs.
      hilog.warn(0x0000, TAG, 'capturer unavailable: %{public}s', describe(e));
      this.capturer = undefined;
    }
  }

  private async teardownDevices(): Promise<void> {
    const capturer = this.capturer;
    this.capturer = undefined;
    if (capturer !== undefined) {
      await capturer.stop().catch(() => {
      });
      await capturer.release().catch(() => {
      });
    }
    const recorder = this.recorder;
    this.recorder = undefined;
    if (recorder !== undefined) {
      await recorder.stop().catch(() => {
      });
      await recorder.release().catch(() => {
      });
    }
    const active = this.active;
    if (active !== undefined && active.fd >= 0) {
      try {
        fs.closeSync(active.fd);
      } catch (e) {
        // The chunk is already closed.
      }
      active.fd = -1;
    }
    this.running = false;
  }

  private startTimers(): void {
    this.levelTimer = setInterval(() => {
      this.readLevel();
    }, 80);
    this.elapsedTimer = setInterval(() => {
      if (this.active === undefined) {
        return;
      }
      try {
        const status: RecordingStatus | null = this.library.recordingStatus();
        if (status !== null) {
          this.elapsedMs = status.elapsedMs;
        }
      } catch (e) {
        // The clock is the core's; a miss keeps the last value.
      }
      this.maybeRotate();
      this.onState();
    }, 250);
  }

  private stopTimers(): void {
    if (this.levelTimer >= 0) {
      clearInterval(this.levelTimer);
      this.levelTimer = -1;
    }
    if (this.elapsedTimer >= 0) {
      clearInterval(this.elapsedTimer);
      this.elapsedTimer = -1;
    }
  }

  private async readLevel(): Promise<void> {
    const capturer = this.capturer;
    // With the live transcript on, its loop reads the microphone and sets the level.
    if (capturer === undefined || this.reading || this.active === undefined || this.liveOn) {
      return;
    }
    this.reading = true;
    try {
      const buffer = await capturer.read(LEVEL_READ_BYTES, true);
      this.level = peakOf(new Int16Array(buffer));
    } catch (e) {
      // A read miss just leaves the meter where it was.
    } finally {
      this.reading = false;
    }
  }

  // Background task (AUD-04)

  private startBackground(): void {
    recordingWantAgent(this.context).then((agent: WantAgent) => {
      return backgroundTaskManager.startBackgroundRunning(this.context,
        backgroundTaskManager.BackgroundMode.AUDIO_RECORDING, agent);
    }).catch((e: Error) => {
      hilog.warn(0x0000, TAG, 'background task refused: %{public}s', e.message);
    });
  }

  private stopBackground(): void {
    try {
      backgroundTaskManager.stopBackgroundRunning(this.context).catch(() => {
      });
    } catch (e) {
      // Nothing to stop.
    }
  }

  private report(e: Object): void {
    hilog.warn(0x0000, TAG, 'recording: %{public}s', describe(e));
  }
}
