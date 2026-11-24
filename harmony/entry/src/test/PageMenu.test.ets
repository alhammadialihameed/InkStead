// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { PageMenuActions, PageMenuEntry, pageMenuEntries, PageMenuState, runPageMenu } from '../main/ets/editor/PageMenuItems';

function state(index: number, count: number): PageMenuState {
  const s = new PageMenuState();
  s.index = index;
  s.pageCount = count;
  s.currentIndex = index;
  return s;
}

function keys(entries: PageMenuEntry[]): string {
  return entries.map((e: PageMenuEntry) => e.key).join(',');
}

/**
 * The page menu on HarmonyOS (note-menu T2, T7): holding a page in the Pages panel, the strip or the overview offers
 * the same rows, Delete page last. Before, only the panel had it; the strip and the overview opened the page.
 */
export default function pageMenuTest() {
  describe('PageMenu', () => {
    it('theRowsInOrderDeleteLast', 0, () => {
      const s = state(1, 3);
      s.canvasTools = true;
      s.hasLiveMath = true;
      s.liveMathMode = 'page';
      const e = pageMenuEntries(s);
      expect(keys(e)).assertEqual('duplicate,paper,earlier,later,bookmark,lock,linkedFrom,read,tapeShow,tapeHide,' +
        'liveMath:off,liveMath:page,liveMath:notebook,delete');
      expect(e[e.length - 1].danger).assertTrue();
      expect(e.filter((x: PageMenuEntry) => x.group === 'liveMath').length).assertEqual(3);
      expect(e.find((x: PageMenuEntry) => x.key === 'liveMath:page')?.selected).assertTrue();
      expect(e.find((x: PageMenuEntry) => x.key === 'liveMath:off')?.selected).assertFalse();
    });

    it('theFirstAndLastPageMoveOneWayAndABookmarkComesOff', 0, () => {
      expect(keys(pageMenuEntries(state(0, 2)))).assertEqual('duplicate,paper,later,bookmark,delete');
      const last = state(1, 2);
      last.bookmarked = true;
      expect(keys(pageMenuEntries(last))).assertEqual('duplicate,paper,earlier,unbookmark,delete');
    });

    it('lockAndLiveMathAreCheckedOnlyForTheOpenPage', 0, () => {
      const s = state(2, 4);
      s.canvasTools = true;
      s.hasLiveMath = true;
      s.pageLocked = true;
      s.liveMathMode = 'notebook';
      expect(pageMenuEntries(s).find((x: PageMenuEntry) => x.key === 'lock')?.selected).assertTrue();
      s.currentIndex = 0;
      const other = pageMenuEntries(s);
      expect(other.find((x: PageMenuEntry) => x.key === 'lock')?.selected).assertFalse();
      expect(other.find((x: PageMenuEntry) => x.key === 'liveMath:notebook')?.selected).assertFalse();
    });

    it('eachRowDoesWhatItSays', 0, () => {
      const done: string[] = [];
      const a = new PageMenuActions();
      a.duplicate = (id: string) => done.push(`duplicate ${id}`);
      a.changePaper = (id: string) => done.push(`paper ${id}`);
      a.move = (from: number, to: number) => done.push(`move ${from} ${to}`);
      a.bookmark = (id: string, on: boolean) => done.push(`bookmark ${id} ${on}`);
      a.setting = (i: number, what: string) => done.push(`setting ${i} ${what}`);
      a.remove = (id: string) => done.push(`delete ${id}`);
      for (const k of ['duplicate', 'paper', 'earlier', 'later', 'bookmark', 'unbookmark', 'lock', 'read',
        'liveMath:page', 'delete']) {
        runPageMenu(k, 'p2', 2, a);
      }
      expect(done.join('|')).assertEqual('duplicate p2|paper p2|move 2 1|move 2 3|bookmark p2 true|bookmark p2 false|' +
        'setting 2 lock|setting 2 read|setting 2 liveMath:page|delete p2');
    });
  });
}
