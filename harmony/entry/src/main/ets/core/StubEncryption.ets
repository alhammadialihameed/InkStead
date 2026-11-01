// SPDX-License-Identifier: GPL-3.0-or-later

import { EncryptionStatus, LibraryItem } from 'libinkstead_ohos.so';
import { parentOf, StubNode, StubTree } from './StubTree';

// Per-file encryption (M8, SYN-23) of notes, folders and notebooks for the in-memory stub library, so the screens can be tried
// without the native core. Nothing is really encrypted: the stub only keeps the flags, the
// password and the recovery code, and refuses what the core refuses, with the core's messages.

export const STUB_LOCKED: string = 'locked: unlock the encrypted notes first';
export const STUB_WRONG_PASSWORD: string = 'wrong password';
export const STUB_WEAK_PASSWORD: string = 'the password is too weak';

/** How long the stub takes for the calls that run scrypt in the core. */
const SLOW_MS = 400;
const AUTO_LOCK_MINUTES: number[] = [0, 1, 5, 15, 60];
const COMMON: string[] = ['password', 'passw0rd', '12345678', '123456789', 'qwertyuiop', 'iloveyou', 'inkstead'];
const CODE_ALPHABET = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/**
 * A rough stand-in for zxcvbn: longer passwords and ones with more kinds of characters score
 * higher, a few well-known ones score 0. Same range as the core, 0 to 4.
 */
export function stubPasswordStrength(password: string): number {
  if (password.length === 0 || COMMON.indexOf(password.toLowerCase()) >= 0) {
    return 0;
  }
  let kinds = 0;
  if (/[a-z]/.test(password)) {
    kinds++;
  }
  if (/[A-Z]/.test(password)) {
    kinds++;
  }
  if (/[0-9]/.test(password)) {
    kinds++;
  }
  if (/[^a-zA-Z0-9]/.test(password)) {
    kinds++;
  }
  const n = password.length;
  let score = n < 8 ? 0 : n < 10 ? 1 : n < 13 ? 2 : n < 16 ? 3 : 4;
  if (kinds === 1) {
    score = Math.max(0, score - 1);
  }
  return score;
}

/** A recovery code is read in any case, with or without dashes; O is 0, I and L are 1. */
export function normRecoveryCode(code: string): string {
  return code.toUpperCase().replace(/[\s\-]/g, '').replace(/O/g, '0').replace(/[IL]/g, '1');
}

function newRecoveryCode(): string {
  const groups: string[] = [];
  for (let g = 0; g < 6; g++) {
    let group = '';
    for (let i = 0; i < 4; i++) {
      group += CODE_ALPHABET.charAt(Math.floor(Math.random() * CODE_ALPHABET.length));
    }
    groups.push(group);
  }
  return groups.join('-');
}

function later<T>(value: T): Promise<T> {
  return new Promise<T>((resolve: (v: T) => void) => {
    setTimeout(() => resolve(value), SLOW_MS);
  });
}

function refuse<T>(message: string): Promise<T> {
  return new Promise<T>((resolve: (v: T) => void, reject: (e: Error) => void) => {
    setTimeout(() => reject(new Error(message)), SLOW_MS);
  });
}

/** The stub library's encryption state. `notify` sends the 'settings'/'encryption' change. */
export class StubVault {
  private tree: StubTree;
  private notify: () => void;
  private setUp: boolean = false;
  private unlocked: boolean = false;
  private password: string = '';
  private recovery: string = '';
  private autoLock: number = 5;
  private lastUseMs: number = 0;
  /** Stands for the core's identity: made at set-up, kept when the password changes. */
  private identity: string = '';
  /** M9: locked notebooks opened since the last lock. */
  private grants: Set<string> = new Set<string>();
  /** M9: `showLockedTitles` of the synced setting. */
  private showTitles: boolean = false;

  constructor(tree: StubTree, notify: () => void) {
    this.tree = tree;
    this.notify = notify;
    tree.hidesTitle = (path: string): boolean => !this.showTitles && this.tree.has(path) &&
      this.tree.get(path).locked && (!this.unlocked || !this.grants.has(path));
  }

