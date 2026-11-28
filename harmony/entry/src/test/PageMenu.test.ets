// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  canAddPage,
  canChangePage,
  canDeletePage,
  HoldTap,
  menuSheetShown,
  PageMenuActions,
  PageMenuEntry,
  pageMenuEntries,
  PageMenuState,
  runPageMenu
} from '../main/ets/editor/PageMenuItems';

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

    it('theFirstAndLastPageShowTheOtherMoveDimmedAndABookmarkComesOff', 0, () => {
      // #536 review: Move earlier and Move later stay in place, dimmed where the page can't move that way.
      const first = pageMenuEntries(state(0, 2));
      expect(keys(first)).assertEqual('duplicate,paper,earlier,later,bookmark,delete');
      expect(first.find((x: PageMenuEntry) => x.key === 'earlier')?.enabled).assertFalse();
      expect(first.find((x: PageMenuEntry) => x.key === 'later')?.enabled).assertTrue();
      const last = state(1, 2);
      last.bookmarked = true;
      const l = pageMenuEntries(last);
      expect(keys(l)).assertEqual('duplicate,paper,earlier,later,unbookmark,delete');
      expect(l.find((x: PageMenuEntry) => x.key === 'earlier')?.enabled).assertTrue();
      expect(l.find((x: PageMenuEntry) => x.key === 'later')?.enabled).assertFalse();
      const only = pageMenuEntries(state(0, 1));
      expect(only.filter((x: PageMenuEntry) => !x.enabled).map((x: PageMenuEntry) => x.key).join(',')).assertEqual('earlier,later,delete');
    });

    it('readModeAndALockDimChangePaperAndDeleteNotDuplicate', 0, () => {
      // Ali's iPad beta notes (2026-11-27): the note's menus dim what read mode or a locked page won't allow.
      expect(canAddPage(true)).assertFalse();
      expect(canAddPage(false)).assertTrue();
      expect(canChangePage(false, true)).assertFalse();
      expect(canChangePage(true, false)).assertFalse();
      expect(canChangePage(false, false)).assertTrue();
      expect(canDeletePage(1, false, false)).assertFalse();
      expect(canDeletePage(3, false, false)).assertTrue();
      expect(canDeletePage(3, true, false)).assertFalse();
      const reading = state(1, 3);
      reading.readMode = true;
      const r = pageMenuEntries(reading);
      expect(r.find((x: PageMenuEntry) => x.key === 'paper')?.enabled).assertFalse();
      expect(r.find((x: PageMenuEntry) => x.key === 'delete')?.enabled).assertFalse();
      expect(r.find((x: PageMenuEntry) => x.key === 'duplicate')?.enabled).assertTrue();
      // The lock belongs to the open page: a held other page keeps its rows.
      const locked = state(1, 3);
      locked.canvasTools = true;
      locked.pageLocked = true;
      expect(pageMenuEntries(locked).find((x: PageMenuEntry) => x.key === 'paper')?.enabled).assertFalse();
      locked.currentIndex = 0;
      expect(pageMenuEntries(locked).find((x: PageMenuEntry) => x.key === 'paper')?.enabled).assertTrue();
      expect(pageMenuEntries(locked).find((x: PageMenuEntry) => x.key === 'delete')?.enabled).assertTrue();
    });

    it('onlyLockAndLiveMathRowsAreReadOutAsCheckedOrNot', 0, () => {
      const s = state(1, 3);
      s.canvasTools = true;
      s.hasLiveMath = true;
      const checkable = pageMenuEntries(s).filter((x: PageMenuEntry) => x.checkable).map((x: PageMenuEntry) => x.key);
      expect(checkable.join(',')).assertEqual('lock,liveMath:off,liveMath:page,liveMath:notebook');
    });

    it('aHoldIsNotAlsoATap', 0, () => {
      // #536 review: on a phone, letting go after a hold also opened the page under the sheet.
      const h = new HoldTap();
      h.down();
      expect(h.tap()).assertTrue();
      h.down();
      h.hold();
      expect(h.tap()).assertFalse();
      // The next touch is a tap again, also when no tap came after the hold.
      h.down();
      h.hold();
      h.down();
      expect(h.tap()).assertTrue();
      // A screen reader's activation comes without a touch: it opens the page.
      h.hold();
      h.reset();
      expect(h.tap()).assertTrue();
    });

    it('theSheetClosesWhenTheWindowGrowsToATablet', 0, () => {
      expect(menuSheetShown(true, true)).assertTrue();
      expect(menuSheetShown(true, false)).assertFalse();
      expect(menuSheetShown(false, true)).assertFalse();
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
