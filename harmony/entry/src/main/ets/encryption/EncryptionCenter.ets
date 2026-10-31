// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkLibrary, LibraryItem } from 'libinkstead_ohos.so';
import { appLibrary, errorText, isLibraryOpen, libraryHasEncryption } from '../core/CoreBridge';
import { normItem } from '../core/LibraryApi';
import {
  AUTO_LOCK_TICK_MS,
  ENCRYPTION_LOCKED_KEY,
  ENCRYPTION_SHEET_KEY,
  ENCRYPTION_VERSION_KEY,
  EncryptionView,
  lockedBetween
} from './EncryptionModel';

// The app's side of encrypted notes (M8, SYN-23): the calls the screens make, the auto-lock
// timer, and the one sheet (set-up, unlock, change password, recovery code) that Index shows for
// whichever screen asked. The core keeps the key and the idle time; the app only asks it to lock.

/** Which sheet a screen asks for. */
export type EncryptionSheetMode = 'setup' | 'unlock' | 'change' | 'code';
/** The set-up sheet's button says Encrypt when it came from the item menu, Save from Settings. */
export type EncryptionPurpose = 'encrypt' | 'settings';

function bump(key: string): void {
  AppStorage.setOrCreate<number>(key, (AppStorage.get<number>(key) ?? 0) + 1);
}

/** The core's message without the "Error: " that a thrown error turned into a string gets. */
function messageOf(e: Object): string {
  const text = errorText(e).trim();
  return text.startsWith('Error: ') ? text.substring(7) : text;
}

export class EncryptionCenter {
  /** The sheet Index shows next, set by ask(). */
  static sheetMode: EncryptionSheetMode = 'setup';
  static sheetPurpose: EncryptionPurpose = 'settings';
  /** Grows with every ask(), so a late close of an old sheet can't cancel a newer request. */
  static sheetRequest: number = 0;

  private static context: common.Context | undefined = undefined;
  private static timer: number = -1;
  private static last: EncryptionView = new EncryptionView();
  private static then: (() => void) | undefined = undefined;

  /** At start: remember the state and run the auto-lock timer while the app is in front. */
  static start(context: common.Context): void {
    EncryptionCenter.context = context;
    EncryptionCenter.last = EncryptionCenter.view();
    EncryptionCenter.startTimer();
  }

  /** The app's library when it can encrypt notes (a native core from M8 on, or the stub). */
  static lib(): InkLibrary | undefined {
    const context = EncryptionCenter.context;
    if (context === undefined || !isLibraryOpen()) {
      return undefined;
    }
    const lib = appLibrary(context);
    return libraryHasEncryption(lib) ? lib : undefined;
  }

  static available(): boolean {
    return EncryptionCenter.lib() !== undefined;
  }

