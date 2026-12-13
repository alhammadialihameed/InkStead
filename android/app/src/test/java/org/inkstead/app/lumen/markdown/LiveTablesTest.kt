// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import org.inkstead.app.knowledge.MdAlignment
import org.inkstead.app.knowledge.MdRange
import org.inkstead.app.knowledge.MdTable
import org.inkstead.app.knowledge.MdTableRow
import org.inkstead.app.library.MdSpan
import org.inkstead.app.library.MdSpanKind
import org.inkstead.app.library.TextChange
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

class LiveTablesTest {
    private val note = "مقدمة 🌊\n\n| Chapter | الحالة |\n| --- | --- |\n| Intro | مسودة |\n| Theory |  |\n\nend"

    /** The ranges the core gives for [note], written out by place so the test needs no native library. */
    private fun tableOf(text: String): MdTable {
        val start = text.indexOf("| Chapter")
        val end = text.indexOf("\n\nend")
        val rows = ArrayList<MdTableRow>()
        var at = start
        for ((i, line) in text.substring(start, end).split('\n').withIndex()) {
            if (i != 1) {
                val bars = line.indices.filter { line[it] == '|' }
                rows += MdTableRow(at, at + line.length, i == 0, bars.zipWithNext { a, b ->
                    val from = (a + 1 until b).firstOrNull { line[it] != ' ' } ?: (a + 2)
                    val to = (b - 1 downTo a + 1).firstOrNull { line[it] != ' ' }?.plus(1) ?: from
                    MdRange(at + from, at + to)
                })
            }
            at += line.length + 1
        }
        return MdTable(start, end, List(2) { MdAlignment.Unspecified }, rows)
    }

    private fun cells(text: String, table: MdTable) = table.rows.map { row -> row.cells.map { text.substring(it.start, it.end) } }

    @Test
    fun rangesFollowEditsAroundAndInsideCells() {
        val tables = NoteTables(note, listOf(tableOf(note)))
        assertEquals(listOf(listOf("Chapter", "الحالة"), listOf("Intro", "مسودة"), listOf("Theory", "")), cells(note, tables.tables.single()))
        for (next in listOf("More\n$note", note + " more", note.replace("Intro", "Intro 🌊 1"), note.replace("مسودة", "مسودة ثانية"), note.replace("Intro", "Int"), note.replace("Theory", "Theory or or"))) {
            val moved = tables.forText(next).tables.single()
            assertEquals(next, tableOf(next).copy(), moved)
        }
        assertSame(tables, tables.forText(note))
    }

    @Test
    fun undoingACellWithAPipeShowsTheNoteAgain() {
        // The core's grid of the note with an escaped pipe in a cell; the pipe's place counts as a letter here.
        val written = note.replace("مسودة", "جاهز ready \\| ok")
        val grid = tableOf(written.replace("\\|", "\\x"))
        val follower = TableFollower(NoteTables(written, listOf(grid)))
        assertEquals("جاهز ready \\| ok", cells(written, follower.at(written).tables.single())[1][1])
        // Undo: the grid follows the text back, or waits for the core; it never shows the undone words.
        val undone = follower.at(note).tables
        assertTrue(undone.isEmpty() || cells(note, undone.single()) == cells(note, tableOf(note)))
        // Redo: back to the parsed text with the pipe restores the grid at once.
        val redone = follower.at(written).tables
        assertEquals(1, redone.size)
        assertEquals("جاهز ready \\| ok", cells(written, redone.single())[1][1])
    }

    @Test
    fun aChangedStructureWaitsForTheCore() {
        val tables = NoteTables(note, listOf(tableOf(note)))
        for (next in listOf(note.replace("| Theory", "Theory"), note.replace("Intro", "In|tro"), note.replace("Intro", "In\ntro"), note.replace("| --- | --- |", "| --- |"))) {
            assertTrue(next, tables.forText(next).tables.isEmpty())
        }
    }

    @Test
    fun theFollowerKeepsATableThroughManySmallEdits() {
        val follower = TableFollower(NoteTables(note, listOf(tableOf(note))))
        var text = note
        for (i in 1..40) {
            text = if (i % 2 == 0) "x$text" else text.replace("Intro", "Intro$i")
            assertEquals(tableOf(text), follower.at(text).tables.single())
        }
    }

    @Test
    fun aCellReadsAsTypedAndOnlyWhatGoesBackExactly() {
        val cell = CellValue.of("a\\|b \\\\ c&#10;d")!!
        assertEquals("a|b \\ c\nd", cell.value)
        assertEquals(0, cell.offsetOf(0))
        assertEquals(1, cell.offsetOf(1))
        assertEquals(2, cell.offsetOf(3))
        assertEquals(cell.value.length, cell.offsetOf(15))
        assertEquals(8, cell.offsetOf(14))
        assertEquals("", CellValue.of("")!!.value)
        // The patch doubles a backslash, which would turn these into something else.
        for (source in listOf("\\*no\\*", "\$\\alpha\$", "end\\")) assertNull(source, CellValue.of(source))
    }

