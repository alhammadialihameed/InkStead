// SPDX-License-Identifier: GPL-3.0-or-later

import { audio } from '@kit.AudioKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { media } from '@kit.MediaKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkLibrary, LiveTranscript, VoiceMessage, VoiceNoteStart } from 'libinkstead_ohos.so';
import { peakOf } from '../audio/AudioModel';
import { LiveRecordings } from '../common/LiveRecordings';
import { lowPower } from './SpeechCenter';
import { downsample48to16, pcmNameOf } from './SpeechModel';

// The microphone side of a voice note (AUD-07). AVRecorder encodes AAC-LC to ADTS into the chunk
// the core names, as for a notebook recording (AUD-01). An AudioCapturer reads the same
// microphone as 48 kHz PCM for the level meter and keeps it at 16 kHz next to the library, so
// the transcription queue can hand it to whisper.cpp without decoding the AAC first. With the
// live transcript on (AUD-08 step 8) the same 16 kHz PCM goes to the core, which transcribes it
// in a sliding window on a worker; a pass runs about once a second.

const TAG = 'Inkstead';
/** 2400 samples of S16LE mono, 50 ms at 48 kHz, a multiple of three for the 16 kHz step. */
const READ_BYTES = 4800;
/** Voice notes stop on their own after 8 hours, like recordings (AUD-04). */
const MAX_MS = 8 * 3600 * 1000;

function describe(e: Object): string {
  return e instanceof Error ? e.message : JSON.stringify(e);
}

/** The folder of the PCM kept for voice notes. */
export function pcmDir(filesDir: string): string {
  return `${filesDir}/speech-pcm`;
}

/** The PCM kept for a voice note's audio, '' when there is none. */
export function pcmFileFor(filesDir: string, audioPath: string): string {
  const path = `${pcmDir(filesDir)}/${pcmNameOf(audioPath)}`;
  try {
    return fs.accessSync(path) ? path : '';
  } catch (e) {
    return '';
  }
}

export class VoiceRecorder {
  /** Level, elapsed time or the locked state changed. */
  onState: () => void = () => {
  };

  private library: InkLibrary;
  private filesDir: string;
  private recorder: media.AVRecorder | undefined = undefined;
  private capturer: audio.AudioCapturer | undefined = undefined;
  private start: VoiceNoteStart | undefined = undefined;
  private chunkFd: number = -1;
  private pcmFd: number = -1;
  private pcmPart: string = '';
  private timer: number = -1;
  private liveTimer: number = -1;
  private liveBusy: boolean = false;
  private startedAt: number = 0;

  conversation: string = '';
  locked: boolean = false;
  level: number = 0;
  elapsedMs: number = 0;
  /** The live transcript; null when it is off or has no speech model. */
  live: LiveTranscript | null = null;

  constructor(library: InkLibrary, filesDir: string) {
    this.library = library;
    this.filesDir = filesDir;
  }

  isRecording(): boolean {
    return this.start !== undefined;
  }

  /** Starts a voice note in `conversation`; false when it could not start. */
  async begin(conversation: string, locked: boolean, liveLang: string | null = null): Promise<boolean> {
    if (this.start !== undefined) {
      return false;
    }
    try {
      const start = this.library.startVoiceNote(conversation);
      this.start = start;
      LiveRecordings.started(this);
      this.chunkFd = fs.openSync(start.chunkPath, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC).fd;
      const recorder = await media.createAVRecorder();
      const profile: media.AVRecorderProfile = {
        audioCodec: media.CodecMimeType.AUDIO_AAC,
        audioBitrate: 48000,
        audioSampleRate: 48000,
        audioChannels: 1,
        fileFormat: media.ContainerFormatType.CFT_AAC
      };
      const config: media.AVRecorderConfig = {
        audioSourceType: media.AudioSourceType.AUDIO_SOURCE_TYPE_MIC,
        profile: profile,
        url: `fd://${this.chunkFd}`
      };
      await recorder.prepare(config);
      await recorder.start();
      this.recorder = recorder;
      this.conversation = conversation;
      this.locked = locked;
      this.startedAt = Date.now();
      this.elapsedMs = 0;
      await this.startCapturer(start.id);
      if (liveLang !== null && this.capturer !== undefined) {
        this.startLive(liveLang);
      }
      this.timer = setInterval(() => {
        this.elapsedMs = Date.now() - this.startedAt;
        if (this.elapsedMs >= MAX_MS) {
          this.finish();
        }
        this.onState();
      }, 200);
      this.onState();
      return true;
    } catch (e) {
      hilog.error(0x0000, TAG, 'voice note start failed: %{public}s', describe(e));
      await this.teardown();
      try {
        this.library.cancelVoiceNote();
      } catch (cancelErr) {
        // Nothing was started.
      }
      this.reset();
      return false;
    }
  }

  lock(): void {
    this.locked = true;
    this.onState();
  }

