// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { Breakpoints } from '../main/ets/common/Breakpoints';
import {
  closeSide, keepSide, NoteSide, openSide, sheetGone, sheetOver, SIDE_CARDS, SIDE_INFO, SIDE_LISTEN, SIDE_VIEWS,
  toggleSide
} from '../main/ets/markdown/NoteSide';
import { paneBreakpoint } from '../main/ets/workspace/WorkspaceModel';

/** As MarkdownEditor.usesSidePanel: the place beside the text only at lg, by the pane's breakpoint. */
function wide(pane: string, window: string): boolean {
  return Breakpoints.effective(pane, window) === Breakpoints.LG;
}

export default function noteSideTest() {
  // AUD-23 and AUD-26 in a Markdown note: Note info, Note views and Listen share the place beside the text.
  describe('NoteSide', () => {
    it('opensViewsBesideTheTextAndClosesInfo', 0, () => {
      let s = toggleSide(new NoteSide(), SIDE_INFO, true);
      expect(s.panel).assertEqual(SIDE_INFO);
      s = toggleSide(s, SIDE_VIEWS, true);
      expect(s.panel).assertEqual(SIDE_VIEWS);
      expect(s.sheet).assertEqual('');
      s = toggleSide(s, SIDE_INFO, true);
      expect(s.panel).assertEqual(SIDE_INFO);
      // The button again closes it.
      s = toggleSide(s, SIDE_INFO, true);
      expect(s.panel).assertEqual('');
    });

    it('opensASheetWhenNarrow', 0, () => {
      const s = toggleSide(new NoteSide(), SIDE_VIEWS, false);
      expect(s.sheet).assertEqual(SIDE_VIEWS);
      expect(s.panel).assertEqual('');
      expect(sheetGone(s, SIDE_VIEWS, false).sheet).assertEqual('');
      // A sheet that goes because the pane grew is not closed: keepSide moved it beside the text.
      const grown = keepSide(s, true);
      expect(grown.panel).assertEqual(SIDE_VIEWS);
      expect(sheetGone(grown, SIDE_VIEWS, true).panel).assertEqual(SIDE_VIEWS);
    });

    it('keepsWhatWasOpenAcrossTheBound', 0, () => {
      const narrow = keepSide(toggleSide(new NoteSide(), SIDE_VIEWS, true), false);
      expect(narrow.sheet).assertEqual(SIDE_VIEWS);
      expect(narrow.panel).assertEqual('');
      const back = keepSide(narrow, true);
      expect(back.panel).assertEqual(SIDE_VIEWS);
      expect(back.sheet).assertEqual('');
      // Nothing open: nothing moves.
      expect(keepSide(new NoteSide(), false).sheet).assertEqual('');
    });

    it('listensBesideTheTextOrInASheet', 0, () => {
      // More › Listen replaces Note info beside the text, and opening it again keeps it open.
      let s = openSide(toggleSide(new NoteSide(), SIDE_INFO, true), SIDE_LISTEN, true);
      expect(s.panel).assertEqual(SIDE_LISTEN);
      expect(openSide(s, SIDE_LISTEN, true).panel).assertEqual(SIDE_LISTEN);
      s = closeSide(s, SIDE_LISTEN);
      expect(s.panel).assertEqual('');
      expect(openSide(new NoteSide(), SIDE_LISTEN, false).sheet).assertEqual(SIDE_LISTEN);
    });

    it('readsAViewInASheetOverTheViews', 0, () => {
      const views = toggleSide(new NoteSide(), SIDE_VIEWS, true);
      const over = sheetOver(views, SIDE_LISTEN);
      expect(over.panel).assertEqual(SIDE_VIEWS);
      expect(over.sheet).assertEqual(SIDE_LISTEN);
      // A move to another wide pane leaves both; narrowing keeps the sheet that is up.
      expect(keepSide(over, true).sheet).assertEqual(SIDE_LISTEN);
      expect(keepSide(over, true).panel).assertEqual(SIDE_VIEWS);
      const narrow = keepSide(over, false);
      expect(narrow.panel).assertEqual('');
      expect(narrow.sheet).assertEqual(SIDE_LISTEN);
      // On a phone the views sheet makes way for Listen's.
      expect(sheetOver(toggleSide(new NoteSide(), SIDE_VIEWS, false), SIDE_LISTEN).sheet).assertEqual(SIDE_LISTEN);
    });

    // LRN-16: Make cards from this note takes the same place.
    it('makesCardsInThePlaceBesideTheText', 0, () => {
      const listening = openSide(new NoteSide(), SIDE_LISTEN, true);
      const cards = openSide(listening, SIDE_CARDS, true);
      expect(cards.panel).assertEqual(SIDE_CARDS);
      expect(toggleSide(cards, SIDE_INFO, true).panel).assertEqual(SIDE_INFO);
      const phone = openSide(new NoteSide(), SIDE_CARDS, false);
      expect(phone.sheet).assertEqual(SIDE_CARDS);
      expect(keepSide(phone, true).panel).assertEqual(SIDE_CARDS);
      expect(closeSide(cards, SIDE_CARDS).panel).assertEqual('');
    });

    it('followsThePaneAt840And1280', 0, () => {
      // Alone in a large window: beside the text.
      expect(wide(paneBreakpoint('single', 1280, 0.5, 12), Breakpoints.LG)).assertTrue();
      // A split 840 window (two sm panes) and a split 1280 one (two md panes): sheets.
      expect(wide(paneBreakpoint('leading', 840, 0.5, 12), Breakpoints.LG)).assertFalse();
      expect(wide(paneBreakpoint('trailing', 1280, 0.5, 12), Breakpoints.LG)).assertFalse();
      // The wide side of a 70 % split keeps the panel; the floating window never has one.
      expect(wide(paneBreakpoint('leading', 1280, 0.7, 12), Breakpoints.LG)).assertTrue();
      expect(wide(paneBreakpoint('pip', 1280, 0.5, 12), Breakpoints.LG)).assertFalse();
      const s = openSide(new NoteSide(), SIDE_LISTEN, wide(paneBreakpoint('leading', 840, 0.5, 12), Breakpoints.LG));
      expect(s.sheet).assertEqual(SIDE_LISTEN);
    });
  });
}
