// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import org.inkstead.app.design.LocalTextScale
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.ai.*
import org.inkstead.app.design.LocalAppLocked
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.lumen.ReadingShot
import org.inkstead.app.lumen.waitForDrawnText
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

class RoundSevenHomeTest {
    @get:Rule val compose = createComposeRule()

    private val home = assistantHome(AiState(enabled = true), ExcludeRules(), place = true, recording = true) {
        EngineConfig(if (it == AiFeature.Summarize) EngineKind.OwnServer else EngineKind.Local)
    }

    @Test fun allFiveLinksDispatch() = review(ReadingShot.Light)
    @Test fun dark() = review(ReadingShot.Dark)
    @Test fun arabic() = review(ReadingShot.Arabic)
    @Test fun large() = review(ReadingShot.Light, 2f)

    @Test fun lockedHomeHasNoContent() {
        compose.setContent {
            CompositionLocalProvider(LocalAppLocked provides true) { HomeLinks(home, {}) {} }
        }
        compose.onNodeWithTag("aiDashboard").assertDoesNotExist()
    }

    @Test fun noEngineShowsOnlyPrivacyActions() {
        val privacy = assistantHome(AiState(enabled = true), ExcludeRules(emptyList())) { EngineConfig() }
        compose.setContent { ReadingShot.Light.Theme { HomeLinks(privacy, {}) {} } }
        compose.waitForDrawnText(compose.onNodeWithTag("aiHomeExclusions"))
        compose.onNodeWithTag("aiHomeLog").assertIsDisplayed()
        compose.onNodeWithTag("aiHomeEngine0").assertDoesNotExist()
        compose.onNodeWithTag("aiHomeAsk").assertDoesNotExist()
        if (InstrumentationRegistry.getArguments().getString("lumenShots") == "true") {
            ReadingShot.Light.save("round-8", "privacy-only")
        }
    }

    private fun review(shot: ReadingShot, scale: Float = 1f) {
        val opened = mutableListOf<HomeAction>()
        compose.setContent {
            CompositionLocalProvider(LocalTextScale provides (scale * 100).toInt()) {
                shot.Theme {
                    Box(Modifier.fillMaxSize().background(LocalInkColors.current.surfaceGrouped).systemBarsPadding()) {
                        org.inkstead.app.lumen.ai.AssistantDashboard(home, place = true) { opened.add(it) }
                    }
                }
            }
        }
        val suffix = if (scale == 2f) "-200" else ""
        val capture = InstrumentationRegistry.getArguments().getString("lumenShots") == "true"
        compose.waitForDrawnText(compose.onNodeWithTag("aiHomeAsk"))
        if (shot == ReadingShot.Light && scale == 1f) holdRoundSevenShot("home")
        if (capture) shot.save("round-8", "assistant$suffix")
        compose.onNodeWithTag("aiHeroAsk").performScrollTo().performClick()
        compose.onNodeWithTag("aiHeroSummary").performScrollTo().performClick()
        compose.runOnIdle {
            assertEquals(listOf(HomeAction.Ask, HomeAction.Summary), opened)
            opened.clear()
        }
        HomeAction.entries.forEach { compose.onNodeWithTag("aiHome$it").performScrollTo().assertHasClickAction().performClick() }
        compose.runOnIdle { assertEquals(HomeAction.entries, opened) }
        compose.onNodeWithTag("aiHomeEngine1").performScrollTo().assertIsDisplayed()
        compose.waitForIdle()
        if (capture) shot.save("round-8", "engines$suffix")
    }
}
