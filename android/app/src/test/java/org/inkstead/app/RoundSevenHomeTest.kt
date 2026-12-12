// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.junit.Assert.*
import org.junit.Test
import org.inkstead.app.ai.*

class RoundSevenHomeTest {
    @Test fun unknownOffAndManagedHaveNoHome() {
        for (state in listOf(null, AiState(), AiState(enabled = true, managedOff = true))) {
            assertTrue(homeActions(state) { error("must not query engines") }.isEmpty())
        }
    }

    @Test fun linksRespectFeatureSwitchesAndEngines() {
        val state = AiState(enabled = true)
        assertEquals(HomeAction.entries, homeActions(state) { EngineKind.Local })
        val selected = state.copy(features = mapOf(AiSwitch.Ask to false))
        assertEquals(listOf(HomeAction.Views, HomeAction.Exclusions, HomeAction.Log),
            homeActions(selected) { if (it == null) EngineKind.Local else EngineKind.Off })
    }
}
