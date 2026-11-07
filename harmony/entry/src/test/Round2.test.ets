// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { Rect, SourceHit, TaskItem } from 'libinkstead_ohos.so';
import { Arrival, arrivalFor, decodeArrival, encodeArrival } from '../main/ets/tasks/ArrivedRules';
import { taskLineStrokes, unionOf } from '../main/ets/tasks/TaskInk';
import { clockOf, FIND_INK, FIND_INK_AND_AUDIO, FindMatch, NotebookFindRules } from '../main/ets/search/NotebookFind';

function box(x: number): Rect {
  const r: Rect = { x: x, y: 10, width: 20, height: 8 };
  return r;
}

function task(id: string, source: string, done: boolean): TaskItem {
  const t: TaskItem = {
    id: id, path: 'Lab notes.md', source: source, line: 4, text: 'Hand in lab report', done: done,
    priority: 0, tags: [], projects: [], contexts: []
  } as TaskItem;
  return t;
}

function hit(source: string, pageId: string, boxes: Rect[]): SourceHit {
  const h: SourceHit = {
    path: 'Biology.ink', title: 'Biology', kind: 'notebook', source: source, snippet: 'cell',
    line: 0, pageId: pageId, boxes: boxes, likely: false
  } as SourceHit;
  return h;
}

export default function round2Test() {
  describe('Round2', () => {
    it('findKeepsThisNotebooksPagesInPageOrder', 0, () => {
      const pages = ['p1', 'p2', 'p3'];
      const hits = [hit('handwriting', 'p3', [box(1)]), hit('transcript', 'p1', [box(2)]), hit('handwriting', 'p1', [box(3)]),
        hit('title', 'p1', []), hit('handwriting', 'gone', [box(4)])];
      const all = NotebookFindRules.matches(hits, pages, FIND_INK_AND_AUDIO);
      expect(all.length).assertEqual(3);
      expect(all[0].pageId).assertEqual('p1');
      expect(all[2].pageId).assertEqual('p3');
      // What was said has no boxes on the page.
      expect(all[0].boxes.length).assertEqual(0);
      const ink = NotebookFindRules.matches(hits, pages, FIND_INK);
      expect(ink.length).assertEqual(2);
      expect(ink.every((m: FindMatch) => m.source !== 'transcript')).assertTrue();
    });

    it('findCountsPagesWrapsAndStartsAtThePageOpen', 0, () => {
      const pages = ['p1', 'p2', 'p3'];
      const m = NotebookFindRules.matches([hit('handwriting', 'p1', [box(1)]), hit('handwriting', 'p3', [box(2)]),
        hit('handwriting', 'p3', [box(3)])], pages, FIND_INK);
      expect(NotebookFindRules.perPage(m).get('p3')).assertEqual(2);
      expect(NotebookFindRules.perPage(m).get('p2') === undefined).assertTrue();
      expect(NotebookFindRules.startAt(m, pages, 1)).assertEqual(1);
      expect(NotebookFindRules.startAt(m, pages, 0)).assertEqual(0);
      expect(NotebookFindRules.wrap(-1, 3)).assertEqual(2);
      expect(NotebookFindRules.wrap(3, 3)).assertEqual(0);
      expect(NotebookFindRules.wrap(5, 0)).assertEqual(0);
      // The current match's box first, then the page's others.
      const boxes = NotebookFindRules.boxesOn(m, 2);
      expect(boxes.length).assertEqual(2);
      expect(boxes[0].x).assertEqual(3);
    });

    it('saidAtReadsAsAClock', 0, () => {
      expect(clockOf(0)).assertEqual('0:00');
      expect(clockOf(65400)).assertEqual('1:05');
      expect(clockOf(3725000)).assertEqual('1:02:05');
    });
  
    it('aReminderOpensItsTaskAtTheLine', 0, () => {
      const tasks = [task('t1', 'markdown', false), task('t2', 'notebook', false), task('t3', 'todotxt', true)];
      const a = arrivalFor(tasks, 't1') as Arrival;
      expect(a.path).assertEqual('Lab notes.md');
      expect(a.line).assertEqual(4);
      // A notebook checkbox not found on a page, a done task and a task that is gone open Tasks instead.
      expect(arrivalFor(tasks, 't2') === undefined).assertTrue();
      expect(arrivalFor(tasks, 't3') === undefined).assertTrue();
      expect(arrivalFor(tasks, 'gone') === undefined).assertTrue();
      const back = decodeArrival(encodeArrival(a)) as Arrival;
      expect(back.task).assertEqual('t1');
      expect(back.title).assertEqual('Hand in lab report');
      expect(back.line).assertEqual(4);
      expect(decodeArrival('') === undefined).assertTrue();
      expect(encodeArrival(undefined)).assertEqual('');
    });

    it('handwrittenTaskInkIsTheLineBesideTheBox', 0, () => {
      const box: Rect = { x: 40, y: 100, width: 16, height: 16 };
      const strokes: Rect[] = [
        { x: 62, y: 98, width: 30, height: 20 },
        { x: 120, y: 102, width: 40, height: 14 },
        { x: 62, y: 160, width: 30, height: 20 },
        { x: 10, y: 100, width: 20, height: 16 },
        { x: 900, y: 100, width: 20, height: 16 }
      ];
      const ltr = taskLineStrokes(box, strokes, false);
      expect(ltr.length).assertEqual(2);
      expect(ltr[1]).assertEqual(1);
      const rtl = taskLineStrokes(box, strokes, true);
      expect(rtl.length).assertEqual(1);
      expect(rtl[0]).assertEqual(3);
      const u = unionOf([strokes[0], strokes[1]]);
      expect(u.x).assertEqual(62);
      expect(u.width).assertEqual(98);
      expect(u.height).assertEqual(20);
    });
  });
}
