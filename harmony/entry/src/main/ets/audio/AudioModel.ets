// SPDX-License-Identifier: GPL-3.0-or-later

import inkstead, { PageMoment, RecordingEvent, ReplayMode, ReplaySettings, TimeLink } from 'libinkstead_ohos.so';

// Pure helpers and the small bridge over the core's free audio functions (AUD-01 to AUD-06).
// Everything here is arithmetic or string work so the whole file runs in the local unit tests,
// where the native module is not packaged.

/** The fixed playback speeds every platform offers (AUD-05); HarmonyOS sets the pace. */
export const SPEED_STEPS: number[] = [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2, 3];
/** Skip back and forward step, in milliseconds. */
export const SKIP_MS = 15000;
/** Default lead-in before a tapped stroke, in seconds (AUD-02). */
export const DEFAULT_LEAD_IN_S = 2;
/** Default recording quality: AAC-LC 64 kbit/s, mono, 48 kHz (AUD-01). */
export const DEFAULT_BITRATE = 64000;

/** Flow 5 R4 (Ali, 26 Nov 2026): Follow (the spec default) first, then Build up, Dim future, Off. */
export const REPLAY_MODES: ReplayMode[] = ['follow', 'buildup', 'dimfuture', 'off'];

/** Two zero-padded digits. */
function pad(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}

/** Milliseconds as `m:ss`, or `h:mm:ss` from an hour on (the timeline and time links). */
export function mmss(ms: number): string {
  const total = Math.max(0, Math.floor(ms / 1000));
  const s = total % 60;
  const m = Math.floor(total / 60) % 60;
  const h = Math.floor(total / 3600);
  return h > 0 ? `${h}:${pad(m)}:${pad(s)}` : `${m}:${pad(s)}`;
}

/** "1x", "1.5x", "2x", without a trailing ".0". */
export function speedLabel(speed: number): string {
  const text = Number.isInteger(speed) ? `${speed}` : `${speed}`;
  return `${text}×`;
}

/** Replay modes arrive through N-API as lowercase; book.json stores dimFuture and buildUp. */
export function normalizeReplayMode(mode: string): ReplayMode {
  const k = mode.replace(/[_\s-]/g, '').toLowerCase();
  if (k === 'dimfuture') {
    return 'dimfuture';
  }
  if (k === 'buildup') {
    return 'buildup';
  }
  if (k === 'off') {
    return 'off';
  }
  return 'follow';
}

/** A replay settings object with the documented defaults, clamped by the core on the way in. */
export function defaultReplay(): ReplaySettings {
  return {
    mode: 'follow',
    followPage: true,
    futureOpacity: 0.2,
    highlightMs: 3000,
    showUntimestamped: true
  };
}

/** The lead-in for a tap, in milliseconds; seconds below 0 count as 0. */
export function leadInMs(seconds: number): number {
  return Math.max(0, Math.round(seconds * 1000));
}

/** The `12:34` label of a time link, the same as the timeline. */
export function timeLinkLabel(atMs: number): string {
  return mmss(atMs);
}

/** Whole seconds for the W3C Media Fragments `#t=` part. */
function timeLinkSeconds(atMs: number): number {
  return Math.max(0, Math.round(atMs / 1000));
}

/**
 * The wikilink for a moment in a recording, `[[Biology.ink/audio/r_….m4a#t=754|12:34]]`
 * (AUD-02 step 8). Prefers the core so the format stays identical across platforms.
 */
export function audioTimeLink(notebookPath: string, rec: string, ext: string, atMs: number): string {
  if (inkstead !== undefined && typeof inkstead.audioTimeLink === 'function') {
    try {
      return inkstead.audioTimeLink(notebookPath, rec, ext, atMs);
    } catch (e) {
      // fall through to the local form
    }
  }
  const base = notebookPath.replace(/\/+$/, '');
  return `[[${base}/audio/${rec}.${ext}#t=${timeLinkSeconds(atMs)}|${mmss(atMs)}]]`;
}

/**
 * Parses a time link back into its parts. The core reads the W3C Media Fragments forms; the local
 * fallback reads the whole-seconds form this app writes.
 */
