// SPDX-License-Identifier: GPL-3.0-or-later

import { AppLock, LibraryItem } from 'libinkstead_ohos.so';

// Plain logic for the app lock (UI-26) and locked notebooks (PAG-25) of M9, kept apart from the
// UI and the core so it can be unit tested. With the native core the rules come from its
// `applock` module (CoreBridge.appLockRules); PlainAppLockRules is the same without it.

/** Bumped when the app lock locks or unlocks; Index shows or hides the lock screen. */
export const APP_LOCK_STATE_KEY: string = 'inkstead.appLockState';
/** True while something covers Inkstead: it is locked, or the lock is on and it was left. */
export const APP_COVERED_KEY: string = 'inkstead.appCovered';
/** The quick note shown alone over the lock screen ("Quick capture while locked"), or ''. */
export const LOCKED_CAPTURE_KEY: string = 'inkstead.lockedCapture';
/** Bumped when the app lock setting changes. */
export const APP_LOCK_SETTING_KEY: string = 'inkstead.appLockSetting';
/** The key in this device's preferences. */
export const APP_LOCK_KEY: string = 'privacy.appLock';
/** "Lock after" choices in minutes; 0 locks as soon as Inkstead leaves the screen. */
export const APP_LOCK_AFTER: number[] = [0, 1, 5, 15];

export function defaultAppLock(): AppLock {
  const lock: AppLock = { on: false, afterMinutes: 0, quickCapture: true };
  return lock;
}

// One change of the setting each, so it leaves what another change set.

export function turnedOff(now: AppLock): AppLock {
  const next: AppLock = { on: false, afterMinutes: now.afterMinutes, quickCapture: now.quickCapture };
  return next;
}

export function withAfter(now: AppLock, minutes: number): AppLock {
  const next: AppLock = { on: now.on, afterMinutes: minutes, quickCapture: now.quickCapture };
  return next;
}

export function withQuickCapture(now: AppLock, allowed: boolean): AppLock {
  const next: AppLock = { on: now.on, afterMinutes: now.afterMinutes, quickCapture: allowed };
  return next;
}

/** The rules the core has; see docs/formats/app-lock.md. */
export interface AppLockRules {
  parse(json: string | null): AppLock;
  json(lock: AppLock): string;
  locksOnReturn(lock: AppLock, leftAtMs: number | null, nowMs: number): boolean;
  capturesWhileLocked(lock: AppLock): boolean;
  hidesInAppSwitcher(lock: AppLock, lockedNotebookOpen: boolean): boolean;
}

/** The longest offered choice that is not longer than `minutes`. */
function roundDown(minutes: number): number {
  let best = 0;
  for (const c of APP_LOCK_AFTER) {
    if (c <= minutes) {
      best = c;
    }
  }
  return best;
}

export class PlainAppLockRules implements AppLockRules {
  parse(json: string | null): AppLock {
    const lock = defaultAppLock();
    if (json === null || json.length === 0) {
      return lock;
    }
    try {
      const o = JSON.parse(json) as Record<string, Object>;
      if (o === null || typeof o !== 'object' || Array.isArray(o)) {
        return lock;
      }
      lock.on = o['on'] === true;
      const after = o['after'];
      lock.afterMinutes = typeof after === 'number' ? roundDown(after) : 0;
      lock.quickCapture = o['quickCapture'] !== false;
    } catch (e) {
      return defaultAppLock();
    }
    return lock;
  }

  json(lock: AppLock): string {
    const after = APP_LOCK_AFTER.indexOf(lock.afterMinutes) >= 0 ? lock.afterMinutes : 0;
    return `{"after":${after},"on":${lock.on},"quickCapture":${lock.quickCapture}}`;
  }

  locksOnReturn(lock: AppLock, leftAtMs: number | null, nowMs: number): boolean {
    if (!lock.on) {
      return false;
    }
    if (leftAtMs === null || lock.afterMinutes === 0 || nowMs < leftAtMs) {
      return true;
    }
    return nowMs - leftAtMs >= lock.afterMinutes * 60000;
  }

  capturesWhileLocked(lock: AppLock): boolean {
    return !lock.on || lock.quickCapture;
  }

  hidesInAppSwitcher(lock: AppLock, lockedNotebookOpen: boolean): boolean {
    return lock.on || lockedNotebookOpen;
  }
}

/** The lock entry an item's menu gets: "Lock notebook", "Remove lock", or none. */
export type ItemLockAction = 'lock' | 'removeLock' | 'none';

export function lockActionFor(item: LibraryItem): ItemLockAction {
  if (`${item.kind}` !== 'notebook') {
    return 'none';
  }
  return item.locked === true ? 'removeLock' : 'lock';
}

/** What has to happen before an item opens, from the core. */
export type NotebookAccess = 'open' | 'authenticate' | 'unlock';

/** The core's answer as one of the three, whatever case it came in. */
export function accessOf(value: string): NotebookAccess {
  const v = `${value}`.toLowerCase();
  return v === 'authenticate' ? 'authenticate' : v === 'unlock' ? 'unlock' : 'open';
}

/** The tabs (by path) of locked notebooks that may no longer show. */
export function closedTabs(paths: string[], locked: string[], access: (path: string) => NotebookAccess): string[] {
  return paths.filter((p: string) => locked.indexOf(p) >= 0 && access(p) !== 'open');
}

