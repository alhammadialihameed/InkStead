// SPDX-License-Identifier: GPL-3.0-or-later

/**
 * Whether the app lock is on (UI-26), for code that must not act or show anything while it is. Only AppLockCenter sets
 * it. Plain logic without imports, so anything can use it and it can be unit tested. Until AppLockCenter has read the
 * setting, Inkstead counts as locked.
 */
export class LockState {
  private static on: boolean = true;
  private static waiting: Map<string, () => void> = new Map();
  private static waiters: (() => void)[] = [];
  private static noNames: boolean = true;
  private static nameWatchers: Set<() => void> = new Set();
  /** Set by AppLockCenter: something opened above the page, so the lock goes above it again. */
  static onLayer: () => void = () => {
  };
  /** Set by AppLockCenter: locks first when the time away is over, also before the app is back in front. */
  static lockIfDue: () => void = () => {
  };

  static isLocked(): boolean {
    return LockState.on;
  }

  /**
   * Whether what shows outside the app (notifications, media controls) may not name a note, a subject or anything else
   * of the library: while the lock is turned on, also while Inkstead is unlocked, and until its setting is known.
   */
  static hidesNames(): boolean {
    return LockState.noNames;
  }

  /** AppLockCenter only. */
  static setHidesNames(hide: boolean): void {
    if (hide !== LockState.noNames) {
      LockState.noNames = hide;
      LockState.nameWatchers.forEach((run: () => void) => run());
    }
  }

  /** Runs `run` when hidesNames changes, until unwatchNames. */
  static watchNames(run: () => void): void {
    LockState.nameWatchers.add(run);
  }

  static unwatchNames(run: () => void): void {
    LockState.nameWatchers.delete(run);
  }

  /** AppLockCenter only. After an unlock, what waited runs in the order it came. */
  static set(locked: boolean): void {
    LockState.on = locked;
    if (locked) {
      return;
    }
    const waiters = LockState.waiters;
    LockState.waiters = [];
    waiters.forEach((resolve: () => void) => resolve());
    const runs = Array.from(LockState.waiting.values());
    LockState.waiting.clear();
    runs.forEach((run: () => void) => {
      try {
        run();
      } catch (e) {
        // One that fails stops neither the others nor the unlock.
      }
    });
  }

  /** Runs `run` now, or after the unlock. While locked, only the newest with the same `key` waits. */
  static whenUnlocked(key: string, run: () => void): void {
    if (!LockState.on) {
      run();
      return;
    }
    LockState.waiting.delete(key);
    LockState.waiting.set(key, run);
  }

  /** Resolves while Inkstead is unlocked: now, or after the unlock. */
  static async unlocked(): Promise<void> {
    LockState.lockIfDue();
    while (LockState.on) {
      await new Promise<void>((resolve: () => void) => {
        LockState.waiters.push(resolve);
      });
      // It may have locked again before this went on.
      LockState.lockIfDue();
    }
  }

  /**
   * For what would show above the lock or outside the app (a dialog, the share panel, a save screen) or change the
   * open library, when it can come after something else has finished. `open` runs while Inkstead is unlocked, checked
   * right before it. While it is locked, it waits for the unlock.
   */
  static async whileUnlocked<T>(open: () => Promise<T>): Promise<T> {
    await LockState.unlocked();
    return open();
  }

  /** A sheet, full-screen cover or menu opened (design/SheetStyle.ets). */
  static layerOpened(): void {
    if (LockState.on) {
      LockState.onLayer();
    }
  }

  /**
   * Runs `act` only while Inkstead is unlocked, checked right before it: for an answer to a request, whose screen may
   * have opened before the lock. False when it is locked: nothing ran, and the request still waits.
   */
  static guard(act: () => void): boolean {
    LockState.lockIfDue();
    if (LockState.on) {
      return false;
    }
    act();
    return true;
  }
}
