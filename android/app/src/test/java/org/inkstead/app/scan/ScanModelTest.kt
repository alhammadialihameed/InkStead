// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import org.inkstead.app.document.DocRect
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Flow 10: page order, crop math, the save plan and the recognition text. */
class ScanModelTest {
    private fun page(id: Long, filter: ScanFilter = ScanFilter.Original) = ScanPage(id, "/scan/p$id.jpg", 3000, 4000, filter = filter)

    private val four = (1L..4L).map { page(it) }

    @Test
    fun pagesMoveDeleteAndRetakeInPlace() {
        assertEquals(listOf(2L, 3L, 1L, 4L), ScanPages.move(four, 0, 2).map { it.id })
        assertEquals(listOf(4L, 1L, 2L, 3L), ScanPages.move(four, 3, 0).map { it.id })
        // Out of range or onto itself: nothing changes.
        assertEquals(four, ScanPages.move(four, 1, 1))
        assertEquals(four, ScanPages.move(four, -1, 2))
        assertEquals(four, ScanPages.move(four, 0, 4))

        assertEquals(listOf(1L, 3L, 4L), ScanPages.delete(four, 1).map { it.id })
        assertEquals(four, ScanPages.delete(four, 9))
        // After deleting, the next page shows; after deleting the last, the one before it.
        assertEquals(1, ScanPages.selectionAfterDelete(1, 4))
        assertEquals(2, ScanPages.selectionAfterDelete(3, 4))
        assertEquals(0, ScanPages.selectionAfterDelete(0, 1))

        // A retake takes the page's place and keeps its filter, with a fresh crop and turn.
        val grey = four.map { it.copy(filter = ScanFilter.Greyscale, rotation = 90, quad = ScanQuad.WHOLE.move(0, 0.1f, 0.1f)) }
        val retaken = ScanPages.retake(grey, 2, page(9))
        assertEquals(listOf(1L, 2L, 9L, 4L), retaken.map { it.id })
        assertEquals(ScanFilter.Greyscale, retaken[2].filter)
        assertEquals(0, retaken[2].rotation)
        assertTrue(retaken[2].quad.isWhole)

        assertTrue(ScanPages.filterAll(four, ScanFilter.BlackAndWhite).all { it.filter == ScanFilter.BlackAndWhite })
    }

    @Test
    fun rotateTurnsAQuarterToTheLeft() {
        val p = page(1)
        assertEquals(270, p.rotatedLeft().rotation)
        assertEquals(180, p.rotatedLeft().rotatedLeft().rotation)
        assertEquals(0, p.rotatedLeft().rotatedLeft().rotatedLeft().rotatedLeft().rotation)
    }

    @Test
    fun cropCornersStayInsideThePhoto() {
        val q = ScanQuad.WHOLE.move(0, -0.2f, 0.3f).move(2, 1.4f, 0.9f)
        assertEquals(ScanPoint(0f, 0.3f), q.corners[0])
        assertEquals(ScanPoint(1f, 0.9f), q.corners[2])
        assertFalse(q.isWhole)
        assertTrue(ScanQuad.WHOLE.isWhole)
    }

    @Test
    fun aCropIsStraightenedToItsLongerEdges() {
        // A page photographed at an angle: the top edge is shorter than the bottom one.
        val q = ScanQuad(listOf(ScanPoint(0.2f, 0.1f), ScanPoint(0.8f, 0.1f), ScanPoint(0.9f, 0.9f), ScanPoint(0.1f, 0.9f)))
        assertEquals(2400 to 3214, CropMath.outputSize(q, 3000, 4000))
        // Turned a quarter, width and height swap.
        assertEquals(3214 to 2400, CropMath.outputSize(q, 3000, 4000, rotation = 90))
        assertEquals(3000 to 4000, CropMath.outputSize(ScanQuad.WHOLE, 3000, 4000))

        assertArrayEquals(floatArrayOf(600f, 400f, 2400f, 400f, 2700f, 3600f, 300f, 3600f), CropMath.sourcePoints(q, 3000, 4000), 0.01f)
        assertArrayEquals(floatArrayOf(0f, 0f, 200f, 0f, 200f, 100f, 0f, 100f), CropMath.targetPoints(200, 100), 0f)

        assertEquals(1650 to 2200, CropMath.fit(3000, 4000, 2200))
        assertEquals(800 to 600, CropMath.fit(800, 600, 2200))
    }

    @Test
    fun onlyAConvexCropOfSomeSizeCanBeUsed() {
        assertTrue(CropMath.usable(ScanQuad.WHOLE))
        // Two corners swapped: the edges cross.
        val crossed = ScanQuad(listOf(ScanPoint(0f, 0f), ScanPoint(1f, 1f), ScanPoint(1f, 0f), ScanPoint(0f, 1f)))
        assertFalse(CropMath.usable(crossed))
        // A sliver.
        val tiny = ScanQuad(listOf(ScanPoint(0.5f, 0.5f), ScanPoint(0.55f, 0.5f), ScanPoint(0.55f, 0.55f), ScanPoint(0.5f, 0.55f)))
        assertFalse(CropMath.usable(tiny))
    }

