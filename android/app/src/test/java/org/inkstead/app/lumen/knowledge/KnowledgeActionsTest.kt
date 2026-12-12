// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.knowledge

import java.io.StringWriter
import org.inkstead.app.knowledge.BaseCsv
import org.inkstead.app.knowledge.BaseLook
import org.inkstead.app.knowledge.BaseRow
import org.inkstead.app.library.DailyPreview
import org.inkstead.app.library.ReadingPlace
import org.inkstead.app.library.TagChanges
import org.inkstead.app.library.DatabaseList
import org.inkstead.app.library.DatabaseSource
import org.junit.Assert.*
import org.junit.Test

class KnowledgeActionsTest {
    @Test fun noFractionIsNotZeroAndPagesStartAtOne() {
        val notebook = ReadingPlace(0, 3, null)
        assertEquals(1, notebook.pageNumber)
        assertNull(notebook.progress)
        assertNull(notebook.copy(page = 3).pageNumber)
        assertEquals(0.25, ReadingPlace(null, null, 0.25).progress!!, 0.0)
    }

    @Test fun onlyAnUnlockedMissingDayCanBeCreated() {
        val missing = DailyPreview(null, false, "", 2, 1, listOf("Seminar"))
        assertTrue(missing.canCreate)
        assertFalse(missing.copy(locked = true).canCreate)
        assertFalse(missing.copy(path = "today.md").canCreate)
    }

    @Test fun unsupportedSourcesKeepTheirFilePath() {
        assertEquals("a#b.md", DatabaseSource("a#b.md#1", emptyList()).path)
        assertEquals("a#b.base", DatabaseSource("a#b.base", emptyList()).path)
        assertTrue(DatabaseList(emptyList(), 0, 1).hasSkipped)
        assertFalse(DatabaseList(emptyList(), 0, 0).hasSkipped)
    }

    @Test fun csvIncludesOnlyShownRowsAndColumns() {
        val columns = listOf("file.name", "note.hidden", "note.text")
        val rows = listOf(
            BaseRow("a", listOf("Selected", "secret", "a,\"b\"\r\nملاحظة")),
            BaseRow("b", listOf("Other", "secret", "excluded")),
        )
        val shown = BaseLook.filter(rows, columns, emptyList(), "selected")
        val writer = StringWriter()
        BaseCsv(listOf("Name", "Hidden", "Tekst"), listOf(0, 2), shown).writeTo(writer)
        assertEquals("\"Name\",\"Tekst\"\r\n\"Selected\",\"a,\"\"b\"\"\r\nملاحظة\"\r\n", writer.toString())
    }

    @Test fun formulasAreTextEvenInHeadersAndAfterWhitespace() {
        val values = listOf("=1", "+2", "-3", "@cmd", "\t =1")
        val out = StringWriter()
        BaseCsv(values, values.indices.toList(), listOf(BaseRow("a", values))).writeTo(out)
        assertEquals("\"'=1\",\"'+2\",\"'-3\",\"'@cmd\",\"'\t =1\"\r\n".repeat(2), out.toString())
    }

    @Test fun lockedAndFailedNotesAreBothSkipped() {
        val result = TagChanges(3, listOf("one"), listOf("two"), listOf("three"))
        assertEquals(2, result.skipped)
    }
}
