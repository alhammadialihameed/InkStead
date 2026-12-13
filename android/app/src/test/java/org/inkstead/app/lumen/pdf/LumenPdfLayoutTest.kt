// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.pdf

import androidx.compose.ui.geometry.Size
import org.inkstead.app.lumen.notebook.LumenTrayDock
import org.inkstead.app.lumen.notebook.LumenTrayLayout
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class LumenPdfLayoutTest {
    @Test
    fun subtitleKeepsOnlyTheContainingFolderAndIsolatesItsDirection() {
        assertEquals("Page 2 of 8", pdfSubtitle("Page 2 of 8", ""))
        assertEquals("صفحة ٢ · \u2068Physics 201\u2069", pdfSubtitle("صفحة ٢", "Work/Physics 201"))
    }

    @Test
    fun annotatedPagesKeepOriginalZeroBasedNumbersAndExcludeInvalidIndices() {
        assertEquals(setOf(0, 3), org.inkstead.app.reader.annotatedIndices(listOf(-1, 0, 3, 3, 4), 4))
        assertTrue(org.inkstead.app.reader.annotatedIndices(emptyList(), 3).isEmpty())
    }

    private val row = Size(520f, 68f)
    private val rail = Size(68f, 420f)
    private val margin = LumenTrayLayout.margin(compact = false)

    @Test
    fun aDockedTrayTakesItsDepthAndMarginFromThatEdgeOnly() {
        assertEquals(LumenPdfLayout.Room(bottom = 88f), LumenPdfLayout.room(LumenTrayDock.Bottom, row, margin, folded = false))
        assertEquals(LumenPdfLayout.Room(top = 88f), LumenPdfLayout.room(LumenTrayDock.Top, row, margin, folded = false))
        assertEquals(LumenPdfLayout.Room(left = 88f), LumenPdfLayout.room(LumenTrayDock.Left, rail, margin, folded = false))
        assertEquals(LumenPdfLayout.Room(right = 88f), LumenPdfLayout.room(LumenTrayDock.Right, rail, margin, folded = false))
    }

    @Test
    fun aTrayThatJustTurnedTakesItsDepthNotItsOldLength() {
        assertEquals(LumenPdfLayout.Room(left = 88f), LumenPdfLayout.room(LumenTrayDock.Left, row, margin, folded = false))
        assertEquals(LumenPdfLayout.Room(bottom = 88f), LumenPdfLayout.room(LumenTrayDock.Bottom, rail, margin, folded = false))
    }

    @Test
    fun aFloatingFoldedOrUnmeasuredTrayLeavesThePagesWhereTheyAre() {
        assertEquals(LumenPdfLayout.Room(), LumenPdfLayout.room(LumenTrayDock.Floating(0.5, 0.9), row, margin, folded = false))
        assertEquals(LumenPdfLayout.Room(), LumenPdfLayout.room(LumenTrayDock.Bottom, row, margin, folded = true))
        assertEquals(LumenPdfLayout.Room(), LumenPdfLayout.room(LumenTrayDock.Left, Size.Zero, margin, folded = false))
    }

    @Test
    fun theDockedTrayNeverCoversThePagesInAnyDock() {
        // The tray's place in the whole page area and the room the PDF keeps clear of it do not overlap.
        val area = Size(1180f, 760f)
        for (dock in listOf(LumenTrayDock.Top, LumenTrayDock.Bottom, LumenTrayDock.Left, LumenTrayDock.Right)) {
            val tray = if (dock.vertical) rail else row
            val c = LumenTrayLayout.centre(dock, area, tray, margin)
            val room = LumenPdfLayout.room(dock, tray, margin, folded = false)
            val pages = floatArrayOf(room.left, room.top, area.width - room.right, area.height - room.bottom)
            val clear = c.x + tray.width / 2 <= pages[0] || c.x - tray.width / 2 >= pages[2] ||
                c.y + tray.height / 2 <= pages[1] || c.y - tray.height / 2 >= pages[3]
            assertTrue("$dock covers the pages", clear)
        }
    }

    @Test
    fun theBarsRiseOnlyOverAFloatingTrayLowOnThePage() {
        val area = Size(411f, 700f)
        val band = LumenPdfLayout.BAR_BAND
        val low = LumenTrayDock.Floating(0.5, 0.95)
        val lift = LumenPdfLayout.lift(low, area, row, 12f, folded = false, band = band)
        val c = LumenTrayLayout.centre(low, area, row, 12f)
        assertEquals(area.height - (c.y - row.height / 2), lift, 0.01f)
        assertEquals(0f, LumenPdfLayout.lift(LumenTrayDock.Floating(0.5, 0.3), area, row, 12f, folded = false, band = band), 0f)
        assertEquals(0f, LumenPdfLayout.lift(low, area, row, 12f, folded = true, band = band), 0f)
        // A docked tray already pushed the pages and their bars up.
        assertEquals(0f, LumenPdfLayout.lift(LumenTrayDock.Bottom, area, row, 12f, folded = false, band = band), 0f)
    }

    @Test
    fun lumenShowsAtMostOneRightEdgeHandleAtATime() {
        // In Lumen Read mode, PageScrubber is visible so the margin handle stays hidden.
        org.junit.Assert.assertFalse(LumenPdfLayout.showMarginHandle(lumenPdf = true, annotating = false, tool = org.inkstead.app.reader.ReaderTool.Ink))
        org.junit.Assert.assertFalse(LumenPdfLayout.showMarginHandle(lumenPdf = true, annotating = false, tool = org.inkstead.app.reader.ReaderTool.Select))
        // In Lumen Write mode, PageScrubber is hidden so the margin handle is shown.
        assertTrue(LumenPdfLayout.showMarginHandle(lumenPdf = true, annotating = true, tool = org.inkstead.app.reader.ReaderTool.Ink))
        // Old design is unchanged.
        assertTrue(LumenPdfLayout.showMarginHandle(lumenPdf = false, annotating = false, tool = org.inkstead.app.reader.ReaderTool.Ink))
    }
}
