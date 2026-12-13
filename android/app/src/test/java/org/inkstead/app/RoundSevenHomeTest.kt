// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.junit.Assert.*
import org.junit.Test
import org.inkstead.app.ai.*

class RoundSevenHomeTest {
    @Test fun unknownOffAndManagedHaveNoHome() {
        for (state in listOf(null, AiState(), AiState(enabled = true, managedOff = true))) {
            assertTrue(assistantHome(state, ExcludeRules()) { error("must not query engines") }.actions.isEmpty())
        }
    }

    @Test fun linksRespectFeatureSwitchesAndEngines() {
        val state = AiState(enabled = true)
        assertEquals(HomeAction.entries, assistantHome(state, ExcludeRules(), place = true, recording = true) { EngineConfig(EngineKind.Local) }.actions)
        val selected = state.copy(features = mapOf(AiSwitch.Ask to false))
        assertEquals(listOf(HomeAction.Views, HomeAction.Exclusions, HomeAction.Log),
            assistantHome(selected, ExcludeRules()) { EngineConfig(if (it == null) EngineKind.Local else EngineKind.Off) }.actions)
    }

    @Test fun dashboardUsesEachActiveEngineAndOnlyCountsTheRules() {
        val home = assistantHome(AiState(enabled = true), ExcludeRules(listOf("private"), listOf("Archive"))) {
            EngineConfig(when (it) {
                AiFeature.Ask -> EngineKind.OwnServer
                AiFeature.Summarize -> EngineKind.Local
                else -> EngineKind.Off
            })
        }
        assertEquals(listOf(HomeAction.Ask, HomeAction.Summary, HomeAction.Exclusions, HomeAction.Log), home.actions)
        assertEquals(mapOf(HomeAction.Ask to true, HomeAction.Summary to false), home.engines.mapValues { it.value.kind.isExternal })
        assertEquals(2, home.exclusions)
        assertFalse(home.toString().contains("Archive"))
    }

    @Test fun extraToolsRequirePlaceSwitchEngineAndRecording() {
        val state = AiState(enabled = true, features = mapOf(AiSwitch.Listen to false))
        val home = assistantHome(state, ExcludeRules(), place = true) {
            EngineConfig(if (it == AiFeature.Quiz) EngineKind.Off else EngineKind.Local)
        }
        assertEquals(listOf(HomeAction.Ask, HomeAction.Summary, HomeAction.Views, HomeAction.Exclusions, HomeAction.Log), home.actions)
    }

    @Test fun privacyRemainsAvailableWithoutAnEngine() {
        val home = assistantHome(AiState(enabled = true), ExcludeRules(emptyList())) { EngineConfig() }
        assertEquals(listOf(HomeAction.Exclusions, HomeAction.Log), home.actions)
        assertTrue(home.engines.isEmpty())
        assertEquals(0, home.exclusions)
    }
}
