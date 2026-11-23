// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { DueNote, ViewsSchedule } from '../main/ets/ai/ViewsKeeper';

export default function viewsKeeperTest() {
  describe('ViewsKeeper', () => {
    it('onlyQuietNotesAreDue', 0, () => {
      const s = new ViewsSchedule();
      s.noteChanged('Biology/Cells.md', 1000);
      s.noteChanged('Biology/Cells.views/Key points.md', 1000);
      s.noteChanged('Lab.ink', 31000);
      s.noteChanged('photo.png', 1000);
      expect(s.due(60000).length).assertEqual(0);
      const due: DueNote[] = s.due(62000);
      expect(due.length).assertEqual(1);
      expect(due[0].path).assertEqual('Biology/Cells.md');
      expect(due[0].quietMs).assertEqual(61000);
      s.noteChanged('Lab.ink', 81000);
      expect(s.due(100000).length).assertEqual(0);
      expect(s.due(141000)[0].path).assertEqual('Lab.ink');
      expect(s.pending).assertEqual(0);
    });
  });
}
