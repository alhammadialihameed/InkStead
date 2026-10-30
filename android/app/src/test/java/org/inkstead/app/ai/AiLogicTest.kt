// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AiLogicTest {
    @Test
    fun missingAdapterMeansNoAi() {
        // Without bindings that carry the M5 AI API, NativeAi is not compiled and every AI entry
        // point stays hidden.
        assertNull(AiBridge.load("org.inkstead.app.core.NoSuchAi"))
        assertNull(AiBridge.load("java.lang.String"))
    }

    @Test
    fun summaryGoesAfterFrontMatterAndTitle() {
        assertEquals(0, AiLogic.insertOffset("Just text\n"))
        assertEquals(8, AiLogic.insertOffset("# Title\nBody\n"))
        val text = "---\ntags: [a]\n---\n# Title\nBody"
        assertEquals("---\ntags: [a]\n---\n# Title\n".length, AiLogic.insertOffset(text))
        assertEquals("---\nx: 1\n---\n".length, AiLogic.insertOffset("---\nx: 1\n---\nBody"))
    }

    @Test
    fun insertedBlockIsSeparatedByBlankLines() {
        assertEquals("## Summary\n\n", AiLogic.insertBlock("## Summary\n", "Body", 0))
        assertEquals("\n## Summary\n\n", AiLogic.insertBlock("## Summary", "# Title\nBody", 8))
        assertEquals("\n\n## Summary\n\n", AiLogic.insertBlock("## Summary", "# Title", 7))
    }

    @Test
    fun rightToLeftWhenMostLettersAreArabic() {
        assertTrue(AiLogic.isMostlyRtl("الخلية هي وحدة الحياة (cell)"))
        assertFalse(AiLogic.isMostlyRtl("The cell is the unit of life (الخلية)"))
        assertFalse(AiLogic.isMostlyRtl("123 456"))
    }

    @Test
    fun namesAndClocks() {
        assertEquals("Cells", AiLogic.stem("Biology/Cells.md"))
        assertEquals("Lab", AiLogic.stem("Lab.ink"))
        assertEquals("Biology", AiLogic.parent("Biology/Cells.md"))
        assertEquals("", AiLogic.parent("Cells.md"))
        assertEquals("12:34", AiLogic.clock(754_000))
        assertEquals("1:02:03", AiLogic.clock(3_723_000))
        assertEquals("Biology.ink", AiLogic.notebookOfRecording("Biology.ink/audio/r_1.m4a"))
        assertNull(AiLogic.notebookOfRecording("audio/r_1.m4a"))
    }

    @Test
    fun exclusionFieldsParse() {
        assertEquals(listOf("private", "work"), AiLogic.parseTags("#private, #work #private"))
        assertEquals(listOf("Diary", "Health/Notes"), AiLogic.parseFolders("Diary, /Health/Notes/"))
    }

    @Test
    fun sourceCardsOpenTheirSpot() {
        fun passage(anchor: Anchor, path: String) =
            Passage("c1", 1, path, SourceKind.Note, anchor, "", "text", 1, true)
        val page = AiLogic.linkOf(passage(Anchor(AnchorKind.Page, pageId = "p-1", page = 2), "Lab.ink"))
        assertEquals("page", page.kind)
        assertEquals("p-1", page.pageId)
        val doc = AiLogic.linkOf(passage(Anchor(AnchorKind.DocPage, page = 4), "Paper.pdf"))
        assertEquals("document", doc.kind)
        assertEquals(4, doc.page)
        val time = AiLogic.linkOf(passage(Anchor(AnchorKind.Time, recording = "Lab.ink/audio/r_1.m4a", atMs = 5000), "Lab.ink/audio/r_1.m4a"))
        assertEquals("Lab.ink", time.path)
        val note = AiLogic.linkOf(passage(Anchor(AnchorKind.Line, line = 3, heading = "Cells"), "Biology.md"))
        assertEquals("note", note.kind)
        assertEquals("Cells", note.heading)
    }

    @Test
    fun engineKindsRoundTrip() {
        EngineKind.entries.forEach { assertEquals(it, EngineKind.of(it.key)) }
        assertEquals(EngineKind.Off, EngineKind.of("something-else"))
        assertTrue(EngineKind.OwnKey.isExternal)
        assertFalse(EngineKind.Local.isExternal)
    }
}
