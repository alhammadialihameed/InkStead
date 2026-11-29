// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.LayerInfo
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Flow 13 Export's owner-kept rows in the notebook's Export as PDF: Choose pages…, Include hidden layers, Images. */
@RunWith(AndroidJUnit4::class)
class OwnerKeptExportUiTest {
    @get:Rule
    val compose = createComposeRule()

    private fun text(id: Int) = InstrumentationRegistry.getInstrumentation().targetContext.getString(id)

    private fun layer(id: String, visible: Boolean, order: Int) = LayerInfo(id, id, order, visible, false, 1f, false, null)

    private var choice: ExportChoice? = null

    private fun show(layers: List<LayerInfo> = emptyList()) = compose.setContent {
        InksteadTheme {
            ExportPdfDialog(CanvasState(layers = layers), onDismiss = {}, pageCount = 10, imagesOffered = true) { choice = it }
        }
    }

    private fun radioIn(tag: String) = compose.onNode(hasClickAction() and hasAnyAncestor(hasTestTag(tag)))

    private fun export() = compose.onNode(hasText(text(R.string.cv_export)) and hasClickAction()).performClick()

    @Test
    fun choosePages() {
        show()
        radioIn("exportChoosePages").performClick()
        compose.onNodeWithTag("exportPageRange").performTextInput("1-3, 5")
        export()
        compose.waitUntil(5_000) { choice != null }
        assertEquals(listOf(1, 2, 3, 5), choice?.pages)
    }

    @Test
    fun includeHiddenLayers() {
        show(listOf(layer("ink", true, 1), layer("notes", false, 2)))
        radioIn("exportHiddenLayers").performClick()
        export()
        compose.waitUntil(5_000) { choice != null }
        assertEquals(setOf("ink", "notes"), choice?.layerIds?.toSet())
    }

    @Test
    fun imagesOnePngPerPage() {
        show()
        radioIn("exportImages").performClick()
        export()
        compose.waitUntil(5_000) { choice != null }
        assertTrue(choice?.images == true)
    }
}
