// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.workspace

import org.inkstead.app.ui.OpenDoc
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The tabs, the split view and the floating window (M9). */
class WorkspaceTest {
    private fun of(vararg paths: String) = paths.fold(Workspace()) { w, p -> w.open(p) }

    private fun Workspace.paths() = tabs.map { it.path }

    @Test
    fun relocationKeepsOrderSelectionSplitAndGroups() {
        val w = of("a.md", "b.md", "c.md").copy(
            active = 2, split = 1, pip = 0,
            groups = listOf(WorkspaceTabGroup("g", "Notes", listOf("a.md", "b.md"))),
        )
        val moved = w.relocated("b.md", "x.md").relocated("x.md", "Folder/x.md")
        assertEquals(listOf("a.md", "Folder/x.md", "c.md"), moved.paths())
        assertEquals(listOf("a.md", "Folder/x.md"), moved.groups.single().paths)
        assertEquals(w, moved.relocated("Folder/x.md", "b.md"))
        assertEquals(w, w.relocated("missing.md", "x.md"))
        assertEquals(listOf("a.md", "c.md"), w.relocated("b.md", "c.md").paths())
    }

    @Test
    fun openingAddsATabInFrontOrActivatesItsTab() {
        val w = of("a.md", "b.ink", "c.pdf")
        assertEquals(listOf("a.md", "b.ink", "c.pdf"), w.paths())
        assertEquals(2, w.active)
        val again = w.open("a.md")
        assertEquals(3, again.tabs.size)
        assertEquals(0, again.active)
        // A page given with it replaces the tab's page.
        assertEquals("p-2", w.open("b.ink", "p-2").activeTab?.page)
    }

    @Test
    fun closingTheTabInFrontBringsTheRightNeighbourElseTheLeft() {
        val w = of("a", "b", "c").activate(1)
        val closed = w.close(1)
        assertEquals(listOf("a", "c"), closed.paths())
        assertEquals("c", closed.activeTab?.path)
        val last = of("a", "b", "c").close(2)
        assertEquals("b", last.activeTab?.path)
        // Closing a tab behind keeps the one in front.
        val behind = of("a", "b", "c").close(0)
        assertEquals("c", behind.activeTab?.path)
        // Closing the last tab leaves none.
        assertTrue(of("a").close(0).isEmpty)
    }

    @Test
    fun closeOthersKeepsOneTab() {
        val w = of("a", "b", "c").openBeside(0).float(1).closeOthers(1)
        assertEquals(listOf("b"), w.paths())
        assertEquals(0, w.active)
        assertNull(w.split)
        assertNull(w.pip)
    }

    @Test
    fun openBesideSplitsAndTappingTheSplitTabSwaps() {
        val w = of("a", "b", "c").activate(0).openBeside(2)
        assertEquals(0, w.active)
        assertEquals(2, w.split)
        val swapped = w.activate(2)
        assertEquals(2, swapped.active)
        assertEquals(0, swapped.split)
        assertEquals(swapped, w.swap())
        assertNull(w.closeSplit().split)
        // The tab in front opened beside: its neighbour takes the front.
        val self = of("a", "b").activate(0).openBeside(0)
        assertEquals(1, self.active)
        assertEquals(0, self.split)
        // One tab cannot split.
        assertNull(of("a").openBeside(0).split)
    }

    @Test
    fun closingAPaneOfTheSplit() {
        val w = of("a", "b", "c").activate(0).openBeside(1)
        val trailing = w.close(1)
        assertNull(trailing.split)
        assertEquals("a", trailing.activeTab?.path)
        // Closing the leading pane: the neighbour that is not beside comes to the front.
        val leading = w.close(0)
        assertEquals("c", leading.activeTab?.path)
        assertEquals("b", leading.splitTab?.path)
        // With only the split tab left, it takes the front.
        val two = of("a", "b").activate(0).openBeside(1).close(0)
        assertEquals("b", two.activeTab?.path)
        assertNull(two.split)
    }

