// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AiSwitchesTest {
    @Test
    fun offByDefaultHidesEveryFeature() {
        val state = AiState()
        assertFalse(state.enabled)
        assertTrue(state.showCard)
        AiSwitch.entries.forEach { assertFalse(it.key, state.shows(it)) }
    }

    @Test
    fun oneSwitchHidesExactlyItsFeature() {
        val state = AiState(enabled = true, features = AiSwitch.entries.associateWith { it != AiSwitch.NoteViews })
        assertFalse(state.shows(AiSwitch.NoteViews))
        AiSwitch.entries
            .filter { it != AiSwitch.NoteViews && it != AiSwitch.WritingTools }
            .forEach { assertTrue(it.key, state.shows(it)) }
    }

    @Test
    fun writingToolsNeverShowOnAndroid() {
        assertFalse(AiState(enabled = true).shows(AiSwitch.WritingTools))
    }

    @Test
    fun keysAreTheCoreNames() {
        assertEquals(
            listOf("summaries", "ask", "noteViews", "askSelection", "askRecording", "listen", "generateCards", "writingTools"),
            AiSwitch.entries.map { it.key },
        )
        AiSwitch.entries.forEach { assertEquals(it, AiSwitch.of(it.key)) }
        assertNull(AiSwitch.of("transcribe"))
    }

    @Test
    fun transcriptionIsRecognitionNotAi() {
        assertNull(AiFeature.Transcribe.switch)
        assertEquals(AiSwitch.GenerateCards, AiFeature.Quiz.switch)
    }
}
