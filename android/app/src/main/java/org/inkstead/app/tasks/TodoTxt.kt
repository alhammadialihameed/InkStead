// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.inkstead.app.knowledge.TxtSpan
import java.time.LocalDate

/**
 * One todo.txt line as the list view shows it (LRN-13). The core parses, completes and archives;
 * this reads a line for display and backs the stub. Format: Gina Trapani's todo.txt, with the
 * Simpletask extensions `due:`, `t:`, `rec:`, `h:`, `pri:` and Inkstead's `rem:`.
 */
data class TodoTask(
    /** Line in the file, from 0. */
    val line: Int,
    val raw: String,
    val done: Boolean,
    val completionDate: String?,
    val creationDate: String?,
    /** 'A' to 'Z', or null. For a done task, its `pri:` value. */
    val priority: Char?,
    /** The line without completion mark, dates and priority. */
    val body: String,
    val projects: List<String>,
    val contexts: List<String>,
    val keyValues: Map<String, String>,
) {
    val due: String? get() = keyValues["due"]
    val threshold: String? get() = keyValues["t"]
    val recurrence: String? get() = keyValues["rec"]
    val reminder: String? get() = keyValues["rem"]
    val hidden: Boolean get() = keyValues["h"] == "1"

    /** The words of [body] that are not projects, contexts or key:value pairs. */
    val title: String
        get() = body.split(' ').filter { w ->
            w.isNotEmpty() && !(w.length > 1 && (w[0] == '+' || w[0] == '@')) && !TodoTxt.keyValue.matches(w)
        }.joinToString(" ")
}

/** Sort order for the todo.txt list (`9:todotxt-filter`). */
enum class TodoSort { Priority, DueDate, FileOrder }

/** Grouping mode for the todo.txt list (`9:todotxt-filter`). */
enum class TodoGroupBy { None, Priority, Project, Context, DueDate }

/** One group of tasks in the todo.txt list; empty [key] means ungrouped or no value. */
data class TodoSection(val key: String, val tasks: List<TodoTask>)

object TodoTxt {
    private val date = Regex("\\d{4}-\\d{2}-\\d{2}")
    internal val keyValue = Regex("([^\\s:]+):(\\S+)")
    private val priority = Regex("^\\(([A-Z])\\) ")

    /** Joins [folder] with `todo.txt` for library-relative paths. */
    fun pathInFolder(folder: String): String =
        folder.trim('/').let { if (it.isEmpty()) "todo.txt" else "$it/todo.txt" }

    /** Filters, sorts, and groups [tasks] for the todo.txt list view. */
    fun organize(
        tasks: List<TodoTask>,
        sort: TodoSort = TodoSort.Priority,
        groupBy: TodoGroupBy = TodoGroupBy.None,
        project: String? = null,
        context: String? = null,
        showDone: Boolean = false,
        hideFuture: Boolean = false,
        today: LocalDate = LocalDate.now(),
    ): List<TodoSection> {
        val todayStr = today.toString()
        val filtered = tasks
            .filter { showDone || !it.done }
            .filter { !it.hidden }
            .filter { !hideFuture || it.threshold == null || it.threshold!! <= todayStr }
            .filter { project == null || project in it.projects }
            .filter { context == null || context in it.contexts }

        val comparator: Comparator<TodoTask> = when (sort) {
            TodoSort.Priority -> compareBy({ it.done }, { it.priority ?: '[' }, { it.due ?: "9999" }, { it.line })
            TodoSort.DueDate -> compareBy({ it.done }, { it.due ?: "9999" }, { it.priority ?: '[' }, { it.line })
            TodoSort.FileOrder -> compareBy({ it.line })
        }
        val sorted = filtered.sortedWith(comparator)
        if (sorted.isEmpty()) return emptyList()

        return when (groupBy) {
            TodoGroupBy.None -> listOf(TodoSection("", sorted))
            TodoGroupBy.Priority -> groupOrdered(sorted) { listOf(it.priority?.let { p -> "($p)" } ?: "") }
            TodoGroupBy.Project -> groupOrdered(sorted) { t -> t.projects.map { "+$it" }.ifEmpty { listOf("") } }
            TodoGroupBy.Context -> groupOrdered(sorted) { t -> t.contexts.map { "@$it" }.ifEmpty { listOf("") } }
            TodoGroupBy.DueDate -> groupOrdered(sorted) { listOf(it.due ?: "") }
        }
    }

    private fun groupOrdered(tasks: List<TodoTask>, keysOf: (TodoTask) -> List<String>): List<TodoSection> {
        val buckets = LinkedHashMap<String, MutableList<TodoTask>>()
        for (task in tasks) {
            for (k in keysOf(task)) {
                buckets.getOrPut(k) { mutableListOf() }.add(task)
            }
        }
        return buckets.entries
            .sortedWith(compareBy({ it.key.isEmpty() }, { it.key }))
            .map { (k, v) -> TodoSection(k, v) }
    }

    fun parse(text: String): List<TodoTask> =
        text.removePrefix("\uFEFF").split('\n').mapIndexedNotNull { i, l ->
            val raw = l.removeSuffix("\r")
            if (raw.isBlank()) null else parseLine(raw, i)
        }

