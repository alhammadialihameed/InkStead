// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkLibrary, LibraryItem } from 'libinkstead_ohos.so';
import { appLibrary, errorText, isLibraryOpen, libraryHasEncryption } from '../core/CoreBridge';
import { normItem } from '../core/LibraryApi';
import { BiometricResult, BiometricUnlock, BiometricUnlockResult } from './BiometricUnlock';
import {
  AUTO_LOCK_TICK_MS,
  ENCRYPTION_LOCKED_KEY,
  ENCRYPTION_SHEET_KEY,
  ENCRYPTION_VERSION_KEY,
  EncryptionView,
  lockedBetween,
  opensEncrypted
} from './EncryptionModel';
import { SystemFlagStore, SystemKeyStore } from './SystemBiometrics';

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
  private static bio: BiometricUnlock | undefined = undefined;
  /** M9: the locked notebooks that could open at the last change. */
  private static openNow: string[] = [];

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
    return opensEncrypted(item) && !EncryptionCenter.view().unlocked;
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
    // M9: "Lock now" on a locked notebook also closes its tab, though the library stays unlocked.
    const lib = EncryptionCenter.lib();
    const openBefore = EncryptionCenter.openNow;
    EncryptionCenter.openNow = lib === undefined ? [] : EncryptionCenter.openLocked(lib);
    const relocked = openBefore.some((p: string) => EncryptionCenter.openNow.indexOf(p) < 0);
    const locked = lockedBetween(EncryptionCenter.last, now) || relocked;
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
      } else if (EncryptionCenter.openLocked(lib).length !== EncryptionCenter.openNow.length) {
        // M9: a locked notebook wasn't used for the auto-lock time; its tab closes.
        EncryptionCenter.onChange();
      }
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'encryption: lockEncryptionIfIdle failed: %{public}s', errorText(e));
    }
  }

  /** M9: the locked notebooks that may open now. */
  private static openLocked(lib: InkLibrary): string[] {
    if (typeof lib.notebookAccess !== 'function') {
      return [];
    }
    try {
      const locked = lib.encryptionStatus().lockedNotebooks ?? [];
      return locked.filter((p: string) => `${lib.notebookAccess(p)}`.toLowerCase() === 'open');
    } catch (e) {
      return [];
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

  /** M9: the core can hide the titles of locked notebooks (PAG-25). */
  static titlesOffered(): boolean {
    const lib = EncryptionCenter.lib();
    return lib !== undefined && typeof lib.setShowLockedTitles === 'function';
  }

  /** "Show titles of locked notebooks", synced. */
  static setShowLockedTitles(show: boolean): void {
    EncryptionCenter.required().setShowLockedTitles(show);
    EncryptionCenter.onChange();
  }

  static lockNow(): void {
    EncryptionCenter.required().lockEncryption();
    EncryptionCenter.onChange();
  }

  /** Encrypts a Markdown note, a notebook or a folder; resolves to the item under its new path. */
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

  // Unlock with fingerprint or face (see BiometricUnlock)

  /** The fingerprint or face unlock; a test may put one with fake stores in its place. */
  static biometrics(): BiometricUnlock | undefined {
    if (EncryptionCenter.bio === undefined && EncryptionCenter.context !== undefined) {
      const context = EncryptionCenter.context;
      EncryptionCenter.bio = new BiometricUnlock(new SystemKeyStore(), new SystemFlagStore(context));
    }
    return EncryptionCenter.bio;
  }

  static setBiometrics(bio: BiometricUnlock | undefined): void {
    EncryptionCenter.bio = bio;
  }

  /** The device has a fingerprint or face that can unlock (Settings shows the toggle). */
  static biometricsOffered(): boolean {
    const bio = EncryptionCenter.biometrics();
    return bio !== undefined && bio.offered();
  }

  /** Turned on for this library on this device. */
  static biometricsOn(): boolean {
    const bio = EncryptionCenter.biometrics();
    return bio !== undefined && bio.isOn(EncryptionCenter.libraryId());
  }

  /** Needs the library unlocked: keeps its key behind the fingerprint or face. */
  static async turnOnBiometrics(): Promise<BiometricResult> {
    const bio = EncryptionCenter.biometrics();
    const lib = EncryptionCenter.lib();
    if (bio === undefined || lib === undefined) {
      return 'failed';
    }
    let key = '';
    try {
      key = lib.encryptionKey();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'encryption: encryptionKey failed: %{public}s', messageOf(e));
      return 'failed';
    }
    try {
      return await bio.turnOn(EncryptionCenter.libraryId(), key, EncryptionCenter.promptReason());
    } finally {
      bump(ENCRYPTION_VERSION_KEY);
    }
  }

  static turnOffBiometrics(): void {
    EncryptionCenter.biometrics()?.turnOff(EncryptionCenter.libraryId());
    bump(ENCRYPTION_VERSION_KEY);
  }

  /** Asks for the fingerprint or face and unlocks with the kept key. */
  static async unlockWithBiometrics(): Promise<BiometricUnlockResult> {
    const bio = EncryptionCenter.biometrics();
    const lib = EncryptionCenter.lib();
    if (bio === undefined || lib === undefined) {
      return 'off';
    }
    try {
      const result = await bio.unlock(EncryptionCenter.libraryId(), EncryptionCenter.promptReason(),
        (key: string) => lib.unlockEncryptionWithKey(key));
      if (result === 'invalidated') {
        hilog.info(0x0000, 'Inkstead', 'encryption: the fingerprint or face key no longer works');
      }
      return result;
    } finally {
      EncryptionCenter.onChange();
    }
  }

  private static libraryId(): string {
    const lib = EncryptionCenter.lib();
    if (lib === undefined) {
      return '';
    }
    try {
      return lib.id();
    } catch (e) {
      return '';
    }
  }

  /** "Unlock encrypted notes", the system prompt's title. */
  private static promptReason(): string {
    const context = EncryptionCenter.context;
    try {
      if (context !== undefined) {
        return context.resourceManager.getStringSync($r('app.string.enc_bio_reason').id);
      }
    } catch (e) {
      // Falls back to English.
    }
    return 'Unlock encrypted notes';
  }

  private static required(): InkLibrary {
    const lib = EncryptionCenter.lib();
    if (lib === undefined) {
      throw new Error('This build of the core cannot encrypt notes.');
    }
    return lib;
  }
}
