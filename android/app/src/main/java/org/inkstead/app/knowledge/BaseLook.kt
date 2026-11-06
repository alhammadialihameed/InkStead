// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import java.time.LocalDate

/*
 * How the table and kanban views of a base look and what the app does on top of the core's query
 * (flow 3, Views A1 to A4): the kind of each column, chip tones, the summary row, filters, sort,
 * grouping and the status cycle. The core keeps the `.base` file as it is, so filters, sort,
 * grouping and hidden columns chosen here live in the open view only. Pure functions, tested on
 * the JVM.
 */

/** What a column holds, from its key and its values. */
enum class ColumnKind { Name, Status, Category, Person, Date, Progress, List, Number, Text }

/** The tone of a status value: planned, draft, doing or in review, done. */
enum class StatusTone { Neutral, Warning, Accent, Success }

/** One filter chip: "Course is Physics 2", or with [negate] "Status is not Planned". */
data class BaseFilter(val column: Int, val value: String, val negate: Boolean = false)

data class BaseSort(val column: Int, val descending: Boolean = false)

/** A value of the summary row under a column. */
sealed interface BaseSummary {
    /** "9 notes". */
    data class Count(val n: Int) : BaseSummary

    /** "3 values": distinct values. */
    data class Distinct(val n: Int) : BaseSummary

    /** "4 of 9 done". */
    data class Done(val done: Int, val total: Int) : BaseSummary

    /** "Oct 4 to Nov 1". */
    data class DateRange(val from: LocalDate, val to: LocalDate) : BaseSummary

    /** "23 of 36 tasks". */
    data class Tasks(val done: Int, val total: Int) : BaseSummary
}

/** What a kanban card shows besides its title: column indexes, -1 when there is none. */
data class CardFields(val chip: Int, val date: Int, val person: Int, val progress: Int)

object BaseLook {
    private val progress = Regex("^\\s*(\\d+)\\s*/\\s*(\\d+)\\s*$")
    private val date = Regex("^(\\d{4})-(\\d{2})-(\\d{2})(?:[ T].*)?$")
    private val number = Regex("^-?\\d+(?:[.,]\\d+)?$")
    private val quoted = Regex("\"((?:[^\"\\\\]|\\\\.)*)\"")

    /** Keys that name a person, shown as an initial on kanban cards. */
    private val personKeys = setOf("person", "partner", "owner", "assignee", "author", "people", "who", "with")

    private val doneWords = setOf("done", "completed", "complete", "finished", "klaar", "gedaan", "منجز", "مكتمل")
    private val accentWords = setOf("doing", "in progress", "in review", "review", "bezig", "قيد التنفيذ")
    private val warningWords = setOf("draft", "concept", "مسودة")

    /** The status cycle when the status chip is tapped. */
    private val cycle = listOf("draft", "doing", "done")

    /** The order of status columns on a kanban; values not in it go after, by name. */
    private val statusOrder = listOf("planned", "todo", "to do", "draft", "doing", "in progress", "in review", "review", "done", "completed")

    fun key(column: String): String = column.removePrefix("note.")

    fun isStatusKey(column: String): Boolean = key(column).equals("status", ignoreCase = true)

    fun isDone(value: String): Boolean = value.trim().lowercase() in doneWords

    fun statusTone(value: String): StatusTone {
        val v = value.trim().lowercase()
        return when {
            v in doneWords -> StatusTone.Success
            v in accentWords -> StatusTone.Accent
            v in warningWords -> StatusTone.Warning
            else -> StatusTone.Neutral
        }
    }

    /** draft → doing → done → draft; anything else starts at draft. Keeps a leading capital. */
    fun nextStatus(current: String): String {
        val i = cycle.indexOf(current.trim().lowercase())
        val next = cycle[(i + 1) % cycle.size]
        val capital = current.trim().firstOrNull()?.isUpperCase() == true
        return if (capital) next.replaceFirstChar { it.uppercase() } else next
    }

