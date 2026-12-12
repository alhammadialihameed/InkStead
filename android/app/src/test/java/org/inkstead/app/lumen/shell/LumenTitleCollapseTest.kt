// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.shell

import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

/** When the shell's bar takes over the large title of a place. */
class LumenTitleCollapseTest {
    private val bar = 100f

    @Test
    fun aPageThatIsStillLoadingDoesNotFlashItsTitleInTheBar() {
        assertFalse(LumenTitleCollapse.inBar(seen = false, titles = 0, titleMiddle = Float.NaN, barBottom = bar))
        assertFalse(LumenTitleCollapse.inBar(seen = true, titles = 1, titleMiddle = Float.NaN, barBottom = bar))
    }

    @Test
    fun theBarTakesTheTitleOnceItsMiddleIsPastTheBar() {
        assertFalse(LumenTitleCollapse.inBar(seen = true, titles = 1, titleMiddle = 140f, barBottom = bar))
        assertFalse(LumenTitleCollapse.inBar(seen = true, titles = 1, titleMiddle = 101f, barBottom = bar))
        assertTrue(LumenTitleCollapse.inBar(seen = true, titles = 1, titleMiddle = 100f, barBottom = bar))
        assertTrue(LumenTitleCollapse.inBar(seen = true, titles = 1, titleMiddle = -300f, barBottom = bar))
    }

    @Test
    fun aTitleTheListLetGoOfStaysInTheBar() {
        // Far down a lazy list the title is not composed any more; where it last was does not matter.
        assertTrue(LumenTitleCollapse.inBar(seen = true, titles = 0, titleMiddle = 140f, barBottom = bar))
    }

    @Test
    fun aPageWithoutALargeTitleLeavesItToTheBar() {
        val page = LumenTitleCollapses().of("empty folder")
        assertFalse(page.inBar)
        page.none()
        assertTrue(page.inBar)
        page.shown()
        page.at(140f)
        assertFalse(page.inBar)
    }

    @Test
    fun aPageStartsAgainAfterItLeft() {
        val pages = LumenTitleCollapses()
        val first = pages.of("notes")
        assertSame(first, pages.of("notes"))
        assertNotSame(first, pages.of("today"))
        first.shown()
        first.gone()
        assertTrue(first.inBar)
        pages.leave("notes")
        assertFalse(pages.of("notes").inBar)
    }
}
