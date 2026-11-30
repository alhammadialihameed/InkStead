// SPDX-License-Identifier: GPL-3.0-or-later

/**
 * Whether the app lock is on (UI-26), for code that must not act or show anything while it is. Only AppLockCenter sets
 * it. Plain logic without imports, so anything can use it and it can be unit tested. Until AppLockCenter has read the
 * setting, Inkstead counts as locked.
 */
export class LockState {
  private static on: boolean = true;
  private static waiting: Map<string, () => void> = new Map();
  /** Set by AppLockCenter: locks first when the time away is over, also before the app is back in front. */
  static lockIfDue: () => void = () => {
  };

  static isLocked(): boolean {
    return LockState.on;
  }

  /** AppLockCenter only. After an unlock, what waited runs in the order it came. */
  static set(locked: boolean): void {
    LockState.on = locked;
    if (locked) {
      return;
    }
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
