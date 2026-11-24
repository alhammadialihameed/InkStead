// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  A11yRect, announcesRemote, announcesSaved, announcesTool, colorNameKey, coveredScreenLevel, MIN_TOUCH, pageObjectText,
  readingOrder, REMOTE_INTERVAL_MS, settingsCovered, showsLargeToolbarLabel, spokenText, syncNews, touchArea
} from '../main/ets/common/A11yRules';
import { lastChangeFrom, SyncView } from '../main/ets/core/SyncModel';
import { DeviceInfo } from 'libinkstead_ohos.so';
import { Size } from '../main/ets/design/Tokens';

/** The page description and when the screen reader hears about saving and sync (UI-20). */
export default function accessibilityTest() {
  describe('Accessibility', () => {
    it('aCoveredScreenIsOutOfTheScreenReadersReach', 0, () => {
      // Settings stays built under Sync, Backup, Encryption, App lock and Location for the way back;
      // while one of them covers it, the screen reader skips it and everything in it.
      expect(settingsCovered(false, false, false, false, false)).assertFalse();
      expect(settingsCovered(true, false, false, false, false)).assertTrue();
      expect(settingsCovered(false, false, false, false, true)).assertTrue();
      expect(coveredScreenLevel(true)).assertEqual('no-hide-descendants');
      expect(coveredScreenLevel(false)).assertEqual('auto');
    });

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
      expect(MIN_TOUCH).assertEqual(48);
      // A 26 vp swatch gets 48 vp around its center; a large control keeps its own size.
      const small = touchArea(26, 26);
      expect(small.width).assertEqual(48);
      expect(small.height).assertEqual(48);
      expect(small.x).assertEqual(-11);
      expect(small.y).assertEqual(-11);
      const large = touchArea(120, 60);
      expect(large.width).assertEqual(120);
      expect(large.x).assertEqual(0);
    });

    it('readsTextBoxesAndImagesAsTheirOwnElements', 0, () => {
      expect(pageObjectText('text', '# Title\n**bold**', undefined)?.text).assertEqual('Title. bold');
      expect(pageObjectText('text', '  ', undefined) === undefined).assertTrue();
      const image = pageObjectText('image', undefined, ' A cat ');
      expect(image?.isImage).assertTrue();
      expect(image?.text).assertEqual('A cat');
      expect(pageObjectText('image', undefined, undefined)?.text).assertEqual('');
      expect(pageObjectText('connector', undefined, undefined) === undefined).assertTrue();
    });

    it('readsPageObjectsByLineFromTheLeadingSide', 0, () => {
      const rects: A11yRect[] = [
        { x: 300, y: 10, width: 100, height: 40 },
        { x: 20, y: 300, width: 100, height: 40 },
        { x: 20, y: 20, width: 100, height: 40 }
      ];
      expect(readingOrder(rects, false).join(',')).assertEqual('2,0,1');
      expect(readingOrder(rects, true).join(',')).assertEqual('0,2,1');
    });

    it('saysTheToolWhenItChangesNotWhenTheEditorOpens', 0, () => {
      expect(announcesTool(undefined, 'ballpoint')).assertFalse();
      expect(announcesTool('eraser', 'eraser')).assertFalse();
      expect(announcesTool('ballpoint', 'eraser')).assertTrue();
      expect(announcesTool('ballpoint', 'pencil')).assertTrue();
    });

    it('saysNewContentAtMostEveryThirtySeconds', 0, () => {
      const now = 1000000;
      expect(REMOTE_INTERVAL_MS).assertEqual(30000);
      expect(announcesRemote(undefined, now)).assertTrue();
      expect(announcesRemote(now - 29000, now)).assertFalse();
      expect(announcesRemote(now - 30000, now)).assertTrue();
    });

    it('namesTheOtherDeviceForNewContent', 0, () => {
      const v = new SyncView();
      v.state = 'online';
      v.lastChangeMs = 5;
      v.lastChangeDevice = 'b';
      const devices: DeviceInfo[] = [
        { id: 'a', name: 'This tablet', platform: 'harmonyos', lastSeenMs: 0, thisDevice: true },
        { id: 'b', name: 'Galaxy Tab', platform: 'android', lastSeenMs: 0, thisDevice: false }
      ];
      expect(lastChangeFrom(v, devices)?.name).assertEqual('Galaxy Tab');
      v.lastChangeDevice = 'a';
      expect(lastChangeFrom(v, devices) === undefined).assertTrue();
    });

    it('showsTheLargeToolbarLabelPastOneAndAHalf', 0, () => {
      expect(showsLargeToolbarLabel(1)).assertFalse();
      expect(showsLargeToolbarLabel(1.5)).assertFalse();
      expect(showsLargeToolbarLabel(2)).assertTrue();
    });
  });
}
