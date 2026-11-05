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
