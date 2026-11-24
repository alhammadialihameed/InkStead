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
        waitUntil("the page is saved") { store.load().tabs.first().page == "p8" }
    }

    @Test
    fun theLastPageStaysSavedWhenTabsChange() {
        val store = MemoryWorkspaceStore()
        val state = state(store)
        state.open(OpenDoc.Notebook("nb", "A.ink"))
        state.setPage("A.ink", "p7")
        state.open(OpenDoc.Notebook("nb2", "B.ink"))
        waitUntil("both tabs are saved") { store.load().tabs.size == 2 }
        waitUntil("A's page is saved with the new tab") { store.load().tabs.first { it.path == "A.ink" }.page == "p7" }
        // Closing a tab forgets its page.
        state.close("A.ink")
        waitUntil("A is closed") { store.load().tabs.size == 1 }
        state.open(OpenDoc.Notebook("nb", "A.ink"))
        waitUntil("A is open again") { store.load().tabs.size == 2 }
        assertEquals(null, store.load().tabs.first { it.path == "A.ink" }.page)
    }
}
