// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { AppLock, ItemKind, LibraryItem } from 'libinkstead_ohos.so';
import {
  accessOf,
  APP_LOCK_AFTER,
  backWhileLocked,
  closedTabs,
  defaultAppLock,
  lockActionFor,
  lockedIntent,
  NotebookAccess,
  PlainAppLockRules,
  weakensAppLock
} from '../main/ets/encryption/AppLockModel';
import { AppIntent, asTypedCapture, decodeIntent, encodeIntent } from '../main/ets/capture/IntentRouter';
import { StubLibrary } from '../main/ets/core/StubCore';

function item(path: string, kind: ItemKind, locked: boolean): LibraryItem {
  const i: LibraryItem = {
    path: path, name: path, kind: kind, parent: '', modifiedMs: 0, createdMs: 0, size: 0, childCount: 0,
    notebookId: undefined, encrypted: locked, locked: locked
  };
  return i;
}

function lock(on: boolean, after: number, quickCapture: boolean): AppLock {
  const l: AppLock = { on: on, afterMinutes: after, quickCapture: quickCapture };
  return l;
}

async function rejection(p: Promise<Object | void | null>): Promise<string> {
  try {
    await p;
  } catch (e) {
    return (e as Error).message;
  }
  return '';
}

export default function appLockTest() {
  describe('AppLockModel', () => {
    // Security check (27 Nov 2026): off, later, or quick capture while locked asks for the device's unlock first.
    it('knowsWhatMakesTheLockWeaker', 0, () => {
      const on: AppLock = { on: true, afterMinutes: 1, quickCapture: false };
      expect(weakensAppLock(on, { on: false, afterMinutes: 1, quickCapture: false })).assertTrue();
      expect(weakensAppLock(on, { on: true, afterMinutes: 5, quickCapture: false })).assertTrue();
      expect(weakensAppLock(on, { on: true, afterMinutes: 1, quickCapture: true })).assertTrue();
      expect(weakensAppLock(on, { on: true, afterMinutes: 0, quickCapture: false })).assertFalse();
      expect(weakensAppLock({ on: false, afterMinutes: 1, quickCapture: true }, on)).assertFalse();
    });

    const rules = new PlainAppLockRules();

    it('readsTheSettingBackAndStartsOff', 0, () => {
      expect(rules.parse(null).on).assertFalse();
      expect(rules.parse('{oops').on).assertFalse();
      expect(rules.parse('[1]').quickCapture).assertTrue();
      const on = lock(true, 5, false);
      const back = rules.parse(rules.json(on));
      expect(back.on).assertTrue();
      expect(back.afterMinutes).assertEqual(5);
      expect(back.quickCapture).assertFalse();
      // A choice that isn't offered rounds down, never up.
      expect(rules.parse('{"on":true,"after":10}').afterMinutes).assertEqual(5);
      expect(rules.parse(rules.json(lock(true, 7, true))).afterMinutes).assertEqual(0);
      expect(APP_LOCK_AFTER.join(',')).assertEqual('0,1,5,15');
      expect(defaultAppLock().on).assertFalse();
    });

    it('locksOnStartAndAfterTheTimeAway', 0, () => {
      expect(rules.locksOnReturn(defaultAppLock(), null, 0)).assertFalse();
      const now = lock(true, 0, true);
      expect(rules.locksOnReturn(now, null, 0)).assertTrue();
      expect(rules.locksOnReturn(now, 1000, 1000)).assertTrue();
      const one = lock(true, 1, true);
      expect(rules.locksOnReturn(one, 0, 59999)).assertFalse();
      expect(rules.locksOnReturn(one, 0, 60000)).assertTrue();
      expect(rules.locksOnReturn(one, 10000, 5000)).assertTrue();
    });

    it('hidesTheTaskViewAndAllowsCaptures', 0, () => {
      expect(rules.hidesInAppSwitcher(defaultAppLock(), false)).assertFalse();
      expect(rules.hidesInAppSwitcher(defaultAppLock(), true)).assertTrue();
      expect(rules.hidesInAppSwitcher(lock(true, 0, true), false)).assertTrue();
      expect(rules.capturesWhileLocked(lock(true, 0, false))).assertFalse();
      expect(rules.capturesWhileLocked(lock(false, 0, false))).assertTrue();
    });

    it('offersLockOrRemoveLockOnNotebooks', 0, () => {
      expect(lockActionFor(item('Lab.ink', 'notebook', false))).assertEqual('lock');
      expect(lockActionFor(item('Lab.ink', 'notebook', true))).assertEqual('removeLock');
      expect(lockActionFor(item('Diary.md', 'note', false))).assertEqual('none');
      expect(accessOf('AUTHENTICATE')).assertEqual('authenticate');
      expect(accessOf('unlock')).assertEqual('unlock');
      expect(accessOf('whatever')).assertEqual('open');
    });

    // Back with the lock up never reaches the app under it: from a quick note it goes to the lock
    // screen, on the lock screen it leaves the app and the lock stays (as Android's moveTaskToBack).
    it('backNeverActsOnTheAppUnderTheLock', 0, () => {
      expect(backWhileLocked(false, false)).assertEqual('app');
      expect(backWhileLocked(true, false)).assertEqual('leave');
      expect(backWhileLocked(true, true)).assertEqual('closeCapture');
    });

    it('capturesATypedNoteWhileLockedOrWaits', 0, () => {
      expect(lockedIntent(false, false, 'reminder')).assertEqual('run');
      expect(lockedIntent(true, true, 'note')).assertEqual('capture');
      expect(lockedIntent(true, true, 'notebook')).assertEqual('capture');
      expect(lockedIntent(true, false, 'note')).assertEqual('wait');
      expect(lockedIntent(true, true, 'daily')).assertEqual('wait');
      expect(lockedIntent(true, true, 'join')).assertEqual('wait');
      // ORG-20: opening a note or recording from Celia waits for the unlock.
      expect(lockedIntent(true, true, 'open')).assertEqual('wait');
      expect(lockedIntent(true, true, 'record')).assertEqual('wait');
      expect(lockedIntent(false, false, 'open')).assertEqual('run');
      const open = new AppIntent();
      open.kind = 'open';
      open.value = 'Biology/Cells (1).md';
      expect(decodeIntent(encodeIntent(open)).value).assertEqual('Biology/Cells (1).md');
      const typed = decodeIntent(asTypedCapture('notebook||widget||1'));
      expect(typed.kind).assertEqual('note');
      expect(typed.value).assertEqual('widget');
    });

    it('closesOnlyTheTabsOfClosedLockedNotebooks', 0, () => {
      const access = (p: string): NotebookAccess => p === 'A.ink' ? 'authenticate' : 'open';
      expect(closedTabs(['A.ink', 'B.ink', 'C.md'], ['A.ink', 'B.ink'], access).join(',')).assertEqual('A.ink');
    });
  });

  describe('StubLockedNotebooks', () => {
    it('asksEachTimeAfterLockNow', 0, async () => {
      const lib = new StubLibrary();
      const book = lib.createNotebookIn('', 'Lab');
      expect(lib.notebookAccess(book.path)).assertEqual('open');
      expect((await rejection(lib.lockNotebook(book.path))).length > 0).assertTrue();
      await lib.setUpEncryption('correct horse battery staple', false);
      const locked = await lib.lockNotebook(book.path);
      expect(locked.locked).assertTrue();
      expect(locked.encrypted).assertTrue();
      expect((lib.encryptionStatus().lockedNotebooks ?? []).join(',')).assertEqual(book.path);
      expect(lib.notebookAccess(book.path)).assertEqual('open');
      lib.lockNotebooks();
      expect(lib.notebookAccess(book.path)).assertEqual('authenticate');
      expect(await rejection(lib.removeNotebookLock(book.path))).assertEqual('locked: unlock the encrypted notes first');
      lib.grantNotebook(book.path);
      expect(lib.notebookAccess(book.path)).assertEqual('open');
      lib.lockEncryption();
      expect(lib.notebookAccess(book.path)).assertEqual('unlock');
      await lib.unlockEncryption('correct horse battery staple');
      expect(lib.notebookAccess(book.path)).assertEqual('authenticate');
      lib.grantNotebook(book.path);
      const plain = await lib.removeNotebookLock(book.path);
      expect(plain.locked).assertFalse();
      expect(plain.encrypted).assertFalse();
    });

    it('hidesTheTitleOfAClosedLockedNotebook', 0, async () => {
      const lib = new StubLibrary();
      const book = lib.createNotebookIn('', 'Lab');
      await lib.setUpEncryption('correct horse battery staple', false);
      await lib.lockNotebook(book.path);
      expect(lib.item(book.path).titleHidden === true).assertFalse();
      lib.markOpened(book.path);
      lib.lockNotebooks();
      expect(lib.item(book.path).titleHidden === true).assertTrue();
      expect(lib.recent(10).filter((i: LibraryItem) => i.path === book.path)[0].titleHidden === true).assertTrue();
      // Typing its name doesn't find it: that would give the title away.
      expect(lib.quickSwitch('Lab', 10).filter((i: LibraryItem) => i.path === book.path).length).assertEqual(0);
      expect(lib.encryptionStatus().showLockedTitles === true).assertFalse();
      lib.setShowLockedTitles(true);
      expect(lib.encryptionStatus().showLockedTitles === true).assertTrue();
      expect(lib.item(book.path).titleHidden === true).assertFalse();
      lib.setShowLockedTitles(false);
      lib.grantNotebook(book.path);
      expect(lib.item(book.path).titleHidden === true).assertFalse();
    });

    it('keepsALockedNotebookLockedWhenItsFolderIsDecrypted', 0, async () => {
      const lib = new StubLibrary();
      const folder = lib.createFolder('', 'Private');
      const book = lib.createNotebookIn(folder.path, 'Lab');
      await lib.setUpEncryption('correct horse battery staple', false);
      await lib.encryptItem(folder.path);
      await lib.lockNotebook(book.path);
      await lib.decryptItem(folder.path);
      const after = lib.listFolder(folder.path, { field: 'name', ascending: true, foldersFirst: true })
        .filter((i: LibraryItem) => i.path === book.path)[0];
      expect(after.locked).assertTrue();
      expect(after.encrypted).assertTrue();
    });
  });
}
