// SPDX-License-Identifier: GPL-3.0-or-later

import { LockState } from './LockState';

/** Where the folders of the libraries that wait for the unlock are kept, also after the app ends: the oldest first. */
export interface WaitingStore {
  get(): string[];
  set(paths: string[]): void;
}

/** The folders in the text that they are saved as; none when it can't be read. */
export function waitingPaths(text: string): string[] {
  if (text.length === 0) {
    return [];
  }
  try {
    const paths = JSON.parse(text) as Object[];
    return Array.isArray(paths) ? paths.filter((p: Object) => typeof p === 'string').map((p: Object) => `${p}`) : [];
  } catch (e) {
    return [];
  }
}

/**
 * Joins, restores, recoveries and shares that end while Inkstead is locked (UI-26): the open library changes only
 * after the unlock. Then each one opens in the order it ended, also after a restart, so the last one ends up open and
 * the person's own library is the same as when none had to wait. Plain logic, so it can be unit tested.
 */
export class WaitingLibrary {
  private store: WaitingStore;
  /** The folders that adopt waits for in this process. */
  private here: string[] = [];

  constructor(store: WaitingStore) {
    this.store = store;
  }

  /** Runs `open` while Inkstead is unlocked. Until then `path` is kept for the next start ('' keeps nothing). */
  async adopt<T>(path: string, open: () => T): Promise<T> {
    if (path.length > 0) {
      this.store.set(this.without(path).concat([path]));
      this.here.push(path);
    }
    try {
      await LockState.unlocked();
      const opened = open();
      if (path.length > 0) {
        this.store.set(this.without(path));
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
   * After a start, once unlocked: `open` gets each folder that still waited when the app ended, the oldest first. True
   * when one is open now. One that can't open (`open` returns false) keeps waiting and doesn't stop the next one, and
   * one that adopt still waits for goes on by itself.
   */
  openAfterStart(open: (path: string) => boolean): boolean {
    let opened = false;
    for (const path of this.store.get()) {
      if (this.here.indexOf(path) < 0 && open(path)) {
        this.store.set(this.without(path));
        opened = true;
      }
    }
    return opened;
  }

  private without(path: string): string[] {
    return this.store.get().filter((other: string) => other !== path);
  }
}
