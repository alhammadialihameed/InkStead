// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlin.math.abs

/** How a PDF moves from one page to the next (flow 8, `8:set-documents`). */
enum class PdfPageTurn(val stored: String) {
    /** Continuous vertical scroll through pages. */
    Scroll("scroll"),
    /** Turn one page at a time with a horizontal swipe. */
    Pages("pages"),
    ;

    companion object {
        fun fromStored(value: String?): PdfPageTurn = entries.firstOrNull { it.stored == value } ?: Scroll
    }
}

/** What a two-finger tap does in a PDF (flow 8, `8:pick-pdftap`). */
enum class PdfTwoFingerTap(val stored: String) {
    Nothing("nothing"),
    Undo("undo"),
    TogglePageStrip("pages"),
    ;

    companion object {
        fun fromStored(value: String?): PdfTwoFingerTap = entries.firstOrNull { it.stored == value } ?: Undo
    }
}

/**
 * Pure gesture rule for turning PDF pages, kept separate from Android views so the JVM tests
 * check both Scroll and Page by page modes directly.
 */
object PdfSwipeRule {
    /**
     * Returns +1 for the next page, -1 for the previous page, or 0 when the gesture does not turn
     * a page. In [PdfPageTurn.Pages] a horizontal swipe turns the page; in [PdfPageTurn.Scroll] a
     * vertical swipe turns the page once the page is at its top or bottom edge (or fits on screen).
     */
    fun step(
        pageTurn: PdfPageTurn,
        dx: Float,
        dy: Float,
        minDistancePx: Float,
        atTopEdge: Boolean,
        atBottomEdge: Boolean,
    ): Int = when (pageTurn) {
        PdfPageTurn.Pages -> {
            if (abs(dx) > minDistancePx && abs(dx) > 2f * abs(dy)) {
                if (dx < 0f) 1 else -1
            } else {
                0
            }
        }
        PdfPageTurn.Scroll -> {
            if (abs(dy) > minDistancePx && abs(dy) > 2f * abs(dx)) {
                when {
                    dy < 0f && atBottomEdge -> 1
                    dy > 0f && atTopEdge -> -1
                    else -> 0
                }
            } else {
                0
            }
        }
    }
}

/**
 * Settings › PDF and ePub on this device (flow 8, `8:set-documents`, `8:set-phone-documents`):
 * the text size a new ePub starts at, how a PDF turns pages, whether the page strip opens by
 * default, whether scanned PDFs offer text recognition, and what a two-finger tap does in a PDF.
 */
class DocumentSettings(private val prefs: SharedPreferences?) {
    private val memory = HashMap<String, String>()

    private fun read(key: String): String? = if (prefs != null) prefs.getString(key, null) else memory[key]

    private fun write(key: String, value: String) {
        if (prefs != null) {
            prefs.edit().putString(key, value).apply()
        } else {
            memory[key] = value
        }
    }

    /** Text size for new ePub books, in percent (90, 100, 115 or 130). Each book keeps its own afterwards. */
    var bookText: Int by mutableStateOf(cleanBookText(read(KEY_BOOK_TEXT)?.toIntOrNull()))
        private set

    fun updateBookText(percent: Int) {
        bookText = cleanBookText(percent)
        write(KEY_BOOK_TEXT, bookText.toString())
    }

    /** Continuous scroll or page by page for PDFs. */
    var pageTurn: PdfPageTurn by mutableStateOf(PdfPageTurn.fromStored(read(KEY_PAGE_TURN)))
        private set

    fun updatePageTurn(turn: PdfPageTurn) {
        pageTurn = turn
        write(KEY_PAGE_TURN, turn.stored)
    }

    /** Whether the PDF reader opens with the thumbnail page strip shown (on wide screens). */
    var showPageStrip: Boolean by mutableStateOf(read(KEY_SHOW_PAGE_STRIP) != "false")
        private set

    fun updateShowPageStrip(show: Boolean) {
        showPageStrip = show
        write(KEY_SHOW_PAGE_STRIP, show.toString())
    }

    /** Whether a PDF that looks like a scan shows the "Recognize text?" prompt. */
    var offerScanOcr: Boolean by mutableStateOf(read(KEY_OFFER_OCR) != "false")
        private set

    fun updateOfferScanOcr(offer: Boolean) {
        offerScanOcr = offer
        write(KEY_OFFER_OCR, offer.toString())
    }

    /** What a two-finger tap does in the PDF reader. */
    var twoFingerTap: PdfTwoFingerTap by mutableStateOf(PdfTwoFingerTap.fromStored(read(KEY_TWO_FINGER_TAP)))
        private set

    fun updateTwoFingerTap(action: PdfTwoFingerTap) {
        twoFingerTap = action
        write(KEY_TWO_FINGER_TAP, action.stored)
    }

    /**
     * Explicit OCR recognition languages (BCP-47 base tags, e.g. `["en", "nl"]`), shared between
     * Settings › PDF and ePub (flow 8) and Scan save (flow 10). Empty means Automatic.
     */
    var recognitionLanguages: List<String> by mutableStateOf(parseLanguages(read(KEY_RECOGNITION_LANGUAGES)))
        private set

    fun updateRecognitionLanguages(languages: List<String>) {
        val cleaned = cleanLanguages(languages)
        recognitionLanguages = cleaned
        write(KEY_RECOGNITION_LANGUAGES, cleaned.joinToString(","))
    }

    fun toggleRecognitionLanguage(tag: String) {
        val base = tag.trim().substringBefore('-').lowercase()
        if (base.isEmpty()) return
        val next = if (base in recognitionLanguages) {
            recognitionLanguages.filterNot { it == base }
        } else {
            recognitionLanguages + base
        }
        updateRecognitionLanguages(next)
    }

    /** Puts all PDF and ePub defaults back. */
    fun restoreDefaults() {
        updateBookText(DEFAULT_BOOK_TEXT)
        updatePageTurn(PdfPageTurn.Scroll)
        updateShowPageStrip(true)
        updateOfferScanOcr(true)
        updateTwoFingerTap(PdfTwoFingerTap.Undo)
        updateRecognitionLanguages(emptyList())
    }

    companion object {
        const val DEFAULT_BOOK_TEXT = 100
        val BOOK_TEXT_SIZES = listOf(90, 100, 115, 130)
        val RECOGNITION_LANGUAGES = listOf("en", "nl", "ar", "de", "fr", "es", "it", "pt")

        const val KEY_BOOK_TEXT = "documents.bookText"
        const val KEY_PAGE_TURN = "documents.pageTurn"
        const val KEY_SHOW_PAGE_STRIP = "documents.showPageStrip"
        const val KEY_OFFER_OCR = "documents.offerOcr"
        const val KEY_TWO_FINGER_TAP = "documents.twoFingerTap"
        const val KEY_RECOGNITION_LANGUAGES = "documents.recognitionLanguages"

        fun cleanBookText(percent: Int?): Int =
            if (percent != null && percent in BOOK_TEXT_SIZES) percent else DEFAULT_BOOK_TEXT

        fun cleanLanguages(languages: List<String>): List<String> =
            languages.map { it.trim().substringBefore('-').lowercase() }.filter { it.isNotEmpty() }.distinct()

        fun parseLanguages(stored: String?): List<String> =
            if (stored.isNullOrBlank()) emptyList() else cleanLanguages(stored.split(","))
    }
}
