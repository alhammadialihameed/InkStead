// SPDX-License-Identifier: GPL-3.0-or-later

import { SpeechJobOptions, SpeechModel, TranscriptCue, TranscriptWord, VoiceMessage } from 'libinkstead_ohos.so';

// Pure helpers for voice notes and transcripts (AUD-07 to AUD-11): the word under the playhead,
// the words of a lasso stretch, paragraphs and their direction, days, the slide gestures and the
// 48 kHz to 16 kHz step for the core's PCM. Everything here runs in the local unit tests.

export const INBOX_PATH: string = 'Voice notes/Inbox.md';
/** A press shorter than this is a tap, which starts a locked recording. */
export const TAP_MS: number = 300;
/** Slide this far (vp) toward the start edge to cancel, or up to lock. */
export const CANCEL_VP: number = 110;
export const LOCK_VP: number = 70;
/** The languages offered in the picker; the core takes any Whisper code. */
export const LANGUAGES: string[] = ['auto', 'en', 'nl', 'ar', 'de', 'fr', 'es', 'it', 'pt', 'tr', 'pl', 'uk', 'ru',
  'zh', 'ja', 'ko', 'hi'];
export const PAUSES_S: number[] = [1, 2, 3, 5];

/** A cue and a word in it. */
export class WordRef {
  cue: number;
  word: number;

  constructor(cue: number, word: number) {
    this.cue = cue;
    this.word = word;
  }
}

/** The plain text, paragraphs separated by blank lines. */
export function plainText(cues: TranscriptCue[]): string {
  let out = '';
  for (const cue of cues) {
    if (out.length > 0) {
      out += cue.newParagraph ? '\n\n' : ' ';
    }
    out += cueText(cue);
  }
  return out;
}

export function cueText(cue: TranscriptCue): string {
  return cue.words.map((w: TranscriptWord) => w.text).join(' ');
}

/** The cue and word spoken at `ms`: the last word that started at or before it. */
export function positionAt(cues: TranscriptCue[], ms: number): WordRef | null {
  let cue = -1;
  for (let i = 0; i < cues.length; i++) {
    if (cues[i].startMs <= ms) {
      cue = i;
    }
  }
  if (cue < 0) {
    return null;
  }
  let word = 0;
  const words = cues[cue].words;
  for (let i = 0; i < words.length; i++) {
    if (words[i].atMs <= ms) {
      word = i;
    }
  }
  return new WordRef(cue, word);
}

/** The words whose start lies in `from`..`to`, in order. */
export function wordsBetween(cues: TranscriptCue[], from: number, to: number): TranscriptWord[] {
  const out: TranscriptWord[] = [];
  for (const cue of cues) {
    if (cue.endMs < from || cue.startMs > to) {
      continue;
    }
    for (const w of cue.words) {
      if (w.atMs >= from && w.atMs <= to) {
        out.push(w);
      }
    }
  }
  return out;
}

