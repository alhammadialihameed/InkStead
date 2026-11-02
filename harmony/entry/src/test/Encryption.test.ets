// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { EncryptionStatus, ItemKind, LibraryItem } from 'libinkstead_ohos.so';
import {
  AUTO_LOCK_CHOICES,
  clampStrength,
  encryptionActionFor,
  encryptionConfirmFor,
  encryptionErrorKind,
  EncryptionView,
  lockedBetween,
  newPasswordProblem,
  normAutoLock,
  opensEncrypted,
  recoveryCodeLines,
  strengthLabel,
  strongEnough
} from '../main/ets/encryption/EncryptionModel';
import { normItem } from '../main/ets/core/LibraryApi';
import { normRecoveryCode, stubPasswordStrength } from '../main/ets/core/StubEncryption';
import { StubLibrary } from '../main/ets/core/StubCore';

function item(path: string, kind: ItemKind, encrypted: boolean): LibraryItem {
  const i: LibraryItem = {
    path: path, name: path, kind: kind, parent: '', modifiedMs: 0, createdMs: 0, size: 0, childCount: 0,
    notebookId: undefined, encrypted: encrypted
  };
  return i;
}

function status(setUp: boolean, unlocked: boolean): EncryptionStatus {
  const s: EncryptionStatus = {
    setUp: setUp, unlocked: unlocked, hasRecoveryCode: false, autoLockMinutes: 5,
    encryptedNotes: [], encryptedFolders: []
  };
  return s;
}

async function rejection(p: Promise<Object | void | null>): Promise<string> {
  try {
    await p;
  } catch (e) {
    return (e as Error).message;
  }
  return '';
}

