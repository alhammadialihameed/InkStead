// SPDX-License-Identifier: GPL-3.0-or-later

import { ConfigurationConstant } from '@kit.AbilityKit';
import { describe, expect, it } from '@ohos/hypium';
import { DEFAULT_EYE_COMFORT, stubTint, tintHex } from '../main/ets/common/DisplaySettings';
import { EINK_COLOR_MODE } from '../main/ets/design/Theme';
import { sheetColors, sheetColorsOf, SheetColors, underTint } from '../main/ets/design/SheetStyle';
import { dark, eink, light, themeColors, themeIds } from '../main/ets/design/Tokens';

const LIGHT: number = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
const DARK: number = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;

function linear(hex: string, at: number): number {
  const v = parseInt(hex.substring(at, at + 2), 16) / 255;
  return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
}

function luminance(hex: string): number {
  return 0.2126 * linear(hex, 1) + 0.7152 * linear(hex, 3) + 0.0722 * linear(hex, 5);
}

function contrast(a: string, b: string): number {
  const x = luminance(a);
  const y = luminance(b);
  return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05);
}

export default function sheetStyleTest() {
  describe('SheetStyle', () => {
    it('noTintKeepsTheColor', 0, () => {
      expect(underTint('#1B2223', '#00000000')).assertEqual('#1B2223');
      expect(underTint('#1B2223', '')).assertEqual('#1B2223');
    });

    it('theTintBlendsLikeTheOverlayOnThePage', 0, () => {
      // The strongest tint (alpha 0.4 of 1, 0.58, 0.16) over white.
      const strongest = tintHex(stubTint({
        on: true, strength: 1, scheduled: false, fromMinute: 0, toMinute: 0
      }, 0));
      expect(strongest).assertEqual('#66ff9429');
      expect(underTint('#FFFFFF', strongest)).assertEqual('#FFD4A9');
    });

    it('sheetsUseTheRaisedSurfaceAndTheTokenScrim', 0, () => {
      expect(sheetColors(LIGHT, '#00000000').container).assertEqual(light.surfaceRaised);
      expect(sheetColors(DARK, '#00000000').container).assertEqual(dark.surfaceRaised);
      expect(sheetColors(DARK, '#00000000').scrim).assertEqual(dark.scrim);
      expect(sheetColors(EINK_COLOR_MODE, '#00000000').scrim).assertEqual(eink.scrim);
    });

    it('everySheetHasItsEdge', 0, () => {
      // The Sheet element (group 2): a 1 vp edge in sheet-edge (outline) in every theme, e-ink too.
      const s: SheetColors = sheetColors(EINK_COLOR_MODE, '#00000000');
      expect(s.border).assertEqual(eink.outline);
      expect(sheetColors(LIGHT, '#00000000').border).assertEqual(light.outline);
      expect(sheetColors(DARK, '#00000000').border).assertEqual(dark.outline);
    });

    it('sheetTextMeetsAaInEveryThemeWithAndWithoutTheDefaultTint', 0, () => {
      const tints = ['#00000000', tintHex(stubTint({
        on: true, strength: DEFAULT_EYE_COMFORT.strength, scheduled: false, fromMinute: 0, toMinute: 0
      }, 0))];
      themeIds.forEach((id) => {
        const c = themeColors(id);
        tints.forEach((tint: string) => {
          const s = sheetColorsOf(c, id === 'eink', tint);
          [s.content, s.muted, c.accent, c.danger].forEach((text: string) => {
            const ratio = contrast(underTint(text, tint), s.container);
            if (ratio < 4.5) {
              console.error(`${id} ${text} on ${s.container} is ${ratio.toFixed(2)}:1`);
            }
            expect(ratio >= 4.5).assertTrue();
          });
        });
      });
    });
  });
}
