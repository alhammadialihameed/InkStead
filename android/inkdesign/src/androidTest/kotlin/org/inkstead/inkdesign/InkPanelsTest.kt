// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Side panel, Popover, Find bar and Page position pill (group 2) on Android. */
@RunWith(AndroidJUnit4::class)
class InkPanelsTest {
    @get:Rule
    val compose = createComposeRule()

    private fun pane(title: String) = compose.onNode(SemanticsMatcher.expectValue(SemanticsProperties.PaneTitle, title))

    @Test
    fun aSidePanelIsAPaneThatCloses() {
        compose.showGallery("side-panel")
        pane("Pages").assertExists()
        compose.onNode(hasContentDescription("Close")).assertHeightIsAtLeast(48.dp).performClick()
        pane("Pages").assertDoesNotExist()
        compose.onNodeWithTag("side-panel-open").performClick()
        // Back closes it too.
        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
        compose.waitForIdle()
        pane("Pages").assertDoesNotExist()
    }

    @Test
    fun aPopoverChangesAtOnceAndClosesOnBack() {
        compose.showGallery("popover")
        compose.onNodeWithTag("popover-open").performClick()
        pane("Ballpoint pen").assertExists()
        compose.onNode(hasText("Bold")).performClick()
        compose.onNodeWithTag("popover-width").assertTextEquals("Width 2")
        compose.waitForIdle()
        Thread.sleep(300)
        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
        compose.waitForIdle()
        pane("Ballpoint pen").assertDoesNotExist()
    }

    @Test
    fun theFindBarStepsThroughMatches() {
        compose.showGallery("find-bar")
        compose.onNode(hasText("2 of 6")).assertExists()
        compose.onNode(hasContentDescription("Next match")).assertHeightIsAtLeast(48.dp).performClick()
        compose.onNode(hasText("3 of 6")).assertExists()
        compose.onNode(hasContentDescription("Previous match")).performClick().performClick()
        compose.onNode(hasText("1 of 6")).assertExists()
        compose.onNode(hasContentDescription("Close find")).assertExists()
    }

    @Test
    fun thePagePillIsAButtonReadInWords() {
        compose.showGallery("page-position-pill")
        compose.onNode(hasContentDescription("Page 47 of 48")).assertHeightIsAtLeast(48.dp).performClick()
        compose.onNodeWithTag("page-pill-goto").assertTextEquals("Go to 1")
        compose.onNode(hasContentDescription("Zoom 150 percent")).assertExists()
    }
}
