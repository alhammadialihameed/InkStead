// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { ItemKind, LibraryItem } from 'libinkstead_ohos.so';
import { freeName, LibraryDrag, moveAllowed, NO_MOVE_TARGET, parentOf, pinnedFirst } from '../main/ets/components/ItemSource';
import { IMPORT_APPS, ImportApp, importsIntoOwnFolder, ImportProgress } from '../main/ets/core/ImportFlow';
import { ImportJob, ImportRunner, showsInterrupted } from '../main/ets/core/ImportRunner';
import { NavItem, PHONE_TABS, phoneNotesBack, phoneStartTab, phoneTabIndex } from '../main/ets/common/Destinations';

function app(id: string): ImportApp {
  return IMPORT_APPS.find((a: ImportApp) => a.id === id) as ImportApp;
}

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

    // Flow 1 `move`: the folder it is in now ("It's here now") and the item's own folders can't be chosen.
    it('movesOnlyIntoAnotherFolder', 0, () => {
      expect(moveAllowed('Biology', ['Physics/Lab'], 'Physics')).assertTrue();
      expect(moveAllowed('', ['Physics/Lab'], 'Physics')).assertTrue();
      expect(moveAllowed('Physics', ['Physics/Lab'], 'Physics')).assertFalse();
      expect(moveAllowed('Physics/Lab', ['Physics/Lab'], 'Physics')).assertFalse();
      expect(moveAllowed('Physics/Lab/Week 3', ['Physics/Lab'], 'Physics')).assertFalse();
      expect(moveAllowed('Physics/Labs', ['Physics/Lab'], 'Physics')).assertTrue();
      expect(moveAllowed(NO_MOVE_TARGET, ['Physics/Lab'], 'Physics')).assertFalse();
      // Select: several items at once; none of them, nor their folders, can take the others.
      expect(moveAllowed('Biology', ['Physics/Lab', 'Physics/Exam'], 'Physics')).assertTrue();
      expect(moveAllowed('Physics/Exam/Week 1', ['Physics/Lab', 'Physics/Exam'], 'Physics')).assertFalse();
    });

    // Flow 1 `import-options`: "They go into a new folder, “Imported from Goodnotes”."
    it('putsHandwritingFilesInTheirOwnFolder', 0, () => {
      expect(importsIntoOwnFolder(app('goodnotes'))).assertTrue();
      expect(importsIntoOwnFolder(app('noteful'))).assertTrue();
      expect(importsIntoOwnFolder(app('other'))).assertFalse();
      expect(importsIntoOwnFolder(app('obsidian'))).assertFalse();
    });

    // Flow 1 `import-interrupted`: Stop import keeps what came over; Try again takes only the rest.
    it('stopsAndTriesTheRestAgain', 0, () => {
      const job = new ImportJob(app('goodnotes'), 'Imported from Goodnotes', ['a', 'b', 'c', 'd']);
      job.progress = new ImportProgress(1, 4);
      expect(showsInterrupted(job)).assertFalse();
      job.stopped = true;
      job.finished = true;
      expect(showsInterrupted(job)).assertTrue();
      const again = ImportRunner.resumeOf(job);
      expect(again.uris.join(',')).assertEqual('b,c,d');
      expect(again.folder).assertEqual('Imported from Goodnotes');
      expect(showsInterrupted(job)).assertFalse();
    });

    // Flow 1 `library-phone`: Back goes up the folders, then to the Notes home, then leaves.
    it('goesBackToTheNotesHomeOnAPhone', 0, () => {
      expect((phoneNotesBack('notes', 'Physics/Lab') as string[]).join('|')).assertEqual('notes|Physics');
      expect((phoneNotesBack('notes', 'Physics') as string[]).join('|')).assertEqual('notes|');
      expect((phoneNotesBack('allNotes', 'Physics') as string[]).join('|')).assertEqual('allNotes|');
      expect((phoneNotesBack('allNotes', '') as string[]).join('|')).assertEqual('notes|');
      expect((phoneNotesBack('recent', '') as string[]).join('|')).assertEqual('notes|');
      expect(phoneNotesBack('notes', '') === undefined).assertTrue();
    });

    // Flow 1 `drag-move`: a drop on a folder moves what can go there; the rest stays.
    it('dropsOnlyWhatAFolderCanTake', 0, () => {
      expect(parentOf('Physics/Lab')).assertEqual('Physics');
      expect(parentOf('Physics')).assertEqual('');
      LibraryDrag.paths = ['Physics/Lab', 'Biology', 'Notes/Week 1'];
      expect(LibraryDrag.movableInto('Biology').join(',')).assertEqual('Physics/Lab,Notes/Week 1');
      expect(LibraryDrag.movableInto('Physics').join(',')).assertEqual('Biology,Notes/Week 1');
      LibraryDrag.paths = [];
    });

    it('leavesAnUnpinnedFolderAsItIs', 0, () => {
      const items = [item('Biology', 'folder', false), item('Essay', 'note', false)];
      expect(pinnedFirst(items)).assertEqual(items);
    });
  });
}
