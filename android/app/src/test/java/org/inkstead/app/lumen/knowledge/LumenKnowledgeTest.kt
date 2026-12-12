// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.knowledge

import java.io.File
import org.inkstead.app.knowledge.LinkLayout
import org.inkstead.app.knowledge.linkLayout
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LumenKnowledgeTest {
    @Test
    fun theFlagIsIndependentAndIncludedInAll() {
        val flags = LumenFlags({ null }, { _, _ -> }, debugBuild = true)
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

    @Test fun eitherPhoneSectionExpandsToTheSamePair() {
        assertEquals(LinkLayout.Graph, linkLayout(false, false))
        assertEquals(LinkLayout.Mentions, linkLayout(false, true))
        assertEquals(LinkLayout.Both, linkLayout(true, false))
        assertEquals(LinkLayout.Both, linkLayout(true, true))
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
}
