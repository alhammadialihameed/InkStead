// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class BaseLookTest {
    private val columns = listOf("file.name", "course", "status", "date", "partner", "tasks", "tags")

    private fun row(name: String, course: String, status: String, date: String, partner: String, tasks: String, tags: String) =
        BaseRow("Lab notes/$name.md", listOf(name, course, status, date, partner, tasks, tags), group = status)

    private val rows = listOf(
        row("The pendulum", "Physics 2", "Draft", "2026-10-25", "Sara", "2/4", "[\"lab\"]"),
        row("Flame tests", "Chemistry", "Draft", "2026-10-23", "Tom", "1/5", "[\"chemistry\"]"),
        row("Titration", "Chemistry", "In review", "2026-10-21", "Tom", "5/5", "[\"chemistry\"]"),
        row("Lab 3: springs", "Physics 2", "Done", "2026-10-18", "Sara", "4/4", "[\"lab\"]"),
        row("Error analysis", "Physics 2", "Done", "2026-10-12", "", "3/3", "[\"lab\"]"),
        row("Lab 5: optics", "Physics 2", "Planned", "2026-11-01", "Sara", "0/4", "[\"lab\"]"),
        row("Osmosis in potato", "Biology", "Planned", "2026-10-30", "Lina", "0/3", "[\"biology\"]"),
    )

    private val kinds = BaseLook.kinds(columns, rows)

    @Test
    fun columnKindsComeFromKeysAndValues() {
        assertEquals(
            listOf(ColumnKind.Name, ColumnKind.Category, ColumnKind.Status, ColumnKind.Date, ColumnKind.Person, ColumnKind.Progress, ColumnKind.List),
            kinds,
        )
        assertEquals(ColumnKind.Text, BaseLook.kindOf("note.summary", 1, listOf("one line", "another line")))
        assertEquals(ColumnKind.Number, BaseLook.kindOf("pages", 1, listOf("300", "12.5")))
        assertEquals(ColumnKind.Date, BaseLook.kindOf("file.mtime", 2, listOf("2026-10-25 14:03")))
    }

    @Test
    fun summaryRowCountsAndRanges() {
        fun sum(i: Int) = BaseLook.summary(kinds[i], rows.map { it.cells[i] })
        assertEquals(BaseSummary.Count(7), sum(0))
        assertEquals(BaseSummary.Distinct(3), sum(1))
        assertEquals(BaseSummary.Done(2, 7), sum(2))
        assertEquals(BaseSummary.DateRange(LocalDate.of(2026, 10, 12), LocalDate.of(2026, 11, 1)), sum(3))
        assertNull(sum(4))
        assertEquals(BaseSummary.Tasks(15, 28), sum(5))
    }

    @Test
    fun filtersMatchValuesAndListItems() {
        val eq = BaseFilterChip.Operation.Equals
        val physics = BaseLook.filter(rows, columns, listOf(BaseFilterChip("course", eq, "Physics 2")))
        assertEquals(4, physics.size)
        val notPlanned = BaseLook.filter(physics, columns, listOf(BaseFilterChip("note.status", BaseFilterChip.Operation.NotEquals, "Planned")))
        assertEquals(listOf("The pendulum", "Lab 3: springs", "Error analysis"), notPlanned.map { it.cells[0] })
        assertEquals(2, BaseLook.filter(rows, columns, listOf(BaseFilterChip("tags", BaseFilterChip.Operation.Contains, "chemistry"))).size)
        // A filter on a column the view does not show is the core's to apply.
        assertEquals(rows.size, BaseLook.filter(rows, columns, listOf(BaseFilterChip("room", eq, "B"))).size)
        assertEquals(listOf("Titration"), BaseLook.filter(rows, columns, emptyList(), query = "titr").map { it.cells[0] })
    }

    @Test
    fun sortsByKindWithEmptyLast() {
        val byDate = BaseLook.sort(rows, BaseSort(3), kinds).map { it.cells[0] }
        assertEquals("Error analysis", byDate.first())
        assertEquals("Lab 5: optics", byDate.last())
        val byPartnerDesc = BaseLook.sort(rows, BaseSort(4, descending = true), kinds).map { it.cells[4] }
        assertEquals("", byPartnerDesc.last())
        assertEquals("Tom", byPartnerDesc.first())
        val byStatus = BaseLook.sort(rows, BaseSort(2), kinds).map { it.cells[2] }
        assertEquals(listOf("Planned", "Planned", "Draft", "Draft", "In review", "Done", "Done"), byStatus)
    }

    @Test
    fun groupByColumnsAndKanbanOrder() {
        val groups = BaseLook.group(rows, 1, kinds[1])
        assertEquals(listOf("Biology", "Chemistry", "Physics 2"), groups.map { it.first })
        assertEquals(4, groups.last().second.size)
        assertEquals(listOf("lab", "chemistry", "biology").sorted(), BaseLook.group(rows, 6, kinds[6]).map { it.first })
        assertEquals(
            listOf("Planned", "Draft", "In review", "Done", ""),
            BaseLook.orderGroups(listOf("", "Done", "Draft", "In review", "Planned"), "status"),
        )
        // "draft" and "Draft" are one column, named as the cycle spells it.
        assertEquals(listOf("Draft", "Done"), BaseLook.orderGroups(listOf("done", "draft", "Draft"), "note.status"))
        assertTrue(BaseLook.inGroup("draft", "Draft"))
        assertEquals(listOf("b", "a"), BaseLook.orderGroups(listOf("b", "a"), "course"))
    }

    @Test
    fun cardShowsCategoryDatePersonAndTasks() {
        assertEquals(CardFields(chip = 1, date = 3, person = 4, progress = 5), BaseLook.cardFields(kinds, columns, "status"))
        assertEquals(-1, BaseLook.cardFields(kinds, columns, "course").chip)
        assertEquals("S", BaseLook.initial(" sara"))
    }

    @Test
    fun statusCyclesAndTones() {
        // Main.dc.html's nextStatus: Planned, Draft, In review, Done, and round, in that spelling.
        assertEquals("Draft", BaseLook.nextStatus("Planned"))
        assertEquals("In review", BaseLook.nextStatus("draft"))
        assertEquals("Done", BaseLook.nextStatus("In Review"))
        assertEquals("Done", BaseLook.nextStatus("doing"))
        assertEquals("Planned", BaseLook.nextStatus("Done"))
        assertEquals("Planned", BaseLook.nextStatus("someday"))
        assertEquals(StatusTone.Done, BaseLook.statusTone("Done"))
        assertEquals(StatusTone.Review, BaseLook.statusTone("In review"))
        assertEquals(StatusTone.Draft, BaseLook.statusTone("draft"))
        assertEquals(StatusTone.Planned, BaseLook.statusTone("planned"))
        assertEquals(StatusTone.Other, BaseLook.statusTone("someday"))
        assertTrue(BaseLook.isDone("completed"))
        assertFalse(BaseLook.isDone("doing"))
    }

    @Test
    fun parsesCellValues() {
        assertEquals(2 to 4, BaseLook.parseProgress(" 2/4 "))
        assertNull(BaseLook.parseProgress("5/4"))
        assertNull(BaseLook.parseProgress("1/0"))
        assertEquals(listOf("a", "b \"c\""), BaseLook.listValues("[\"a\",\"b \\\"c\\\"\"]"))
        assertEquals(emptyList<String>(), BaseLook.listValues("[]"))
        assertNull(BaseLook.listValues("plain"))
        assertNull(BaseLook.parseDate("2026-13-01"))
        assertEquals(BaseLook.categoryTone("Chemistry"), BaseLook.categoryTone(" chemistry"))
    }

    @Test
    fun movingACardWritesTheGroupProperty() {
        // The stub library's kanban: moving a card is setNoteProperty on the view's group property.
        val text = "---\nstatus: Draft\ncourse: Physics 2\n---\n# The pendulum\n"
        val moved = FrontMatter.set(text, BaseLook.key("note.status"), "In review")
        assertEquals("---\nstatus: In review\ncourse: Physics 2\n---\n# The pendulum\n", moved)
    }
}