    @Test
    fun theSavePlanNamesThePathAndWhatIsMissing() {
        val pdf = SaveForm(ScanDestination.Pdf, "Lab 4 worksheet", "School", recognize = true)
        assertEquals("School/Lab 4 worksheet.pdf", ScanSave.pathLine(pdf))
        assertEquals("Lab 4 worksheet.pdf", ScanSave.pathLine(pdf.copy(folder = "")))
        // Slashes cannot make a folder.
        assertEquals("School/Lab 4 a b.pdf", ScanSave.pathLine(pdf.copy(name = "Lab 4 a/b")))
        assertNull(ScanSave.problem(pdf, 4, intoNotebook = false))
        assertEquals(SaveProblem.NoName, ScanSave.problem(pdf.copy(name = "  "), 4, intoNotebook = false))
        assertEquals(SaveProblem.NoPages, ScanSave.problem(pdf, 0, intoNotebook = false))

        val note = SaveForm(ScanDestination.NoteAttachment, "Lab 4 worksheet", "", recognize = false)
        assertEquals(SaveProblem.NoNote, ScanSave.problem(note, 4, intoNotebook = false))
        val picked = note.copy(notePath = "Physics/Lab notes/Lab 4.md")
        assertNull(ScanSave.problem(picked, 4, intoNotebook = false))
        assertEquals("Physics/Lab notes/Lab 4 worksheet.pdf", ScanSave.pathLine(picked))

        // Pages into the open notebook need no name.
        val pages = SaveForm(ScanDestination.NotebookPages, "", "School", recognize = false)
        assertNull(ScanSave.problem(pages, 4, intoNotebook = true))
        assertEquals(SaveProblem.NoName, ScanSave.problem(pages, 4, intoNotebook = false))

        assertEquals(20, ScanSave.ocrSeconds(4))
    }

    @Test
    fun pagesGoAtTheEndOrTheStartOfTheNotebook() {
        assertEquals(49..52, ScanSave.insertedRange(48, 4, InsertAt.End))
        assertEquals(1..4, ScanSave.insertedRange(48, 4, InsertAt.Start))
        assertEquals(48, ScanSave.insertIndex(48, InsertAt.End))
        assertEquals(0, ScanSave.insertIndex(48, InsertAt.Start))
    }

    @Test
    fun theAttachmentIsEmbeddedOnALineOfItsOwnAtTheEnd() {
        assertEquals("# Lab 4\n\nText.\n\n![[Lab 4 worksheet.pdf]]\n", ScanSave.embedAtEnd("# Lab 4\n\nText.\n\n\n", "Lab 4 worksheet.pdf"))
        assertEquals("![[Scan.pdf]]\n", ScanSave.embedAtEnd("", "Scan.pdf"))
    }

    @Test
    fun recognitionSaysWhichPageIsUnderWay() {
        val s = OcrState(done = 1, total = 4, running = true)
        assertEquals(2, s.current)
        assertEquals(0.375f, s.fraction, 0.0001f)
        assertFalse(s.finished)
        assertEquals(0.25f, s.copy(paused = true).fraction, 0.0001f)
        val done = OcrState(4, 4, running = false)
        assertTrue(done.finished)
        assertEquals(4, done.current)
        assertEquals(1f, done.fraction, 0f)
        assertEquals(0f, OcrState(0, 0, running = false).fraction, 0f)
    }

    @Test
    fun theScanBarAsksOnlyForAPdfWithoutText() {
        assertTrue(ScanBarRule.asks(sampledPages = 3, pagesWithText = 0, ocrDone = 0, dismissed = false))
        assertFalse(ScanBarRule.asks(3, 1, 0, false))
        assertFalse(ScanBarRule.asks(3, 0, 2, false))
        assertFalse(ScanBarRule.asks(3, 0, 0, true))
        assertFalse(ScanBarRule.asks(0, 0, 0, false))
    }

    @Test
    fun recognizedWordsBecomeSelectableLinesAndHits() {
        val page = OcrPageText(
            page = 1,
            words = listOf(
                OcrWord("Time", DocRect(10f, 20f, 40f, 10f), line = 0, lowConfidence = false),
                OcrWord("10", DocRect(56f, 20f, 20f, 10f), line = 0, lowConfidence = false),
                OcrWord("swings", DocRect(10f, 40f, 60f, 10f), line = 1, lowConfidence = true),
            ),
            text = "Time 10\nswings",
        )
        val runs = OcrText.runs(page)
        assertEquals(listOf("Time 10", "swings"), runs.map { it.text })
        // One box per character, the space spanning the gap between the words.
        assertEquals(7, runs[0].rects.size)
        assertEquals(DocRect(10f, 20f, 10f, 10f), runs[0].rects[0])
        assertEquals(DocRect(50f, 20f, 6f, 10f), runs[0].rects[4])

        val hits = OcrText.hits(page, "SWING")
        assertEquals(1, hits.size)
        assertEquals(1, hits[0].page)
        assertEquals(DocRect(10f, 40f, 50f, 10f), hits[0].rects.single())
        assertEquals("swings", hits[0].snippet)
        assertEquals(2, OcrText.hits(page, "i").size)
        assertTrue(OcrText.hits(page, " ").isEmpty())
        // Accents do not matter: "Tíme" finds "Time".
        assertEquals(1, OcrText.hits(page, "Tíme").size)
    }
}
