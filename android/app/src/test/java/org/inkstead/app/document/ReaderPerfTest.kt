// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

/** The pieces that keep a long PDF fast: lazy page sizes, prefetch, the render queue, staged search. */
class ReaderPerfTest {
    /** Counts the core calls a [DocumentNotebook] makes. */
    private class Counting(private val inner: DocumentHandle) : DocumentHandle by inner {
        var sizeCalls = 0
        var inkOpens = 0

        override fun pageSize(page: Int): DocSize {
            sizeCalls++
            return if (page == 1) DocSize(842f, 595f) else inner.pageSize(page)
        }

        override fun openInkPage(page: Int): org.inkstead.app.ink.InkPageHandle {
            inkOpens++
            return inner.openInkPage(page)
        }
    }

    @Test
    fun pagesDoNotReadEverySize() {
        val doc = Counting(StubDocument("Long.pdf"))
        val nb = DocumentNotebook(doc)
        val pages = nb.pages()
        assertEquals(3, pages.size)
        // Only the first page is read; the others are guessed from it.
        assertEquals(1, doc.sizeCalls)
        assertEquals(pages[0].width, pages[1].width, 0f)
        assertFalse(nb.allSizesKnown)
        assertNull(nb.sizesInOrder())
        // The real size comes when the page is needed, once.
        assertEquals(842f, nb.pageSize(1).width, 0f)
        nb.pageSize(1)
        assertEquals(2, doc.sizeCalls)
        assertEquals(842f, nb.pages()[1].width, 0f)
        nb.fillAll()
        assertTrue(nb.allSizesKnown)
        assertEquals(3, nb.sizesInOrder()!!.size)
    }

    @Test
    fun preloadedSizesNeedNoCoreCalls() {
        val doc = Counting(StubDocument("Cached.pdf"))
        val nb = DocumentNotebook(doc)
        val sizes = listOf(DocSize(100f, 200f), DocSize(300f, 400f), DocSize(500f, 600f))
        nb.preloadSizes(sizes.take(2)) // wrong count: ignored
        assertFalse(nb.allSizesKnown)
        nb.preloadSizes(sizes)
        assertTrue(nb.allSizesKnown)
        assertEquals(listOf(100f, 300f, 500f), nb.pages().map { it.width })
        assertEquals(0, doc.sizeCalls)
        assertEquals(DocSize(300f, 400f), nb.sizeOrGuess(1))
    }

    @Test
    fun prefetchedInkPageIsTakenOnce() {
        val doc = Counting(StubDocument("Prefetch.pdf"))
        val nb = DocumentNotebook(doc)
        nb.prefetchPage(1)
        nb.prefetchPage(1)
        nb.prefetchPage(7) // out of range
        assertEquals(1, doc.inkOpens)
        val first = nb.openPage(DocumentNotebook.pageId(1))
        assertEquals(1, doc.inkOpens)
        // The second open is a new one: the editor keeps the handle it got.
        val second = nb.openPage(DocumentNotebook.pageId(1))
        assertEquals(2, doc.inkOpens)
        assertTrue(first !== second)
        assertSame(first, first)
    }

    @Test
    fun pageSizesRoundTrip() {
        val sizes = listOf(DocSize(595f, 842f), DocSize(842.5f, 595.25f))
        val bytes = PageSizes.encode(sizes)
        assertEquals(sizes, PageSizes.decode(bytes, 2))
        assertNull(PageSizes.decode(bytes, 3))
        assertNull(PageSizes.decode(bytes.copyOf(bytes.size - 1), 2))
        assertNull(PageSizes.decode(PageSizes.encode(listOf(DocSize(0f, 10f))), 1))
    }

    @Test
    fun renderQueueRunsScreenFirstNewestFirst() {
        val q = RenderQueue<String>()
        q.push("prefetch-next", RenderQueue.Priority.Prefetch)
        q.push("tile-a", RenderQueue.Priority.Tile)
        q.push("tile-b", RenderQueue.Priority.Tile)
        q.push("preview", RenderQueue.Priority.Preview)
        // Asking again for a waiting job with a higher priority moves it up.
        q.push("prefetch-next", RenderQueue.Priority.Preview)
        assertEquals(4, q.size)
        assertEquals("prefetch-next", q.pop())
        assertEquals("preview", q.pop())
        assertEquals("tile-b", q.pop())
        // A lower priority does not move a job down.
        q.push("tile-a", RenderQueue.Priority.Prefetch)
        q.push("other", RenderQueue.Priority.Prefetch)
        assertEquals("tile-a", q.pop())
        assertEquals(1, q.retain { it != "other" })
        assertTrue(q.isEmpty())
        assertNull(q.pop())
    }

    @Test
    fun searchStagesGrowAndStopAtTheEnd() {
        assertEquals(listOf(1, 25, 100, 500), SearchStages.limits(500))
        assertEquals(listOf(1, 10), SearchStages.limits(10))
        assertEquals(listOf(1), SearchStages.limits(1))
        // Fewer hits than asked for: the whole document was read.
        assertTrue(SearchStages.isComplete(25, 3, 500))
        assertFalse(SearchStages.isComplete(25, 25, 500))
        assertTrue(SearchStages.isComplete(500, 500, 500))
    }
}
