// SPDX-License-Identifier: GPL-3.0-or-later

import { AppLock } from 'libinkstead_ohos.so';
import { AppLockRules, defaultAppLock } from './AppLockModel';

/** Where the app lock's setting is kept on this device. Each step throws when it fails. */
export interface LockStorage {
  /** Opens it when it isn't open yet. */
  open(): void;
  /** '' when nothing was saved. */
  get(): string;
  /** In memory only, until flush. */
  put(text: string): void;
  /** Resolves once everything that was put is saved for the next start. */
  flush(): Promise<void>;
}

/** 'refused': the check failed or was cancelled. 'failed': it could not be saved. Both leave the setting as it was. */
export type LockChange = 'saved' | 'refused' | 'failed';

/**
 * The app lock's setting (UI-26). What it says is always what was really saved: a change counts only once it is saved
 * for the next start, and one that could not be saved is taken back in the storage too. Changes run one at a time, in
 * the order they came, and each starts from the setting that the one before it left. Plain logic, so it can be unit
 * tested.
 */
export class LockSetting {
  private storage: LockStorage;
  private rules: AppLockRules;
  private now: AppLock = defaultAppLock();
  /** `now` as it is saved. */
  private text: string = '';
  private known: boolean = false;
  /** The storage can still hold a change that could not be saved. */
  private undo: boolean = false;
  private last: Promise<void> = Promise.resolve();
  /** The setting changed from `was`. */
  onChange: (was: AppLock) => void = () => {
  };
  /**
   * The setting couldn't be read at the start, and a change found now that the lock is on. The app must lock as at a
   * start, and the change isn't made: the person unlocks first.
   */
  onLateOn: () => void = () => {
  };

  constructor(storage: LockStorage, rules: AppLockRules) {
    this.storage = storage;
    this.rules = rules;
  }

  value(): AppLock {
    return this.now;
  }

  /**
   * Reads the saved setting, once: after that, only a change that was saved changes it. False when it could not be
   * read. Then it stays the default, off; that is open before release.
   */
  read(): boolean {
    if (this.known) {
      return true;
    }
    try {
      this.storage.open();
      this.text = this.storage.get();
      this.now = this.rules.parse(this.text.length > 0 ? this.text : null);
      this.known = true;
      return true;
    } catch (e) {
      return false;
    }
  }

  /**
   * Saves what `edit` makes of the setting, when `allow` lets it (the device's check). `edit` gets the setting as it is
   * when its turn comes, so a second change doesn't undo the first.
   */
  change(edit: (now: AppLock) => AppLock,
    allow: (now: AppLock, next: AppLock) => Promise<boolean>): Promise<LockChange> {
    return this.inTurn<LockChange>(() => this.apply(edit, allow));
  }

  /** Takes a change that could not be saved out of the storage, when that failed too. */
  settle(): Promise<void> {
    return this.inTurn<void>(async () => {
      if (this.undo) {
        await this.takeBack();
      }
    });
  }

  private inTurn<T>(step: () => Promise<T>): Promise<T> {
    const run = this.last.then(() => step());
    this.last = run.then(() => {
    }, () => {
    });
    return run;
  }

  private async apply(edit: (now: AppLock) => AppLock,
    allow: (now: AppLock, next: AppLock) => Promise<boolean>): Promise<LockChange> {
    if (!this.known) {
      // It could not be read before. A change of the default could turn a saved lock off without a check.
      const before = this.now;
      if (!this.read()) {
        return 'failed';
      }
      this.onChange(before);
      if (this.now.on) {
        this.onLateOn();
        return 'refused';
      }
    }
    const was = this.now;
    const next = this.rules.parse(this.rules.json(edit(was)));
    const text = this.rules.json(next);
    if (!this.undo && text === this.rules.json(was)) {
      return 'saved';
    }
    if (!(await allow(was, next))) {
      return 'refused';
    }
    try {
      this.storage.open();
      this.storage.put(text);
      await this.storage.flush();
    } catch (e) {
      this.undo = true;
      await this.takeBack();
      return 'failed';
    }
    this.undo = false;
    this.text = text;
    this.now = next;
    this.onChange(was);
    return 'saved';
  }

  /** Another part of the app saves the same storage, so the old text goes back into memory first. */
  private async takeBack(): Promise<void> {
    try {
      this.storage.open();
      this.storage.put(this.text);
      await this.storage.flush();
      this.undo = false;
    } catch (e) {
      // Tried again by settle.
    }
  }
}
