// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { ItemKind, LibraryItem } from 'libinkstead_ohos.so';
import {
  openNotebookPaths,
  pauseLasts,
  QueueConditions,
  queueClosed,
  queueConditions,
  QueueNotebook,
  queueNotebook,
  queueNotebooks,
  queueOrder,
  queuePages,
  queuePause,
  queueRequeue,
  queueRest,
  BIG_BACKLOG,
  IDLE_MS,
  MAX_REST_MS,
  MIN_REST_MS,
  TOUCH_PAUSE_MS
} from '../main/ets/search/HandwritingQueueRules';
import { LiveRecordings } from '../main/ets/common/LiveRecordings';

class Owner {
}

function book(path: string, modified: number, closed: boolean = false): QueueNotebook {
  return queueNotebook(path, `b-${path}`, modified, closed);
}

function paths(list: QueueNotebook[]): string {
  return list.map((b: QueueNotebook) => b.path).join(',');
}

function item(path: string, kind: ItemKind, encrypted: boolean = false, locked: boolean = false): LibraryItem {
  const slash = path.lastIndexOf('/');
  const i: LibraryItem = {
    path: path,
    name: path.substring(slash + 1),
    kind: kind,
    parent: slash < 0 ? '' : path.substring(0, slash),
    modifiedMs: 1,
    createdMs: 1,
    size: 0,
    childCount: 0,
    notebookId: kind === 'notebook' ? `id-${path}` : undefined,
    encrypted: encrypted,
    locked: locked
  };
  return i;
}

function when(edit: number, now: number): QueueConditions {
  const c = queueConditions();
  c.lastEditMs = edit;
  c.nowMs = now;
  return c;
}

/**
 * The background queue that reads handwriting for search (flow 5): the order it reads notebooks
 * in, when it waits and the notebooks it leaves alone.
 */
