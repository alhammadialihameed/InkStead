// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.ai

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.ai.*
import org.inkstead.app.design.LocalAppLocked
import org.inkstead.app.design.InWindowTextScale
import org.inkstead.app.design.LocalTextScale
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.ReadingShot
import org.inkstead.app.ui.*
import org.junit.After
import org.junit.Rule
import org.junit.Test

class LumenAiPlaceTest : org.inkstead.app.lumen.knowledge.OrganiseOrientation() {
    // The v2 rule resumes coroutines on the main thread, as the app does. The first rule resumes them on the
    // background thread, where a fast read can finish while its part of the screen is still being composed.
    @get:Rule val compose = createComposeRule()
    private val library = FlowLibrary("ai-place")

    @After fun cleanUp() = library.delete()

    @Test fun light() = place(ReadingShot.Light)
    @Test fun dark() = place(ReadingShot.Dark)
    @Test fun arabic() = place(ReadingShot.Arabic)
    @Test fun large() = place(ReadingShot.Light, 200)

    private fun place(shot: ReadingShot, scale: Int = 100) {
        val repo = library.repository
        val note = repo.library.createNote("", "Lab notes")
        repo.library.openNote(note.path).apply {
            setText("Measure the resonant frequency on Thursday.")
            save()
        }
        val service = checkNotNull(AiBridge.support?.service(repo.library))
        service.setAiEnabled(true)
        service.setEngineConfig(null, EngineConfig(EngineKind.Local))
        service.setFeatureSwitch(AiSwitch.Summaries, true)
        service.setFeatureSwitch(AiSwitch.Ask, true)
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Ai, true) }
        val locked = mutableStateOf(false)
        val unavailable = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings, LocalAppLocked provides locked.value,
                LocalTextScale provides scale) {
                shot.Theme {
                    InWindowTextScale {
                        Box(Modifier.fillMaxSize().systemBarsPadding()) {
                            LumenAiPlace(repo, onOpen = {}, onUnavailable = { unavailable.value = true })
                        }
                    }
                }
            }
        }
        compose.waitForTag("aiHeroAsk")
        compose.onNodeWithTag("aiHomeRecording").assertDoesNotExist()
        val capture = InstrumentationRegistry.getArguments().getString("lumenShots") == "true"
        fun save(name: String) {
            if (capture) {
                compose.onRoot().captureToImage()
                shot.save("places-ai", if (scale == 200) "$name-200" else name)
            }
        }
        save("assistant")
        compose.onNodeWithTag("aiHomeEngine0").performScrollTo().assertIsDisplayed()
        save("privacy")
        compose.onNodeWithTag("aiHeroSummary").performScrollTo().performClick()
        compose.waitForTag("aiPickNote")
        compose.waitForText("Lab notes")
        compose.runOnIdle { locked.value = true }
        compose.waitForNoTag("aiDashboard")
        compose.onNodeWithText("Lab notes").assertDoesNotExist()
        service.setAiEnabled(false)
        compose.runOnIdle { locked.value = false; AiSwitchEvents.changed() }
        compose.waitUntil(10_000) { unavailable.value }
        compose.onNodeWithTag("aiDashboard").assertDoesNotExist()
    }
}
