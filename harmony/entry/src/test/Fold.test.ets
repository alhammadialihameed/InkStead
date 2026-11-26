// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { FoldRect, InkFold } from 'inkdesign';
import { FoldState } from '../main/ets/common/Folds';

/** Folds: what is on a crease, and where a floating bar goes to be clear of it (InkFold, Folds). */
export default function foldTest() {
  // A half-folded screen in vp: a crease that is a line at x = 519 in a 1038 vp window, and one 38 vp wide.
  const line: FoldRect = { left: 519, top: 0, right: 519, bottom: 1076 };
  const wide: FoldRect = { left: 500, top: 0, right: 538, bottom: 1076 };

  describe('Fold', () => {
    it('aBarReachingOverALineIsOnTheFold', 0, () => {
      expect(InkFold.crosses({ left: 400, top: 50, right: 650, bottom: 100 }, line)).assertTrue();
      expect(InkFold.crosses({ left: 269, top: 50, right: 519, bottom: 100 }, line)).assertFalse(); // touching it
      expect(InkFold.crosses({ left: 550, top: 50, right: 750, bottom: 100 }, line)).assertFalse();
      expect(InkFold.across({ left: 0, top: 0, right: 250, bottom: 50 }, [line, wide])).assertUndefined();
      expect(InkFold.across({ left: 495, top: 0, right: 505, bottom: 50 }, [line, wide])).assertDeepEquals(wide);
    });

    it('aFloatingBarMovesTheShortWayToASideItFits', 0, () => {
      // 250 wide at 400: 131 back to end at the line, or 119 on to start at it; the shorter way wins.
      expect(InkFold.shiftClear(400, 250, line, 0, 1038)).assertEqual(119);
      // A bar mostly in the end half goes to the end.
      expect(InkFold.shiftClear(450, 250, line, 0, 1038)).assertEqual(69);
      // Clear of a wide crease too: 150 back to its start edge or 138 on past its end edge.
      expect(InkFold.shiftClear(400, 250, wide, 0, 1038)).assertEqual(138);
    });

    it('aBarThatFitsOnOneSideOnlyGoesThere', 0, () => {
      // The window ends at 650: 19 on would leave it, so it goes 181 back to the start side.
      expect(InkFold.shiftClear(500, 200, line, 0, 650)).assertEqual(-181);
    });

    it('aBarWiderThanEitherHalfStays', 0, () => {
      expect(InkFold.shiftClear(250, 600, line, 0, 1038)).assertEqual(0);
    });

    it('theWindowKnowsItsFoldsInVp', 0, () => {
      // A crease 0 px wide at x = 1557 px of a window that starts 3 px in, at density 3.
      const state = FoldState.fromCreases([{ left: 1560, top: 0, width: 0, height: 3228 }], 3, 0, 3114, 3);
      expect(state.windowWidth).assertEqual(1038);
      expect(state.folds[0].left).assertEqual(519);
      expect(state.splits({ left: 0, top: 0, right: 1038, bottom: 56 })).assertTrue();
      expect(state.splits({ left: 0, top: 0, right: 400, bottom: 56 })).assertFalse();
      expect(state.shift({ left: 400, top: 900, right: 650, bottom: 960 })).assertEqual(119);
      const back = FoldState.parse(JSON.stringify(state));
      expect(back.folds.length).assertEqual(1);
      expect(FoldState.parse('').folds.length).assertEqual(0);
      expect(new FoldState().shift({ left: 400, top: 0, right: 650, bottom: 50 })).assertEqual(0);
    });
  });
}
