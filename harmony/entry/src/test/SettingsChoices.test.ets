// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { isStartupChoice, isTapAction, startupPlan, StartupPlan, syncedBool } from '../main/ets/common/SettingsChoices';
import { withoutPages } from '../main/ets/workspace/WorkspaceModel';
import { Workspace } from 'libinkstead_ohos.so';

export default function settingsChoicesTest() {
  describe('SettingsChoices', () => {
    it('startupFollowsTheChoice', 0, () => {
      const last: StartupPlan = startupPlan('lastNotebook', true);
      expect(last.showTabs).assertTrue();
      expect(last.newNote).assertFalse();
      const library: StartupPlan = startupPlan('library', true);
      expect(library.showTabs).assertFalse();
      expect(library.newNote).assertFalse();
      const note: StartupPlan = startupPlan('newNote', true);
      expect(note.showTabs).assertFalse();
      expect(note.newNote).assertTrue();
    });

    it('resumeOffOpensTabsOnTheirFirstPage', 0, () => {
      expect(startupPlan('lastNotebook', false).keepPages).assertFalse();
      expect(startupPlan('lastNotebook', true).keepPages).assertTrue();
      const w: Workspace = {
        tabs: [{ path: 'Maths.ink', page: 'p7' }, { path: 'Notes.md', page: null }],
        active: 1,
        split: null,
        splitRatio: 0.5,
        pip: null
      };
      const plain: Workspace = withoutPages(w);
      expect(plain.tabs.length).assertEqual(2);
      expect(plain.tabs[0].path).assertEqual('Maths.ink');
      expect(plain.tabs[0].page === null || plain.tabs[0].page === undefined).assertTrue();
      expect(plain.active).assertEqual(1);
    });

    it('syncedValuesAreChecked', 0, () => {
      expect(isStartupChoice('library')).assertTrue();
      expect(isStartupChoice('somewhere')).assertFalse();
      expect(isTapAction('none')).assertTrue();
      expect(isTapAction('zoom')).assertFalse();
      expect(syncedBool('true')).assertEqual(true);
      expect(syncedBool(' false ')).assertEqual(false);
      expect(syncedBool('"true"') === undefined).assertTrue();
      expect(syncedBool(undefined) === undefined).assertTrue();
    });
  });
}
