// SPDX-License-Identifier: GPL-3.0-or-later

import { EncryptionStatus, LibraryItem } from 'libinkstead_ohos.so';

// Plain logic for encrypted notes (M8, SYN-23), kept apart from the UI and the core so it can be
// unit tested: password strength labels, which item menu entry an item gets, what an error from
// the core means, and the encryption status as the screens show it.

/** Bumped whenever the status or a setting of encrypted notes may have changed. */
export const ENCRYPTION_VERSION_KEY: string = 'inkstead.encryptionVersion';
/** Bumped when the library locks (auto-lock, Lock now, or another device's change). */
export const ENCRYPTION_LOCKED_KEY: string = 'inkstead.encryptionLocked';
/** Bumped when a screen asks for the set-up, unlock, change or code sheet (see EncryptionCenter.ask). */
export const ENCRYPTION_SHEET_KEY: string = 'inkstead.encryptionSheet';

/** The observer's 'settings' change for encrypted notes carries this path. */
export const ENCRYPTION_SETTING: string = 'encryption';

/** New passwords need at least this score (zxcvbn "fair"); the core refuses weaker ones. */
export const MIN_STRENGTH: number = 2;

/** Choices of "Lock after", in minutes; 0 is "When you leave Inkstead". */
export const AUTO_LOCK_CHOICES: number[] = [0, 1, 5, 15, 60];
/** The core's default. */
export const DEFAULT_AUTO_LOCK: number = 5;

/** How often the app asks the core to lock after the chosen idle time, while in front. */
export const AUTO_LOCK_TICK_MS: number = 30000;

export type StrengthLabel = 'veryWeak' | 'weak' | 'fair' | 'good' | 'strong';

const LABELS: StrengthLabel[] = ['veryWeak', 'weak', 'fair', 'good', 'strong'];

/** The score as a whole number from 0 to 4, whatever the caller got. */
export function clampStrength(score: number): number {
  if (!Number.isFinite(score)) {
    return 0;
  }
  return Math.max(0, Math.min(4, Math.floor(score)));
}

/** Very weak, Weak, Fair, Good, Strong for scores 0 to 4. */
export function strengthLabel(score: number): StrengthLabel {
  return LABELS[clampStrength(score)];
}

/** A new password with this score is accepted. */
export function strongEnough(score: number): boolean {
  return clampStrength(score) >= MIN_STRENGTH;
}

/**
 * What stops a new password: 'empty' (nothing typed yet, or the repeat is still empty), 'weak'
 * (below Fair), 'mismatch' (the repeat differs), or 'none' (it can be saved).
 */
export type PasswordProblem = 'none' | 'empty' | 'weak' | 'mismatch';

export function newPasswordProblem(password: string, repeat: string, score: number): PasswordProblem {
  if (password.length === 0) {
    return 'empty';
  }
  if (!strongEnough(score)) {
    return 'weak';
  }
  if (repeat !== password) {
    return repeat.length === 0 ? 'empty' : 'mismatch';
  }
  return 'none';
}

/** What an error from the core (or the stub) means for the screens. */
export type EncryptionError = 'locked' | 'wrongPassword' | 'weakPassword' | 'other';

/** The core's messages: `locked: …`, `wrong password`, `the password is too weak`. */
export function encryptionErrorKind(message: string): EncryptionError {
  let text = message.trim();
  if (text.startsWith('Error: ')) {
    text = text.substring(7).trim();
  }
  const lower = text.toLowerCase();
  if (lower.startsWith('locked')) {
    return 'locked';
  }
  if (lower.startsWith('wrong password')) {
    return 'wrongPassword';
  }
  if (lower.indexOf('too weak') >= 0) {
    return 'weakPassword';
  }
  return 'other';
}

/** The encryption entry an item's menu gets: "Encrypt…", "Remove encryption", or none. */
export type ItemEncryptionAction = 'encrypt' | 'decrypt' | 'none';

