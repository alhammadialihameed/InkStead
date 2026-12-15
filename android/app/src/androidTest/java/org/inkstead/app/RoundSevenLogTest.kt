// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.junit.Assert.*
import org.junit.Test
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import org.inkstead.app.lumen.LumenTestTheme
import org.junit.Rule
import org.inkstead.app.ai.*

class RoundSevenLogTest {
    @get:Rule val compose = createComposeRule()

    private val row = LogEntry("", 1L, "Sample", "", "Ask", null, null, null, null, emptyList(), "200", null, null)

    @Test fun rejectedClearShowsRowAndRetry() {
        compose.setContent {
            LumenTestTheme { LogRows(LogState(listOf(row), R.string.log_clear_failed), false) {} }
        }
        compose.onNodeWithText("Sample").assertExists()
        compose.onNodeWithTag("logRetry").assertHasClickAction()
        holdRoundSevenShot("clear")
    }
}
