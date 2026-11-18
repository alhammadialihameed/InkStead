// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { InkButtonVariant, InkDesign, InkSubmit } from 'inkdesign';

export default function inkDesignTest() {
  describe('InkDesign', () => {
    it('theAppReachesTheLibrary', 0, () => {
      // #240: the design system's code library is its own HAR module the app depends on.
      expect(InkDesign.ELEMENTS_DIR).assertEqual('design/elements');
    });

    it('exportsTheProvisionalControls', 0, () => {
      // #185: thin wrappers pending #308, reached from the app through the library.
      const variants: number[] = [InkButtonVariant.Primary, InkButtonVariant.Secondary, InkButtonVariant.Quiet];
      expect(new Set<number>(variants).size).assertEqual(3);
      const submits: number[] = [InkSubmit.Next, InkSubmit.Done];
      expect(new Set<number>(submits).size).assertEqual(2);
    });
  });
}