    @Test
    fun floatingAndBringingToFront() {
        val w = of("a", "b", "c").activate(0).float(2)
        assertEquals(2, w.pip)
        assertEquals(0, w.active)
        // Tapping the floating tab brings it out of its window.
        val tapped = w.activate(2)
        assertEquals(2, tapped.active)
        assertNull(tapped.pip)
        assertEquals(tapped, w.pipToFront())
        assertNull(w.unfloat().pip)
        assertEquals(3, w.unfloat().tabs.size)
        // Floating the split tab ends the split.
        val split = of("a", "b", "c").activate(0).openBeside(1).float(1)
        assertNull(split.split)
        assertEquals(1, split.pip)
        // Floating the tab in front: the split tab takes its place.
        val front = of("a", "b", "c").activate(0).openBeside(1).float(0)
        assertEquals(1, front.active)
        assertNull(front.split)
        assertEquals(0, front.pip)
        // The only tab does not float.
        assertNull(of("a").float(0).pip)
        // Opening the floating tab beside moves it into the pane.
        val beside = w.openBeside(2)
        assertEquals(2, beside.split)
        assertNull(beside.pip)
    }

    @Test
    fun closingKeepsIndicesPointingAtTheSameTabs() {
        val w = of("a", "b", "c", "d").activate(3).openBeside(2).float(1)
        val closed = w.close(0)
        assertEquals("d", closed.activeTab?.path)
        assertEquals("c", closed.splitTab?.path)
        assertEquals("b", closed.pipTab?.path)
        val pipClosed = w.close(1)
        assertNull(pipClosed.pip)
        assertEquals("c", pipClosed.splitTab?.path)
    }

    @Test
    fun ratioIsClampedAndPagesAreKept() {
        assertEquals(0.8f, Workspace().withRatio(0.95f).splitRatio)
        assertEquals(0.2f, Workspace().withRatio(0.05f).splitRatio)
        val w = of("a.ink").withPage("a.ink", "p-7")
        assertEquals("p-7", w.tabs[0].page)
        assertEquals(w, w.withPage("missing", "p"))
    }

    @Test
    fun normalizedMergesRepeatsAndRepairsIndices() {
        val raw = Workspace(
            tabs = listOf(WorkspaceTab("a"), WorkspaceTab("b"), WorkspaceTab("a"), WorkspaceTab("")),
            active = 2,
            split = 0,
            splitRatio = 0.9f,
            pip = 7,
        )
        val n = raw.normalized()
        assertEquals(listOf("a", "b"), n.paths())
        assertEquals(0, n.active)
        // The split pointed at the tab in front, the window out of range.
        assertNull(n.split)
        assertNull(n.pip)
        assertEquals(0.8f, n.splitRatio)
    }

    @Test
    fun atMostMaxTabsDroppingTheLeftmostNotOnScreen() {
        var w = Workspace()
        for (i in 0 until Workspace.MAX_TABS) w = w.open("t$i")
        w = w.activate(0).openBeside(1)
        w = w.open("new")
        assertEquals(Workspace.MAX_TABS, w.tabs.size)
        assertEquals("new", w.activeTab?.path)
        // t0 was in front before "new" came; t1 is beside, so it stays.
        assertFalse("t0" in w.paths())
        assertTrue("t2" in w.paths())
        assertEquals("t1", w.splitTab?.path)
    }

    @Test
    fun memoryStoreSavesNormalized() {
        val store = MemoryWorkspaceStore()
        val saved = store.save(Workspace(tabs = listOf(WorkspaceTab("a"), WorkspaceTab("a")), active = 1))
        assertEquals(1, saved.tabs.size)
        assertEquals(0, saved.active)
        assertEquals(saved, store.load())
    }

    @Test
    fun tabOfAScreen() {
        assertEquals("N.ink" to "p-1", WorkspaceState.tabOf(OpenDoc.Notebook("nb-1", "N.ink", "p-1")))
        assertEquals("a.md" to null, WorkspaceState.tabOf(OpenDoc.Note("a.md", 4)))
        assertEquals("b.pdf" to "3", WorkspaceState.tabOf(OpenDoc.Document("b.pdf", 3)))
        assertEquals("x.base" to null, WorkspaceState.tabOf(OpenDoc.Knowledge("base", "x.base")))
    }

    @Test
    fun tabNamesAndDropTypes() {
        assertEquals("Plan", tabName("Work/Plan.md"))
        assertEquals("Sketches", tabName("Sketches.ink"))
        assertEquals("Paper.pdf", tabName("Papers/Paper.pdf"))
        assertTrue(acceptsTypes(setOf(INKJ_MIME, "text/plain")))
        assertTrue(acceptsTypes(setOf("image/png")))
        assertFalse(acceptsTypes(setOf("application/zip")))
    }
}
