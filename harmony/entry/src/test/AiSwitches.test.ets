// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { AiState } from 'libinkstead_ohos.so';
import { AI_SWITCHES, aiShows, aiStateOff, aiWriterShows, switchOf } from '../main/ets/ai/AiSwitches';

export default function aiSwitchesTest() {
  describe('AiSwitches', () => {
    it('offByDefaultHidesEveryFeature', 0, () => {
      const state = aiStateOff();
      expect(state.enabled).assertFalse();
      expect(state.showCard).assertTrue();
      AI_SWITCHES.forEach((s) => expect(aiShows(state, s)).assertFalse());
    });

    it('aFreshInstallRunsNothingUntilAiIsTurnedOn', 0, () => {
      // AUD-22: the master switch is off on a fresh install (the core's ai_features_are_off_by_default);
      // every feature's own switch is on under it, and still nothing shows until AI is turned on.
      const state = aiStateOff();
      expect(state.enabled).assertFalse();
      state.features.forEach((v) => expect(v.on).assertTrue());
      AI_SWITCHES.forEach((s) => expect(aiShows(state, s)).assertFalse());
      expect(aiWriterShows(state)).assertFalse();
      state.enabled = true;
      expect(aiShows(state, 'summaries')).assertTrue();
    });

    it('oneSwitchHidesExactlyItsFeature', 0, () => {
      const state: AiState = aiStateOff();
      state.enabled = true;
      state.features = state.features.map((v) => {
        v.on = v.feature !== 'noteViews';
        return v;
      });
      expect(aiShows(state, 'noteViews')).assertFalse();
      expect(aiShows(state, 'summaries')).assertTrue();
      expect(aiShows(state, 'askSelection')).assertTrue();
      expect(aiShows(state, 'writingTools')).assertFalse();
    });

    it('switchNamesAndFeatures', 0, () => {
      expect(AI_SWITCHES.length).assertEqual(8);
      expect(switchOf('quiz')).assertEqual('generateCards');
      expect(switchOf('transcribe')).assertUndefined();
    });
    // AUD-22 / #470 on the iPad: the system's AI writing showed in text fields with AI off.
    it('theSystemAiWriterFollowsTheAiSwitchAndWritingTools', 0, () => {
      const state: AiState = aiStateOff();
      expect(aiWriterShows(state)).assertFalse();
      state.enabled = true;
      expect(aiWriterShows(state)).assertTrue();
      // Writing Tools turned off (on an iPad; the switch syncs).
      state.features = state.features.map((v) => {
        v.on = v.feature !== 'writingTools';
        return v;
      });
      expect(aiWriterShows(state)).assertFalse();
      // A managed setting turned AI off.
      const managed: AiState = aiStateOff();
      managed.managedOff = true;
      expect(aiWriterShows(managed)).assertFalse();
    });
  });
}
