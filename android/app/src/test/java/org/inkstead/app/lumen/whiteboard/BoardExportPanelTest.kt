// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.whiteboard

import java.io.File
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Export board (Tablet-Whiteboard board): a side panel of the board on a tablet, the formats the core can write. */
class BoardExportPanelTest {
    private val source = File("src/main/java/org/inkstead/app/lumen/whiteboard/BoardFrames.kt").readText()
    private val sheet = source.substringAfter("internal fun BoardExportSheet(")

    @Test
    fun exportIsTheBoardsSidePanelOnATabletAndASheetOnAPhone() {
        // CanvasSheet: a 420 dp panel at the end of the board from 600 dp up, a bottom sheet below.
        assertTrue(sheet.contains("CanvasSheet(") && sheet.contains("panelWidth = 420.dp"))
        assertFalse(sheet.contains("InkBottomSheet("))
    }

    @Test
    fun onlyFormatsTheCoreExportsAreOffered() {
        // exportWhiteboard writes PDF and PNG; the board's SVG chip waits for a core export.
        assertFalse(sheet.contains("SVG", ignoreCase = true))
        for (tag in listOf("whiteboard.png", "whiteboard.pdf", "whiteboard.save", "whiteboard.share", "whiteboard.paper")) {
            assertTrue(tag, sheet.contains("\"$tag\""))
        }
    }

    @Test
    fun theBoardsWordsExistInEveryLanguage() {
        for (dir in listOf("values", "values-nl", "values-ar")) {
            val strings = File("src/main/res/$dir/strings_lumen_whiteboard.xml").readText()
            for (name in listOf("lumen_board_png", "lumen_board_area", "lumen_board_save")) {
                assertTrue("$dir $name", strings.contains("name=\"$name\""))
            }
        }
    }
}
