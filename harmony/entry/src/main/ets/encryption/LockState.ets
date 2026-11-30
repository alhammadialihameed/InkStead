// SPDX-License-Identifier: GPL-3.0-or-later

/** Where the window of an ability is. */
export enum WindowPlace {
  /** Shown, and it takes input. */
  FRONT,
  /** In the background, or shown but taking no input (as in the task view). */
  BEHIND,
  /** Closed, or not one of the app's windows. */
  GONE
}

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
  /**
   * Set by AppLockCenter: locks first when the time away is over, also before the app is back in front. With the
   * context of a window's ability, that window's own time counts too.
   */
  static lockIfDue: (where?: Object) => void = () => {
  };
  /** Set by AppLockCenter: whether the window of this ability context is really in front, not only open. */
  static inFront: (where: Object) => WindowPlace = () => WindowPlace.BEHIND;
  /** Set by AppLockCenter: something that waited for its window can't open any more, and the person hears so. */
  static onDropped: () => void = () => {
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
    LockState.wake();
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

  /** AppLockCenter only: after an unlock, and when a window comes to the front, leaves it or goes. */
  static wake(): void {
    const waiters = LockState.waiters;
    LockState.waiters = [];
    waiters.forEach((resolve: () => void) => resolve());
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

  /** Runs `open` while Inkstead is unlocked, checked in the same step. While it is locked, it waits for the unlock. */
  static async afterUnlock<T>(open: () => T): Promise<T> {
    while (true) {
      LockState.lockIfDue();
      if (!LockState.on) {
        return open();
      }
      await new Promise<void>((resolve: () => void) => {
        LockState.waiters.push(resolve);
      });
    }
  }

  /**
   * For what opens outside the app's own screens (a share panel, a save screen, the print dialog), when that can come
   * after something else has finished. `open` runs while the window it belongs to (`where`, its ability's context) is
   * really in front and Inkstead is unlocked, with both checked right before it. Until then it waits. It never opens
   * in another window. When its own window is gone, the person hears that it didn't work, and this throws.
   */
  static async whileUnlocked<T>(where: Object, open: () => Promise<T>): Promise<T> {
    while (true) {
      LockState.lockIfDue(where);
      const place = LockState.inFront(where);
      if (place === WindowPlace.GONE) {
        LockState.onDropped();
        throw new Error('its window is gone');
      }
      if (!LockState.on && place === WindowPlace.FRONT) {
        return open();
      }
      await new Promise<void>((resolve: () => void) => {
        LockState.waiters.push(resolve);
      });
    }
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
  static guard(act: () => void, where?: Object): boolean {
    LockState.lockIfDue(where);
    if (LockState.on) {
      return false;
    }
    act();
    return true;
  }
}
