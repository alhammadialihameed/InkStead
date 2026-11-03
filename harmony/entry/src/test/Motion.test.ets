// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { motionDuration, motionOff } from '../main/ets/design/Motion';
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
    });

    it('eInkModeAndAnimationScaleOffStopEveryAnimation', 0, () => {
      expect(motionOff(false, 1)).assertFalse();
      expect(motionOff(false, 0.5)).assertFalse();
      expect(motionOff(false, 0)).assertTrue();
      expect(motionOff(true, 1)).assertTrue();
      expect(motionDuration(Motion.popover, false)).assertEqual(200);
      expect(motionDuration(Motion.popover, true)).assertEqual(0);
    });
  });
}
