// SPDX-License-Identifier: GPL-3.0-or-later

// AUD-26, Listen to a note (design f5-m12 "Listen to a note", "Listen as a conversation"): the times, speeds,
// languages and voices of the Listen panel. Pure, for the tests; the core calls are in ListenCore.

import { AiUtterance, AiVoice } from 'libinkstead_ohos.so';
import { ListenUtterance, ttsLanguage } from './NoteSpeaker';

/** The system voice gives no durations: the times are estimates at about 160 words a minute at 1× (as on iPad). */
export const LISTEN_WORDS_PER_MINUTE: number = 160;

/** The speeds the panel offers (f5-m12): 1×, 1.25× and 1.5×. */
export const LISTEN_SPEEDS: number[] = [1, 1.25, 1.5];

/** The words of a piece, as the estimate counts them. */
export function listenWords(text: string): number {
  const t = text.trim();
  return t.length === 0 ? 0 : t.split(/\s+/).length;
}

/** How long `script` takes at `speed`, in seconds (an estimate from its words). */
export function listenSeconds(script: ListenUtterance[], speed: number): number {
  let words = 0;
  for (const u of script) {
    words += listenWords(u.text);
  }
  return words / (LISTEN_WORDS_PER_MINUTE / 60 * Math.max(speed, 0.5));
}

/** How far along: the pieces before `index`, in seconds. */
export function listenElapsed(script: ListenUtterance[], index: number, speed: number): number {
  return listenSeconds(script.slice(0, Math.max(0, Math.min(index, script.length))), speed);
}

/** "1:55": seconds, rounded, as minutes and seconds (hours as minutes, as a note is rarely that long). */
export function listenClock(seconds: number): string {
  const s = Math.max(0, Math.round(seconds));
  const rest = s % 60;
  return `${Math.floor(s / 60)}:${rest < 10 ? '0' : ''}${rest}`;
}

/** Elapsed over total, 0 to 1, for the progress bar. */
export function listenFraction(elapsed: number, total: number): number {
  return total > 0 ? Math.min(1, Math.max(0, elapsed / total)) : 0;
}

/** "1.25×". */
export function listenSpeedLabel(speed: number): string {
  return `${speed}×`;
}

/** The segment of `speed` (1× when it is not one of the panel's). */
export function listenSpeedIndex(speed: number): number {
  const at = LISTEN_SPEEDS.indexOf(speed);
  return at >= 0 ? at : 0;
}

/** The speed of segment `index`. */
export function listenSpeedAt(index: number): number {
  return index >= 0 && index < LISTEN_SPEEDS.length ? LISTEN_SPEEDS[index] : 1;
}

/** 'en' from 'en-Latn-US' or 'en_US'. */
export function baseLanguage(tag: string): string {
  const parts = tag.split(/[-_]/);
  return parts.length > 0 ? parts[0].toLowerCase() : '';
}

/** The language to read a piece in: its own, else the note's. */
export function utteranceLanguage(u: ListenUtterance, noteLang: string): string {
  return u.lang.length > 0 ? u.lang : noteLang;
}

/**
 * The languages Core Speech Kit's textToSpeech reads: Chinese and English, with its own voices and none to add
 * (API reference: developer.huawei.com/consumer/cn/doc/harmonyos-references/hms-ai-texttospeech).
 */
export const READ_ALOUD_LANGUAGES: string[] = ['zh', 'en'];

/** The base language with the most words in `script` ('' for an empty script). */
export function mainLanguage(script: ListenUtterance[], noteLang: string): string {
  const words = new Map<string, number>();
  let best = '';
  let most = -1;
  for (const u of script) {
    const lang = baseLanguage(utteranceLanguage(u, noteLang));
    const n = (words.get(lang) ?? 0) + listenWords(u.text);
    words.set(lang, n);
    if (n > most) {
      most = n;
      best = lang;
    }
  }
  return best;
}

/**
 * Whether this device can read the script: its main language is Chinese or English. Checked before Play and Save as
 * recording, so a Dutch or Arabic note says so instead of being read in the wrong voice or stopping on the way.
 */
export function canReadAloud(script: ListenUtterance[], noteLang: string): boolean {
  const lang = mainLanguage(script, noteLang);
  return lang.length === 0 || READ_ALOUD_LANGUAGES.indexOf(lang) >= 0;
}

