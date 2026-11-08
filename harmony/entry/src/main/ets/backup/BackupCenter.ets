// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BackupEntry, BackupSchedule, InkLibrary } from 'libinkstead_ohos.so';
import { DeviceSettings } from '../common/DeviceSettings';
import {
  appLibrary,
  checkInkBackupPassword,
  checkInkFolderBackupPassword,
  errorText,
  isLibraryOpen,
  libraryHasBackup,
  libraryHasBackupFolder,
  listInkFolderBackups,
  restoreInkBackup,
  restoreInkFolderBackup
} from '../core/CoreBridge';
import { BackupWork } from './BackupWork';
import {
  BACKUP_VERSION_KEY,
  backupErrorText,
  backupPasswordAlias,
  BackupView,
  MISSING_PASSWORD,
  PASSWORD_NOT_KEPT
} from './BackupModel';

// Backups to WebDAV, Nextcloud or a folder (SYN-19) and restoring them (SYN-22) for the app's
// library. The core keeps the address and user or the folder, and the schedule; the app password
// stays in the Asset Store, as the AI keys do (AiDevice.ets), and is handed to each call. It is
// never logged. Scheduled backups run in the background through WorkScheduler (BackupWork) and
// when the app comes to the foreground.

function bump(): void {
  AppStorage.setOrCreate<number>(BACKUP_VERSION_KEY, (AppStorage.get<number>(BACKUP_VERSION_KEY) ?? 0) + 1);
}

function bytes(text: string): Uint8Array {
  return new util.TextEncoder().encodeInto(text);
}

function text(data: Uint8Array): string {
  return util.TextDecoder.create('utf-8').decodeToString(data);
}

/** App passwords in the Asset Store: readable after the first unlock, on this device only. */
export class BackupPasswords {
  static get(libraryId: string): string | null {
    const alias = backupPasswordAlias(libraryId);
    if (alias.length === 0) {
      return null;
    }
    try {
      const query: asset.AssetMap = new Map();
      query.set(asset.Tag.ALIAS, bytes(alias));
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
      const found: asset.AssetMap[] = asset.querySync(query);
      if (found.length === 0) {
        return null;
      }
      const secret = found[0].get(asset.Tag.SECRET) as Uint8Array;
      return secret === undefined ? null : text(secret);
    } catch (e) {
      // Not found, or the store is locked.
      return null;
    }
  }

  static set(libraryId: string, password: string): boolean {
    const alias = backupPasswordAlias(libraryId);
    if (alias.length === 0) {
      return false;
    }
    BackupPasswords.remove(libraryId);
    try {
      const attrs: asset.AssetMap = new Map();
      attrs.set(asset.Tag.ALIAS, bytes(alias));
      attrs.set(asset.Tag.SECRET, bytes(password));
      attrs.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
      attrs.set(asset.Tag.SYNC_TYPE, asset.SyncType.THIS_DEVICE);
      asset.addSync(attrs);
      return true;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'backup: keeping the password failed: %{public}d', (e as BusinessError).code);
      return false;
    }
  }

  static remove(libraryId: string): void {
    const alias = backupPasswordAlias(libraryId);
    if (alias.length === 0) {
      return;
    }
    try {
      const query: asset.AssetMap = new Map();
      query.set(asset.Tag.ALIAS, bytes(alias));
      asset.removeSync(query);
    } catch (e) {
      // Nothing to remove.
    }
  }
}

/**
 * The calls the Backup page makes, and the scheduled backup when the app comes to the
 * foreground. Screens watch BACKUP_VERSION_KEY.
 */
export class BackupCenter {
  /** A backup of the app's library is running (from the page or the schedule). */
  static running: boolean = false;

  /** The library can make backups (a native core from M8 on, or the stub). */
  static available(lib: InkLibrary | undefined): boolean {
    return lib !== undefined && libraryHasBackup(lib);
  }

