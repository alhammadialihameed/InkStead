// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { ttsLanguage, ttsSpeed } from '../main/ets/listen/NoteSpeaker';

export default function listenTest() {
  describe('Listen', () => {
    it('speedStaysInRange', 0, () => {
      expect(ttsSpeed(1)).assertEqual(1);
      expect(ttsSpeed(0.1)).assertEqual(0.5);
      expect(ttsSpeed(5)).assertEqual(2);
    });

    it('languageTags', 0, () => {
      expect(ttsLanguage('nl', 'nl')).assertEqual('nl-NL');
      expect(ttsLanguage('ar', '')).assertEqual('ar');
      expect(ttsLanguage('', 'NL')).assertEqual('');
    });
  });
}
