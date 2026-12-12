// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.junit.Assert.*
import org.junit.Test
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import org.inkstead.app.design.InksteadTheme
import org.junit.Rule
import org.inkstead.app.ai.*

class RoundSevenHomeTest {
    @get:Rule val compose = createComposeRule()

    @Test fun allFiveLinksDispatch() {
        val opened = mutableListOf<HomeAction>()
        compose.setContent { InksteadTheme { HomeLinks(HomeAction.entries) { opened.add(it) } } }
        compose.waitForIdle()
        holdRoundSevenShot("home")
        HomeAction.entries.forEach { compose.onNodeWithTag("aiHome$it").performScrollTo().performClick() }
        compose.runOnIdle { assertEquals(HomeAction.entries, opened) }
    }
}
