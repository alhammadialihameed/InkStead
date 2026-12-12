// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.whiteboard

import java.io.File
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.StubCanvasObjects
import org.inkstead.app.ink.ViewTransform
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LumenWhiteboardTest {
    @Test
    fun onlyNewLumenPagesGetDotsAndPaperFailuresNeverBlockOpening() {
        val library = org.inkstead.app.ink.StubCore().openLibrary("whiteboard", null)
        val book = library.openNotebook(library.createNotebook("Notes").id)
        val first = book.pages().first().id
        book.setTemplate(first, "blank")
        org.inkstead.app.canvas.initializeWhiteboard(false) { error("Disabled must not open the notebook") }
        assertEquals("blank", book.pages().first().template)
        val added = book.addPage(1, "blank")
        org.inkstead.app.canvas.initializeWhiteboard(true, added.id) { book }
        assertEquals("blank", book.pages().first().template)
        assertEquals("dotted", book.pages()[1].template)
        val failing = object : org.inkstead.app.ink.InkNotebookHandle by book {
            override fun setTemplate(pageId: String, template: String) = error("Paper unavailable")
        }
        org.inkstead.app.canvas.initializeWhiteboard(true) { failing }
        assertEquals("blank", book.pages().first().template)
        org.inkstead.app.canvas.initializeWhiteboard(true) { book }
        assertEquals("dotted", book.pages().first().template)
    }

    @Test
    fun exportKeepsNegativeViewAndFrameOriginsAndUsesNullForWholeBoard() {
        val view = InkRect(-300f, -200f, 400f, 200f)
        val frame = StubCanvasObjects.fromJson(frameJson(view, "One"))
        assertEquals(listOf(null, view, frame.visualBounds), exportAreas(view, listOf(frame)))
        assertEquals("image/png", BoardExport(view, false, true).mime)
        assertEquals("application/pdf", BoardExport(null, true, false).mime)
    }

    @Test
    fun independentAndOffByDefault() {
        val flags = LumenFlags({ null }, { _, _ -> })
        assertFalse(flags.whiteboard)
        flags.set(LumenArea.Whiteboard, true)
        assertTrue(flags.whiteboard)
        assertFalse(flags.notebook)
        assertTrue(LumenArea.Whiteboard in LumenFlags.ALL_FOR_THIS_RUN)
    }

    @Test
    fun presentationOnly() {
        val files = File("src/main/java/org/inkstead/app/lumen/whiteboard").walk().filter { it.extension == "kt" }.toList()
        assertTrue(files.isNotEmpty())
        for (file in files) {
            val source = file.readText()
            for (api in listOf("java.io.", "java.net.", "android.security.", "KeyStore", "InkRepository", "CoreBridge", "uniffi.", "CanvasController", "ScanImages", "ScanSaver", "OcrBridge")) {
                assertFalse(api, api in source)
            }
        }
    }

    @Test
    fun zoomUsesTheBoardsDensityAndWaitsForLayout() {
        assertEquals(100, boardZoom(3f, 3f))
        assertEquals(67, boardZoom(2f, 3f))
        assertEquals(null, boardZoom(0f, 3f))
        assertEquals(null, boardZoom(Float.NaN, 2f))
    }

    @Test
    fun zoomStepsKeepTheSameBoardPointAtTheCentre() {
        val start = ViewTransform(2f, 90f, -72f)
        val closer = stepZoom(start, 800f, 400f, 2f, true)
        assertEquals(2.5f, closer.scale)
        assertEquals(start.toPage(400f, 200f), closer.toPage(400f, 200f))
        assertEquals(start, stepZoom(closer, 800f, 400f, 2f, false))
    }

    @Test
    fun framesKeepNegativeCoordinatesAndPresentInStableOrder() {
        val frame = StubCanvasObjects.fromJson(frameJson(InkRect(-300f, -200f, 400f, 200f), "One"))
        assertEquals(InkRect(-280f, -180f, 360f, 160f), frame.bounds)
        assertEquals("One", frameName(frame))
        val first = StubCanvasObjects.withId(frame, "a")
        val second = StubCanvasObjects.withId(frame, "b")
        assertEquals(listOf(first, second), orderedFrames(listOf(second, first)))
    }
}
