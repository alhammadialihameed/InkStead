// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { KeptFont } from 'libinkstead_ohos.so';
import { CatalogFonts } from '../main/ets/canvas/CatalogFonts';
import { fontFamilyFor } from '../main/ets/canvas/CanvasRenderer';

/**
 * More fonts on HarmonyOS (docs/spec/tools/fonts.md): a kept family registers from its regular file, and
 * text that names an unregistered id falls back (T3).
 */
export default function catalogFontsTest() {
  describe('CatalogFonts', () => {
    it('aKeptFamilyRegistersFromItsRegularFile', 0, () => {
      const family: KeptFont = {
        id: 'test-garamond', name: 'Test Garamond', size: 3, used: true, notes: 1,
        files: [{ style: 'bold', path: '/b.ttf' }, { style: 'regular', path: '/r.ttf' }]
      };
      expect(CatalogFonts.fileOf(family)).assertEqual('/r.ttf');
      CatalogFonts.reset();
      expect(CatalogFonts.isRegistered('test-garamond')).assertFalse();
      expect(fontFamilyFor('test-garamond', 'sans-serif')).assertEqual('sans-serif');
      expect(fontFamilyFor('caveat', 'sans-serif')).assertEqual('Caveat');
    });
  });
}
