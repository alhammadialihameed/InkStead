// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Group 5B, panels and pages, on Android. */
@RunWith(AndroidJUnit4::class)
class InkPagesToolsTest {
    @get:Rule
    val compose = createComposeRule()

    private val radio = SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.RadioButton)

    @Test
    fun aShapeIsChosenWithItsPlace() {
        compose.showGallery("shape-picker")
        val arrow = compose.onNode(hasContentDescription("Arrow") and radio)
        arrow.performClick().assertIsSelected().assertHeightIsAtLeast(48.dp)
        arrow.assert(SemanticsMatcher.keyIsDefined(SemanticsProperties.CollectionItemInfo))
    }

    @Test
    fun aLayerIsChosenAndItsEyeHides() {
        compose.showGallery("layers-panel")
        compose.onNode(hasText("Background") and radio).performClick().assertIsSelected()
        compose.onNode(hasContentDescription("Show Ink")).performClick().assertIsOff()
        compose.onNode(hasText("Ink") and SemanticsMatcher.keyIsDefined(SemanticsActions.CustomActions)).assertExists()
    }

    @Test
    fun addPageOptionsAddAPage() {
        compose.showGallery("add-page-options")
        compose.onNode(hasContentDescription("Dark") and radio).performClick().assertIsSelected()
        compose.onNodeWithText("Add page").performClick()
        compose.onNodeWithTag("add-page-count").assertTextEquals("Added 1")
    }

    @Test
    fun aStickerIsPlacedByItsName() {
        compose.showGallery("sticker-picker")
        compose.onNode(hasContentDescription("Check")).performClick()
        compose.onNodeWithTag("sticker-placed").assertTextEquals("Placed Check")
    }

    @Test
    fun theLockBadgeHasItsWord() {
        compose.showGallery("lock-badge")
        compose.onNodeWithText("Locked").assertExists()
    }

    @Test
    fun aPageIsOpenedFromTheStrip() {
        compose.showGallery("page-strip")
        compose.onNode(hasContentDescription("Page 2, current page")).assertIsSelected()
        compose.onNode(hasContentDescription("Page 1")).performClick()
        compose.onNode(hasContentDescription("Page 1, current page")).assertIsSelected()
        compose.onNode(hasContentDescription("Add page")).assertExists()
    }

    @Test
    fun anOutlineFoldsAndMarksWhereYouAre() {
        compose.showGallery("outline")
        compose.onNode(hasText("Measurements")).assertIsSelected()
        compose.onNode(hasText("Lab 3: springs") and SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "expanded")).assertExists()
    }
}
