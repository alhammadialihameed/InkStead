// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { announcesSaved, colorNameKey, spokenText, syncNews } from '../main/ets/common/A11yRules';
import { Size } from '../main/ets/design/Tokens';

/** The page description and when the screen reader hears about saving and sync (UI-20). */
export default function accessibilityTest() {
  describe('Accessibility', () => {
    it('turnsHandwritingLinesIntoSentences', 0, () => {
      expect(spokenText('Shopping list\n  milk \n\n')).assertEqual('Shopping list. milk');
      expect(spokenText(' \n ')).assertEqual('');
    });

    it('cutsLongHandwritingAtAWord', 0, () => {
      const words: string[] = [];
      for (let i = 0; i < 400; i++) {
        words.push('word');
      }
      const spoken = spokenText(words.join(' '), 50);
      expect(spoken.length <= 51).assertTrue();
      expect(spoken.endsWith('word…')).assertTrue();
    });

    it('saysSavedAtMostOnceAMinute', 0, () => {
      const now = 1000000;
      expect(announcesSaved(undefined, now)).assertTrue();
      expect(announcesSaved(now - 10000, now)).assertFalse();
      expect(announcesSaved(now - 61000, now)).assertTrue();
    });

    it('saysSyncTroubleAndItsEndOnly', 0, () => {
      // Every edit goes through Syncing: not news.
      expect(syncNews(undefined, 'syncing')).assertEqual('');
      expect(syncNews(undefined, 'upToDate')).assertEqual('');
      expect(syncNews(undefined, 'local')).assertEqual('');
      expect(syncNews(undefined, 'offline')).assertEqual('offline');
      expect(syncNews('offline', 'offline')).assertEqual('');
      expect(syncNews('offline', 'upToDate')).assertEqual('upToDate');
      expect(syncNews('attention', 'upToDate')).assertEqual('upToDate');
      expect(syncNews('upToDate', 'attention')).assertEqual('attention');
      expect(syncNews('attention', 'attention')).assertEqual('');
    });

    it('namesColorsAndTheClosestOneForOthers', 0, () => {
      expect(colorNameKey('#1F5FBFFF')).assertEqual('a11y_color_blue');
      expect(colorNameKey('#d62828')).assertEqual('a11y_color_red');
      expect(colorNameKey('#C02020FF')).assertEqual('a11y_color_red');
      expect(colorNameKey('#FFE14DFF')).assertEqual('a11y_color_yellow');
    });

    it('keepsTouchTargetsAt48vp', 0, () => {
      expect(Size.hitTarget).assertEqual(48);
      expect(Size.toolButton).assertEqual(48);
    });
  });
}
