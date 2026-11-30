// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.study.StudyTimer
import org.inkstead.app.study.TimerPresetsMenu
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Flow 6's owner-kept row: Study's timer offers Focus, the two breaks with their minutes, and Stopwatch. */
@RunWith(AndroidJUnit4::class)
class OwnerKeptStudyUiTest {
    @get:Rule
    val compose = createComposeRule()

    @After
    fun stopTheTimer() {
        runCatching { StudyTimer.stop() }
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    @Test
    fun theTimerOffersItsPresets() {
        compose.setContent { InksteadTheme { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } } }
        compose.openPlace("Study", text(R.string.study))
        compose.waitForTag("studyScreen")
        compose.waitForTag("studyTimer")
        compose.onNodeWithTag("studyTimer").performScrollTo().performClick()
        compose.waitForTag("timerPreset-focus")
        compose.waitForText(androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().targetContext.getString(R.string.timer_preset_focus, 25))
        compose.waitForTag("timerPreset-short-break")
        compose.waitForTag("timerPreset-long-break")
        compose.onNodeWithTag("timerPreset-stopwatch").performClick()
        compose.waitForNoTag("timerPreset-stopwatch")
    }

    @Test
    fun eachPresetStartsItsPhase() {
        val started = mutableListOf<String>()
        compose.setContent {
            InksteadTheme { TimerPresetsMenu(onStart = { started += it }) { open -> Box(Modifier.size(48.dp).clickable(onClick = open).testTag("presets")) } }
        }
        val phases = listOf("focus", "short-break", "long-break", "stopwatch")
        phases.forEach { phase ->
            compose.onNodeWithTag("presets").performClick()
            compose.waitForTag("timerPreset-$phase")
            compose.onNodeWithTag("timerPreset-$phase").performClick()
            compose.waitForNoTag("timerPreset-$phase")
        }
        compose.runOnIdle { assertEquals(phases, started) }
    }
}