  status(): EncryptionStatus {
    const notes: string[] = [];
    const folders: string[] = [];
    for (const n of this.tree.under('')) {
      if (n.encrypted && n.kind === 'note') {
        notes.push(n.path);
      } else if (n.encrypted && n.kind === 'folder') {
        folders.push(n.path);
      }
    }
    const s: EncryptionStatus = {
      setUp: this.setUp,
      unlocked: this.unlocked,
      hasRecoveryCode: this.recovery.length > 0,
      autoLockMinutes: this.autoLock,
      encryptedNotes: notes.sort(),
      encryptedFolders: folders.sort(),
      lockedNotebooks: this.lockedPaths(),
      showLockedTitles: this.showTitles
    };
    return s;
  }

  setUpEncryption(password: string, recoveryCode: boolean): Promise<string | null> {
    if (this.setUp) {
      return refuse<string | null>('encryption is already set up');
    }
    if (stubPasswordStrength(password) < 2) {
      return refuse<string | null>(STUB_WEAK_PASSWORD);
    }
    this.setUp = true;
    this.password = password;
    this.identity = `stub-key-${Date.now().toString(36)}-${Math.floor(Math.random() * 1e9).toString(36)}`;
    this.recovery = recoveryCode ? newRecoveryCode() : '';
    this.open();
    return later<string | null>(recoveryCode ? this.recovery : null);
  }

  unlock(password: string): Promise<void> {
    if (!this.setUp || password !== this.password) {
      return refuse<void>(STUB_WRONG_PASSWORD);
    }
    this.open();
    return later<void>(undefined);
  }

  unlockWithKey(key: string): Promise<void> {
    if (!this.setUp || key !== this.key()) {
      return refuse<void>(STUB_WRONG_PASSWORD);
    }
    this.open();
    return later<void>(undefined);
  }

  encryptionKey(): string {
    this.requireUnlocked();
    return this.key();
  }

  recover(code: string, newPassword: string): Promise<void> {
    if (!this.setUp || this.recovery.length === 0 || normRecoveryCode(code) !== normRecoveryCode(this.recovery)) {
      return refuse<void>(STUB_WRONG_PASSWORD);
    }
    if (stubPasswordStrength(newPassword) < 2) {
      return refuse<void>(STUB_WEAK_PASSWORD);
    }
    this.password = newPassword;
    this.open();
    return later<void>(undefined);
  }

  changePassword(oldPassword: string, newPassword: string): Promise<void> {
    if (!this.setUp || oldPassword !== this.password) {
      return refuse<void>(STUB_WRONG_PASSWORD);
    }
    if (stubPasswordStrength(newPassword) < 2) {
      return refuse<void>(STUB_WEAK_PASSWORD);
    }
    this.password = newPassword;
    this.open();
    return later<void>(undefined);
  }

  newRecoveryCode(): Promise<string> {
    if (!this.unlocked) {
      return refuse<string>(STUB_LOCKED);
    }
    this.recovery = newRecoveryCode();
    this.notify();
    return later<string>(this.recovery);
  }

  removeRecoveryCode(): void {
    this.recovery = '';
    this.notify();
  }

  setAutoLock(minutes: number): void {
    if (AUTO_LOCK_MINUTES.indexOf(minutes) < 0) {
      throw new Error(`invalid argument: auto-lock after ${minutes} minutes`);
    }
    this.autoLock = minutes;
    this.notify();
  }

  lock(): void {
    if (this.unlocked) {
      this.unlocked = false;
      this.grants.clear();
      this.notify();
    }
  }

  // M9: locked notebooks (PAG-25), with the core's rules.

  lockedPaths(): string[] {
    const out: string[] = [];
    for (const n of this.tree.under('')) {
      if (n.kind === 'notebook' && n.locked) {
        out.push(n.path);
      }
    }
    return out.sort();
  }

  access(path: string): 'open' | 'authenticate' | 'unlock' {
    if (!this.tree.has(path) || !this.tree.get(path).encrypted) {
      return 'open';
    }
    if (!this.unlocked) {
      return 'unlock';
    }
    const node = this.tree.get(path);
    return node.locked && !this.grants.has(path) ? 'authenticate' : 'open';
  }

