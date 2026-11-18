// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { InkDesign } from 'inkdesign';

export default function inkDesignTest() {
  describe('InkDesign', () => {
    it('theAppReachesTheLibrary', 0, () => {
      // #240: the design system's code library is its own HAR module the app depends on.
      expect(InkDesign.ELEMENTS_DIR).assertEqual('design/elements');
    });
  });
}
