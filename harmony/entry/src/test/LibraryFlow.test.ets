// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { ItemKind, LibraryItem } from 'libinkstead_ohos.so';
import { freeName, pinnedFirst } from '../main/ets/components/ItemSource';
import { NavItem, PHONE_TABS, phoneStartTab, phoneTabIndex } from '../main/ets/common/Destinations';

function item(path: string, kind: ItemKind, pinned: boolean): LibraryItem {
  const i: LibraryItem = {
    path: path, name: path, kind: kind, parent: '', modifiedMs: 0, createdMs: 0, size: 0, childCount: 0,
    notebookId: undefined, pinned: pinned
  };
  return i;
}

export default function libraryFlowTest() {
  describe('LibraryFlow', () => {
    // Flow 1 (decided 26 Nov 2026): pinned items stay on top of the one grid, with their badge.
    it('putsPinnedItemsOnTopInTheirOwnOrder', 0, () => {
      const items = [item('Biology', 'folder', false), item('Lab 2', 'notebook', true), item('Essay', 'note', false),
        item('Exam', 'notebook', true)];
      expect(pinnedFirst(items).map((i: LibraryItem) => i.path).join(',')).assertEqual('Lab 2,Exam,Biology,Essay');
    });

    // Flow 1 `name-clash`: the next free name, whatever the case of the names already there.
    it('offersTheNextFreeName', 0, () => {
      expect(freeName('Biology', ['Biology'])).assertEqual('Biology (2)');
      expect(freeName('Biology', ['biology', 'Biology (2)', 'BIOLOGY (3)'])).assertEqual('Biology (4)');
    });

    // Start tab (Ali, 26 Nov 2026): Notes for a new or empty library, then the tab used last.
    it('opensOnNotesForANewOrEmptyLibrary', 0, () => {
      expect(phoneStartTab('', false)).assertEqual('notes');
      expect(phoneStartTab('today', true)).assertEqual('notes');
      expect(phoneStartTab('gone', false)).assertEqual('notes');
    });

    it('opensOnTheTabUsedLast', 0, () => {
      expect(phoneStartTab('today', false)).assertEqual('today');
      expect(phoneStartTab('tasks', false)).assertEqual('tasks');
    });

    it('hasNotesFirstAndTodaySecond', 0, () => {
      expect(PHONE_TABS.map((t: NavItem) => t.id).join(',')).assertEqual('notes,today,study,tasks,voice');
      expect(phoneTabIndex('today')).assertEqual(1);
      expect(phoneTabIndex('allNotes')).assertEqual(0);
    });

    it('leavesAnUnpinnedFolderAsItIs', 0, () => {
      const items = [item('Biology', 'folder', false), item('Essay', 'note', false)];
      expect(pinnedFirst(items)).assertEqual(items);
    });
  });
}
