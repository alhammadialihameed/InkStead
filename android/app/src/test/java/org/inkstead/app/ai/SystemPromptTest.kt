// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import org.junit.Assert.assertEquals
import org.junit.Test

class SystemPromptTest {
    @Test
    fun instructionsComeFirst() {
        assertEquals(
            "You summarize.\n\n[1] (Cells)\nThe nucleus.",
            SystemPrompt.of(listOf("system" to "You summarize.", "user" to "[1] (Cells)\nThe nucleus.")),
        )
    }

    @Test
    fun earlierTurnsKeepTheirRoles() {
        assertEquals(
            "S\n\nQuestion: Q1\n\nAnswer: A1\n\nQuestion: Q2",
            SystemPrompt.of(listOf("system" to "S", "user" to "Q1", "assistant" to "A1", "user" to "Q2")),
        )
    }
}
