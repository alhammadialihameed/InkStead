// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { holdEntries, holdEntryIsDanger, holdKindOf } from '../main/ets/canvas/HoldMenu';

// Flow 2 `e2-hold-*` (Ali's decision 9): a held object's own menu, per kind, Delete last in red.
export default function holdMenuTest() {
  describe('HoldMenu', () => {
    it('givesEachObjectKindItsMenu', 0, () => {
      expect(holdKindOf('text')).assertEqual('textbox');
      expect(holdKindOf('table')).assertEqual('table');
      expect(holdKindOf('link')).assertEqual('link');
      expect(holdKindOf('linkcard')).assertEqual('link');
      expect(holdKindOf('checkbox')).assertEqual('checkbox');
      expect(holdKindOf('sticker')).assertEqual('sticker');
      expect(holdKindOf('image')).assertEqual('image');
      // Shapes, frames and connectors keep the lasso bar only.
      expect(holdKindOf('frame')).assertEqual('');
    });

    it('listsTheEntriesAsDrawn', 0, () => {
      expect(holdEntries('textbox', false).join(',')).assertEqual('editText,copy,duplicate,-,delete');
      expect(holdEntries('table', false).join(',')).assertEqual('addRow,addColumn,-,copy,-,delete');
      expect(holdEntries('link', false).join(',')).assertEqual('open,editLink,copyLink,-,removeLink');
      expect(holdEntries('sticker', false).join(',')).assertEqual('copy,duplicate,-,bringFront,-,delete');
      expect(holdEntries('image', false).join(',')).assertEqual('cut,copy,duplicate,addLink,bringFront,-,delete');
    });

    it('checksOrUnchecksABox', 0, () => {
      expect(holdEntries('checkbox', false)[0]).assertEqual('check');
      expect(holdEntries('checkbox', true)[0]).assertEqual('uncheck');
    });

    it('endsEveryMenuWithItsRedEntry', 0, () => {
      for (const k of ['textbox', 'table', 'link', 'checkbox', 'sticker', 'image']) {
        const e = holdEntries(k, false);
        expect(holdEntryIsDanger(e[e.length - 1])).assertTrue();
        expect(e.slice(0, e.length - 1).some((id: string) => holdEntryIsDanger(id))).assertFalse();
      }
    });
  });
}
