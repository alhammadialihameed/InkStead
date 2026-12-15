// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.junit.Assert.*
import org.junit.Test
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import org.inkstead.app.lumen.LumenTestTheme
import org.junit.Rule
import org.inkstead.app.ai.PrivacyRetry

class RoundSevenPrivacyTest {
    @get:Rule val compose = createComposeRule()

    @Test fun unavailableOffersRetry() {
        var retries = 0
        compose.setContent { LumenTestTheme { androidx.compose.foundation.layout.Column { PrivacyRetry { retries++ } } } }
        compose.onNodeWithTag("privacyRetry").assertExists()
        holdRoundSevenShot("privacy")
        compose.onNodeWithTag("privacyRetry").performClick()
        compose.runOnIdle { assertEquals(1, retries) }
    }
}
