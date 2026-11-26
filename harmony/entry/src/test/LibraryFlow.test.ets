// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { ItemKind, LibraryItem } from 'libinkstead_ohos.so';
import { pinnedFirst } from '../main/ets/components/ItemSource';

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

    it('leavesAnUnpinnedFolderAsItIs', 0, () => {
      const items = [item('Biology', 'folder', false), item('Essay', 'note', false)];
      expect(pinnedFirst(items)).assertEqual(items);
    });
  });
}