  static view(lib: InkLibrary | undefined): BackupView {
    if (lib === undefined || !libraryHasBackup(lib)) {
      return new BackupView();
    }
    try {
      return BackupView.from(lib.backupSettings());
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'backup: settings failed: %{public}s', errorText(e));
      return new BackupView();
    }
  }

  /** Whether this device has the app password for the library's server; a folder needs none. */
  static hasPassword(lib: InkLibrary): boolean {
    if (BackupCenter.view(lib).isFolder()) {
      return true;
    }
    const p = BackupPasswords.get(lib.id());
    return p !== null && p.length > 0;
  }

  /** The core can back up to a folder (SYN-19). */
  static canUseFolder(lib: InkLibrary | undefined): boolean {
    return lib !== undefined && libraryHasBackupFolder(lib);
  }

  /**
   * Makes a picked folder the backup place instead of a server: `uri` for its permission, `path`
   * for the core, `label` as the page shows it. The server's password is forgotten.
   */
  static chooseFolder(context: common.Context, lib: InkLibrary, uri: string, path: string,
    label: string): BackupView {
    if (lib.setBackupFolder === undefined) {
      throw new Error('This build of the core cannot back up to a folder.');
    }
    try {
      lib.setBackupFolder(path, label);
    } catch (e) {
      throw new Error(backupErrorText(errorText(e)));
    }
    BackupPasswords.remove(lib.id());
    DeviceSettings.setBackupFolderUri(uri);
    bump();
    const v = BackupCenter.view(lib);
    BackupWork.update(context, v, true);
    return v;
  }

  /** The password to hand the core: the server's app password, or '' for a folder. */
  private static passwordFor(lib: InkLibrary): string | null {
    if (BackupCenter.view(lib).isFolder()) {
      return '';
    }
    const password = BackupPasswords.get(lib.id());
    return password === null || password.length === 0 ? null : password;
  }

  /**
   * Checks the server, keeps the setup in the core and the password in the Asset Store. When
   * the password cannot be kept, the setup is undone, so a server never waits for a password
   * this device does not have.
   */
  static async connect(lib: InkLibrary, url: string, user: string, password: string): Promise<BackupView> {
    try {
      await lib.connectWebdav(url.trim(), user.trim(), password);
    } catch (e) {
      throw new Error(backupErrorText(errorText(e)));
    }
    if (!BackupPasswords.set(lib.id(), password)) {
      BackupCenter.forget(lib);
      throw new Error(PASSWORD_NOT_KEPT);
    }
    DeviceSettings.setBackupFolderUri('');
    bump();
    const v = BackupCenter.view(lib);
    BackupWork.update(getContextOrUndefined(), v, true);
    return v;
  }

  /** Forgets the server and the password; the backups on the server stay. */
  static disconnect(lib: InkLibrary): void {
    BackupCenter.forget(lib);
    DeviceSettings.setBackupFolderUri('');
    bump();
    BackupWork.update(getContextOrUndefined(), BackupCenter.view(lib), true);
  }

  static setSchedule(lib: InkLibrary, schedule: BackupSchedule): void {
    lib.setBackupSchedule(schedule);
    bump();
    BackupWork.update(getContextOrUndefined(), BackupCenter.view(lib), true);
  }

  /** The core has "Encrypt backup" (M8 and later). */
  static canEncrypt(lib: InkLibrary | undefined): boolean {
    return lib !== undefined && typeof lib.setBackupEncryption === 'function';
  }

  /** "Encrypt backup"; on throws until the password for encrypted notes is set up. */
  static setEncryption(lib: InkLibrary, on: boolean): void {
    try {
      lib.setBackupEncryption(on);
    } catch (e) {
      throw new Error(backupErrorText(errorText(e)));
    } finally {
      bump();
    }
  }

  /**
   * Checks the password for encrypted notes (or the recovery code) of an encrypted backup
   * before the library is switched. Rejects with the core's `wrong password`.
   */
  static async checkPassword(lib: InkLibrary, entry: BackupEntry, backupPassword: string): Promise<void> {
    const v = BackupCenter.view(lib);
    const password = BackupCenter.passwordFor(lib);
    if (!v.connected() || password === null) {
      throw new Error(MISSING_PASSWORD);
    }
    try {
      if (v.isFolder()) {
        await checkInkFolderBackupPassword(v.folder, entry.name, backupPassword);
      } else {
        await checkInkBackupPassword(v.url, v.user, password, entry.name, backupPassword);
      }
    } catch (e) {
      throw new Error(backupErrorText(errorText(e)));
    }
  }

  /** Makes a backup now. The core keeps the result (last backup, last error) in its setup. */
  static async backUpNow(lib: InkLibrary): Promise<BackupEntry> {
    const password = BackupCenter.passwordFor(lib);
    if (password === null) {
      throw new Error(MISSING_PASSWORD);
    }
    BackupCenter.running = true;
    bump();
    try {
      return await lib.backUpNow(password);
    } catch (e) {
      throw new Error(backupErrorText(errorText(e)));
    } finally {
      BackupCenter.running = false;
      bump();
    }
  }

  /** The backups on the server or in the folder, newest first. */
  static async list(lib: InkLibrary): Promise<BackupEntry[]> {
    const password = BackupCenter.passwordFor(lib);
    if (password === null) {
      throw new Error(MISSING_PASSWORD);
    }
    try {
      const v = BackupCenter.view(lib);
      if (v.isFolder()) {
        return await listInkFolderBackups(lib, v.folder);
      }
      return await lib.listBackups(password);
    } catch (e) {
      throw new Error(backupErrorText(errorText(e)));
    }
  }

  /**
   * Restores a backup from this library's server as a new library and makes it the app's
   * library; an encrypted one with `backupPassword`. The caller restarts sync and returns the
   * app to the library.
   */
  static async restore(context: common.Context, lib: InkLibrary, entry: BackupEntry,
    backupPassword: string | null): Promise<InkLibrary> {
    const v = BackupCenter.view(lib);
    const password = BackupCenter.passwordFor(lib);
    if (!v.connected() || password === null) {
      throw new Error(MISSING_PASSWORD);
    }
    try {
      const restored = v.isFolder() ?
        await restoreInkFolderBackup(context, v.folder, entry.name, backupPassword) :
        await restoreInkBackup(context, v.url, v.user, password, entry.name, backupPassword);
      bump();
      return restored;
    } catch (e) {
      throw new Error(backupErrorText(errorText(e)));
    }
  }

  /** On start and on return to the app: a daily or weekly backup that is due runs now. */
  static runIfDue(context: common.Context): void {
    if (BackupCenter.running || !isLibraryOpen()) {
      return;
    }
    const lib = appLibrary(context);
    if (!libraryHasBackup(lib)) {
      return;
    }
    BackupCenter.context = context;
    // The background work follows the setup (made by an older version, or lost).
    BackupWork.update(context, BackupCenter.view(lib), false);
    let due = false;
    try {
      due = lib.backupDue();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'backup: backupDue failed: %{public}s', errorText(e));
    }
    if (!due || !BackupCenter.hasPassword(lib)) {
      return;
    }
    hilog.info(0x0000, 'Inkstead', 'backup: a scheduled backup is due');
    BackupCenter.backUpNow(lib).then(() => {
      hilog.info(0x0000, 'Inkstead', 'backup: scheduled backup done');
    }).catch((e: Error) => {
      // The core keeps the error; the Backup page shows it.
      hilog.warn(0x0000, 'Inkstead', 'backup: scheduled backup failed: %{public}s', e.message);
    });
  }

  /** Set on the first foreground run, for the calls the Backup page makes without one. */
  static context: common.Context | undefined = undefined;

  private static forget(lib: InkLibrary): void {
    try {
      lib.disconnectWebdav();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'backup: disconnect failed: %{public}s', errorText(e));
    }
    BackupPasswords.remove(lib.id());
  }
}

function getContextOrUndefined(): common.Context | undefined {
  return BackupCenter.context;
}