  grant(path: string): void {
    const node = this.tree.get(path);
    if (!node.locked) {
      return;
    }
    this.requireUnlocked();
    this.grants.add(path);
  }

  lockNotebook(path: string): Promise<LibraryItem> {
    const node = this.tree.get(path);
    if (node.kind !== 'notebook') {
      return refuse<LibraryItem>(`invalid argument: ${path} is not a notebook`);
    }
    if (!this.setUp) {
      return refuse<LibraryItem>('invalid argument: encryption is not set up');
    }
    if (!this.unlocked) {
      return refuse<LibraryItem>(STUB_LOCKED);
    }
    node.encrypted = true;
    node.locked = true;
    this.grants.add(path);
    this.notify();
    return later<LibraryItem>(this.tree.toItem(node));
  }

  removeLock(path: string): Promise<LibraryItem> {
    const node = this.tree.get(path);
    if (node.locked && (!this.unlocked || !this.grants.has(path))) {
      return refuse<LibraryItem>(STUB_LOCKED);
    }
    node.locked = false;
    node.encrypted = false;
    this.grants.delete(path);
    this.notify();
    return later<LibraryItem>(this.tree.toItem(node));
  }

  setShowTitles(show: boolean): void {
    if (!this.setUp) {
      throw new Error('not found: encryption is not set up');
    }
    this.showTitles = show;
    this.notify();
  }

  lockAll(): void {
    if (this.grants.size > 0) {
      this.grants.clear();
      this.notify();
    }
  }

  lockIfIdle(inBackground: boolean): boolean {
    if (!this.unlocked) {
      return false;
    }
    const due = this.autoLock === 0 ? inBackground : Date.now() - this.lastUseMs >= this.autoLock * 60000;
    if (due) {
      this.lock();
    }
    return due;
  }

  isEncrypted(path: string): boolean {
    return this.tree.has(path) && path.length > 0 && this.tree.get(path).encrypted;
  }

  encrypt(path: string): Promise<LibraryItem> {
    if (!this.unlocked) {
      return refuse<LibraryItem>(STUB_LOCKED);
    }
    const node = this.tree.get(path);
    if (node.kind !== 'note' && node.kind !== 'folder' && node.kind !== 'notebook') {
      return refuse<LibraryItem>(`invalid argument: ${path} cannot be encrypted`);
    }
    this.setFlag(node, true);
    this.lastUseMs = Date.now();
    return later<LibraryItem>(this.tree.toItem(node));
  }

  decrypt(path: string): Promise<LibraryItem> {
    if (!this.unlocked) {
      return refuse<LibraryItem>(STUB_LOCKED);
    }
    const node = this.tree.get(path);
    if (node.locked) {
      // A locked notebook loses its lock with its encryption, and only when it is open.
      return this.removeLock(path);
    }
    this.setFlag(node, false);
    this.lastUseMs = Date.now();
    return later<LibraryItem>(this.tree.toItem(node));
  }

  /** Opening an encrypted note or notebook needs the key, and counts as using it. */
  opening(node: StubNode): void {
    if (node.encrypted) {
      this.requireUnlocked();
      if (node.locked && !this.grants.has(node.path)) {
        throw new Error(STUB_LOCKED);
      }
      this.lastUseMs = Date.now();
    }
  }

  /** Whether a new note or notebook in `parent` is encrypted at once; throws while locked. */
  encryptsNewNote(parent: string): boolean {
    let p = parent;
    while (p.length > 0) {
      if (this.tree.has(p) && this.tree.get(p).encrypted) {
        this.requireUnlocked();
        return true;
      }
      p = parentOf(p);
    }
    return false;
  }

  private setFlag(node: StubNode, on: boolean): void {
    for (const n of this.tree.under(node.path)) {
      // A locked notebook in a folder keeps its own lock and encryption.
      if ((n.kind === 'note' || n.kind === 'folder' || n.kind === 'notebook') && (on || !n.locked)) {
        n.encrypted = on;
      }
    }
  }

  private open(): void {
    this.unlocked = true;
    this.lastUseMs = Date.now();
    this.notify();
  }

  private requireUnlocked(): void {
    if (!this.unlocked) {
      throw new Error(STUB_LOCKED);
    }
  }

  private key(): string {
    return this.identity;
  }
}
