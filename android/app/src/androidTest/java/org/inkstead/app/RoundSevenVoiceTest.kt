// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.junit.Assert.*
import org.junit.Test
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import org.inkstead.app.design.InksteadTheme
import org.junit.Rule
import org.inkstead.app.speech.*

class RoundSevenVoiceTest {
    @get:Rule val compose = createComposeRule()

    @Test fun failedFirstReadCanRetry() {
        val read = androidx.compose.runtime.mutableStateOf(VoiceRead.Failed)
        compose.setContent { InksteadTheme { VoiceReadStatus(read.value, { read.value = VoiceRead.Loading }) } }
        compose.onNodeWithTag("voiceRetry").assertExists()
        holdRoundSevenShot("voice")
        compose.onNodeWithTag("voiceRetry").performClick()
        compose.onNodeWithTag("voiceLoading").assertExists()
        compose.onNodeWithTag("voiceRetry").assertDoesNotExist()
    }
}
