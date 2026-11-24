// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { ListMirror } from '../main/ets/editor/ListMirror';

/**
 * #439 on Android: every stroke rebuilt the editor around the page. On HarmonyOS each stroke copied the pages, the
 * deleted pages and the headings into the editor's state as new lists, so the Pages panel was built again per stroke.
 */
export default function listMirrorTest() {
  describe('ListMirror', () => {
    it('theSameListIsNotCopiedAgain', 0, () => {
      const m = new ListMirror<string>();
      const pages = ['p1', 'p2'];
      expect(m.changed(pages)).assertTrue();
      // A stroke: the controller hands over the same pages.
      expect(m.changed(pages)).assertFalse();
      expect(m.changed(pages)).assertFalse();
    });

    it('aNewListIsCopied', 0, () => {
      const m = new ListMirror<string>();
      m.changed(['p1']);
      // The controller read the pages again (a page added, moved or bookmarked).
      expect(m.changed(['p1'])).assertTrue();
      expect(m.changed([])).assertTrue();
    });
  });
}