export default function encryptionTest() {
  describe('EncryptionModel', () => {
    it('labelsTheStrength', 0, () => {
      expect(strengthLabel(0)).assertEqual('veryWeak');
      expect(strengthLabel(1)).assertEqual('weak');
      expect(strengthLabel(2)).assertEqual('fair');
      expect(strengthLabel(3)).assertEqual('good');
      expect(strengthLabel(4)).assertEqual('strong');
      expect(strengthLabel(-3)).assertEqual('veryWeak');
      expect(strengthLabel(9)).assertEqual('strong');
      expect(strengthLabel(Number.NaN)).assertEqual('veryWeak');
      expect(clampStrength(2.7)).assertEqual(2);
      expect(strongEnough(1)).assertFalse();
      expect(strongEnough(2)).assertTrue();
    });

    it('findsWhatStopsANewPassword', 0, () => {
      expect(newPasswordProblem('', '', 0)).assertEqual('empty');
      expect(newPasswordProblem('abc', 'abc', 1)).assertEqual('weak');
      expect(newPasswordProblem('long enough words', '', 3)).assertEqual('empty');
      expect(newPasswordProblem('long enough words', 'long enough', 3)).assertEqual('mismatch');
      expect(newPasswordProblem('long enough words', 'long enough words', 3)).assertEqual('none');
    });

    it('givesMarkdownNotesNotebooksAndFoldersTheMenuEntry', 0, () => {
      expect(encryptionActionFor(item('Diary.md', 'note', false))).assertEqual('encrypt');
      expect(encryptionActionFor(item('Diary.md.age', 'note', true))).assertEqual('decrypt');
      expect(encryptionActionFor(item('Private', 'folder', false))).assertEqual('encrypt');
      expect(encryptionActionFor(item('Private', 'folder', true))).assertEqual('decrypt');
      expect(encryptionActionFor(item('Lectures.ink', 'notebook', false))).assertEqual('encrypt');
      expect(encryptionActionFor(item('Lectures.ink', 'notebook', true))).assertEqual('decrypt');
      expect(encryptionActionFor(item('Paper.pdf', 'file', false))).assertEqual('none');
      expect(encryptionActionFor(item('todo.txt', 'note', false))).assertEqual('none');
      // An item from a core without the flag is never encrypted.
      const old = item('Old.md', 'note', false);
      old.encrypted = undefined;
      expect(encryptionActionFor(old)).assertEqual('encrypt');
      expect(normItem(old).encrypted).assertFalse();
    });

    it('confirmsNotebooksAndFolders', 0, () => {
      expect(encryptionConfirmFor(item('Diary.md', 'note', false))).assertEqual('note');
      expect(encryptionConfirmFor(item('Lectures.ink', 'notebook', false))).assertEqual('notebook');
      expect(encryptionConfirmFor(item('Private', 'folder', false))).assertEqual('folder');
      expect(opensEncrypted(item('Lectures.ink', 'notebook', true))).assertTrue();
      expect(opensEncrypted(item('Diary.md.age', 'note', true))).assertTrue();
      expect(opensEncrypted(item('Lectures.ink', 'notebook', false))).assertFalse();
      // A folder only lists its items; they ask when they are opened.
      expect(opensEncrypted(item('Private', 'folder', true))).assertFalse();
    });

    it('classifiesTheCoresErrors', 0, () => {
      expect(encryptionErrorKind('locked: unlock the encrypted notes first')).assertEqual('locked');
      expect(encryptionErrorKind('Error: locked: unlock the encrypted notes first')).assertEqual('locked');
      expect(encryptionErrorKind('wrong password')).assertEqual('wrongPassword');
      expect(encryptionErrorKind('the password is too weak')).assertEqual('weakPassword');
      expect(encryptionErrorKind('not found: note x')).assertEqual('other');
      expect(encryptionErrorKind('')).assertEqual('other');
    });

    it('showsTheStatus', 0, () => {
      expect(EncryptionView.from(undefined).state()).assertEqual('off');
      expect(EncryptionView.from(status(true, false)).state()).assertEqual('locked');
      expect(EncryptionView.from(status(true, true)).state()).assertEqual('unlocked');
      // Not set up can't be unlocked.
      expect(EncryptionView.from(status(false, true)).state()).assertEqual('off');
      const s = status(true, true);
      s.encryptedFolders = ['Journal/Private', 'Health'];
      s.autoLockMinutes = 7;
      const v = EncryptionView.from(s);
      expect(v.folderNames().join(',')).assertEqual('Private,Health');
      expect(v.autoLockMinutes).assertEqual(5);
      expect(normAutoLock(0)).assertEqual(0);
      expect(AUTO_LOCK_CHOICES.join(',')).assertEqual('0,1,5,15,60');
      expect(lockedBetween(EncryptionView.from(status(true, true)), EncryptionView.from(status(true, false))))
        .assertTrue();
      expect(lockedBetween(EncryptionView.from(status(true, false)), EncryptionView.from(status(true, true))))
        .assertFalse();
    });

    it('splitsTheRecoveryCode', 0, () => {
      expect(recoveryCodeLines('abcd-efgh-jkmn-pqrs-tvwx-yz01').join('|')).assertEqual('ABCD-EFGH-JKMN|PQRS-TVWX-YZ01');
      expect(recoveryCodeLines(' ABCD EFGH ').join('|')).assertEqual('ABCD-EFGH');
      expect(recoveryCodeLines('').length).assertEqual(0);
      expect(normRecoveryCode('abcd-oil1')).assertEqual('ABCD0111');
    });
  });

  describe('StubEncryption', () => {
    it('scoresPasswords', 0, () => {
      expect(stubPasswordStrength('')).assertEqual(0);
      expect(stubPasswordStrength('password')).assertEqual(0);
      expect(stubPasswordStrength('abc')).assertEqual(0);
      expect(stubPasswordStrength('correct horse battery staple')).assertEqual(4);
      expect(stubPasswordStrength('Tulips-2026')).assertEqual(2);
    });

    it('encryptsLocksAndUnlocks', 0, async () => {
      const lib = StubLibrary.withSamples();
      const note = lib.createNote('', 'Diary');
      expect(lib.encryptionStatus().setUp).assertFalse();
      expect(await rejection(lib.setUpEncryption('abc', false))).assertEqual('the password is too weak');
      const code = await lib.setUpEncryption('correct horse battery staple', true);
      expect(code !== null && code.length === 29).assertTrue();
      const encrypted = await lib.encryptItem(note.path);
      expect(encrypted.encrypted).assertTrue();
      expect(lib.encryptionStatus().encryptedNotes.join(',')).assertEqual(note.path);
      lib.lockEncryption();
      expect(lib.encryptionStatus().unlocked).assertFalse();
      let message = '';
      try {
        lib.openNote(note.path);
      } catch (e) {
        message = (e as Error).message;
      }
      expect(encryptionErrorKind(message)).assertEqual('locked');
      expect(await rejection(lib.unlockEncryption('nope'))).assertEqual('wrong password');
      await lib.recoverEncryption(code ?? '', 'another long pass phrase');
      expect(lib.encryptionStatus().unlocked).assertTrue();
      expect(lib.openNote(note.path).path()).assertEqual(note.path);
      const plain = await lib.decryptItem(note.path);
      expect(plain.encrypted).assertFalse();
    });

    it('locksWhenIdleOrLeaving', 0, async () => {
      const lib = new StubLibrary();
      await lib.setUpEncryption('correct horse battery staple', false);
      expect(lib.lockEncryptionIfIdle(true)).assertFalse();
      lib.setEncryptionAutoLock(0);
      expect(lib.lockEncryptionIfIdle(false)).assertFalse();
      expect(lib.lockEncryptionIfIdle(true)).assertTrue();
      expect(lib.encryptionStatus().unlocked).assertFalse();
      let threw = false;
      try {
        lib.setEncryptionAutoLock(7);
      } catch (e) {
        threw = true;
      }
      expect(threw).assertTrue();
    });

    it('encryptsNotebooks', 0, async () => {
      const lib = new StubLibrary();
      const book = lib.createNotebookIn('', 'Lectures');
      const id = book.notebookId ?? '';
      await lib.setUpEncryption('correct horse battery staple', false);
      const encrypted = await lib.encryptItem(book.path);
      expect(encrypted.encrypted).assertTrue();
      expect(lib.isEncrypted(book.path)).assertTrue();
      expect(lib.openNotebook(id).id()).assertEqual(id);
      lib.lockEncryption();
      let message = '';
      try {
        lib.openNotebook(id);
      } catch (e) {
        message = (e as Error).message;
      }
      expect(encryptionErrorKind(message)).assertEqual('locked');
      await lib.unlockEncryption('correct horse battery staple');
      const plain = await lib.decryptItem(book.path);
      expect(plain.encrypted).assertFalse();
    });

    it('encryptsNotebooksInAnEncryptedFolder', 0, async () => {
      const lib = new StubLibrary();
      const folder = lib.createFolder('', 'Private');
      const before = lib.createNotebookIn(folder.path, 'Old');
      await lib.setUpEncryption('correct horse battery staple', false);
      await lib.encryptItem(folder.path);
      expect(lib.isEncrypted(before.path)).assertTrue();
      expect(lib.createNotebookIn(folder.path, 'New').encrypted).assertTrue();
    });

    it('keepsTheKeyWhenThePasswordChanges', 0, async () => {
      const lib = new StubLibrary();
      let locked = '';
      try {
        lib.encryptionKey();
      } catch (e) {
        locked = (e as Error).message;
      }
      expect(encryptionErrorKind(locked)).assertEqual('locked');
      await lib.setUpEncryption('correct horse battery staple', false);
      const key = lib.encryptionKey();
      await lib.changeEncryptionPassword('correct horse battery staple', 'another long pass phrase');
      expect(lib.encryptionKey()).assertEqual(key);
      lib.lockEncryption();
      expect(await rejection(lib.unlockEncryptionWithKey('not the key'))).assertEqual('wrong password');
      await lib.unlockEncryptionWithKey(key);
      expect(lib.encryptionStatus().unlocked).assertTrue();
    });

    it('encryptsNotesAddedToAnEncryptedFolder', 0, async () => {
      const lib = new StubLibrary();
      const folder = lib.createFolder('', 'Private');
      await lib.setUpEncryption('correct horse battery staple', false);
      await lib.encryptItem(folder.path);
      expect(lib.isEncrypted(folder.path)).assertTrue();
      expect(lib.createNote(folder.path, 'Inside').encrypted).assertTrue();
      lib.lockEncryption();
      let message = '';
      try {
        lib.createNote(folder.path, 'Another');
      } catch (e) {
        message = (e as Error).message;
      }
      expect(encryptionErrorKind(message)).assertEqual('locked');
    });
  });
}
