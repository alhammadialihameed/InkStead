// SPDX-License-Identifier: GPL-3.0-or-later

import { BackupEntry, BackupSchedule, BackupSettings } from 'libinkstead_ohos.so';

// Plain logic for backups to WebDAV and Nextcloud (SYN-19) and restoring them (SYN-22), kept
// apart from the UI and the Asset Store so it can be unit tested.

/** 'inkstead.backupVersion': bumped whenever the setup, a backup or its result changes. */
export const BACKUP_VERSION_KEY: string = 'inkstead.backupVersion';

/** The schedules in the order the picker shows them. */
export const BACKUP_SCHEDULES: BackupSchedule[] = ['off', 'daily', 'weekly'];

/** Error messages of the app's own; the page shows its translated text for them. */
export const MISSING_PASSWORD: string = 'backup: no app password on this device';
export const PASSWORD_NOT_KEPT: string = 'backup: the app password could not be kept';

/** Shown in the empty server address field; not translated. */
export const BACKUP_SERVER_PLACEHOLDER: string = 'https://cloud.example.org';

/** Asset Store alias of a library's app password; the core keeps one setup per library. */
export function backupPasswordAlias(libraryId: string): string {
  return libraryId.length === 0 ? '' : `backup-webdav-${libraryId}`;
}

/** 'off', 'daily' or 'weekly', whatever case the core uses; anything else is 'off'. */
export function normSchedule(value: string): BackupSchedule {
  const s = value.replace(/[_\-\s]/g, '').toLowerCase();
  if (s === 'daily') {
    return 'daily';
  }
  return s === 'weekly' ? 'weekly' : 'off';
}

/**
 * The core's error text starts with "sync: "; the page shows the message alone. An error turned
 * into a string starts with "Error: ", which goes too.
 */
export function backupErrorText(message: string): string {
  let text = message.trim();
  if (text.startsWith('Error: ')) {
    text = text.substring(7);
  }
  if (text.startsWith('sync: ')) {
    text = text.substring(6);
  }
  return text.trim();
}

/** "cloud.example.org" from "https://ali@cloud.example.org/remote.php/dav/files/ali/". */
export function serverHost(url: string): string {
  let rest = url.trim();
  const scheme = rest.indexOf('://');
  if (scheme >= 0) {
    rest = rest.substring(scheme + 3);
  }
  const slash = rest.search(/[\/?#]/);
  if (slash >= 0) {
    rest = rest.substring(0, slash);
  }
  const at = rest.lastIndexOf('@');
  if (at >= 0) {
    rest = rest.substring(at + 1);
  }
  return rest;
}

/** "cloud.example.org · ali" for the Server section. */
export function serverLine(url: string, user: string): string {
  const host = serverHost(url);
  const name = user.trim();
  if (name.length === 0) {
    return host;
  }
  return host.length === 0 ? name : `${host} · ${name}`;
}

/** Connect is possible once all three fields have something in them. */
export function canConnect(url: string, user: string, password: string): boolean {
  return url.trim().length > 0 && user.trim().length > 0 && password.length > 0;
}

/** Restoring the backup needs the password for encrypted notes; older cores send no flag. */
export function isEncryptedBackup(e: BackupEntry): boolean {
  return e.encrypted === true || e.name.endsWith('.zip.age');
}

/** Newest first, by the time in the name; the core already sends them so. */
export function newestFirst(entries: BackupEntry[]): BackupEntry[] {
  return entries.slice().sort((a: BackupEntry, b: BackupEntry) => Number(b.createdMs) - Number(a.createdMs));
}

/** The backup setup as the page shows it: no nulls, numbers as numbers, the error without prefix. */
export class BackupView {
  url: string = '';
  user: string = '';
  schedule: BackupSchedule = 'off';
  lastBackupMs: number = 0;
  lastError: string = '';
  /** "Encrypt backup": backups are encrypted with the password for encrypted notes. */
  encrypt: boolean = false;

  static from(s: BackupSettings | null | undefined): BackupView {
    const v = new BackupView();
    if (s === null || s === undefined) {
      return v;
    }
    v.url = typeof s.url === 'string' ? s.url : '';
    v.user = typeof s.user === 'string' ? s.user : '';
    v.schedule = normSchedule(`${s.schedule}`);
    const last = Number(s.lastBackupMs);
    v.lastBackupMs = Number.isFinite(last) && last > 0 ? last : 0;
    v.lastError = typeof s.lastError === 'string' ? backupErrorText(s.lastError) : '';
    v.encrypt = s.encrypt === true;
    return v;
  }

  /** A server is set up for this library. */
  connected(): boolean {
    return this.url.length > 0;
  }

  hasBackup(): boolean {
    return this.lastBackupMs > 0;
  }

  server(): string {
    return serverLine(this.url, this.user);
  }
}
