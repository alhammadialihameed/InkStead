// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { TIP_IDS, TipId } from '../main/ets/common/Onboarding';
import { hasOpenSum } from '../main/ets/common/TextUtil';

// The live math Off tip (live-math-answer "Off tip", owner 27 Nov 2026): the first written sum ending in "=" while
// live math is off offers to turn it on, once per device, as one of the tips.
export default function liveMathTipTest() {
  describe('LiveMathTip', () => {
    it('seesASumWaitingForItsAnswer', 0, () => {
      expect(hasOpenSum('12 × 4 =')).assertTrue();
      expect(hasOpenSum('Lab notes\nx = 3 + 4 = ')).assertTrue();
      expect(hasOpenSum('3+4＝')).assertTrue();
    });

    it('leavesOtherLinesAlone', 0, () => {
      expect(hasOpenSum('Lab notes')).assertFalse();
      expect(hasOpenSum('a = b')).assertFalse();
      expect(hasOpenSum('12 × 4 = 48')).assertFalse();
      expect(hasOpenSum('speed =')).assertFalse();
    });

    it('isOneOfTheTips', 0, () => {
      expect(TIP_IDS.indexOf('liveMathOff' as TipId) >= 0).assertTrue();
    });
  });
}