/** The engine's language tag for a piece: the system region goes with the note's own language only. */
export function listenTag(lang: string, noteLang: string, region: string): string {
  const l = lang.length > 0 ? lang : noteLang;
  return ttsLanguage(l, baseLanguage(l) === baseLanguage(noteLang) ? region : '');
}

/** 1 for the first voice of a conversation, 2 for the second: "Voice 1", "Voice 2". */
export function speakerNumber(u: ListenUtterance): number {
  return u.speaker === 1 ? 2 : 1;
}

/** "Key points · Pendulum lab" for a view, else the note's title. */
export function listenSubtitle(title: string, viewName: string): string {
  return viewName.length > 0 ? `${viewName} · ${title}` : title;
}

/** The core's pieces as the speaker's (the two are separate types in ArkTS). */
export function utterancesOf(pieces: AiUtterance[]): ListenUtterance[] {
  return pieces.map((p: AiUtterance) => {
    const u: ListenUtterance = { text: p.text, lang: p.lang, speaker: Number(p.speaker), heading: p.heading === true };
    return u;
  });
}

/** A device voice's id for the core: the language and the engine's `person`. */
export function voiceId(lang: string, person: number): string {
  return `${person}|${lang}`;
}

/** The engine's `person` of a voice id; 0 (the default voice) for none. */
export function personOf(id: string): number {
  const at = id.indexOf('|');
  const n = at > 0 ? Number(id.substring(0, at)) : NaN;
  return Number.isInteger(n) && n >= 0 ? n : 0;
}

/**
 * The voice for `lang` without the core, as its pick_voice: the chosen one when it speaks the language, else the
 * best of the language's (the system region first, then quality); null when the device has none.
 */
export function fallbackPickVoice(lang: string, voices: AiVoice[], chosen: string | null, region: string): string | null {
  const want = baseLanguage(lang);
  if (want.length === 0) {
    return null;
  }
  const matching = voices.filter((v: AiVoice) => baseLanguage(v.lang) === want);
  if (chosen !== null && matching.some((v: AiVoice) => v.id === chosen)) {
    return chosen;
  }
  let best: AiVoice | undefined = undefined;
  let bestRank = -1;
  const r = region.toLowerCase();
  for (const v of matching) {
    const rank = (r.length > 0 && v.lang.toLowerCase().endsWith(r) ? 1000000 : 0) + Number(v.quality);
    if (rank > bestRank) {
      best = v;
      bestRank = rank;
    }
  }
  return best === undefined ? null : best.id;
}

/** Two voices for a conversation without the core: two different ones, or the same one twice; none without a voice. */
export function fallbackConversationVoices(lang: string, voices: AiVoice[], region: string): string[] {
  const first = fallbackPickVoice(lang, voices, null, region);
  if (first === null) {
    return [];
  }
  const second = fallbackPickVoice(lang, voices.filter((v: AiVoice) => v.id !== first), null, region);
  return [first, second === null ? first : second];
}

/** The voice of a conversation's piece from the pair: speaker 0 the first, 1 the second. */
export function conversationVoice(pair: string[], speaker: number): string {
  return pair.length === 0 ? '' : pair[Math.abs(speaker) % pair.length];
}

/**
 * The script of a Markdown text without the core (a view, when the installed core is older): one piece per
 * paragraph line, the marks of headings, lists and tasks taken off; a heading is marked so the voice pauses.
 */
export function fallbackScriptOf(markdown: string): ListenUtterance[] {
  const pieces: ListenUtterance[] = [];
  let inProperties = false;
  const lines = markdown.split('\n');
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i].trim();
    if (i === 0 && line === '---') {
      inProperties = true;
      continue;
    }
    if (inProperties) {
      inProperties = line !== '---';
      continue;
    }
    const heading = line.startsWith('#');
    const text = line.replace(/^#+\s*/, '').replace(/^[-*+]\s+(\[[ xX]\]\s+)?/, '').replace(/^\d+[.)]\s+/, '')
      .replace(/[*_`]/g, '').trim();
    if (text.length > 0) {
      const u: ListenUtterance = { text: text, lang: '', speaker: 0, heading: heading };
      pieces.push(u);
    }
  }
  return pieces;
}
