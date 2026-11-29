// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.graph

import org.junit.Assert.assertEquals
import org.junit.Test

/** Owner-kept rows, flow 3: the graph's filters for daily notes, handwriting pages and PDFs and files. */
class GraphKindsTest {
    private fun node(path: String, kind: GraphNodeKind, depth: Int = 1) = GraphNode(path, path, kind, depth, false, false, 1, 0f, 0f)

    private val graph = NoteGraph(
        nodes = listOf(
            node("Physics/Waves.md", GraphNodeKind.Note, depth = 0),
            node("Daily notes/2026-11-29.md", GraphNodeKind.Note),
            node("Physics/Lab.ink", GraphNodeKind.Notebook),
            node("Physics/Mechanics.pdf", GraphNodeKind.File),
            node("Physics/Tides.md", GraphNodeKind.Note),
        ),
        edges = listOf(GraphEdge(0, 1, false), GraphEdge(0, 2, false), GraphEdge(0, 3, false), GraphEdge(0, 4, true), GraphEdge(2, 4, false)),
    )

    @Test
    fun everythingShowsByDefault() {
        assertEquals(graph, graph.withKinds(GraphOptions(), "Daily notes"))
    }

    @Test
    fun hiddenKindsLeaveWithTheirLinks() {
        val g = graph.withKinds(GraphOptions(showDaily = false, showFiles = false), "Daily notes")
        assertEquals(listOf("Physics/Waves.md", "Physics/Lab.ink", "Physics/Tides.md"), g.nodes.map { it.path })
        assertEquals(listOf(GraphEdge(0, 1, false), GraphEdge(0, 2, true), GraphEdge(1, 2, false)), g.edges)
    }

    @Test
    fun aDailyNoteIsKnownByItsDateNameOutsideTheFolderToo() {
        val g = NoteGraph(listOf(node("Waves.md", GraphNodeKind.Note, 0), node("2026-11-28.md", GraphNodeKind.Note)), listOf(GraphEdge(0, 1, false)))
        assertEquals(1, g.withKinds(GraphOptions(showDaily = false), "").nodes.size)
        // The note itself stays even when it is a daily note.
        assertEquals(1, NoteGraph(listOf(node("2026-11-29.md", GraphNodeKind.Note, 0))).withKinds(GraphOptions(showDaily = false), "").nodes.size)
    }
}
