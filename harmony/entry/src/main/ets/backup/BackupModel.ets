// SPDX-License-Identifier: GPL-3.0-or-later

import { BackupEntry, BackupSchedule, BackupSettings } from 'libinkstead_ohos.so';

// Plain logic for backups to WebDAV, Nextcloud or a folder (SYN-19), restoring them (SYN-22),
// Nextcloud Login Flow v2 and the background work that makes scheduled backups, kept apart from
// the UI, the Asset Store and WorkScheduler so it can be unit tested.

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

/** The last part of a folder path, for a folder without a label. */
export function lastFolderName(path: string): string {
  const parts = path.split('/').filter((p: string) => p.length > 0);
  return parts.length === 0 ? path : parts[parts.length - 1];
}

/** The backup setup as the page shows it: no nulls, numbers as numbers, the error without prefix. */
export class BackupView {
  url: string = '';
  user: string = '';
  /** The backup folder's path when backups go to a folder; '' otherwise. */
  folder: string = '';
  folderLabel: string = '';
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
    v.folder = typeof s.folder === 'string' && v.url.length === 0 ? s.folder : '';
    v.folderLabel = typeof s.folderLabel === 'string' ? s.folderLabel : '';
    return v;
  }

  /** A server or a folder is set up for this library. */
  connected(): boolean {
    return this.url.length > 0 || this.folder.length > 0;
  }

  /** Backups go to a folder: no app password, nothing to sign in to. */
  isFolder(): boolean {
    return this.url.length === 0 && this.folder.length > 0;
  }

  /** The folder's name as the page shows it. */
  folderName(): string {
    return this.folderLabel.trim().length > 0 ? this.folderLabel.trim() : lastFolderName(this.folder);
  }

  hasBackup(): boolean {
    return this.lastBackupMs > 0;
  }

  server(): string {
    return this.isFolder() ? this.folderName() : serverLine(this.url, this.user);
  }
}

// Nextcloud Login Flow v2 (SYN-19)

/** How often the app asks whether the person granted access in the browser. */
export const NEXTCLOUD_POLL_MS: number = 3000;
/** The server forgets the login after 20 minutes. */
export const NEXTCLOUD_TIMEOUT_MS: number = 20 * 60 * 1000;
/** Error text of the app's own when the 20 minutes ran out. */
export const NEXTCLOUD_TIMED_OUT: string = 'nextcloud: the sign-in timed out';

/** A Nextcloud address is something with a dot or a port, at least "cloud.example.org". */
export function canStartNextcloud(server: string): boolean {
  const s = server.trim();
  return s.length > 3 && (s.indexOf('.') > 0 || s.indexOf(':') > 0) && s.indexOf(' ') < 0;
}

/** The poll that ran out of time stops; the person can start again. */
export function nextcloudTimedOut(startedMs: number, nowMs: number): boolean {
  return nowMs - startedMs >= NEXTCLOUD_TIMEOUT_MS;
}

// Scheduled backups in the background (WorkScheduler)

/** The conditions the background work runs under; the plain form of workScheduler.WorkInfo. */
export class BackupWorkPlan {
  /** Every so often; WorkScheduler runs it when the conditions also hold. */
  repeatMs: number = 0;
  /** Only on Wi-Fi: a server is on the network, a folder on the tablet is not. */
  wifi: boolean = false;
  /** Only while charging, as the spec asks for nightly backups. */
  charging: boolean = true;
}

/** The background work's id; one per app. */
export const BACKUP_WORK_ID: number = 4207;
/** The WorkSchedulerExtensionAbility in module.json5. */
export const BACKUP_WORK_ABILITY: string = 'BackupWorkAbility';

/**
 * The background work for a setup: null when nothing is set up or the schedule is off (the work
 * is stopped then). The core decides whether a backup is due each time it runs, so twice a day
 * is enough for a daily schedule and once a day for a weekly one.
 */
export function backupWorkPlan(v: BackupView): BackupWorkPlan | null {
  if (!v.connected() || v.schedule === 'off') {
    return null;
  }
  const plan = new BackupWorkPlan();
  plan.repeatMs = v.schedule === 'weekly' ? 24 * 3600 * 1000 : 12 * 3600 * 1000;
  plan.wifi = !v.isFolder();
  plan.charging = true;
  return plan;
}