    fun parseProgress(cell: String): Pair<Int, Int>? {
        val m = progress.matchEntire(cell) ?: return null
        val done = m.groupValues[1].toIntOrNull() ?: return null
        val total = m.groupValues[2].toIntOrNull() ?: return null
        return if (total > 0 && done <= total) done to total else null
    }

    fun parseDate(cell: String): LocalDate? {
        val m = date.matchEntire(cell.trim()) ?: return null
        return runCatching { LocalDate.of(m.groupValues[1].toInt(), m.groupValues[2].toInt(), m.groupValues[3].toInt()) }.getOrNull()
    }

    /** A list value as the core sends it (JSON, `["a","b"]`); null for other values. */
    fun listValues(cell: String): List<String>? {
        val t = cell.trim()
        if (!t.startsWith("[") || !t.endsWith("]")) return null
        if (t.removeSurrounding("[", "]").isBlank()) return emptyList()
        return quoted.findAll(t).map { it.groupValues[1].replace("\\\"", "\"").replace("\\\\", "\\") }.toList()
    }

    /** The values a cell holds: the list's items, or the cell itself. */
    fun values(cell: String): List<String> = listValues(cell) ?: listOf(cell.trim()).filter { it.isNotEmpty() }

    fun kindOf(column: String, index: Int, cells: List<String>): ColumnKind {
        val k = key(column).lowercase()
        if (index == 0 || k == "file.name" || k == "file.basename") return ColumnKind.Name
        if (k == "status") return ColumnKind.Status
        if (k == "tags" || k == "file.tags") return ColumnKind.List
        val filled = cells.map { it.trim() }.filter { it.isNotEmpty() && it != "[]" }
        if (filled.isEmpty()) return if (k in personKeys) ColumnKind.Person else ColumnKind.Text
        return when {
            filled.all { parseProgress(it) != null } -> ColumnKind.Progress
            filled.all { listValues(it) != null } -> ColumnKind.List
            filled.all { parseDate(it) != null } -> ColumnKind.Date
            filled.all { number.matches(it) } -> ColumnKind.Number
            k in personKeys -> ColumnKind.Person
            filled.distinct().size < filled.size && filled.all { it.length <= 24 } -> ColumnKind.Category
            else -> ColumnKind.Text
        }
    }

    fun kinds(columns: List<String>, rows: List<BaseRow>): List<ColumnKind> =
        columns.mapIndexed { i, c -> kindOf(c, i, rows.map { it.cells.getOrNull(i).orEmpty() }) }

    /** The summary under a column, or null where there is none. */
    fun summary(kind: ColumnKind, cells: List<String>): BaseSummary? {
        val filled = cells.map { it.trim() }.filter { it.isNotEmpty() }
        return when (kind) {
            ColumnKind.Name -> BaseSummary.Count(cells.size)
            ColumnKind.Status -> BaseSummary.Done(cells.count { isDone(it) }, cells.size)
            ColumnKind.Category -> BaseSummary.Distinct(filled.distinctBy { it.lowercase() }.size)
            ColumnKind.Date -> {
                val dates = filled.mapNotNull { parseDate(it) }
                if (dates.isEmpty()) null else BaseSummary.DateRange(dates.min(), dates.max())
            }
            ColumnKind.Progress -> {
                val p = filled.mapNotNull { parseProgress(it) }
                if (p.isEmpty()) null else BaseSummary.Tasks(p.sumOf { it.first }, p.sumOf { it.second })
            }
            else -> null
        }
    }

    fun matches(row: BaseRow, filter: BaseFilter): Boolean {
        val hit = values(row.cells.getOrNull(filter.column).orEmpty()).any { it.equals(filter.value, ignoreCase = true) }
        return hit != filter.negate
    }

    /** The rows that pass every filter and whose name holds [query]. */
    fun filter(rows: List<BaseRow>, filters: List<BaseFilter>, query: String = ""): List<BaseRow> {
        val q = query.trim()
        return rows.filter { row ->
            filters.all { matches(row, it) } && (q.isEmpty() || row.cells.firstOrNull().orEmpty().contains(q, ignoreCase = true))
        }
    }

