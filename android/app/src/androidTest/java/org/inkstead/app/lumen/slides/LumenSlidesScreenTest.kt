// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.slides

import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.lumen.ReadingShot
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.slides.SlidesScreen
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.waitForTag
import org.junit.After
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class LumenSlidesScreenTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val library = FlowLibrary("slides")

    @After fun cleanUp() = library.delete()

    private fun open(enabled: Boolean, shot: ReadingShot? = null) {
        library.root.resolve("Waves.md").writeText("# Waves\n\nEnergy in motion\n\n---\n\n# Frequency")
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Slides, enabled) }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                (shot ?: ReadingShot.Light).Theme { SlidesScreen(library.repository, "Waves.md", onClose = {}) }
            }
        }
        compose.waitForTag("presentSplitManual")
        if (enabled) compose.onNodeWithTag("lumen.slideSplit").assertExists()
        else compose.onNodeWithTag("lumen.slideSplit").assertDoesNotExist()
        if (shot != null) {
            compose.waitForIdle()
            shot.save("slides", "split")
        }
        compose.onNodeWithTag("presentSplitManual").performClick()
        compose.waitForTag("slideCounter")
        if (shot != null) {
            // The slide HTML loads asynchronously after the controls appear.
            android.os.SystemClock.sleep(1200)
            shot.save("slides", "stage")
        }
    }

    @Test fun lightEnglish() = open(true, ReadingShot.Light)
    @Test fun darkEnglish() = open(true, ReadingShot.Dark)
    @Test fun lightArabic() = open(true, ReadingShot.Arabic)

    @Test fun classicBarStaysByDefault() {
        open(false)
        compose.onNodeWithTag("lumen.slideBar").assertDoesNotExist()
        compose.onNodeWithTag("slidesClose").assertExists()
    }

    @Test fun sheetOpensDeckWithLumenTools() {
        open(true)
        compose.onNodeWithTag("lumen.slideBar").assertExists()
        compose.onNodeWithTag("slidesLaser").performClick()
        compose.onNodeWithTag("slidesPen").performClick()
    }
}
