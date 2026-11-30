// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { BOOK_TEXT_SIZES, DocumentPrefs } from '../main/ets/document/DocumentPrefs';

export default function documentPrefsTest() {
  describe('DocumentPrefs', () => {
    it('aNewBookStartsAtOneOfTheFourSizes', 0, () => {
      expect(BOOK_TEXT_SIZES.join(' ')).assertEqual('90 100 115 130');
      expect(DocumentPrefs.bookTextOf('115')).assertEqual(115);
      // Anything else is the default size.
      expect(DocumentPrefs.bookTextOf('120')).assertEqual(100);
      expect(DocumentPrefs.bookTextOf('')).assertEqual(100);
    });

    it('aTwoFingerTapUndoesUnlessSetOtherwise', 0, () => {
      expect(new DocumentPrefs().twoFingerTap).assertEqual('undo');
      expect(DocumentPrefs.tapOf('pages')).assertEqual('pages');
      expect(DocumentPrefs.tapOf('nothing')).assertEqual('nothing');
      expect(DocumentPrefs.tapOf('zoom')).assertEqual('undo');
    });

    it('scansAreOfferedAndThePagesStayClosedByDefault', 0, () => {
      const p = new DocumentPrefs();
      expect(p.offerOcr).assertTrue();
      expect(p.showPages).assertFalse();
      expect(p.bookText).assertEqual(100);
      // A PDF scrolls unless Page by page is chosen.
      expect(p.pageTurn).assertEqual('scroll');
    });
  });
}
