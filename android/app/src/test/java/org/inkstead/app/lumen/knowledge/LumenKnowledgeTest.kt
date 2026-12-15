// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.knowledge

import androidx.compose.ui.graphics.Color
import java.io.File
import org.inkstead.app.graph.GraphNode
import org.inkstead.app.graph.GraphNodeKind
import org.inkstead.app.graph.GraphEdge
import org.inkstead.app.graph.NoteGraph
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LumenKnowledgeTest {
    @Test
    fun theFlagIsIndependentAndIncludedInAll() {
        val flags = LumenFlags({ "false" }, { _, _ -> }, debugBuild = true)
        assertFalse(flags.knowledge)
        flags.set(LumenArea.ExtraPlaces, true)
        assertFalse(flags.knowledge)
        flags.set(LumenArea.Knowledge, true)
        assertTrue(flags.knowledge)
        assertTrue(LumenArea.Knowledge in LumenFlags.ALL_FOR_THIS_RUN)
        assertEquals(setOf(LumenArea.Knowledge), LumenFlags.areasIn("lumen.knowledge"))
    }

    @Test fun portraitKeepsTheSummaryBelowTheGraph() {
        assertTrue(org.inkstead.app.knowledge.stackGraph(900f, 1300f))
        assertTrue(org.inkstead.app.knowledge.stackGraph(720f, 600f))
        assertFalse(org.inkstead.app.knowledge.stackGraph(960f, 720f))
    }

    private fun node(i: Int) = GraphNode(
        "$i.md", "Topic $i", GraphNodeKind.Note, if (i == 0) 0 else 1,
        false, false, 1, (i % 20) * 55f, (i / 20) * 110f,
    )

    @Test fun lockedEndpointsDisappearFromTheListCountsAndEdges() {
        val graph = NoteGraph(
            nodes = listOf(node(0), node(1).copy(locked = true), node(2), node(3).copy(titleHidden = true), node(4)),
            edges = (1..4).map { GraphEdge(0, it, false) }, folders = listOf("private", "public"),
        )
        val visible = graph.visibleGraph { it == "4.md" || it == "private" }
        assertEquals(listOf("0.md", "2.md"), visible.nodes.map { it.path })
        assertEquals(listOf(GraphEdge(0, 1, false)), visible.edges)
        assertEquals(listOf(1, 1), visible.nodes.map { it.links })
        assertEquals(listOf("public"), visible.folders)
        assertEquals(NoteGraph(), graph.visibleGraph { it == "0.md" })
    }

    @Test fun captionsAvoidAllThreeHundredMarksAndRemainStable() {
        val graph = NoteGraph(nodes = List(300, ::node))
        for (scale in listOf(1f, 2f)) {
            val scene = graphScene(graph, 1200f, 1800f, scale, "Daily")
            assertEquals(scene, graphScene(graph, 1200f, 1800f, scale, "Daily"))
            val labels = scene.captions.filterNotNull()
            assertTrue(labels.isNotEmpty())
            labels.forEachIndexed { index, box ->
                assertFalse(labels.take(index).any { it.overlaps(box) })
                scene.points.forEachIndexed { i, point ->
                    assertFalse(box.inflate(if (i == 0) 23.9f else 11.9f).contains(point))
                }
            }
        }
    }

    @Test fun onlyNotesInTheDailyFolderGetTheCalendarMark() {
        val graph = NoteGraph(nodes = listOf(
            node(0).copy(path = "Daily/2026-10-12.md"),
            node(1).copy(path = "Other/2026-10-12.md"),
            node(2).copy(path = "Daily/2026-10-13.pdf", kind = GraphNodeKind.File),
        ))
        assertEquals(setOf("Daily/2026-10-12.md"), graphScene(graph, 350f, 380f, 1f, "Daily").daily)
    }

    @Test
    fun graphMarksMatchTheirLegend() {
        assertEquals(17f, graphRadius(true))
        assertEquals(9f, graphRadius(false))
        val kinds = org.inkstead.app.graph.GraphNodeKind.entries
        assertEquals(kinds.size, kinds.map { it.label() }.distinct().size)
    }

    @Test
    fun presentationDoesNotReachTheLibraryOrSecrets() {
        val files = File("src/main/java/org/inkstead/app/lumen/knowledge").walkTopDown().filter { it.extension == "kt" }.toList()
        assertTrue(files.isNotEmpty())
        val forbidden = listOf(
            "InkRepository", "InkLibraryHandle", "InkCore", "CoreBridge", "GraphBridge", "KnowledgeBridge", "GraphApi",
            "org.inkstead.core", "SharedPreferences", "java.io", "java.net", "okhttp", "KeyStore", "SecretStore", "javax.crypto",
            "deleteTrash(", "emptyTrash(", "restoreTrash(", "BackupModel", "EncryptionModel", "CrashCenter",
        )
        for (file in files) {
            val code = file.readText()
            for (word in forbidden) assertFalse("${file.name} uses $word", word in code)
        }
    }

    @Test
    fun dailyNotesSplitsIntoTwoColumnsOnWideTablets() {
        assertFalse(splitDaily(412f))
        assertFalse(splitDaily(800f))
        assertTrue(splitDaily(840f))
        assertTrue(splitDaily(1280f))
    }

    @Test
    fun dailyPreviewRendersWikilinksWithoutRawBracketsAndStylesThem() {
        val formatted = formatDailyPreview("Review [[Waves]] and [[Ch3|Kinetic theory]] before seminar.", Color.Blue)
        assertEquals("Review Waves and Kinetic theory before seminar.", formatted.text)
        assertEquals(2, formatted.spanStyles.size)
        val first = formatted.spanStyles[0]
        assertEquals("Waves", formatted.text.substring(first.start, first.end))
        assertEquals(Color.Blue, first.item.color)
        val second = formatted.spanStyles[1]
        assertEquals("Kinetic theory", formatted.text.substring(second.start, second.end))
        assertEquals(Color.Blue, second.item.color)
    }
}
