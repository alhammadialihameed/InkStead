// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { batteryInfo, thermal } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkLibrary, SpeechJob, SpeechJobInput } from 'libinkstead_ohos.so';
import { DeviceStore } from '../knowledge/DeviceStore';
import { decodeForSpeech, hasAudioDecoder } from '../audio/AudioDecoder';
import { pcmSource } from '../audio/AudioDecodeModel';
import { jobOptions, transcribeWhen } from './SpeechModel';
import { pcmFileFor } from './VoiceRecorder';
import { PendingQuestionsCenter } from '../ai/PendingQuestionsDisk';

// The device's speech settings and the transcription queue runner (AUD-08). One job at a time:
// the queue copies the 16 kHz PCM the voice recorder kept into the file the core names, or has
// the system codecs decode the recording into it (notebook recordings, imported audio, voice
// notes from other devices), and lets the core run whisper.cpp on its worker thread. Without a
// decoder (the stub core) recordings with no kept PCM are left to the other devices, and their
// transcripts arrive through sync.

const TAG = 'Inkstead';

/** AppStorage key bumped when a job changed, so screens reload what they show. */
export const SPEECH_VERSION_KEY: string = 'inkstead.speechVersion';

export class SpeechKeys {
  static readonly RECORD_MODE: string = 'speech.recordMode';
  static readonly WHEN: string = 'speech.when';
  /** Flow 5 R2: "While charging" under Always. */
  static readonly WHILE_CHARGING: string = 'speech.whileCharging';
  static readonly LANGUAGE: string = 'speech.language';
  static readonly MODEL: string = 'speech.model';
  static readonly TRANSLATE: string = 'speech.translate';
  static readonly VOCABULARY: string = 'speech.vocabulary';
  static readonly SHOW_TIMES: string = 'speech.showTimes';
  static readonly PAUSE_S: string = 'speech.pause';
  static readonly WIFI_ONLY: string = 'speech.wifiOnly';
  /** AUD-10: "Identify speakers" for new transcripts. */
  static readonly SPEAKERS: string = 'speech.speakers';
  /** AUD-07: live transcript while recording a voice note; off for the battery. */
  static readonly LIVE: string = 'speech.live';
}

/** The speech settings of this device, from preferences. */
export class SpeechPrefs {
  recordMode: string = 'hold';
  /** 'ask', 'always' or 'never' (transcribeWhen). */
  whenToRun: string = 'ask';
  /** Always, but only while charging. */
  whileCharging: boolean = false;
  language: string = 'auto';
  model: string = '';
  translate: boolean = false;
  vocabulary: boolean = true;
  showTimes: boolean = false;
  pauseS: number = 2;
  wifiOnly: boolean = true;
  speakers: boolean = false;
  liveTranscript: boolean = false;

  static load(context: common.Context): SpeechPrefs {
    const p = new SpeechPrefs();
    p.recordMode = DeviceStore.get(context, SpeechKeys.RECORD_MODE, 'hold');
    const when = DeviceStore.get(context, SpeechKeys.WHEN, 'ask');
    p.whenToRun = transcribeWhen(when);
    p.whileCharging = when === 'charging' || DeviceStore.get(context, SpeechKeys.WHILE_CHARGING, 'false') === 'true';
    p.language = DeviceStore.get(context, SpeechKeys.LANGUAGE, 'auto');
    p.model = DeviceStore.get(context, SpeechKeys.MODEL, '');
    p.translate = DeviceStore.get(context, SpeechKeys.TRANSLATE, 'false') === 'true';
    p.vocabulary = DeviceStore.get(context, SpeechKeys.VOCABULARY, 'true') === 'true';
    p.showTimes = DeviceStore.get(context, SpeechKeys.SHOW_TIMES, 'false') === 'true';
    const pause = Number.parseInt(DeviceStore.get(context, SpeechKeys.PAUSE_S, '2'));
    p.pauseS = Number.isFinite(pause) && pause > 0 ? pause : 2;
    p.wifiOnly = DeviceStore.get(context, SpeechKeys.WIFI_ONLY, 'true') === 'true';
    p.speakers = DeviceStore.get(context, SpeechKeys.SPEAKERS, 'false') === 'true';
    p.liveTranscript = DeviceStore.get(context, SpeechKeys.LIVE, 'false') === 'true';
    return p;
  }