    @Test
    fun marksAndEscapesGoAndATapFindsItsPlaceInTheSource() {
        val source = "ألف **bold** a\\|b"
        val from = source.indexOf("**")
        val to = source.lastIndexOf("**")
        val styled = AnnotatedString.Builder(source).apply {
            addStyle(ParagraphStyle(lineHeight = 30.sp), 0, source.length)
            addStyle(SpanStyle(fontWeight = FontWeight.Bold), from, to + 2)
        }.toAnnotatedString()
        val shown = CellDisplay.of(styled, listOf(
            MdSpan(from, to + 2, MdSpanKind.Bold), MdSpan(from, from + 2, MdSpanKind.Syntax), MdSpan(to, to + 2, MdSpanKind.Syntax),
        ))
        assertEquals("ألف bold a|b", shown.text.text)
        assertTrue(shown.text.paragraphStyles.isEmpty())
        val bold = shown.text.spanStyles.single()
        assertEquals("bold", shown.text.text.substring(bold.start, bold.end))
        assertEquals(source.indexOf("bold"), shown.sourceAt(shown.text.text.indexOf("bold")))
        assertEquals(source.length - 1, shown.sourceAt(shown.text.text.length - 1))
        assertEquals(source.length, shown.sourceAt(shown.text.text.length))
    }

    /** A note with the editing on it; [edits] counts what would each be one Undo. */
    private inner class Open(var text: String = note, val safe: Boolean = true) {
        val edits = ArrayList<TextChange>()
        var refusals = 0
        val editing = LiveTableEditing(
            CoroutineScope(Dispatchers.Unconfined),
            { _, start, end, value -> if (safe) TextChange(start, end - start, value.replace("|", "\\|")) else null },
            Dispatchers.Unconfined,
        ).also { e ->
            e.text = { text }
            e.apply = { c ->
                edits += c
                text = text.replaceRange(c.start, c.start + c.len, c.inserted)
            }
            e.refused = { refusals++ }
        }

        fun cell(row: Int, column: Int) = tableOf(text).rows[row].cells[column]

        fun type(words: String) {
            val cell = editing.active!!
            for (i in 1..words.length) cell.field = TextFieldValue(words.substring(0, i), TextRange(i))
        }
    }

    @Test
    fun aCellIsOneEditHoweverMuchIsTyped() {
        val open = Open()
        assertTrue(open.editing.open(open.cell(1, 0)))
        open.type("Introduction")
        assertTrue("nothing goes into the note while typing", open.edits.isEmpty())
        open.editing.open(open.cell(1, 1))
        assertEquals(1, open.edits.size)
        open.type("نهائي final")
        open.editing.leave()
        assertEquals(2, open.edits.size)
        assertEquals(note.replace("Intro", "Introduction").replace("مسودة", "نهائي final"), open.text)
        // A look without a change is no edit.
        open.editing.open(open.cell(2, 0))
        open.editing.leave()
        assertEquals(2, open.edits.size)
        assertNull(open.editing.active)
    }

    @Test
    fun aTapPutsTheCaretWhereItWas() {
        val open = Open()
        open.editing.open(open.cell(1, 1), 3)
        assertEquals(TextRange(3), open.editing.active!!.field.selection)
        open.editing.open(open.cell(1, 0))
        assertEquals(TextRange(5), open.editing.active!!.field.selection)
    }

    @Test
    fun savingKeepsTheCellOpenAndTheNextEditIsCounted() {
        val open = Open()
        open.editing.open(open.cell(1, 0))
        open.type("Start")
        open.editing.flush(keep = true)
        assertNotNull(open.editing.active)
        open.editing.flush(keep = true)
        assertEquals(1, open.edits.size)
        open.type("Start 2")
        open.editing.flush()
        assertEquals(note.replace("Intro", "Start 2"), open.text)
        assertNull(open.editing.active)
    }

    @Test
    fun aTableWaitingForTheCoreKeepsItsPlace() {
        val tables = NoteTables(note, listOf(tableOf(note)))
        val next = note.replace("Intro", "a\\|b")
        val moved = tables.forText(next)
        assertTrue("the grid waits for the core", moved.tables.isEmpty())
        val table = tableOf(note)
        assertEquals(listOf(table.start..table.end - 1), moved.bounds)
        // Back to the parsed text: the place is the parsed one again.
        assertEquals(listOf(table.start..table.end), moved.forText(note).bounds)
    }

    @Test
    fun savingATrailingSpaceClosesTheCellAndKeepsTheWords() {
        val open = Open()
        open.editing.open(open.cell(1, 0))
        open.type("New ")
        open.editing.flush(keep = true)
        // The core's cell would not end after the space: the cell closes instead of refusing the next edit.
        assertNull(open.editing.active)
        assertEquals(note.replace("Intro", "New "), open.text)
    }