/** True when the first strong character of `text` is right to left (Hebrew or Arabic). */
export function isRtl(text: string): boolean {
  for (let i = 0; i < text.length; i++) {
    const c = text.charCodeAt(i);
    if ((c >= 0x0590 && c <= 0x08FF) || (c >= 0xFB1D && c <= 0xFDFF) || (c >= 0xFE70 && c <= 0xFEFF)) {
      return true;
    }
    if ((c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || (c >= 0xC0 && c <= 0x24F) ||
      (c >= 0x370 && c <= 0x52F)) {
      return false;
    }
  }
  return false;
}

/** One day of messages. */
export class DayGroup {
  key: string;
  dayMs: number;
  messages: VoiceMessage[];

  constructor(key: string, dayMs: number, messages: VoiceMessage[]) {
    this.key = key;
    this.dayMs = dayMs;
    this.messages = messages;
  }
}

/** Messages grouped by local day, oldest first. */
export function groupByDay(messages: VoiceMessage[]): DayGroup[] {
  const sorted = messages.slice().sort((a: VoiceMessage, b: VoiceMessage): number => a.atMs - b.atMs);
  const out: DayGroup[] = [];
  for (const m of sorted) {
    const d = new Date(m.atMs);
    const start = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
    const key = `${d.getFullYear()}-${d.getMonth() + 1}-${d.getDate()}`;
    if (out.length > 0 && out[out.length - 1].key === key) {
      out[out.length - 1].messages.push(m);
    } else {
      out.push(new DayGroup(key, start, [m]));
    }
  }
  return out;
}

/** What the microphone does with the finger: 'keep', 'cancel' or 'lock'. */
export function pressOf(dx: number, dy: number, rtl: boolean): string {
  const toward = rtl ? -dx : dx;
  if (toward < -CANCEL_VP) {
    return 'cancel';
  }
  if (dy < -LOCK_VP) {
    return 'lock';
  }
  return 'keep';
}

/** The model new jobs use: the setting, or the installed recommended one, or the first recommended. */
export function effectiveModel(setting: string, models: SpeechModel[]): string {
  if (setting.length > 0) {
    return setting;
  }
  for (const m of models) {
    if (m.recommended && m.installed) {
      return m.id;
    }
  }
  for (const m of models) {
    if (m.recommended) {
      return m.id;
    }
  }
  return '';
}

export function jobOptions(lang: string, model: string, translate: boolean, vocabulary: boolean,
  again: boolean, speakers: boolean = false, speakersOnly: boolean = false): SpeechJobOptions {
  const o: SpeechJobOptions = {
    lang: lang,
    model: model,
    translate: translate,
    vocabulary: vocabulary,
    speakers: speakers || speakersOnly,
    speakerCount: 0,
    threads: 0,
    speakersOnly: speakersOnly,
    again: again
  };
  return o;
}

/**
 * 48 kHz mono S16LE to 16 kHz: the mean of each three samples. Returns the bytes to append to the
 * core's PCM file; `samples` may hold a trailing one or two that wait for the next call.
 */
export function downsample48to16(samples: Int16Array): Int16Array {
  const n = Math.floor(samples.length / 3);
  const out = new Int16Array(n);
  for (let i = 0; i < n; i++) {
    out[i] = Math.round((samples[3 * i] + samples[3 * i + 1] + samples[3 * i + 2]) / 3);
  }
  return out;
}

/** The file name of the PCM kept for a voice note, from its audio path. */
export function pcmNameOf(audioPath: string): string {
  const slash = audioPath.lastIndexOf('/');
  const name = slash >= 0 ? audioPath.substring(slash + 1) : audioPath;
  const dot = name.lastIndexOf('.');
  return `${dot > 0 ? name.substring(0, dot) : name}.pcm`;
}

/** The library path of a notebook recording's audio file. */
export function recordingAudioPath(notebookPath: string, file: string): string {
  return notebookPath.length === 0 ? `audio/${file}` : `${notebookPath}/audio/${file}`;
}

const SPEECH_ERROR_PREFIXES: string[] = ['invalid argument:', 'not found:', 'transcription:'];

/**
 * The reason of a core speech error, without the core's prefixes ("invalid argument:
 * transcription: "), which mean nothing to the reader; starts with a capital (the same wording
 * as iOS and Android).
 */
export function cleanSpeechError(message: string): string {
  let m = message.trim();
  let changed = true;
  while (changed) {
    changed = false;
    for (const prefix of SPEECH_ERROR_PREFIXES) {
      if (m.toLowerCase().startsWith(prefix)) {
        m = m.substring(prefix.length).trim();
        changed = true;
      }
    }
  }
  return m.length > 0 ? m.charAt(0).toUpperCase() + m.substring(1) : m;
}

/** A download failed because the core has no model list. */
export function isMissingModelList(message: string): boolean {
  return cleanSpeechError(message).startsWith('The model list is not available');
}

/** Fetching the model list again answered that it is not there (HTTP 4xx): not published yet. */
export function modelListNotOnline(refreshError: string): boolean {
  return refreshError.indexOf('HTTP 4') >= 0;
}

/**
 * Flow 5 R2 (Ali, 26 Nov 2026): after Stop, transcribe Ask (the default; the app offers it), Always or Never. The
 * values before it read on: "now" and "charging" are Always (charging with While charging), "manual" is Never.
 */
export function transcribeWhen(stored: string): string {
  switch (stored) {
    case 'always':
    case 'now':
    case 'charging':
      return 'always';
    case 'never':
    case 'manual':
      return 'never';
    default:
      return 'ask';
  }
}