/**
 * What a launch's intent (a quick capture, a shortcut, a reminder, a link) does while the app lock
 * may be up (UI-26): run as usual, show only a new typed note over the lock screen ("Quick capture
 * while locked"), or wait for the unlock.
 */
export type LockedIntent = 'run' | 'capture' | 'wait';

/**
 * What Back does while the app lock may be up (UI-26): with the lock up it never reaches the app under
 * it. From a quick note written while locked it goes to the lock screen; on the lock screen it leaves
 * the app (the lock stays), as on Android. 'app' means the lock is down and Back goes on as usual.
 */
export type LockedBack = 'app' | 'closeCapture' | 'leave';

export function backWhileLocked(appLocked: boolean, capturing: boolean): LockedBack {
  if (!appLocked) {
    return 'app';
  }
  return capturing ? 'closeCapture' : 'leave';
}

/**
 * What the app frame does about a device that asks to be added (SYN-06), while it may be locked (UI-26) or Add a
 * device is open and answers itself: ask, let it wait for the unlock, say that a request that waited has ended, or
 * nothing. 'shown': Add a device shows it, so it no longer waits, and its end is told there. A lock never answers a
 * request.
 */
export type PairingStep = 'none' | 'ask' | 'shown' | 'wait' | 'ended';

export function pairingStep(locked: boolean, answersItself: boolean, pending: boolean, waited: boolean): PairingStep {
  if (locked) {
    return pending ? 'wait' : 'none';
  }
  if (!pending) {
    return waited ? 'ended' : 'none';
  }
  return answersItself ? 'shown' : 'ask';
}

/**
 * Whether a request waited for the unlock, so only one that ended while locked is told as ended (UI-26, LH-2). One
 * that Add a device or the app frame asked about is accepted, turned away or ended there, and told there.
 */
export class PairingWait {
  private waited: boolean = false;

  next(locked: boolean, answersItself: boolean, pending: boolean): PairingStep {
    const step = pairingStep(locked, answersItself, pending, this.waited);
    if (step !== 'none') {
      this.waited = step === 'wait';
    }
    return step;
  }
}

/**
 * Which of the app's windows are in front, so the time away counts only while none is: switching between the main
 * window and an extra one is not leaving Inkstead.
 */
export class WindowsInFront {
  private ids: string[] = [];

  any(): boolean {
    return this.ids.length > 0;
  }

  /** True when none was in front: Inkstead comes back. */
  enter(id: string): boolean {
    const back = this.ids.length === 0;
    if (this.ids.indexOf(id) < 0) {
      this.ids.push(id);
    }
    return back;
  }

  /** True when none is in front any more: Inkstead was left. */
  leave(id: string): boolean {
    const had = this.ids.length > 0;
    this.ids = this.ids.filter((other: string) => other !== id);
    return had && this.ids.length === 0;
  }
}

/**
 * Why the task view and screenshots show nothing of Inkstead. It is hidden while any reason holds, so one that ends
 * doesn't show what another still hides.
 */
export class PrivacyReasons {
  private secrets: number = 0;
  private lockedIn: string[] = [];

  /** A secret (the recovery code) is on screen, or no longer. */
  secret(shown: boolean): void {
    this.secrets = Math.max(0, this.secrets + (shown ? 1 : -1));
  }

  /** A window shows a locked notebook in a tab, or no longer does. */
  lockedNotebook(window: string, open: boolean): void {
    this.lockedIn = this.lockedIn.filter((w: string) => w !== window);
    if (open) {
      this.lockedIn.push(window);
    }
  }

  hides(rules: AppLockRules, lock: AppLock): boolean {
    return this.secrets > 0 || rules.hidesInAppSwitcher(lock, this.lockedIn.length > 0);
  }
}

/** Whether the item of a capture may show over the lock: a typed note that anyone can read, nothing else. */
export function isLockedNoteItem(item: LibraryItem): boolean {
  return `${item.kind}` === 'note' && item.encrypted !== true && item.locked !== true;
}

export function lockedIntent(appLocked: boolean, capturesWhileLocked: boolean, kind: string): LockedIntent {
  if (!appLocked) {
    return 'run';
  }
  if ((kind === 'note' || kind === 'notebook') && capturesWhileLocked) {
    return 'capture';
  }
  return 'wait';
}

/**
 * Whether Inkstead counts as locked now, for actions from outside the app such as Celia's "Add to
 * a note" (ORG-20). In the background the lock screen only comes up on return, so the lock that
 * will show then counts already; a process started only for an intent (no window yet, `started`
 * false) counts as just started, locked when the lock is on.
 */
export function lockedNow(rules: AppLockRules, lock: AppLock, started: boolean, locked: boolean,
  leftAtMs: number | null, nowMs: number): boolean {
  if (!started) {
    return rules.locksOnReturn(lock, null, nowMs);
  }
  if (locked) {
    return true;
  }
  return leftAtMs !== null && rules.locksOnReturn(lock, leftAtMs, nowMs);
}

/**
 * Whether going from `from` to `to` makes the app lock weaker: turning it off, locking later, or allowing quick
 * capture while locked. Such a change asks for the device's own unlock first (security check, 27 Nov 2026).
 */
export function weakensAppLock(from: AppLock, to: AppLock): boolean {
  if (!from.on) {
    return false;
  }
  return !to.on || to.afterMinutes > from.afterMinutes || (to.quickCapture && !from.quickCapture);
}
