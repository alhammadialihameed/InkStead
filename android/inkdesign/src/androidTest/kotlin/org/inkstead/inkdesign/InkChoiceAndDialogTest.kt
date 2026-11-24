// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isDialog
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Choice card and Dialog (group 1) on Android: radio semantics, availability, the destructive dialog, Back. */
@RunWith(AndroidJUnit4::class)
class InkChoiceAndDialogTest {
    @get:Rule
    val compose = createComposeRule()

    private fun card(title: String) = compose.onNode(hasText(title, substring = true) and hasAnyAncestor(hasTestTag("choice-cards")) and
        SemanticsMatcher.keyIsDefined(SemanticsProperties.Selected))

    @Test
    fun exactlyOneCardIsChosenAndReadAsARadioButton() {
        compose.showGallery("choice-card")
        val device = card("On this device")
        device.assert(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.RadioButton)).assertIsSelected().assertHeightIsAtLeast(48.dp)
        assertEquals(0, device.fetchSemanticsNode().config[SemanticsProperties.CollectionItemInfo].rowIndex)
        card("In a folder you choose").performClick().assertIsSelected()
        device.assertIsNotSelected()
        // Not available yet: still readable, can't be chosen.
        card("Inkstead Sync").assertIsNotEnabled()
    }

    @Test
    fun aDestructiveDialogAsksAndBackIsCancel() {
        compose.showGallery("dialog")
        compose.onNodeWithTag("dialog-open-destructive").performClick()
        compose.onNode(isDialog()).assertExists()
        compose.onNodeWithText("Delete this recording?").assertExists()
        compose.onNodeWithText("Delete").performClick()
        compose.onNodeWithTag("dialog-answer").assertTextEquals("Answer: delete")
        compose.onNodeWithTag("dialog-open-destructive").performClick()
        compose.onNode(isDialog()).assertExists()
        // Back goes to the dialog's window once it has focus.
        compose.waitUntil(5_000) { compose.onAllNodes(isDialog()).fetchSemanticsNodes().isNotEmpty() }
        Thread.sleep(500)
        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
        compose.waitForIdle()
        compose.onNode(isDialog()).assertDoesNotExist()
        compose.onNodeWithTag("dialog-answer").assertTextEquals("Answer: cancel")
    }

    @Test
    fun twoWaysAreEachNamedInFull() {
        compose.showGallery("dialog")
        compose.onNodeWithTag("dialog-open-two").performClick()
        compose.onNodeWithText("Delete recording, keep timestamps").performClick()
        compose.onNodeWithTag("dialog-answer").assertTextEquals("Answer: recording")
    }

    @Test
    fun everyThemeAndWindowShowsTheCards() {
        compose.inEveryThemeAndWindow("choice-card") { theme, window ->
            card("On this device").assert(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.RadioButton), { "$theme, $window" })
        }
    }
}