  /** Quietly off when the core has no speech model or no live transcript. */
  private startLive(lang: string): void {
    try {
      if (typeof this.library.startLiveTranscript !== 'function') {
        return;
      }
      this.library.startLiveTranscript(lang, 16000);
    } catch (e) {
      return;
    }
    const empty: LiveTranscript = { stable: '', tentative: '', heardMs: 0, paused: false };
    this.live = empty;
    this.liveTimer = setInterval(() => {
      if (this.liveBusy || this.live === null) {
        return;
      }
      this.liveBusy = true;
      this.library.setLiveLowPower(lowPower());
      this.library.stepLiveTranscript().then((text: LiveTranscript | null) => {
        this.liveBusy = false;
        if (text !== null && this.live !== null) {
          this.live = text;
          this.onState();
        }
      }).catch((e: Object) => {
        // The model did not load: no live text this time.
        hilog.warn(0x0000, TAG, 'live transcript stopped: %{public}s', describe(e));
        this.liveBusy = false;
        this.stopLive();
        this.onState();
      });
    }, 1000);
  }

  private stopLive(): void {
    if (this.liveTimer >= 0) {
      clearInterval(this.liveTimer);
      this.liveTimer = -1;
    }
    if (this.live !== null) {
      this.live = null;
      try {
        this.library.stopLiveTranscript();
      } catch (e) {
        // Nothing to stop.
      }
    }
  }

  /** Stops and sends: the message, or null for a note under half a second. */
  async finish(): Promise<VoiceMessage | null> {
    if (this.start === undefined) {
      return null;
    }
    await this.teardown();
    let message: VoiceMessage | null = null;
    try {
      message = this.library.finishVoiceNote();
    } catch (e) {
      hilog.warn(0x0000, TAG, 'voice note finish failed: %{public}s', describe(e));
      this.dropPcm();
      this.reset();
      throw e as Error;
    }
    const audioPath = message === null ? null : message.audioPath;
    if (audioPath !== null && this.pcmPart.length > 0) {
      try {
        fs.renameSync(this.pcmPart, `${pcmDir(this.filesDir)}/${pcmNameOf(audioPath)}`);
      } catch (e) {
        this.dropPcm();
      }
    } else {
      this.dropPcm();
    }
    this.reset();
    return message;
  }

  /** Slide to cancel: nothing is kept. */
  async cancel(): Promise<void> {
    if (this.start === undefined) {
      return;
    }
    await this.teardown();
    try {
      this.library.cancelVoiceNote();
    } catch (e) {
      hilog.warn(0x0000, TAG, 'voice note cancel failed: %{public}s', describe(e));
    }
    this.dropPcm();
    this.reset();
  }

  private reset(): void {
    this.start = undefined;
    LiveRecordings.ended(this);
    this.conversation = '';
    this.locked = false;
    this.level = 0;
    this.elapsedMs = 0;
    this.pcmPart = '';
    this.onState();
  }

  private dropPcm(): void {
    if (this.pcmPart.length > 0) {
      try {
        fs.unlinkSync(this.pcmPart);
      } catch (e) {
        // Already gone.
      }
    }
  }

  private async startCapturer(id: string): Promise<void> {
    try {
      const dir = pcmDir(this.filesDir);
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir);
      }
      this.pcmPart = `${dir}/${id}.part`;
      this.pcmFd = fs.openSync(this.pcmPart, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC).fd;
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
      await capturer.start();
      this.capturer = capturer;
      this.readLoop(capturer);
    } catch (e) {
      // Without the PCM the note is kept; the queue decodes the AAC instead.
      hilog.warn(0x0000, TAG, 'voice capturer unavailable: %{public}s', describe(e));
      this.capturer = undefined;
    }
  }

  private async readLoop(capturer: audio.AudioCapturer): Promise<void> {
    while (this.capturer === capturer) {
      try {
        const buffer = await capturer.read(READ_BYTES, true);
        const samples = new Int16Array(buffer);
        this.level = peakOf(samples);
        if (this.pcmFd >= 0 || this.live !== null) {
          const out = downsample48to16(samples);
          if (this.pcmFd >= 0) {
            fs.writeSync(this.pcmFd, out.buffer);
          }
          if (this.live !== null) {
            this.library.pushLiveAudio(new Uint8Array(out.buffer), 16000);
          }
        }
      } catch (e) {
        break;
      }
    }
  }

  private async teardown(): Promise<void> {
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
    this.stopLive();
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
    if (this.chunkFd >= 0) {
      try {
        fs.closeSync(this.chunkFd);
      } catch (e) {
        // Closed already.
      }
      this.chunkFd = -1;
    }
    if (this.pcmFd >= 0) {
      try {
        fs.closeSync(this.pcmFd);
      } catch (e) {
        // Closed already.
      }
      this.pcmFd = -1;
    }
  }
}