    /** Compares two cells of a column of [kind]; empty cells go last either way. */
    fun compare(kind: ColumnKind, a: String, b: String): Int {
        val ea = a.isBlank() || a.trim() == "[]"
        val eb = b.isBlank() || b.trim() == "[]"
        if (ea || eb) return ea.compareTo(eb)
        return when (kind) {
            ColumnKind.Date -> compareValues(parseDate(a), parseDate(b))
            ColumnKind.Progress -> compareValues(parseProgress(a)?.let { it.first.toDouble() / it.second }, parseProgress(b)?.let { it.first.toDouble() / it.second })
            ColumnKind.Number -> compareValues(a.trim().replace(',', '.').toDoubleOrNull(), b.trim().replace(',', '.').toDoubleOrNull())
            ColumnKind.Status -> compareValues(statusRank(a), statusRank(b)).takeIf { it != 0 } ?: a.compareTo(b, ignoreCase = true)
            else -> values(a).joinToString(", ").compareTo(values(b).joinToString(", "), ignoreCase = true)
        }
    }

    fun sort(rows: List<BaseRow>, sort: BaseSort?, kinds: List<ColumnKind>): List<BaseRow> {
        if (sort == null) return rows
        val kind = kinds.getOrNull(sort.column) ?: ColumnKind.Text
        return rows.sortedWith { x, y ->
            val a = x.cells.getOrNull(sort.column).orEmpty()
            val b = y.cells.getOrNull(sort.column).orEmpty()
            val empty = (a.isBlank() || a.trim() == "[]").compareTo(b.isBlank() || b.trim() == "[]")
            if (empty != 0) empty else compare(kind, a, b).let { if (sort.descending) -it else it }
        }
    }

    private fun statusRank(value: String): Int {
        val i = statusOrder.indexOf(value.trim().lowercase())
        return if (i < 0) statusOrder.size else i
    }

    /** Kanban columns in reading order: by status for a status property, empty last. */
    fun orderGroups(groups: List<String>, groupBy: String?): List<String> {
        if (groupBy == null || !isStatusKey(groupBy)) return groups
        return groups.sortedWith(compareBy<String>({ it.isEmpty() }, { statusRank(it) }))
    }

    /**
     * The rows of a table grouped by a column: groups in the column's order (status by status,
     * others by name), rows without a value last. A list value groups under its first item.
     */
    fun group(rows: List<BaseRow>, column: Int, kind: ColumnKind): List<Pair<String, List<BaseRow>>> {
        val by = LinkedHashMap<String, MutableList<BaseRow>>()
        rows.forEach { row ->
            val g = values(row.cells.getOrNull(column).orEmpty()).firstOrNull().orEmpty()
            by.getOrPut(g) { ArrayList() } += row
        }
        val keys = by.keys.sortedWith { a, b -> compare(kind, a, b) }
        return keys.map { it to by.getValue(it) }
    }

    /** The values a filter on [column] can pick, as they appear, without repeats. */
    fun choices(rows: List<BaseRow>, column: Int): List<String> =
        rows.flatMap { values(it.cells.getOrNull(column).orEmpty()) }.distinctBy { it.lowercase() }.sortedWith(String.CASE_INSENSITIVE_ORDER)

    /** What a card shows: the first category chip, date, person and progress, not the group's column. */
    fun cardFields(kinds: List<ColumnKind>, columns: List<String>, groupBy: String?): CardFields {
        fun first(kind: ColumnKind) = kinds.indices.firstOrNull { i ->
            kinds[i] == kind && (groupBy == null || key(columns.getOrNull(i).orEmpty()) != key(groupBy))
        } ?: -1
        return CardFields(first(ColumnKind.Category), first(ColumnKind.Date), first(ColumnKind.Person), first(ColumnKind.Progress))
    }

    /** A person's initial for a card. */
    fun initial(name: String): String = name.trim().firstOrNull { it.isLetterOrDigit() }?.uppercase().orEmpty()

    /** The tone of a category chip: the same value always gets the same tone. */
    fun categoryTone(value: String): Int = Math.floorMod(value.trim().lowercase().hashCode(), 4)
}
