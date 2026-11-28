// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { hostOf, viewBody, viewLines } from '../main/ets/ai/NoteViewText';

export default function noteViewTextTest() {
  describe('NoteViewText', () => {
    it('theBodyStartsAfterTheProperties', 0, () => {
      expect(viewBody('---\nview: key-points\n---\n# Key points\n- One')).assertEqual('# Key points\n- One');
      expect(viewBody('# Key points\n- One')).assertEqual('# Key points\n- One');
    });

    it('linesKeepTheirPlaceForSourceNumbers', 0, () => {
      // The heading is line 0; the blank line 2 is skipped but still counted.
      const lines = viewLines('# Key points\n- Mass\n\n- [ ] Ask Lewis');
      expect(lines.length).assertEqual(3);
      expect(lines[0].src).assertEqual(0);
      expect(lines[1].src).assertEqual(1);
      expect(lines[2].kind).assertEqual('todo');
      expect(lines[2].src).assertEqual(3);
    });

    it('aWebSourceShowsItsHost', 0, () => {
      expect(hostOf('https://www.en.wikipedia.org/wiki/Pendulum')).assertEqual('en.wikipedia.org');
      expect(hostOf('http://example.com')).assertEqual('example.com');
      expect(hostOf('not a url')).assertEqual('not a url');
    });
  });
}