  pauseMs(): number {
    return Math.max(1, this.pauseS) * 1000;
  }
}

/** Whether this library object has the speech API (a core built before M5 speech has not). */
export function hasSpeech(lib: InkLibrary): boolean {
  return typeof lib.voiceInbox === 'function' && typeof lib.voiceMessages === 'function' &&
    typeof lib.runSpeechJob === 'function';
}

function bump(): void {
  AppStorage.setOrCreate<number>(SPEECH_VERSION_KEY, (AppStorage.get<number>(SPEECH_VERSION_KEY) ?? 0) + 1);
}

function describe(e: Object): string {
  return e instanceof Error ? e.message : JSON.stringify(e);
}

/** Copies the kept 16 kHz PCM from `fromMs` into the core's job file. */
function copyKeptPcm(source: string, input: SpeechJobInput): void {
  const skip = Math.floor(input.fromMs * input.sampleRate / 1000) * 2;
  const from = fs.openSync(source, fs.OpenMode.READ_ONLY);
  const to = fs.openSync(input.pcmFile, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
  try {
    const buf = new ArrayBuffer(1 << 16);
    let offset = skip;
    while (true) {
      const n = fs.readSync(from.fd, buf, { offset: offset });
      if (n <= 0) {
        break;
      }
      fs.writeSync(to.fd, buf, { length: n });
      offset += n;
    }
  } finally {
    fs.closeSync(from);
    fs.closeSync(to);
  }
}

/** Fills the job's PCM file, from the kept PCM or the decoder; false when there is no way to. */
async function preparePcm(filesDir: string, audioPath: string, input: SpeechJobInput): Promise<boolean> {
  const kept = pcmFileFor(filesDir, audioPath);
  switch (pcmSource(kept, hasAudioDecoder())) {
    case 'kept':
      copyKeptPcm(kept, input);
      return true;
    case 'decode':
      await decodeForSpeech(input);
      return true;
    default:
      return false;
  }
}

/** Under 20% and not charging, or a hot device: live and queued work wait (AUD-08). */
export function lowPower(): boolean {
  const charging = batteryInfo.chargingStatus === batteryInfo.BatteryChargeState.ENABLE ||
    batteryInfo.chargingStatus === batteryInfo.BatteryChargeState.FULL;
  return thermal.getLevel() >= thermal.ThermalLevel.HOT || (batteryInfo.batterySOC < 20 && !charging);
}

export class SpeechCenter {
  private static working: boolean = false;
  private static heldBack: boolean = false;
  /** A message for the screen on top, then cleared. */
  static notice: string = '';

  static isHeldBack(): boolean {
    return SpeechCenter.heldBack;
  }

  /** Queues a recording with the device's settings and runs the queue. */
  static queue(context: common.Context, lib: InkLibrary, audioPath: string, again: boolean, user: boolean,
    lang: string, speakersOnly: boolean = false): void {
    if (!hasSpeech(lib)) {
      return;
    }
    const p = SpeechPrefs.load(context);
    try {
      lib.queueTranscription(audioPath, jobOptions(lang.length > 0 ? lang : p.language, p.model, p.translate,
        p.vocabulary, again, p.speakers || speakersOnly, speakersOnly), user);
    } catch (e) {
      hilog.warn(0x0000, TAG, 'queue transcription: %{public}s', describe(e));
      SpeechCenter.notice = describe(e);
    }
    bump();
    SpeechCenter.kick(context, lib, user);
  }

  /** Runs the next job when nothing runs. `force` ignores "While charging" for a job the person asked for. */
  static kick(context: common.Context, lib: InkLibrary, force: boolean): void {
    if (SpeechCenter.working || !hasSpeech(lib)) {
      return;
    }
    const p = SpeechPrefs.load(context);
    const charging = batteryInfo.chargingStatus === batteryInfo.BatteryChargeState.ENABLE ||
      batteryInfo.chargingStatus === batteryInfo.BatteryChargeState.FULL;
    if (!force && p.whenToRun === 'always' && p.whileCharging && !charging) {
      return;
    }
    const hot = thermal.getLevel() >= thermal.ThermalLevel.HOT;
    const low = batteryInfo.batterySOC < 20 && !charging;
    if (hot || low) {
      if (!SpeechCenter.heldBack) {
        SpeechCenter.heldBack = true;
        lib.pauseSpeechJobs();
        bump();
      }
      return;
    }
    if (SpeechCenter.heldBack) {
      SpeechCenter.heldBack = false;
      lib.resumeSpeechJobs();
    }
    let job: SpeechJob | null = null;
    try {
      job = lib.nextSpeechJob();
    } catch (e) {
      job = null;
    }
    // Ask and Never run only what the person asked for; Always runs everything.
    if (job === null || (!force && p.whenToRun !== 'always' && !job.user)) {
      return;
    }
    const current: SpeechJob = job;
    SpeechCenter.working = true;
    bump();
    let input: SpeechJobInput;
    try {
      input = lib.speechJobInput(current.id);
    } catch (e) {
      hilog.warn(0x0000, TAG, 'speech input: %{public}s', describe(e));
      SpeechCenter.skip(context, lib, current);
      return;
    }
    preparePcm(context.filesDir, current.audioPath, input).then((ready: boolean) => {
      if (!ready) {
        SpeechCenter.skip(context, lib, current);
        return;
      }
      SpeechCenter.run(context, lib, current);
    }).catch((e: Error) => {
      hilog.warn(0x0000, TAG, 'decode for speech: %{public}s', e.message);
      SpeechCenter.skip(context, lib, current);
    });
  }

  /** Nothing this device can decode: leave it to another device and say so once. */
  private static skip(context: common.Context, lib: InkLibrary, current: SpeechJob): void {
    try {
      lib.cancelSpeechJob(current.id);
    } catch (e) {
      // Gone already.
    }
    if (current.user) {
      SpeechCenter.notice = 'nopcm';
    }
    SpeechCenter.working = false;
    bump();
    SpeechCenter.kick(context, lib, false);
  }

  private static run(context: common.Context, lib: InkLibrary, current: SpeechJob): void {
    lib.runSpeechJob(current.id).then((done: SpeechJob) => {
      if (done.state === 'failed' && done.user && done.message.length > 0) {
        SpeechCenter.notice = done.message;
      }
      // AUD-25: questions asked during the recording go into its new transcript.
      if (done.state === 'done') {
        PendingQuestionsCenter.transcriptMade(context, lib, done.audioPath);
      }
    }).catch((e: Error) => {
      hilog.warn(0x0000, TAG, 'transcription failed: %{public}s', e.message);
      SpeechCenter.notice = e.message;
      try {
        lib.cancelSpeechJob(current.id);
      } catch (cancelErr) {
        // Gone already.
      }
    }).finally(() => {
      SpeechCenter.working = false;
      bump();
      SpeechCenter.kick(context, lib, false);
    });
  }

  /** At launch: voice notes a crash cut off are finished, then the queue starts. Returns how many. */
  static repair(context: common.Context, lib: InkLibrary): number {
    if (!hasSpeech(lib)) {
      return 0;
    }
    let n = 0;
    try {
      n = lib.repairVoiceNotes().length;
    } catch (e) {
      hilog.warn(0x0000, TAG, 'repair voice notes: %{public}s', describe(e));
    }
    SpeechCenter.kick(context, lib, false);
    return n;
  }
}
