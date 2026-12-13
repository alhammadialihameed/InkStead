// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import org.inkstead.app.R
import org.junit.Assert.assertEquals
import org.junit.Test

/** Shared document header Back and More icons match the boards in Lumen and stay classic when off. */
class ReaderHeaderIconTest {
    @Test
    fun readerHeaderUsesLumenArrowAndVerticalMoreWhenFlagIsOn() {
        assertEquals(R.drawable.ic_lumen_nb_back, readerHeaderIcon(R.drawable.ic_back, "pdfBack", pdfLumen = true, epubLumen = false))
        assertEquals(R.drawable.ic_lumen_more_vert, readerHeaderIcon(R.drawable.ic_more, "pdfMoreButton", pdfLumen = true, epubLumen = false))
        assertEquals(R.drawable.ic_lumen_nb_back, readerHeaderIcon(R.drawable.ic_back, "epubBack", pdfLumen = false, epubLumen = true))
        assertEquals(R.drawable.ic_lumen_more_vert, readerHeaderIcon(R.drawable.ic_more, "epubMore", pdfLumen = false, epubLumen = true))
    }

    @Test
    fun readerHeaderKeepsClassicIconsWhenFlagIsOff() {
        assertEquals(R.drawable.ic_back, readerHeaderIcon(R.drawable.ic_back, "pdfBack", pdfLumen = false, epubLumen = true))
        assertEquals(R.drawable.ic_more, readerHeaderIcon(R.drawable.ic_more, "pdfMoreButton", pdfLumen = false, epubLumen = true))
        assertEquals(R.drawable.ic_back, readerHeaderIcon(R.drawable.ic_back, "epubBack", pdfLumen = true, epubLumen = false))
        assertEquals(R.drawable.ic_more, readerHeaderIcon(R.drawable.ic_more, "epubMore", pdfLumen = true, epubLumen = false))
        assertEquals(R.drawable.ic_search, readerHeaderIcon(R.drawable.ic_search, "pdfSearch", pdfLumen = true, epubLumen = true))
    }
}
