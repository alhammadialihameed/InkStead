// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { parseCaptureUri } from '../main/ets/capture/CaptureLogic';

/**
 * Security review of ORG-20: an inkstead:// link on HarmonyOS carries nothing to write. Notes are
 * written from Celia (Intents Kit) only, which the person asked.
 */
export default function linkWritesTest() {
  describe('LinkWrites', () => {
    it('assistantLinksDoNothing', 0, () => {
      const links = ['inkstead://assistant/add?path=Diary.md&text=x', 'inkstead://assistant/new?text=x',
        'inkstead://assistant/task?text=x', 'inkstead://assistant/record'];
      links.forEach((l: string) => expect(parseCaptureUri(l).kind).assertEqual(''));
      // A blank quick note is all a link can make.
      expect(parseCaptureUri('inkstead://capture?kind=note&via=widget').kind).assertEqual('note');
    });
  });
}
