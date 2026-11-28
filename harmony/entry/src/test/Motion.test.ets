// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  centreRect, InkOpen, InkPen, InkRect, lerpRect, motionDuration, motionOff, motionStill, shelfReordered, shelfSnapOffset
} from '../main/ets/design/Motion';
import { Motion } from '../main/ets/design/Tokens';

export default function motionTest() {
  describe('Motion', () => {
    it('namedAnimationsUseTheSpecsTokens', 0, () => {
      expect(Motion.crossfade.duration).assertEqual(Motion.short);
      expect(Motion.popover.duration).assertEqual(Motion.medium);
      expect(Motion.popover.exit.x2).assertEqual(Motion.easeIn.x2);
      expect(Motion.toast.exit.x1).assertEqual(Motion.easeIn.x1);
      expect(Motion.pageTurn.duration).assertEqual(Motion.long);
      expect(Motion.openNotebook.duration).assertEqual(Motion.extraLong);
      expect(Motion.openNotebook.curve.x1).assertEqual(Motion.easeEmphasized.x1);
      expect(Motion.sheet.spring?.response).assertEqual(Motion.springSmooth.response);
      expect(Motion.select.spring?.dampingFraction).assertEqual(Motion.springSnappy.dampingFraction);
      expect(Motion.crossfade.spring === undefined).assertTrue();
      expect(Motion.scaleEnter).assertEqual(0.94);
      expect(Motion.toastHold).assertEqual(4000);
      expect(Motion.recentShelf.spring?.response).assertEqual(Motion.springSmooth.response);
    });

    it('theRecentShelfSettlesOnTheNearestCard', 0, () => {
      // Cards 236 wide with 16 between them: a step of 252.
      expect(shelfSnapOffset(0, 252, 1000)).assertEqual(0);
      expect(shelfSnapOffset(100, 252, 1000)).assertEqual(0);
      expect(shelfSnapOffset(140, 252, 1000)).assertEqual(252);
      expect(shelfSnapOffset(900, 252, 800)).assertEqual(800);
      expect(shelfSnapOffset(-20, 252, 800)).assertEqual(0);
      expect(shelfSnapOffset(77, 0, 800)).assertEqual(77);
    });

    it('onlyAReorderedShelfSlides', 0, () => {
      expect(shelfReordered(['a', 'b', 'c'], ['b', 'a', 'c'])).assertTrue();
      expect(shelfReordered(['a', 'b'], ['a', 'b'])).assertFalse();
      expect(shelfReordered(['a', 'b'], ['c', 'a'])).assertFalse();
      expect(shelfReordered([], ['a'])).assertFalse();
    });

    it('eInkModeAndAnimationScaleOffStopEveryAnimation', 0, () => {
      expect(motionOff(false, 1)).assertFalse();
      expect(motionOff(false, 0.5)).assertFalse();
      expect(motionOff(false, 0)).assertTrue();
      expect(motionOff(true, 1)).assertTrue();
      expect(motionDuration(Motion.popover, false)).assertEqual(200);
      expect(motionDuration(Motion.popover, true)).assertEqual(0);
    });

    it('reduceMotionOffOverridesTheSystem', 0, () => {
      // System: follows the system's animator scale.
      expect(motionStill(false, 1, false, false)).assertFalse();
      expect(motionStill(false, 0, false, false)).assertTrue();
      // Off (a11y.reduceMotionOff): moves even with the system's animations off.
      expect(motionStill(false, 0, false, true)).assertFalse();
      // On: still, whatever the system.
      expect(motionStill(false, 1, true, false)).assertTrue();
      // E-ink: always still.
      expect(motionStill(true, 1, false, true)).assertTrue();
    });

    it('theOpenNotebookGrowsFromItsTile', 0, () => {
      const tile = new InkRect(100, 200, 160, 213);
      const full = new InkRect(0, 0, 1280, 800);
      const start = lerpRect(tile, full, 0);
      const end = lerpRect(tile, full, 1);
      expect(start.x).assertEqual(100);
      expect(start.height).assertEqual(213);
      expect(end.width).assertEqual(1280);
      expect(end.y).assertEqual(0);
      expect(lerpRect(tile, full, 0.5).x).assertEqual(50);
      // Without a tile on screen the page grows from the middle, at scale-enter.
      const centre = centreRect(full);
      expect(Math.round(centre.width)).assertEqual(Math.round(1280 * Motion.scaleEnter));
      expect(Math.round(centre.x * 2 + centre.width)).assertEqual(1280);
      expect(InkOpen.sourceOf('nothing/here.ink') === undefined).assertTrue();
    });

    it('toastsWaitWhileThePenIsDown', 0, async () => {
      let shown = false;
      InkPen.setDown(true);
      InkPen.whenLifted(() => {
        shown = true;
      });
      expect(shown).assertFalse();
      InkPen.setDown(false);
      await new Promise<void>((resolve: () => void) => setTimeout(resolve, 120));
      expect(shown).assertTrue();
    });
  });
}
