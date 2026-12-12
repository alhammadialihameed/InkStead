// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.knowledge

import java.io.StringWriter
import kotlinx.coroutines.runBlocking
import org.inkstead.app.knowledge.BaseCsv
import org.inkstead.app.knowledge.BaseLook
import org.inkstead.app.knowledge.BaseRow
import org.inkstead.app.library.TagCount
import org.inkstead.app.ui.RemovalReport
import org.inkstead.app.ui.exactTagCountAvailable
import org.inkstead.app.ui.removeFromNotes
import org.junit.Assert.*
import org.junit.Test

class KnowledgeActionsTest {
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

    @Test fun countExcludesAmbiguousParentTags() {
        val tags = listOf(TagCount("study", 3), TagCount("study/a", 1))
        assertFalse(exactTagCountAvailable("study", tags))
        assertTrue(exactTagCountAvailable("study/a", tags))
        assertFalse(exactTagCountAvailable("missing", tags))
    }

    @Test fun removalContinuesAndOnlyFailuresNeedRetrying() = runBlocking {
        val changed = mutableSetOf<String>()
        val paths = listOf("a", "locked", "b", "a")
        val first = removeFromNotes(paths) { check(it != "locked"); changed.add(it) }
        assertEquals(RemovalReport(2, listOf("locked")), first)
        assertEquals(RemovalReport(1, emptyList()), removeFromNotes(first.failed) { changed.add(it) })
        assertEquals(RemovalReport(0, emptyList()), removeFromNotes(paths) { changed.add(it) })
    }
}
