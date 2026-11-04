// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  markIn,
  MAX_SETTINGS_HITS,
  normalizeSearch,
  SettingsEntry,
  SettingsHit,
  searchSettings,
  settingsMatch,
  synonymWord,
  targetGroup,
  targetPart
} from '../main/ets/components/SettingsSearch';

export default function settingsSearchTest() {
  describe('SettingsSearch', () => {
    it('everyWordMustBeThere', 0, () => {
      expect(settingsMatch('dark', 'Theme Appearance dark, light, night')).assertTrue();
      expect(settingsMatch('  NIGHT them ', 'Theme Appearance dark, light, night')).assertTrue();
      expect(settingsMatch('dark sync', 'Theme Appearance dark, light, night')).assertFalse();
      expect(settingsMatch('   ', 'Theme')).assertFalse();
    });

    it('accentsAndArabicMarksDoNotCount', 0, () => {
      expect(normalizeSearch('Thème')).assertEqual('theme');
      expect(settingsMatch('خط', 'خطّ')).assertTrue();
    });

    it('resultsShowANameOnce', 0, () => {
      const theme = $r('app.string.theme');
      const pages = $r('app.string.pages_in_dark_theme');
      const syn = $r('app.string.syn_theme');
      const text = (r: Resource): string => r === theme ? 'Theme' : r === pages ? 'Pages in dark theme' : 'dark, night';
      const entries: SettingsEntry[] = [
        new SettingsEntry(theme, undefined, syn, 'appearance'),
        new SettingsEntry(pages, undefined, syn, 'appearance'),
        new SettingsEntry(theme, undefined, syn, 'other')
      ];
      const hits: SettingsHit[] = searchSettings('dark', entries, text);
      expect(hits.length).assertEqual(2);
      // A name that holds the word comes before one found through a synonym.
      expect(hits[0].title).assertEqual('Pages in dark theme');
      expect(hits[1].title).assertEqual('Theme');
    });

    it('hitsPutNamesFirstMarkTheMatchAndNameTheOtherWord', 0, () => {
      const theme = $r('app.string.theme');
      const pages = $r('app.string.pages_in_dark_theme');
      const syn = $r('app.string.syn_theme');
      const text = (r: Resource): string => r === theme ? 'Theme' : r === pages ? 'Pages in dark theme' : 'dark, night';
      const entries: SettingsEntry[] = [
        new SettingsEntry(theme, undefined, syn, 'appearance'),
        new SettingsEntry(pages, undefined, undefined, 'appearance')
      ];
      const hits: SettingsHit[] = searchSettings('dark', entries, text);
      expect(hits[0].title).assertEqual('Pages in dark theme');
      expect(hits[0].markStart).assertEqual(9);
      expect(hits[0].markEnd).assertEqual(13);
      expect(hits[1].title).assertEqual('Theme');
      expect(hits[1].markStart).assertEqual(-1);
      expect(hits[1].synonym).assertEqual('dark');
    });

    it('theMarkFindsTheOriginalLettersWithoutAccents', 0, () => {
      const mark = markIn('theme', 'Thème sombre');
      expect(mark[0]).assertEqual(0);
      expect(mark[1]).assertEqual(5);
      expect(markIn('pen', 'Theme').length).assertEqual(0);
      expect(synonymWord(['nig'], 'dark, night')).assertEqual('night');
    });

    it('hitsStopAtEight', 0, () => {
      const pen = $r('app.string.settings_page_pen');
      const entries: SettingsEntry[] = [];
      for (let i = 0; i < 12; i++) {
        entries.push(new SettingsEntry(pen, undefined, undefined, `pen${i}`));
      }
      let n = 0;
      const hits = searchSettings('pen', entries, (r: Resource): string => `Pen ${n++}`);
      expect(hits.length).assertEqual(MAX_SETTINGS_HITS);
    });

    it('aTargetNamesItsGroupAndPart', 0, () => {
      expect(targetGroup('appearance/theme')).assertEqual('appearance');
      expect(targetPart('appearance/theme')).assertEqual('theme');
      expect(targetGroup('pen')).assertEqual('pen');
      expect(targetPart('pen')).assertEqual('');
    });
  });
}
