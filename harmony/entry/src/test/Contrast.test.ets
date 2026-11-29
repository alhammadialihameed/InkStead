// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { InkTheme } from 'inkdesign';
import { EINK_COLOR_MODE, isDarkMode, PAPER_COLOR_MODE, withContrast } from '../main/ets/design/Theme';

export default function contrastTest() {
  describe('Contrast', () => {
    it('increaseContrastDrawsTheHighContrastThemes', 0, () => {
      expect(withContrast(InkTheme.LIGHT, true)).assertEqual(InkTheme.HC_LIGHT);
      expect(withContrast(InkTheme.DARK, true)).assertEqual(InkTheme.HC_DARK);
      // Paper turns into high-contrast light; e-ink stays as it is.
      expect(withContrast(PAPER_COLOR_MODE, true)).assertEqual(InkTheme.HC_LIGHT);
      expect(withContrast(EINK_COLOR_MODE, true)).assertEqual(EINK_COLOR_MODE);
      // Off (and System) keep the theme's own colors.
      expect(withContrast(InkTheme.DARK, false)).assertEqual(InkTheme.DARK);
      expect(withContrast(PAPER_COLOR_MODE, false)).assertEqual(PAPER_COLOR_MODE);
    });

    it('highContrastDarkIsStillDark', 0, () => {
      // Pages in the dark theme (PAG-23) stay dark with Increase contrast on.
      expect(isDarkMode(InkTheme.HC_DARK)).assertTrue();
      expect(isDarkMode(InkTheme.DARK)).assertTrue();
      expect(isDarkMode(InkTheme.HC_LIGHT)).assertFalse();
      expect(isDarkMode(PAPER_COLOR_MODE)).assertFalse();
    });
  });
}
