// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.workspace

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import org.inkstead.app.ui.OpenDoc
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Scrolling through a notebook changes its page again and again. The tab keeps that page so it opens there again,
 * but the page was part of the workspace's Compose state, so every page change rebuilt the app around the editor:
 * the tabs, the document host and the editor screen (the phone emulator's trace of a scroll, 24 November 2026).
 */
class WorkspacePagesTest {

    private fun waitUntil(what: String, check: () -> Boolean) {
        val end = System.currentTimeMillis() + 5_000
        while (!check()) {
            assertTrue("timed out: $what", System.currentTimeMillis() < end)
            Thread.sleep(10)
        }
    }

    private fun state(store: WorkspaceStore) = WorkspaceState({ store }, CoroutineScope(Dispatchers.Unconfined), persistent = true)

    @Test
    fun aPageChangeIsSavedWithoutChangingTheWorkspaceState() {
        val store = MemoryWorkspaceStore()
        val state = state(store)
        state.open(OpenDoc.Notebook("nb", "A.ink"))
        waitUntil("the tab is saved") { store.load().tabs.size == 1 }
        val before = state.workspace

        state.setPage("A.ink", "p7")
        state.setPage("A.ink", "p8")

        assertSame("a page change rebuilt the app around the editor", before, state.workspace)
        waitUntil("the page is saved") { store.load().tabs.firstOrNull()?.page == "p8" }
    }

    @Test
    fun theLastPageStaysSavedWhenTabsChange() {
        val store = MemoryWorkspaceStore()
        val state = state(store)
        state.open(OpenDoc.Notebook("nb", "A.ink"))
        state.setPage("A.ink", "p7")
        state.open(OpenDoc.Notebook("nb2", "B.ink"))
        waitUntil("both tabs are saved") { store.load().tabs.size == 2 }
        waitUntil("A's page is saved with the new tab") { store.load().tabs.firstOrNull { it.path == "A.ink" }?.page == "p7" }
        // Closing a tab forgets its page.
        state.close("A.ink")
        waitUntil("A is closed") { store.load().tabs.size == 1 }
        state.open(OpenDoc.Notebook("nb", "A.ink"))
        waitUntil("A is open again") { store.load().tabs.size == 2 }
        assertEquals(null, store.load().tabs.first { it.path == "A.ink" }.page)
    }

    /** A store whose saves wait until [release]: a page can change while one runs. */
    private class SlowStore : WorkspaceStore {
        private val inner = MemoryWorkspaceStore()
        val waiting = java.util.concurrent.CountDownLatch(1)
        @Volatile var block = false
        override fun load(): Workspace = inner.load()
        override fun save(workspace: Workspace): Workspace {
            if (block) waiting.await(5, java.util.concurrent.TimeUnit.SECONDS)
            return inner.save(workspace)
        }
        fun release() = waiting.countDown()
    }

    @Test
    fun aPageChangeWhileASaveRunsLeavesTheStateAlone() {
        val store = SlowStore()
        val state = state(store)
        state.open(OpenDoc.Notebook("nb", "A.ink"))
        waitUntil("the tab is saved") { store.load().tabs.size == 1 }
        val before = state.workspace
        store.block = true
        state.setPage("A.ink", "p7")
        // The save of p7 waits in the store; the page changes again meanwhile.
        Thread.sleep(100)
        state.setPage("A.ink", "p8")
        store.release()
        waitUntil("p8 is saved") { store.load().tabs.firstOrNull()?.page == "p8" }
        Thread.sleep(50)
        assertSame("a save that came back after another page change replaced the workspace", before, state.workspace)
    }

    @Test
    fun openingAnOpenTabOnAnotherPageSavesThatPage() {
        val store = MemoryWorkspaceStore()
        val state = state(store)
        state.open(OpenDoc.Notebook("nb", "A.ink"))
        state.setPage("A.ink", "p7")
        waitUntil("p7 is saved") { store.load().tabs.firstOrNull()?.page == "p7" }
        // A search hit opens the same notebook on another page.
        state.open(OpenDoc.Notebook("nb", "A.ink", "p2"))
        waitUntil("p2 is saved") { store.load().tabs.firstOrNull()?.page == "p2" }
    }
}