    @Test
    fun anEditFromAnotherDeviceMovesTheOpenCell() {
        val open = Open()
        open.editing.open(open.cell(1, 0))
        open.type("Opening")
        open.text = "Above\n" + open.text
        assertNotNull(open.editing.isActive(open.cell(1, 0), open.text))
        open.editing.leave()
        assertEquals("Above\n" + note.replace("Intro", "Opening"), open.text)
    }

    /** The device log of train 12: a cell's edit went in before the grid drew again, and Enter used the old range. */
    @Test
    fun aRangeFromTheFrameBeforeACellEditMovesWithIt() {
        val open = Open()
        val drawn = open.text
        val next = open.cell(2, 0)
        open.editing.open(open.cell(1, 0))
        open.type("Introduction")
        open.editing.leave()
        assertEquals(note.replace("Intro", "Introduction"), open.text)
        // The grid on screen still has the ranges of [drawn].
        assertTrue(open.editing.open(next, base = drawn))
        assertEquals("Theory", open.editing.active!!.field.text)
        assertNotNull(open.editing.isActive(open.cell(2, 0), open.text))
        open.type("Theory 2")
        open.editing.leave()
        assertEquals(note.replace("Intro", "Introduction").replace("Theory", "Theory 2"), open.text)
    }

    @Test
    fun wordsTheCoreRefusesStayInTheCell() {
        val open = Open(safe = false)
        open.editing.open(open.cell(1, 0))
        open.type("bad")
        open.editing.leave()
        assertEquals(1, open.refusals)
        assertEquals("bad", open.editing.active!!.field.text)
        assertEquals(note, open.text)
        assertFalse(open.editing.active!!.changed.not())
        open.editing.cancel()
        assertNull(open.editing.active)
    }

    @Test
    fun columnsFillTheCardOrScroll() {
        assertEquals(1000, columnWidths(intArrayOf(100, 200, 100), 96, 1000).sum())
        assertArrayEquals(intArrayOf(250, 500, 250), columnWidths(intArrayOf(100, 200, 100), 96, 1000))
        val tight = columnWidths(intArrayOf(300, 60, 300), 96, 400)
        assertEquals(400, tight.sum())
        assertEquals(60, tight[1])
        assertTrue(tight.all { it >= 60 })
        // Even the narrow columns do not fit: the table is wider than the card and scrolls.
        assertArrayEquals(intArrayOf(96, 96, 96), columnWidths(intArrayOf(300, 300, 300), 96, 200))
    }

    @Test
    fun aLongNoteFollowsTypingWithoutTheCore() {
        val before = (1..1000).joinToString("\n") { "Line $it with **bold** words." } + "\n\n"
        val text = before + note + "\n" + (1..1000).joinToString("\n") { "سطر $it" }
        val start = before.length
        val base = tableOf(note)
        val table = base.copy(
            start = base.start + start, end = base.end + start,
            rows = base.rows.map { r -> r.copy(start = r.start + start, end = r.end + start, cells = r.cells.map { MdRange(it.start + start, it.end + start) }) },
        )
        val follower = TableFollower(NoteTables(text, listOf(table)))
        var now = text
        val took = System.nanoTime()
        repeat(100) {
            now = now.substring(0, 20) + "a" + now.substring(20)
            assertEquals(table.start + it + 1, follower.at(now).tables.single().start)
        }
        // A generous bound for a shared build machine; on a phone a frame has room for many of these.
        assertTrue((System.nanoTime() - took) / 100 < 8_000_000)
    }

    /** The device log of train 12: Redo brings back a longer cell, and the caret was just past the table. */
    @Test
    fun aRedoThatLengthensACellKeepsTheCaretOutOfTheTable() {
        val undone = "# Plan\n\n| Chapter | الحالة | Words |\n| --- | :-: | --: |\n| Introduction | مسودة أولى | 10 |\n" +
            "| **Theory** | draft مع شرح | a\\|b |\n\nAfter\n"
        val start = undone.indexOf("| Chapter")
        val end = undone.indexOf("\n\nAfter")
        val tables = NoteTables(undone, emptyList(), listOf(start..end))
        val caret = end + 2
        val redone = undone.replace("draft مع شرح", "جاهز ready \\| ok")
        val cursor = redone.indexOf("جاهز ready \\| ok") + "جاهز ready \\| ok".length
        val delta = redone.length - undone.length
        assertEquals(TextRange(caret + delta), selectionAfterStep(TextFieldValue(undone, TextRange(caret)), redone, cursor, tables))
        // The same step back: the caret stays after the table too.
        assertEquals(TextRange(caret), selectionAfterStep(TextFieldValue(redone, TextRange(caret + delta)), undone,
            undone.indexOf("draft مع شرح") + "draft مع شرح".length, tables.forText(redone)))
        // A caret that was in the table goes where the core puts it, as before.
        assertEquals(TextRange(cursor), selectionAfterStep(TextFieldValue(undone, TextRange(start + 3)), redone, cursor, tables))
        // Without the grid the core's place counts.
        assertEquals(TextRange(cursor), selectionAfterStep(TextFieldValue(undone, TextRange(caret)), redone, cursor, null))
    }
}