    fun parseLine(raw: String, line: Int): TodoTask {
        var rest = raw
        var done = false
        var completion: String? = null
        var creation: String? = null
        var pri: Char? = null
        if (rest.startsWith("x ")) {
            done = true
            rest = rest.substring(2)
            date.matchAt(rest, 0)?.let {
                completion = it.value
                rest = rest.substring(it.value.length).trimStart()
            }
        } else {
            priority.find(rest)?.let {
                pri = it.groupValues[1][0]
                rest = rest.substring(4)
            }
        }
        date.matchAt(rest, 0)?.takeIf { rest.length == 10 || rest[10] == ' ' }?.let {
            creation = it.value
            rest = rest.substring(10).trimStart()
        }
        val words = rest.split(' ')
        val kv = LinkedHashMap<String, String>()
        for (w in words) keyValue.matchEntire(w)?.let { m -> if (!w.startsWith("http")) kv[m.groupValues[1]] = m.groupValues[2] }
        if (done && pri == null) kv["pri"]?.singleOrNull()?.takeIf { it in 'A'..'Z' }?.let { pri = it }
        return TodoTask(
            line = line,
            raw = raw,
            done = done,
            completionDate = completion,
            creationDate = creation,
            priority = pri,
            body = rest,
            projects = words.filter { it.length > 1 && it[0] == '+' }.map { it.substring(1) },
            contexts = words.filter { it.length > 1 && it[0] == '@' }.map { it.substring(1) },
            keyValues = kv,
        )
    }

    /** Highlighting as the core's `todo_spans` gives it, for the stub. */
    fun spans(text: String, today: String): List<TxtSpan> {
        val out = ArrayList<TxtSpan>()
        var start = 0
        for (l in text.split('\n')) {
            val raw = l.removeSuffix("\r")
            val bom = if (start == 0 && raw.startsWith("\uFEFF")) 1 else 0
            val line = raw.substring(bom)
            val base = start + bom
            if (line.isNotBlank()) {
                val t = parseLine(line, 0)
                if (t.done) out += TxtSpan(base, base + line.length, "done")
                if (!t.done && t.priority != null) out += TxtSpan(base, base + 3, "priority", t.priority - 'A' + 1)
                date.findAll(line).forEach { m -> out += TxtSpan(base + m.range.first, base + m.range.last + 1, "date") }
                var at = 0
                for (w in line.split(' ')) {
                    val s = base + at
                    when {
                        w.length > 1 && w[0] == '+' -> out += TxtSpan(s, s + w.length, "project")
                        w.length > 1 && w[0] == '@' -> out += TxtSpan(s, s + w.length, "context")
                        w.startsWith("due:") && date.matches(w.substring(4)) -> {
                            val d = w.substring(4)
                            out += TxtSpan(s, s + w.length, if (!t.done && d < today) "overdue" else if (d == today) "today" else "due")
                        }
                        keyValue.matches(w) && !w.startsWith("http") -> out += TxtSpan(s, s + w.length, "keyvalue")
                    }
                    at += w.length + 1
                }
            }
            start += l.length + 1
        }
        return out.sortedBy { it.start }
    }

    /**
     * Completes [raw] as Simpletask does: `x DONE CREATED text pri:A`. With `rec:`, also returns
     * the next task (the second element), dated from the due date for `rec:+1w`, from today
     * otherwise.
     */
    fun complete(raw: String, today: LocalDate): Pair<String, String?> {
        val t = parseLine(raw, 0)
        if (t.done) return raw to null
        val body = t.body + (t.priority?.let { " pri:$it" } ?: "")
        val created = t.creationDate?.let { "$it " } ?: ""
        val doneLine = "x $today $created$body"
        val rec = t.recurrence ?: return doneLine to null
        val strict = rec.startsWith("+")
        val m = Regex("\\+?(\\d+)([dwmyb])").matchEntire(rec) ?: return doneLine to null
        val n = m.groupValues[1].toLong()
        fun shift(d: LocalDate) = when (m.groupValues[2]) {
            "d" -> d.plusDays(n)
            "w" -> d.plusWeeks(n)
            "m" -> d.plusMonths(n)
            "y" -> d.plusYears(n)
            else -> d.plusDays(n)
        }
        val dueBase = if (strict) t.due?.let { runCatching { LocalDate.parse(it) }.getOrNull() } ?: today else today
        var next = t.body
        t.due?.let { next = next.replace("due:$it", "due:${shift(dueBase)}") }
        t.threshold?.let { th ->
            val base = if (strict) runCatching { LocalDate.parse(th) }.getOrNull() ?: today else today
            next = next.replace("t:$th", "t:${shift(base)}")
        }
        val nextLine = (t.priority?.let { "($it) " } ?: "") + (if (t.creationDate != null) "$today " else "") + next
        return doneLine to nextLine
    }

    /** A new task line; [creationDate] goes after the priority, as the spec wants. */
    fun newLine(input: String, creationDate: String?): String {
        val m = priority.find(input)
        return if (m != null) {
            m.value + (creationDate?.let { "$it " } ?: "") + input.substring(4)
        } else {
            (creationDate?.let { "$it " } ?: "") + input
        }
    }
}
