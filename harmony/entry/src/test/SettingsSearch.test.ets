// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  normalizeSearch,
  SettingsEntry,
  SettingsHit,
  searchSettings,
  settingsMatch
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

    it('resultsKeepTheirOrderAndShowANameOnce', 0, () => {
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
      expect(hits[0].title).assertEqual('Theme');
      expect(hits[1].title).assertEqual('Pages in dark theme');
    });
  });
}
