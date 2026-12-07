// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import org.inkstead.app.document.ReaderSettings
import org.inkstead.app.scan.ScanBarRule
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Flow 8 (PDF and ePub): defaults, validation, reader coupling, and scan OCR prompt gating. */
class DocumentSettingsTest {

    @Test
    fun startsWithExpectedDefaultsAndRestoresThem() {
        val docs = DocumentSettings(null)
        assertEquals(100, docs.bookText)
        assertEquals(PdfPageTurn.Scroll, docs.pageTurn)
        assertTrue(docs.showPageStrip)
        assertTrue(docs.offerScanOcr)
        assertEquals(PdfTwoFingerTap.Undo, docs.twoFingerTap)

        docs.updateBookText(130)
        docs.updatePageTurn(PdfPageTurn.Pages)
        docs.updateShowPageStrip(false)
        docs.updateOfferScanOcr(false)
        docs.updateTwoFingerTap(PdfTwoFingerTap.TogglePageStrip)

        assertEquals(130, docs.bookText)
        assertEquals(PdfPageTurn.Pages, docs.pageTurn)
        assertFalse(docs.showPageStrip)
        assertFalse(docs.offerScanOcr)
        assertEquals(PdfTwoFingerTap.TogglePageStrip, docs.twoFingerTap)

        docs.restoreDefaults()
        assertEquals(100, docs.bookText)
        assertEquals(PdfPageTurn.Scroll, docs.pageTurn)
        assertTrue(docs.showPageStrip)
        assertTrue(docs.offerScanOcr)
        assertEquals(PdfTwoFingerTap.Undo, docs.twoFingerTap)
    }

    @Test
    fun cleansInvalidBookTextAndStoredValues() {
        assertEquals(90, DocumentSettings.cleanBookText(90))
        assertEquals(100, DocumentSettings.cleanBookText(100))
        assertEquals(115, DocumentSettings.cleanBookText(115))
        assertEquals(130, DocumentSettings.cleanBookText(130))
        assertEquals(100, DocumentSettings.cleanBookText(null))
        assertEquals(100, DocumentSettings.cleanBookText(200))

        assertEquals(PdfPageTurn.Scroll, PdfPageTurn.fromStored(null))
        assertEquals(PdfPageTurn.Scroll, PdfPageTurn.fromStored("unknown"))
        assertEquals(PdfPageTurn.Pages, PdfPageTurn.fromStored("pages"))

        assertEquals(PdfTwoFingerTap.Undo, PdfTwoFingerTap.fromStored(null))
        assertEquals(PdfTwoFingerTap.Nothing, PdfTwoFingerTap.fromStored("nothing"))
        assertEquals(PdfTwoFingerTap.TogglePageStrip, PdfTwoFingerTap.fromStored("pages"))
    }

    @Test
    fun newEpubStartsWithConfiguredBookTextAndPreserves115Percent() {
        for (size in DocumentSettings.BOOK_TEXT_SIZES) {
            val initial = ReaderSettings.forNewBook(size)
            assertEquals(size, initial.fontPercent)
            val roundTrip = ReaderSettings.decode(initial.encode())
            assertEquals(size, roundTrip.fontPercent)
        }
    }

    @Test
    fun pdfSwipeRuleRespectsScrollAndPageByPageModes() {
        // Page by page: horizontal swipe turns pages; vertical swipe does not.
        assertEquals(1, PdfSwipeRule.step(PdfPageTurn.Pages, dx = -120f, dy = 10f, minDistancePx = 80f, atTopEdge = true, atBottomEdge = true))
        assertEquals(-1, PdfSwipeRule.step(PdfPageTurn.Pages, dx = 120f, dy = -10f, minDistancePx = 80f, atTopEdge = true, atBottomEdge = true))
        assertEquals(0, PdfSwipeRule.step(PdfPageTurn.Pages, dx = 10f, dy = -150f, minDistancePx = 80f, atTopEdge = true, atBottomEdge = true))

        // Scroll: vertical swipe turns page only at the matching edge; horizontal swipe does not.
        assertEquals(1, PdfSwipeRule.step(PdfPageTurn.Scroll, dx = 5f, dy = -120f, minDistancePx = 80f, atTopEdge = false, atBottomEdge = true))
        assertEquals(0, PdfSwipeRule.step(PdfPageTurn.Scroll, dx = 5f, dy = -120f, minDistancePx = 80f, atTopEdge = true, atBottomEdge = false))
        assertEquals(-1, PdfSwipeRule.step(PdfPageTurn.Scroll, dx = 5f, dy = 120f, minDistancePx = 80f, atTopEdge = true, atBottomEdge = false))
        assertEquals(0, PdfSwipeRule.step(PdfPageTurn.Scroll, dx = 5f, dy = 120f, minDistancePx = 80f, atTopEdge = false, atBottomEdge = true))
        assertEquals(0, PdfSwipeRule.step(PdfPageTurn.Scroll, dx = -150f, dy = 5f, minDistancePx = 80f, atTopEdge = true, atBottomEdge = true))
    }

    @Test
    fun scanBarRuleStopsOfferingWhenSettingIsOff() {
        assertTrue(ScanBarRule.asks(sampledPages = 3, pagesWithText = 0, ocrDone = 0, dismissed = false, enabled = true))
        assertFalse(ScanBarRule.asks(sampledPages = 3, pagesWithText = 0, ocrDone = 0, dismissed = false, enabled = false))
    }
}