export function parseAudioTimeLink(link: string): TimeLink | null {
  if (inkstead !== undefined && typeof inkstead.parseAudioTimeLink === 'function') {
    try {
      return inkstead.parseAudioTimeLink(link);
    } catch (e) {
      // fall through to the local form
    }
  }
  const m = /^\[\[\s*([^\]|#]+?\/audio\/(r_[A-Za-z0-9]+)\.(m4a|aac))#t=(\d+(?:\.\d+)?)/.exec(link.trim());
  if (m === null) {
    return null;
  }
  const filePath = m[1];
  const atMs = Math.round(parseFloat(m[4]) * 1000);
  const rec = m[2];
  const ext = m[3];
  const notebook = filePath.substring(0, filePath.length - `/audio/${rec}.${ext}`.length);
  return { notebook: notebook, rec: rec, ext: ext, atMs: atMs, filePath: filePath };
}

/** The page to show at a moment, the last moment at or before `tMs` (AUD-03 "Follow page"). */
export function followPage(moments: PageMoment[], tMs: number): string | null {
  if (inkstead !== undefined && typeof inkstead.followPage === 'function') {
    try {
      return inkstead.followPage(moments, tMs);
    } catch (e) {
      // fall through
    }
  }
  let page: string | null = null;
  for (const m of moments) {
    if (m.atMs <= tMs) {
      page = m.pageId;
    } else {
      break;
    }
  }
  return page;
}

/** The peak absolute sample of S16LE PCM, 0..1. */
export function peakOf(samples: Int16Array): number {
  if (samples.length === 0) {
    return 0;
  }
  let peak = 0;
  for (let i = 0; i < samples.length; i++) {
    const v = Math.abs(samples[i]);
    if (v > peak) {
      peak = v;
    }
  }
  return peak / 32768;
}

/** A stretch of a recording, in milliseconds. */
export class TimeSpan {
  fromMs: number;
  toMs: number;

  constructor(fromMs: number, toMs: number) {
    this.fromMs = fromMs;
    this.toMs = toMs;
  }
}

/** Below this share of the loudest bar a stretch counts as silent (Skip silence, flow 5). */
export const SILENCE_LEVEL = 0.06;
/** Silence shorter than this is a pause in speech and is kept. */
export const SILENCE_MIN_MS = 1200;
/** A little of each silence is kept so words are not clipped. */
export const SILENCE_KEEP_MS = 250;

/**
 * The silent stretches of a recording from its waveform bars (the levels the app reads for the
 * waveform): runs of bars under SILENCE_LEVEL of the loudest one that last SILENCE_MIN_MS or more,
 * each shortened by SILENCE_KEEP_MS at both ends.
 */
export function silentSpans(bars: number[], durationMs: number): TimeSpan[] {
  const out: TimeSpan[] = [];
  if (bars.length === 0 || durationMs <= 0) {
    return out;
  }
  const loudest = Math.max(...bars);
  if (loudest <= 0) {
    return out;
  }
  const step = durationMs / bars.length;
  let start = -1;
  for (let i = 0; i <= bars.length; i++) {
    const quiet = i < bars.length && bars[i] / loudest < SILENCE_LEVEL;
    if (quiet && start < 0) {
      start = i;
    } else if (!quiet && start >= 0) {
      const from = start * step + SILENCE_KEEP_MS;
      const to = Math.min(durationMs, i * step) - SILENCE_KEEP_MS;
      if (to - from >= SILENCE_MIN_MS - 2 * SILENCE_KEEP_MS) {
        out.push(new TimeSpan(Math.round(from), Math.round(to)));
      }
      start = -1;
    }
  }
  return out;
}

/** Where to jump when playback at `positionMs` is inside a silent stretch, or -1. */
export function skipSilenceTarget(spans: TimeSpan[], positionMs: number): number {
  for (const s of spans) {
    if (positionMs >= s.fromMs && positionMs < s.toMs - 100) {
      return s.toMs;
    }
  }
  return -1;
}

/** `count` bars from `bars`, each the loudest of its share, for a narrower waveform. */
export function shrinkBars(bars: number[], count: number): number[] {
  if (bars.length <= count) {
    return bars;
  }
  const out: number[] = [];
  for (let i = 0; i < count; i++) {
    const a = Math.floor(i * bars.length / count);
    const b = Math.max(a + 1, Math.floor((i + 1) * bars.length / count));
    out.push(Math.max(...bars.slice(a, b)));
  }
  return out;
}

/** The marked moments' times in order; the first is "Marked moment 1" (flow 5, Main). */
export function markTimes(events: RecordingEvent[]): number[] {
  return events.filter((e: RecordingEvent) => e.kind === 'marker').map((e: RecordingEvent) => e.atMs)
    .sort((a: number, b: number) => a - b);
}

/** The numbers (from 1) of the marks in `fromMs` until `toMs`, for one transcript passage. */
export function markNumbersBetween(times: number[], fromMs: number, toMs: number): number[] {
  const out: number[] = [];
  times.forEach((t: number, i: number) => {
    if (t >= fromMs && t < toMs) {
      out.push(i + 1);
    }
  });
  return out;
}
