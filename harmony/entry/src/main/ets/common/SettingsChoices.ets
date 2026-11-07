// SPDX-License-Identifier: GPL-3.0-or-later

// The choices behind the settings of flow 8 that the app keeps itself: what opens at startup and
// what the finger taps do. Plain functions, tested with hypium; the same rules as Android.

/** Settings › General › Open at startup; the value in the synced settings. */
export type StartupChoice = 'lastNotebook' | 'library' | 'newNote';

/** Settings › Gestures and keyboard: what a two- or three-finger tap does. */
export type TapAction = 'undo' | 'redo' | 'none';

export function isStartupChoice(v: string): boolean {
  return v === 'lastNotebook' || v === 'library' || v === 'newNote';
}

export function isTapAction(v: string): boolean {
  return v === 'undo' || v === 'redo' || v === 'none';
}

/** What the app does with the saved tabs when it starts. */
export class StartupPlan {
  /** The tabs cover the library. */
  showTabs: boolean;
  /** Tabs open on the page they were left on; otherwise on their first page. */
  keepPages: boolean;
  /** A new note opens in front. */
  newNote: boolean;

  constructor(showTabs: boolean, keepPages: boolean, newNote: boolean) {
    this.showTabs = showTabs;
    this.keepPages = keepPages;
    this.newNote = newNote;
  }
}

/** The plan for a start of the app, from Open at startup and Resume where you left off. */
export function startupPlan(choice: StartupChoice, resume: boolean): StartupPlan {
  if (choice === 'library') {
    return new StartupPlan(false, resume, false);
  }
  if (choice === 'newNote') {
    return new StartupPlan(false, resume, true);
  }
  return new StartupPlan(true, resume, false);
}

/** The value of a synced boolean: JSON true or false; undefined when unset or malformed. */
export function syncedBool(json: string | null | undefined): boolean | undefined {
  const s = (json ?? '').trim();
  if (s === 'true') {
    return true;
  }
  if (s === 'false') {
    return false;
  }
  return undefined;
}

/** Settings › Gestures and keyboard › Tap timeout (PEN-05): 200, 250 or 350 ms; 250 is Normal. */
export const TAP_TIMEOUTS: number[] = [200, 250, 350];
export const DEFAULT_TAP_TIMEOUT: number = 250;

/** The nearest of the three; Normal for none. */
export function cleanTapTimeout(ms: number | undefined): number {
  if (ms === undefined || Number.isNaN(ms)) {
    return DEFAULT_TAP_TIMEOUT;
  }
  let best = TAP_TIMEOUTS[0];
  for (const t of TAP_TIMEOUTS) {
    if (Math.abs(t - ms) < Math.abs(best - ms)) {
      best = t;
    }
  }
  return best;
}

/** Settings › Appearance › Text size (flow 8): percent on top of the system's font size. */
export const TEXT_SCALES: number[] = [85, 100, 115, 130, 150];
export const DEFAULT_TEXT_SCALE: number = 100;

export function cleanTextScale(percent: number | undefined): number {
  if (percent === undefined || Number.isNaN(percent)) {
    return DEFAULT_TEXT_SCALE;
  }
  let best = TEXT_SCALES[0];
  for (const t of TEXT_SCALES) {
    if (Math.abs(t - percent) < Math.abs(best - percent)) {
      best = t;
    }
  }
  return best;
}

/** Settings › Study › Daily reminder: "19:00", or '' for off; anything else is off. */
export function parseReminderTime(value: string): string {
  const m = /^(\d{1,2}):(\d{2})$/.exec(value.trim());
  if (m === null) {
    return '';
  }
  const h = Number(m[1]);
  const min = Number(m[2]);
  if (h > 23 || min > 59) {
    return '';
  }
  return `${h < 10 ? '0' : ''}${h}:${m[2]}`;
}

/** The hour and minute of a reminder time from parseReminderTime. */
export function reminderParts(time: string): number[] {
  const parts = time.split(':');
  return [Number(parts[0]), Number(parts[1])];
}

/** The time the reminder row offers when it is turned on, as in the design. */
export const DEFAULT_REMINDER_TIME: string = '19:00';

/** When a tip was seen, as "Tips you have seen" says it: 'today', 'yesterday' or 'earlier'. */
export function seenDay(atMs: number, nowMs: number): string {
  const at = new Date(atMs);
  const now = new Date(nowMs);
  const day = (d: Date): number => new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
  const diff = Math.round((day(now) - day(at)) / 86400000);
  return diff <= 0 ? 'today' : diff === 1 ? 'yesterday' : 'earlier';
}
