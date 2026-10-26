// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { contrastOf, inkDisplayColor, PagePaint, pagePaint, rgbaToHex } from '../main/ets/editor/DarkPages';
import { dark, light } from '../main/ets/design/Tokens';

const TINTED_PAGE = '#25292A';

export default function darkPagesTest() {
  describe('DarkPages', () => {
    it('tintsOnlyInDarkThemeWhenChosen', 0, () => {
      expect(pagePaint(dark, true, true).tinted).assertTrue();
      expect(pagePaint(dark, true, false).tinted).assertFalse();
      expect(pagePaint(light, false, true).tinted).assertFalse();
    });

    it('flipsNeutralInk', 0, () => {
      const paint: PagePaint = pagePaint(dark, true, true);
      const black = rgbaToHex(inkDisplayColor('#1A1A1AFF', 1, 'ballpoint', paint, dark));
      expect(contrastOf(black, TINTED_PAGE) >= 7).assertTrue();
    });

    it('liftsColoredInkToFiveToOne', 0, () => {
      const paint: PagePaint = pagePaint(dark, true, true);
      const colors: string[] = ['#1F4FBFFF', '#C62828FF', '#2E7D32FF', '#6A1B9AFF'];
      for (const c of colors) {
        const shown = rgbaToHex(inkDisplayColor(c, 1, 'fountain', paint, dark));
        expect(contrastOf(shown, TINTED_PAGE) >= 4.95).assertTrue();
      }
    });

    it('keepsWhiteInkLightAndPaperUnchanged', 0, () => {
      const tinted: PagePaint = pagePaint(dark, true, true);
      expect(rgbaToHex(inkDisplayColor('#FFFFFFFF', 1, 'ballpoint', tinted, dark))).assertEqual('#F4F6F6');
      const paper: PagePaint = pagePaint(dark, true, false);
      expect(inkDisplayColor('#1A1A1AFF', 1, 'ballpoint', paper, dark).indexOf('26,26,26') >= 0).assertTrue();
    });
  });
}