export default function handwritingQueueTest() {
  describe('HandwritingQueueOrder', () => {
    it('readsOpenNotebooksFirstThenTheMostRecentlyEdited', 0, () => {
      const all = [book('Old.ink', 10), book('New.ink', 30), book('Open.ink', 5), book('Middle.ink', 20)];
      expect(paths(queueOrder(all, ['Open.ink']))).assertEqual('Open.ink,New.ink,Middle.ink,Old.ink');
      // Several open, front tab first; a path that is not a notebook is ignored.
      expect(paths(queueOrder(all, ['Gone.ink', 'Old.ink', 'Open.ink']))).assertEqual('Old.ink,Open.ink,New.ink,Middle.ink');
      // Same time: by path.
      expect(paths(queueOrder([book('B.ink', 1), book('A.ink', 1)], []))).assertEqual('A.ink,B.ink');
    });

    it('leavesLockedAndEncryptedNotebooksOut', 0, () => {
      const all = [book('Diary.ink', 50, true), book('Physics.ink', 10), book('Secret.ink', 40, true)];
      expect(paths(queueOrder(all, ['Diary.ink']))).assertEqual('Physics.ink');
      expect(paths(queueClosed(all))).assertEqual('Diary.ink,Secret.ink');
      const queue = [book('Physics.ink', 10)];
      expect(paths(queueRequeue(book('Diary.ink', 60, true), queue))).assertEqual('Physics.ink');
    });

    it('sendsAnEditedNotebookBackToTheFrontOnce', 0, () => {
      const queue = [book('A.ink', 3), book('B.ink', 2), book('C.ink', 1)];
      expect(paths(queueRequeue(book('C.ink', 9), queue))).assertEqual('C.ink,A.ink,B.ink');
      expect(paths(queueRequeue(book('D.ink', 9), queue))).assertEqual('D.ink,A.ink,B.ink,C.ink');
    });

    it('readsThePageOnScreenLast', 0, () => {
      expect(queuePages(['p1', 'p2', 'p3'], ['p1']).join(',')).assertEqual('p2,p3,p1');
      expect(queuePages(['p1', 'p2'], []).join(',')).assertEqual('p1,p2');
    });

    it('takesTheNotebookTabsFrontFirst', 0, () => {
      expect(openNotebookPaths(['Note.md', 'A.ink', 'B.ink'], 2).join(',')).assertEqual('B.ink,A.ink');
      expect(openNotebookPaths(['A.ink', 'Book.pdf'], 1).join(',')).assertEqual('A.ink');
      expect(openNotebookPaths([], 0).length).assertEqual(0);
    });
  });

  // Politeness: the reading never competes with the person, and goes slowly on battery.
  describe('HandwritingQueuePoliteness', () => {
    it('waitsWhileTheScreenIsTouched', 0, () => {
      const c = queueConditions();
      c.nowMs = 100000;
      c.lastTouchMs = 99500;
      expect(queuePause(c)).assertEqual('touching');
      expect(pauseLasts('touching')).assertFalse();
      c.lastTouchMs = 100000 - TOUCH_PAUSE_MS;
      expect(queuePause(c)).assertEqual('');
    });

    it('waitsWithABigBacklogOnBatteryForTheChargerOrAQuietMoment', 0, () => {
      const c = queueConditions();
      c.nowMs = 1000000;
      c.backlog = BIG_BACKLOG + 1;
      c.charging = false;
      c.lastTouchMs = 990000;
      expect(queuePause(c)).assertEqual('waitsForCharger');
      expect(pauseLasts('waitsForCharger')).assertTrue();
      c.charging = true;
      expect(queuePause(c)).assertEqual('');
      c.charging = false;
      c.lastTouchMs = 1000000 - IDLE_MS;
      expect(queuePause(c)).assertEqual('');
      c.lastTouchMs = 990000;
      c.backlog = BIG_BACKLOG;
      expect(queuePause(c)).assertEqual('');
    });

    it('restsAfterEachPageLongerOnBattery', 0, () => {
      expect(queueRest(800, true)).assertEqual(800);
      expect(queueRest(800, false)).assertEqual(2400);
      expect(queueRest(5, true)).assertEqual(MIN_REST_MS);
      expect(queueRest(60000, false)).assertEqual(MAX_REST_MS);
    });
  });

  describe('HandwritingQueuePausing', () => {
    it('waitsWhileThePersonWritesAndGoesOnFiveSecondsLater', 0, () => {
      expect(queuePause(when(99000, 100000))).assertEqual('writing');
      expect(queuePause(when(95100, 100000))).assertEqual('writing');
      expect(queuePause(when(95000, 100000))).assertEqual('');
      expect(queuePause(when(-1, 100000))).assertEqual('');
    });

    it('waitsWhileRecordingInPowerSavingWhenHotAndInTheBackground', 0, () => {
      const rec = queueConditions();
      rec.recording = true;
      expect(queuePause(rec)).assertEqual('recording');
      const save = queueConditions();
      save.powerSave = true;
      expect(queuePause(save)).assertEqual('powerSave');
      const hot = queueConditions();
      hot.thermalLevel = 3;
      expect(queuePause(hot)).assertEqual('hot');
      hot.thermalLevel = 2;
      expect(queuePause(hot)).assertEqual('');
      const all = queueConditions();
      all.inBackground = true;
      all.recording = true;
      all.powerSave = true;
      expect(queuePause(all)).assertEqual('background');
      expect(pauseLasts('recording')).assertTrue();
      expect(pauseLasts('hot')).assertTrue();
      expect(pauseLasts('writing')).assertFalse();
      expect(pauseLasts('background')).assertFalse();
    });

    it('seesRecordingsUntilTheyEnd', 0, () => {
      const a = new Owner();
      const b = new Owner();
      expect(LiveRecordings.any()).assertFalse();
      LiveRecordings.started(a);
      LiveRecordings.started(b);
      LiveRecordings.ended(a);
      expect(LiveRecordings.any()).assertTrue();
      LiveRecordings.ended(b);
      LiveRecordings.ended(b);
      expect(LiveRecordings.any()).assertFalse();
    });
  });

  describe('HandwritingQueueWalk', () => {
    it('findsNotebooksInFoldersAndClosesLockedAndEncryptedOnes', 0, () => {
      const tree = new Map<string, LibraryItem[]>();
      tree.set('', [item('School', 'folder'), item('Private', 'folder', true), item('Inbox.ink', 'notebook'),
        item('Plans.ink', 'notebook'), item('Diary.ink', 'notebook', true, true), item('Shopping.md', 'note')]);
      tree.set('School', [item('School/Waves.ink', 'notebook'), item('School/Secret.ink', 'notebook', true)]);
      tree.set('Private', [item('Private/Hidden.ink', 'notebook')]);
      const found = queueNotebooks((folder: string): LibraryItem[] => tree.get(folder) ?? [], ['Plans.ink']);
      const open = found.filter((b: QueueNotebook) => !b.isClosed).map((b: QueueNotebook) => b.path).sort();
      const closed = found.filter((b: QueueNotebook) => b.isClosed).map((b: QueueNotebook) => b.path).sort();
      // The encrypted folder is not opened.
      expect(open.join(',')).assertEqual('Inbox.ink,School/Waves.ink');
      expect(closed.join(',')).assertEqual('Diary.ink,Plans.ink,School/Secret.ink');
    });
  });
}
