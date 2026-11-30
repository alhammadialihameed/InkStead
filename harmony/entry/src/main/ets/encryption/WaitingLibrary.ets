// SPDX-License-Identifier: GPL-3.0-or-later

import { LockState } from './LockState';

/** Where the folder of a library that waits for the unlock is kept, also after the app ends. '' for none. */
export interface WaitingStore {
  get(): string;
  set(path: string): void;
}

/**
 * A join, restore, recovery or share that ends while Inkstead is locked (UI-26): the open library changes only after
 * the unlock. Plain logic, so it can be unit tested.
 */
export class WaitingLibrary {
  private store: WaitingStore;
  /** The folders that adopt waits for in this process. */
  private here: string[] = [];

  constructor(store: WaitingStore) {
    this.store = store;
  }

  /**
   * Runs `open` while Inkstead is unlocked. Until then `path` is kept for the next start. When two wait, the one that
   * ended last is the open library afterwards, as when neither had to wait. '' keeps nothing (the stub).
   */
  async adopt<T>(path: string, open: () => T): Promise<T> {
    if (path.length > 0) {
      this.store.set(path);
      this.here.push(path);
    }
    try {
      await LockState.unlocked();
      const opened = open();
      if (path.length > 0 && this.store.get() === path) {
        this.store.set('');
      }
      return opened;
    } finally {
      const at = this.here.indexOf(path);
      if (at >= 0) {
        this.here.splice(at, 1);
      }
    }
  }

  /**
   * After a start, once unlocked: `open` gets the folder that still waited when the app ended. True when it is open
   * now. One that `open` can't open (it returns false) keeps waiting, and one that adopt still waits for goes on by
   * itself.
   */
  openAfterStart(open: (path: string) => boolean): boolean {
    const path = this.store.get();
    if (path.length === 0 || this.here.indexOf(path) >= 0 || !open(path)) {
      return false;
    }
    this.store.set('');
    return true;
  }
}