/**
 * Markdown notes, notebooks and folders can be encrypted; PDFs, EPUBs and other files can't
 * (yet). An encrypted note, notebook or folder offers to remove the encryption.
 */
export function encryptionActionFor(item: LibraryItem): ItemEncryptionAction {
  const kind = `${item.kind}`;
  if (kind === 'folder' || kind === 'notebook') {
    return item.encrypted === true ? 'decrypt' : 'encrypt';
  }
  if (kind !== 'note') {
    return 'none';
  }
  if (item.encrypted === true) {
    return 'decrypt';
  }
  return item.path.toLowerCase().endsWith('.md') ? 'encrypt' : 'none';
}

/** Which confirmation an item gets before it is encrypted, or decrypted: a note needs none to encrypt. */
export type EncryptionConfirm = 'note' | 'notebook' | 'folder';

export function encryptionConfirmFor(item: LibraryItem): EncryptionConfirm {
  const kind = `${item.kind}`;
  if (kind === 'folder') {
    return 'folder';
  }
  return kind === 'notebook' ? 'notebook' : 'note';
}

/** Opening this item needs the library unlocked: an encrypted note or notebook (folders just list). */
export function opensEncrypted(item: LibraryItem): boolean {
  const kind = `${item.kind}`;
  return item.encrypted === true && (kind === 'note' || kind === 'notebook');
}

/** The Settings row's value: Off, Locked or Unlocked. */
export type LockState = 'off' | 'locked' | 'unlocked';

/** A valid "Lock after" value; anything else becomes the default. */
export function normAutoLock(minutes: number): number {
  const m = Number(minutes);
  return AUTO_LOCK_CHOICES.indexOf(m) >= 0 ? m : DEFAULT_AUTO_LOCK;
}

function lastSegment(path: string): string {
  const i = path.lastIndexOf('/');
  return i < 0 ? path : path.substring(i + 1);
}

/** The encryption status as the screens show it: no nulls, numbers as numbers. */
export class EncryptionView {
  setUp: boolean = false;
  unlocked: boolean = false;
  hasRecoveryCode: boolean = false;
  autoLockMinutes: number = DEFAULT_AUTO_LOCK;
  notes: string[] = [];
  folders: string[] = [];
  /** M9: titles of locked notebooks show while they may not open (synced; off by default). */
  showLockedTitles: boolean = false;

  static from(s: EncryptionStatus | null | undefined): EncryptionView {
    const v = new EncryptionView();
    if (s === null || s === undefined) {
      return v;
    }
    v.setUp = s.setUp === true;
    v.unlocked = v.setUp && s.unlocked === true;
    v.hasRecoveryCode = s.hasRecoveryCode === true;
    v.autoLockMinutes = normAutoLock(s.autoLockMinutes);
    v.notes = Array.isArray(s.encryptedNotes) ? s.encryptedNotes.slice() : [];
    v.folders = Array.isArray(s.encryptedFolders) ? s.encryptedFolders.slice() : [];
    v.showLockedTitles = s.showLockedTitles === true;
    return v;
  }

  state(): LockState {
    if (!this.setUp) {
      return 'off';
    }
    return this.unlocked ? 'unlocked' : 'locked';
  }

  /** The encrypted folders by name, in the order the core gives them. */
  folderNames(): string[] {
    return this.folders.map((p: string) => lastSegment(p));
  }
}

/** True when going from `before` to `after` locked the library (an open note then closes). */
export function lockedBetween(before: EncryptionView, after: EncryptionView): boolean {
  return before.unlocked && !after.unlocked;
}

/** The recovery code in lines of three groups ("ABCD-EFGH-JKMN"), for the code screen. */
export function recoveryCodeLines(code: string): string[] {
  const groups = code.trim().toUpperCase().split(/[\s\-]+/).filter((g: string) => g.length > 0);
  const lines: string[] = [];
  for (let i = 0; i < groups.length; i += 3) {
    lines.push(groups.slice(i, i + 3).join('-'));
  }
  return lines;
}
