// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { Breakpoints } from '../main/ets/common/Breakpoints';
import { keepSide, NoteSide, sheetGone, SIDE_INFO, SIDE_VIEWS, toggleSide } from '../main/ets/markdown/NoteSide';
import { paneBreakpoint } from '../main/ets/workspace/WorkspaceModel';

/** As MarkdownEditor.usesSidePanel: the place beside the text only at lg, by the pane's breakpoint. */
function wide(pane: string, window: string): boolean {
  return Breakpoints.effective(pane, window) === Breakpoints.LG;
}

export default function noteSideTest() {
  // AUD-23 in a Markdown note: Note info and Note views share the place beside the text; sheets when narrow.
  describe('NoteSide', () => {
    it('opensViewsBesideTheTextAndClosesInfo', 0, () => {
      let s = toggleSide(new NoteSide(), SIDE_INFO, true);
      expect(s.infoOpen).assertTrue();
      s = toggleSide(s, SIDE_VIEWS, true);
      expect(s.viewsOpen).assertTrue();
      expect(s.infoOpen).assertFalse();
      expect(s.viewsSheet || s.infoSheet).assertFalse();
      // Info again: views go.
      s = toggleSide(s, SIDE_INFO, true);
      expect(s.infoOpen).assertTrue();
      expect(s.viewsOpen).assertFalse();
      // The button again closes it.
      s = toggleSide(s, SIDE_INFO, true);
      expect(s.infoOpen || s.viewsOpen).assertFalse();
    });

    it('opensASheetWhenNarrow', 0, () => {
      const s = toggleSide(new NoteSide(), SIDE_VIEWS, false);
      expect(s.viewsSheet).assertTrue();
      expect(s.viewsOpen).assertFalse();
      expect(sheetGone(s, SIDE_VIEWS, false).viewsSheet).assertFalse();
      // A sheet that goes because the pane grew is not closed: keepSide moved it beside the text.
      const grown = keepSide(s, true);
      expect(grown.viewsOpen).assertTrue();
      expect(sheetGone(grown, SIDE_VIEWS, true).viewsOpen).assertTrue();
    });

    it('keepsWhatWasOpenAcrossTheBound', 0, () => {
      const beside = toggleSide(new NoteSide(), SIDE_VIEWS, true);
      const narrow = keepSide(beside, false);
      expect(narrow.viewsSheet).assertTrue();
      expect(narrow.viewsOpen).assertFalse();
      const back = keepSide(narrow, true);
      expect(back.viewsOpen).assertTrue();
      expect(back.viewsSheet).assertFalse();
      const info = keepSide(keepSide(toggleSide(new NoteSide(), SIDE_INFO, true), false), true);
      expect(info.infoOpen).assertTrue();
      expect(info.viewsOpen).assertFalse();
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
      const s = toggleSide(new NoteSide(), SIDE_VIEWS, wide(paneBreakpoint('leading', 840, 0.5, 12), Breakpoints.LG));
      expect(s.viewsSheet).assertTrue();
    });
  });
}
