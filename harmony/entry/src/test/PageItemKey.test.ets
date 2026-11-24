// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { PageSummary } from 'libinkstead_ohos.so';
import { pageItemKey } from '../main/ets/editor/PageItemKey';

function page(index: number, bookmarked: boolean = false, template: string = 'blank'): PageSummary {
  const p: PageSummary = { id: 'p-b', index: index, template: template, width: 595, height: 842,
    bookmarked: bookmarked, modifiedMs: 1000, kind: 'paper', locked: false };
  return p;
}

export default function pageItemKeyTest() {
  describe('PageItemKey', () => {
    // The page before it was deleted: page B moves from 2 to 1. Its tile must be built again, or it
    // keeps saying "2" and its menu deletes the page after it (#536).
    it('aPageThatMovedIsBuiltAgain', 0, () => {
      expect(pageItemKey(page(1)) === pageItemKey(page(0))).assertFalse();
    });

    // Bookmarked from the strip's menu: the menu must offer Remove bookmark next time.
    it('aBookmarkedPageIsBuiltAgain', 0, () => {
      expect(pageItemKey(page(1, false)) === pageItemKey(page(1, true))).assertFalse();
    });

    it('aNewPaperIsBuiltAgain', 0, () => {
      expect(pageItemKey(page(1, false, 'blank')) === pageItemKey(page(1, false, 'lined'))).assertFalse();
    });

    it('theSamePageKeepsItsKey', 0, () => {
      expect(pageItemKey(page(1, true, 'lined'))).assertEqual(pageItemKey(page(1, true, 'lined')));
    });
  });
}