  static view(): EncryptionView {
    const lib = EncryptionCenter.lib();
    if (lib === undefined) {
      return new EncryptionView();
    }
    try {
      return EncryptionView.from(lib.encryptionStatus());
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'encryption: status failed: %{public}s', errorText(e));
      return new EncryptionView();
    }
  }

  /** Whether opening this item needs the unlock screen first. */
  static needsUnlock(item: LibraryItem): boolean {
    return item.encrypted === true && `${item.kind}` === 'note' && !EncryptionCenter.view().unlocked;
  }

  // Auto-lock

  /** Back in front: lock if the idle time ran out meanwhile, and check every 30 seconds again. */
  static onForeground(): void {
    EncryptionCenter.startTimer();
    EncryptionCenter.lockIfIdle(false);
  }

  /** "When you leave Inkstead" locks now; the other choices keep counting from the last use. */
  static onBackground(): void {
    EncryptionCenter.stopTimer();
    EncryptionCenter.lockIfIdle(true);
  }

  /**
   * The observer's 'settings' change for 'encryption' (lock, unlock, a setting, another device),
   * or a call made here. Screens watch the version key; a lock also bumps the locked key, so an
   * open encrypted note closes.
   */
  static onChange(): void {
    const now = EncryptionCenter.view();
    const locked = lockedBetween(EncryptionCenter.last, now);
    EncryptionCenter.last = now;
    bump(ENCRYPTION_VERSION_KEY);
    if (locked) {
      hilog.info(0x0000, 'Inkstead', 'encryption: locked');
      bump(ENCRYPTION_LOCKED_KEY);
    }
  }

  private static lockIfIdle(inBackground: boolean): void {
    const lib = EncryptionCenter.lib();
    if (lib === undefined) {
      return;
    }
    try {
      if (lib.lockEncryptionIfIdle(inBackground)) {
        EncryptionCenter.onChange();
      }
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'encryption: lockEncryptionIfIdle failed: %{public}s', errorText(e));
    }
  }

  private static startTimer(): void {
    EncryptionCenter.stopTimer();
    EncryptionCenter.timer = setInterval(() => EncryptionCenter.lockIfIdle(false), AUTO_LOCK_TICK_MS);
  }

  private static stopTimer(): void {
    if (EncryptionCenter.timer >= 0) {
      clearInterval(EncryptionCenter.timer);
      EncryptionCenter.timer = -1;
    }
  }

  // The sheet

  /** Asks Index to show a sheet; `then` runs once it finished with success. */
  static ask(mode: EncryptionSheetMode, purpose: EncryptionPurpose, then?: () => void): void {
    EncryptionCenter.sheetMode = mode;
    EncryptionCenter.sheetPurpose = purpose;
    EncryptionCenter.then = then;
    EncryptionCenter.sheetRequest++;
    bump(ENCRYPTION_SHEET_KEY);
  }

  /** The sheet of request `request` closed; on success the asking screen goes on. */
  static finish(request: number, ok: boolean): void {
    if (request !== EncryptionCenter.sheetRequest) {
      return;
    }
    const then = EncryptionCenter.then;
    EncryptionCenter.then = undefined;
    if (ok && then !== undefined) {
      then();
    }
  }

  /** Runs `then` now when unlocked, after the unlock screen when locked, never when not set up. */
  static whenUnlocked(purpose: EncryptionPurpose, then: () => void): void {
    const v = EncryptionCenter.view();
    if (v.unlocked) {
      then();
    } else if (v.setUp) {
      EncryptionCenter.ask('unlock', purpose, then);
    }
  }

  // Calls. Errors are rejected with the core's message (see encryptionErrorKind).

  static async setUp(password: string, recoveryCode: boolean): Promise<string | null> {
    try {
      const code = await EncryptionCenter.required().setUpEncryption(password, recoveryCode);
      return code === undefined || code === null || code.length === 0 ? null : code;
    } catch (e) {
      throw new Error(messageOf(e));
    } finally {
      EncryptionCenter.onChange();
    }
  }

  static async unlock(password: string): Promise<void> {
    try {
      await EncryptionCenter.required().unlockEncryption(password);
    } catch (e) {
      throw new Error(messageOf(e));
    } finally {
      EncryptionCenter.onChange();
    }
  }

  static async recover(code: string, newPassword: string): Promise<void> {
    try {
      await EncryptionCenter.required().recoverEncryption(code.trim(), newPassword);
    } catch (e) {
      throw new Error(messageOf(e));
    } finally {
      EncryptionCenter.onChange();
    }
  }

  static async changePassword(oldPassword: string, newPassword: string): Promise<void> {
    try {
      await EncryptionCenter.required().changeEncryptionPassword(oldPassword, newPassword);
    } catch (e) {
      throw new Error(messageOf(e));
    } finally {
      EncryptionCenter.onChange();
    }
  }

  static async newRecoveryCode(): Promise<string> {
    try {
      return await EncryptionCenter.required().newEncryptionRecoveryCode();
    } catch (e) {
      throw new Error(messageOf(e));
    } finally {
      EncryptionCenter.onChange();
    }
  }

  static removeRecoveryCode(): void {
    EncryptionCenter.required().removeEncryptionRecoveryCode();
    EncryptionCenter.onChange();
  }

  static setAutoLock(minutes: number): void {
    EncryptionCenter.required().setEncryptionAutoLock(minutes);
    EncryptionCenter.onChange();
  }

  static lockNow(): void {
    EncryptionCenter.required().lockEncryption();
    EncryptionCenter.onChange();
  }

  /** Encrypts a Markdown note or a folder; resolves to the item under its new path. */
  static async encrypt(path: string): Promise<LibraryItem> {
    try {
      return normItem(await EncryptionCenter.required().encryptItem(path));
    } catch (e) {
      throw new Error(messageOf(e));
    } finally {
      EncryptionCenter.onChange();
    }
  }

  static async decrypt(path: string): Promise<LibraryItem> {
    try {
      return normItem(await EncryptionCenter.required().decryptItem(path));
    } catch (e) {
      throw new Error(messageOf(e));
    } finally {
      EncryptionCenter.onChange();
    }
  }

  private static required(): InkLibrary {
    const lib = EncryptionCenter.lib();
    if (lib === undefined) {
      throw new Error('This build of the core cannot encrypt notes.');
    }
    return lib;
  }
}
