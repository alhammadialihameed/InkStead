// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.longClick
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Group 4, Lists, rows and tiles, on Android. */
@RunWith(AndroidJUnit4::class)
class InkListsTest {
    @get:Rule
    val compose = createComposeRule()

    private val radio = SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.RadioButton)
    private val selectable = SemanticsMatcher.keyIsDefined(SemanticsProperties.Selected)

    @Test
    fun aRowIsChosenAndReadAsOne() {
        compose.showGallery("list-row")
        compose.onNode(hasText("Organic chemistry") and hasText("Yesterday, 24 pages") and selectable).assertIsSelected().assertHeightIsAtLeast(48.dp)
        compose.onNode(hasText("Physics lab") and selectable).performClick().assertIsSelected()
    }

    @Test
    fun settingsRowsOpenAndChoose() {
        compose.showGallery("settings-rows")
        compose.onNode(hasText("Lock after") and hasText("Immediately")).performClick()
        compose.onNodeWithTag("settings-opened").assertTextEquals("Opened 1")
        compose.onNode(hasText("5 minutes") and radio).performClick().assertIsSelected()
        compose.onNode(hasText("Lock after") and hasText("5 minutes")).assertExists()
    }

    @Test
    fun aTileOpensAndALongPressSelects() {
        compose.showGallery("notebook-tile")
        val tile = compose.onNode(hasContentDescription("Organic chemistry, notebook, synced, 24 pages"))
        tile.performClick()
        compose.onNodeWithTag("tile-state").assertTextEquals("Opened 1, selecting false")
        tile.performTouchInput { longClick() }
        tile.performClick().assertIsOn()
    }

    @Test
    fun aCoverIsChosenLikeARadioButton() {
        compose.showGallery("cover-picker")
        compose.onNode(hasContentDescription("Red") and radio).assertIsSelected()
        compose.onNode(hasContentDescription("Green") and radio).assertHeightIsAtLeast(44.dp).performClick().assertIsSelected()
        compose.onNode(hasContentDescription("Red") and radio).assertIsNotSelected()
    }

    @Test
    fun aSearchHitOpensWhereItIs() {
        compose.showGallery("search-result")
        compose.onNode(hasText("Page 48, handwriting")).performClick()
        compose.onNodeWithTag("search-opened").assertTextEquals("Opened 48")
    }

    @Test
    fun aTrashRowRestoresAndDeletes() {
        compose.showGallery("trash-row")
        compose.onNodeWithText("Delete permanently").performClick()
        compose.onNodeWithTag("trash-result").assertTextEquals("Result delete")
        compose.onNode(hasText("Lab draft") and SemanticsMatcher.keyIsDefined(SemanticsActions.CustomActions)).assertExists()
    }

    @Test
    fun aVersionIsChosen() {
        compose.showGallery("version-history")
        compose.onNode(hasText("08:40") and selectable).performClick().assertIsSelected()
        compose.onNode(hasText("Before the exam") and selectable).assertIsNotSelected()
    }

    @Test
    fun quickCaptureTilesAreButtons() {
        compose.showGallery("quick-capture")
        compose.onNode(hasText("Notebook") and hasText("Pages to write on")).performClick()
        compose.onNodeWithTag("capture-made").assertTextEquals("Made notebook")
    }

    @Test
    fun aTemplateIsChosen() {
        compose.showGallery("template-tile")
        compose.onNode(hasText("Lined") and radio).assertIsSelected()
        compose.onNode(hasText("Dotted") and radio).performClick().assertIsSelected()
    }
}
