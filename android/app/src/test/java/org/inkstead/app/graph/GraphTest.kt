// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.graph

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The local graph (MD-22): the stub walks links like the core, and the viewport fits and zooms. */
class GraphTest {
    private val lib: InkLibraryHandle = StubCore().openLibrary("test", null)

    private fun note(title: String, text: String) {
        val note = lib.openNote(lib.createNote("", title).path)
        note.setText(text)
        note.save()
    }

    @Test
    fun stubFollowsLinksBothWays() {
        note("Cells", "See [[Membrane]] and [[Organelles]].")
        note("Membrane", "Part of [[Cells]]. Made of [[Proteins]].")
        note("Proteins", "Chains.")
        note("Lecture", "Today: [[Cells]].")

        val one = StubGraph(lib).localGraph("Cells.md", GraphOptions())
        assertEquals("Cells.md", one.nodes.first().path)
        assertEquals(setOf("Cells.md", "Membrane.md", "Organelles", "Lecture.md"), one.nodes.map { it.path }.toSet())
        assertEquals(GraphNodeKind.Missing, one.nodes.single { it.path == "Organelles" }.kind)
        val membrane = one.nodes.indexOfFirst { it.path == "Membrane.md" }
        assertTrue(one.edges.any { it.from == 0 && it.to == membrane && it.both })

        val two = StubGraph(lib).localGraph("Cells.md", GraphOptions(depth = 2, showMissing = false))
        assertTrue(two.nodes.any { it.path == "Proteins.md" })
        assertFalse(two.nodes.any { it.kind == GraphNodeKind.Missing })
    }

    @Test
    fun optionsKeepDepthAndDeadLinksOnly() {
        val json = GraphOptions(depth = 3, showMissing = false, tags = listOf("biology")).toJson()
        assertEquals(GraphOptions(depth = 3, showMissing = false), GraphOptions.fromJson(json))
        assertEquals(GraphOptions(), GraphOptions.fromJson(null))
        assertEquals(3, GraphOptions.fromJson("""{"depth":9}""").depth)
    }

    @Test
    fun viewportFitsAndZoomsAroundTheFingers() {
        val nodes = listOf(
            GraphNode("a", "a", GraphNodeKind.Note, 0, false, false, 1, 0f, 0f),
            GraphNode("b", "b", GraphNodeKind.Note, 1, false, false, 1, 200f, 100f),
        )
        val view = GraphViewport.of(nodes, 400f, 300f, 1f)
        for (n in nodes) {
            assertTrue(view.x(n.x) in 47.5f..352.5f)
            assertTrue(view.y(n.y) in 0f..300f)
        }
        val zoomed = view.zoomed(2f, 120f, 90f)
        assertEquals(2f, zoomed.zoom)
        assertEquals((view.x(200f) - 120f) * 2, zoomed.x(200f) - 120f, 0.001f)
        assertEquals((view.y(100f) - 90f) * 2, zoomed.y(100f) - 90f, 0.001f)
    }
}
