// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.NoteHandle
import org.inkstead.app.library.RemoteTextEdit
import org.inkstead.app.library.SortOrder
import org.inkstead.app.library.StubMarkdown
import org.inkstead.app.tasks.CalendarTxt
import org.inkstead.app.tasks.ChecklistModel
import org.inkstead.app.tasks.TaskLine
import org.inkstead.app.tasks.TodoTxt
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.UUID

/**
 * The M6 library calls on top of the generic library API, for the stub core. Notes are real
 * stub notes; todo.txt, calendar.txt and `.base` files live in memory here, because the stub
 * library only knows Markdown notes. Seeded with a few tasks, one base and calendar lines so the
 * screens have something to show.
 */
class StubKnowledgeLibrary(private val library: InkLibraryHandle) : KnowledgeLibrary {
    private val cache = HashMap<String, String>()
    private val files = HashMap<String, String>()
    private var customCallouts = "[]"
    private var macros = "{}"
    private val zone: ZoneId get() = ZoneId.systemDefault()
    private fun today(): LocalDate = LocalDate.now(zone)

    init {
        val t = today()
        files[TODO] = listOf(
            "(A) $t Finish biology report +School @home due:${t.plusDays(2)}",
            "(B) Buy groceries @store",
            "$t Get the bike repaired +House t:${t.plusDays(5)}",
            "x $t ${t.minusDays(2)} Call the dentist @phone pri:C",
        ).joinToString("\n", postfix = "\n")
        files[CALENDAR] = (-3..10).joinToString("\n", postfix = "\n") { i ->
            val d = t.plusDays(i.toLong())
            CalendarTxt.prefix(d) + when (i) {
                0 -> " 09:00 Dentist @Downtown, 14:00-16:00 Seminar +Biology"
                2 -> " #exam Biology Ch3"
                else -> ""
            }
        }
        files[BASE] = """
            filters:
              and:
                - file.ext == "md"
            views:
              - type: table
                name: All notes
                order: [file.name, status, file.mtime]
              - type: kanban
                name: Board
                groupBy: status
        """.trimIndent() + "\n"
    }

    /** An in-memory text file as a note handle, for todo.txt, calendar.txt and `.base` in the stub. */
    fun textFile(path: String, create: Boolean): NoteHandle? {
        if (path !in files) {
            if (!create) return null
            files[path] = ""
        }
        return MemoryText(path)
    }

    fun hasTextFile(path: String): Boolean = path in files

    private inner class MemoryText(private val path: String) : NoteHandle {
        private val undo = ArrayList<String>()
        private val redo = ArrayList<String>()
        override fun path() = path
        override fun title() = LibraryPaths.fileName(path)
        override fun text() = files[path].orEmpty()
        override fun replace(start: Int, len: Int, text: String) {
            val old = text()
            undo += old
            redo.clear()
            files[path] = old.substring(0, start) + text + old.substring(start + len)
        }
        override fun setText(text: String) {
            undo += text()
            redo.clear()
            files[path] = text
        }
        override fun undo(): Boolean {
            val prev = undo.removeLastOrNull() ?: return false
            redo += text()
            files[path] = prev
            return true
        }
        override fun redo(): Boolean {
            val next = redo.removeLastOrNull() ?: return false
            undo += text()
            files[path] = next
            return true
        }
        override fun canUndo() = undo.isNotEmpty()
        override fun canRedo() = redo.isNotEmpty()
        override fun takeRemoteEdits(): List<RemoteTextEdit> = emptyList()
        override fun save() = Unit
    }

    // Render cache

    override fun renderCacheGet(key: String): String? = cache[key]

    override fun renderCachePut(key: String, value: String) {
        cache[key] = value
    }

    override fun calloutTypes(): List<CalloutType> = Callouts.defaults

    override fun setCustomCallouts(json: String) {
        customCallouts = json
    }

    override fun katexMacros(): String = macros

    override fun setKatexMacros(json: String) {
        macros = json
    }

    // Templates and daily notes

    private fun allItems(folder: String = ""): List<LibraryItem> =
        runCatching { library.listFolder(folder, SortOrder.Default) }.getOrDefault(emptyList()).flatMap { item ->
            if (item.kind == ItemKind.Folder) listOf(item) + allItems(item.path) else listOf(item)
        }

    private fun notes(): List<LibraryItem> = allItems().filter { it.kind == ItemKind.Note }

    private fun textOf(path: String): String =
        files[path] ?: runCatching { library.openNote(path).text() }.getOrDefault("")

    private fun writeText(path: String, text: String) {
        if (path in files) {
            files[path] = text
            return
        }
        val note = library.openNote(path)
        note.setText(text)
        note.save()
    }

    override fun templates(): List<LibraryItem> = allItems(TEMPLATES).filter { it.kind == ItemKind.Note }

    private val variable = Regex("(\\\\?)\\{\\{([^{}]+)\\}\\}")
    private val offset = Regex("^(date|time)([+-]\\d+)([dwMy])$")

    override fun expandTemplate(templatePath: String, ctx: TemplateContext): TemplateResult =
        expand(textOf(templatePath), ctx)

    internal fun expand(source: String, ctx: TemplateContext): TemplateResult {
        val prompts = ArrayList<TemplatePrompt>()
        val now = LocalDateTime.ofInstant(Instant.ofEpochMilli(ctx.nowMs), zone).atZone(zone)
        var cursor: Int? = null
        val out = StringBuilder()
        var last = 0
        for (m in variable.findAll(source)) {
            out.append(source, last, m.range.first)
            last = m.range.last + 1
            if (m.groupValues[1].isNotEmpty()) {
                out.append(m.value.substring(1))
                continue
            }
            val body = m.groupValues[2]
            val name = body.substringBefore(':').trim()
            val arg = body.substringAfter(':', "").takeIf { ':' in body }
            val shifted = offset.find(name)
            val value: String? = when {
                name == "title" -> ctx.title
                name == "folder" -> LibraryPaths.fileName(ctx.folder)
                name == "date" -> MomentFormat.format(arg ?: "YYYY-MM-DD", now, ctx.lang)
                name == "time" -> MomentFormat.format(arg ?: "HH:mm", now, ctx.lang)
                shifted != null -> {
                    val n = shifted.groupValues[2].toLong()
                    val t = when (shifted.groupValues[3]) {
                        "d" -> now.plusDays(n)
                        "w" -> now.plusWeeks(n)
                        "M" -> now.plusMonths(n)
                        else -> now.plusYears(n)
                    }
                    MomentFormat.format(arg ?: if (shifted.groupValues[1] == "date") "YYYY-MM-DD" else "HH:mm", t, ctx.lang)
                }
                name == "cursor" -> {
                    cursor = out.length
                    ""
                }
                name == "clipboard" -> ctx.clipboard
                name == "uuid" -> UUID.randomUUID().toString()
                name == "prompt" -> {
                    val q = arg.orEmpty()
                    ctx.answers[q] ?: run {
                        prompts += TemplatePrompt(q, q, emptyList())
                        ""
                    }
                }
                name == "select" -> {
                    val q = arg.orEmpty().substringBefore('|')
                    val options = arg.orEmpty().substringAfter('|', "").split(',').map { it.trim() }.filter { it.isNotEmpty() }
                    ctx.answers[q] ?: run {
                        prompts += TemplatePrompt(q, q, options)
                        ""
                    }
                }
                else -> null
            }
            out.append(value ?: m.value)
        }
        out.append(source, last, source.length)
        val warning = if ("<%" in source && "%>" in source) "templater" else null
        return TemplateResult(out.toString(), cursor, prompts.distinctBy { it.key }, warning)
    }

    override fun createNoteFromTemplate(parent: String, title: String, templatePath: String, ctx: TemplateContext): LibraryItem {
        // "" is the folder's default template (MD-11 step 7); with none, a plain note as in the core.
        val template = templatePath.ifEmpty { FolderTemplates.lookup(runCatching { library.setting(KnowledgeSettings.FOLDER_TEMPLATES) }.getOrNull(), parent).orEmpty() }
        val result = if (template.isEmpty()) TemplateResult("# $title\n", 0) else expandTemplate(template, ctx.copy(title = title, folder = parent))
        require(result.prompts.isEmpty()) { "Template needs answers" }
        val item = library.createNote(parent, title)
        writeText(item.path, result.text)
        return library.item(item.path)
    }

    override fun insertTemplate(notePath: String, at: Int, templatePath: String, ctx: TemplateContext): TemplateResult {
        // Like the core: the whole new text, not written.
        val text = textOf(notePath)
        val pos = at.coerceIn(0, text.length)
        val result = expandTemplate(templatePath, ctx)
        if (result.prompts.isNotEmpty()) return result.copy(text = text, cursor = pos)
        return result.copy(
            text = text.substring(0, pos) + result.text + text.substring(pos),
            cursor = pos + (result.cursor ?: result.text.length),
        )
    }

    private fun dailyPath(date: LocalDate) = "$DAILY/$date.md"

    override fun dailyNote(date: String): LibraryItem {
        val d = if (date.isEmpty()) today() else LocalDate.parse(date)
        val path = dailyPath(d)
        runCatching { return library.item(path) }
        if (runCatching { library.item(DAILY) }.isFailure) library.createFolder("", DAILY)
        val item = library.createNote(DAILY, d.toString())
        return library.item(item.path)
    }

    override fun dailyNoteDates(month: String): List<String> =
        runCatching { library.listFolder(DAILY, SortOrder.Default) }.getOrDefault(emptyList())
            .filter { it.kind == ItemKind.Note && it.name.startsWith(month) }
            .map { it.name }
            .sorted()

    override fun adjacentDaily(path: String, step: Int): LibraryItem? {
        val name = LibraryPaths.fileName(path).removeSuffix(".md")
        val date = runCatching { LocalDate.parse(name) }.getOrNull() ?: return null
        return runCatching { dailyNote(date.plusDays(step.toLong()).toString()) }.getOrNull()
    }

    // Bases: one base over all notes, by their `status` property.

    override fun baseQuery(source: String, view: String, offset: Int, limit: Int): BaseResult {
        val views = listOf(BaseView("All notes", "table"), BaseView("Board", "kanban", "status"))
        val current = views.firstOrNull { it.name == view } ?: views.first()
        val rows = notes().map { n ->
            val props = StubMarkdown.properties(textOf(n.path))
            val status = props.firstOrNull { it.key == "status" }?.value.orEmpty()
            BaseRow(
                path = n.path,
                cells = listOf(n.name, status, DateTimeFormatter.ISO_LOCAL_DATE.format(Instant.ofEpochMilli(n.modifiedMs).atZone(zone))),
                group = status,
            )
        }
        val groups = rows.map { it.group }.distinct().sortedWith(compareBy({ it.isEmpty() }, { it }))
        return BaseResult(
            views = views,
            columns = listOf("file.name", "status", "file.mtime"),
            titles = listOf("Name", "Status", "Modified"),
            rows = rows.drop(offset).let { if (limit == 0) it else it.take(limit) },
            groups = if (current.kind == "kanban") groups else emptyList(),
        )
    }

    override fun setNoteProperty(path: String, key: String, value: String) {
        writeText(path, FrontMatter.set(textOf(path), key, value))
    }

    override fun createNoteInGroup(source: String, view: String, group: String, title: String): LibraryItem {
        val item = library.createNote(LibraryPaths.parentOf(source.substringBefore('#')), title)
        val groupBy = baseQuery(source, view, 0, 0).views.firstOrNull { it.name == view }?.groupBy ?: "status"
        if (group.isNotEmpty()) setNoteProperty(item.path, groupBy, group)
        return library.item(item.path)
    }

    override fun newBase(parent: String, name: String, scope: String): LibraryItem {
        val filter = when {
            scope.startsWith("folder:") -> "file.inFolder(\"${scope.removePrefix("folder:")}\")"
            scope.startsWith("tag:") -> "file.hasTag(\"${scope.removePrefix("tag:")}\")"
            else -> "file.ext == \"md\""
        }
        val path = LibraryPaths.join(parent, "$name.base")
        files[path] = "filters:\n  and:\n    - '$filter'\nviews:\n  - type: table\n    name: Table\n    order: [file.name]\n"
        return LibraryItem(path, "$name.base", ItemKind.File, parent, System.currentTimeMillis(), System.currentTimeMillis(), 0)
    }

    // Tasks

    private fun markdownTasks(): List<TaskItem> = notes().flatMap { n ->
        textOf(n.path).split('\n').mapIndexedNotNull { i, line ->
            val p = TaskLine.parse(line) ?: return@mapIndexedNotNull null
            TaskItem(
                id = "${n.path}#$i",
                path = n.path,
                source = "markdown",
                line = i,
                text = p.text,
                done = p.done,
                due = p.fields.due,
                scheduled = p.fields.scheduled,
                start = p.fields.start,
                doneDate = p.doneDate,
                recurrence = p.fields.recurrence,
                reminder = p.fields.reminder,
                priority = p.fields.priority,
                tags = Regex("#([\\p{L}\\p{N}_/-]+)").findAll(p.text).map { it.groupValues[1] }.toList(),
                projects = listOf(n.parent).filter { it.isNotEmpty() },
            )
        }
    }

    private fun todoTasks(): List<TaskItem> = TodoTxt.parse(files[TODO].orEmpty()).map { t ->
        TaskItem(
            id = "$TODO#${t.line}",
            path = TODO,
            source = "todotxt",
            line = t.line,
            text = t.title,
            done = t.done,
            due = t.due,
            doneDate = t.completionDate,
            recurrence = t.recurrence,
            reminder = t.reminder?.replace('T', ' '),
            priority = t.priority?.let { (it - 'A' + 1).coerceAtMost(5) } ?: 0,
            projects = t.projects,
            contexts = t.contexts,
        )
    }

    override fun tasks(filter: TaskFilter): List<TaskItem> {
        var all = markdownTasks() + todoTasks()
        if (all.none { it.source == "markdown" }) all = all + demoTasks()
        return all.filter { t ->
            (filter.includeDone || !t.done) &&
                (filter.folders.isEmpty() || filter.folders.any { f -> t.path.startsWith("$f/") || f.isEmpty() }) &&
                (filter.tags.isEmpty() || t.tags.any { it in filter.tags }) &&
                (filter.projects.isEmpty() || t.projects.any { it in filter.projects }) &&
                (filter.contexts.isEmpty() || t.contexts.any { it in filter.contexts }) &&
                (filter.priorities.isEmpty() || t.priority in filter.priorities) &&
                (filter.query.isBlank() || t.text.contains(filter.query, ignoreCase = true))
        }
    }

    /** The few fake tasks the stub shows when the library has none. They point nowhere. */
    private fun demoTasks(): List<TaskItem> {
        val t = today()
        return listOf(
            TaskItem("demo#1", "", "markdown", 0, text = "Email Sara the lab data", due = t.minusDays(2).toString(), priority = 2, projects = listOf("School")),
            TaskItem("demo#2", "", "markdown", 1, text = "Repeat for 0.50 m and 0.30 m", due = t.toString(), projects = listOf("School")),
            TaskItem("demo#3", "", "markdown", 2, text = "Water the plants", due = t.plusDays(2).toString(), recurrence = "every week", projects = listOf("Home")),
            TaskItem("demo#4", "", "markdown", 3, text = "Hand in biology report", due = t.plusDays(6).toString(), reminder = "${t.plusDays(5)} 19:00", priority = 2),
        )
    }

    private fun editLine(id: String, change: (String) -> List<String>) {
        val path = id.substringBeforeLast('#')
        val line = id.substringAfterLast('#').toIntOrNull() ?: return
        if (path.isEmpty()) return
        val lines = textOf(path).split('\n').toMutableList()
        if (line !in lines.indices) return
        val replacement = change(lines[line])
        lines.removeAt(line)
        lines.addAll(line, replacement)
        writeText(path, lines.joinToString("\n"))
    }

    override fun setTaskDone(id: String, done: Boolean): TaskItem? {
        val path = id.substringBeforeLast('#')
        if (path == TODO) {
            if (done) todoComplete(TODO, id.substringAfterLast('#').toInt())
            return null
        }
        editLine(id) { line ->
            val p = TaskLine.parse(line) ?: return@editLine listOf(line)
            val doneLine = TaskLine.setDone(line, done, today().toString())
            val rec = p.fields.recurrence
            if (done && rec != null && p.fields.due != null) {
                // A recurring task gets its next copy right above the checked one (LRN-02 step 6).
                val next = Recurrence.next(LocalDate.parse(p.fields.due), rec)
                if (next != null) {
                    val copy = TaskLine.write(p.copy(done = false, doneDate = null), p.fields.copy(due = next.toString()))
                    return@editLine listOf(copy, doneLine)
                }
            }
            listOf(doneLine)
        }
        return null
    }

    override fun setTaskFields(id: String, fields: TaskFields) {
        editLine(id) { line -> listOf(TaskLine.parse(line)?.let { TaskLine.write(it, fields) } ?: line) }
    }

    override fun snoozeTask(id: String, untilMs: Long) {
        val at = LocalDateTime.ofInstant(Instant.ofEpochMilli(untilMs), zone)
        val value = "${at.toLocalDate()} ${at.toLocalTime().toString().take(5)}"
        editLine(id) { line -> listOf(TaskLine.parse(line)?.let { TaskLine.write(it, it.fields.copy(reminder = value)) } ?: line) }
    }

    override fun reminders(fromMs: Long, limit: Int): List<Reminder> =
        tasks(TaskFilter()).filter { it.reminder != null && it.path.isNotEmpty() }.mapNotNull { t ->
            val r = t.reminder!!
            val zoneId = r.split(' ').getOrNull(2)?.let { runCatching { ZoneId.of(it) }.getOrNull() } ?: zone
            val at = runCatching { LocalDateTime.parse(r.take(16).replace(' ', 'T')).atZone(zoneId).toInstant().toEpochMilli() }.getOrNull()
                ?: return@mapNotNull null
            if (at < fromMs) return@mapNotNull null
            Reminder(
                id = Integer.toHexString("${t.path}|${t.text}|$r".hashCode()),
                taskId = t.id,
                title = t.text,
                body = LibraryPaths.fileName(t.path),
                path = t.path,
                line = t.line,
                fireAtMs = at,
            )
        }.sortedBy { it.fireAtMs }.take(limit)

    // todo.txt

    override fun todoAdd(path: String, text: String) {
        val old = files[path].orEmpty()
        val line = TodoTxt.newLine(text.trim(), today().toString())
        files[path] = if (old.isEmpty() || old.endsWith("\n")) "$old$line\n" else "$old\n$line\n"
    }

    override fun todoComplete(path: String, line: Int) {
        val lines = files[path].orEmpty().split('\n').toMutableList()
        if (line !in lines.indices) return
        val (done, next) = TodoTxt.complete(lines[line], today())
        lines[line] = done
        if (next != null) lines.add(line + 1, next)
        files[path] = lines.joinToString("\n")
    }

    override fun todoArchive(path: String, donePath: String): Int {
        val lines = files[path].orEmpty().split('\n')
        val (done, open) = lines.partition { it.startsWith("x ") }
        files[path] = open.joinToString("\n")
        val old = files[donePath].orEmpty()
        files[donePath] = old + done.joinToString("\n", postfix = "\n")
        return done.size
    }

    // calendar.txt

    override fun calendarDays(path: String, from: String, to: String): List<CalendarDay> =
        CalendarTxt.days(textOf(path)).filter { it.date >= from && it.date <= to }

    override fun calendarAdd(path: String, date: String, text: String) {
        files[path] = CalendarTxt.add(files[path].orEmpty(), LocalDate.parse(date), text)
    }

    override fun calendarGenerateYear(path: String, year: Int) {
        val have = CalendarTxt.days(files[path].orEmpty()).map { it.date }.toSet()
        val lines = CalendarTxt.yearLines(year).trimEnd().split('\n').filter { it.take(10) !in have }
        files[path] = files[path].orEmpty() + lines.joinToString("\n", postfix = "\n")
        calendarSortMerge(path)
    }

    override fun calendarSortMerge(path: String) {
        val text = files[path].orEmpty()
        val days = CalendarTxt.days(text).groupBy { it.date }.toSortedMap()
        files[path] = days.entries.joinToString("\n", postfix = "\n") { (date, list) ->
            val items = list.flatMap { it.items }.joinToString(", ") { it.text }
            CalendarTxt.prefix(LocalDate.parse(date)) + if (items.isEmpty()) "" else " $items"
        }
    }

    override fun agenda(from: String, to: String): List<AgendaItem> {
        val cal = calendarDays(CALENDAR, from, to).flatMap { d ->
            d.items.map { AgendaItem(d.date, it.start, it.end, it.text, "calendar", CALENDAR, d.line) }
        }
        val dated = tasks(TaskFilter()).filter { it.due != null && it.due >= from && it.due <= to }
            .map { AgendaItem(it.due!!, null, null, it.text, it.source, it.path, it.line) }
        return (cal + dated).sortedWith(compareBy({ it.date }, { it.start ?: "99" }))
    }

    // Checklists

    override fun newChecklist(parent: String, title: String): LibraryItem {
        val item = library.createNote(parent, title)
        writeText(item.path, "---\ntype: checklist\n---\n# $title\n\n- [ ] \n")
        return library.item(item.path)
    }

    override fun checklistToggle(path: String, line: Int) {
        writeText(path, ChecklistModel.toggle(textOf(path), line))
    }

    // Slides

    override fun slides(notePath: String, text: String): SlideDeck = StubSlides.deck(text)

    // Quick capture

    override fun quickCapture(kind: String, via: String): LibraryItem {
        if (runCatching { library.item(INBOX) }.isFailure) library.createFolder("", INBOX)
        val name = LocalDateTime.now(zone).format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH.mm"))
        val item = if (kind == "notebook") library.createNotebookIn(INBOX, name) else library.createNote(INBOX, name)
        return library.item(item.path)
    }

    override fun inkBlockRefs(notePath: String, text: String): List<InkBlockRef> = emptyList()

    // The system assistant: the stub makes the note; the core's tests cover the rules.

    // Without the core nothing goes into system search.
    override fun systemSearchLibraryId(): String = ""

    override fun systemSearchItems(): List<SystemSearchEntry> = emptyList()

    private var titlesInSystemSearch = true

    override fun systemSearchOn(): Boolean = titlesInSystemSearch

    override fun setSystemSearchOn(on: Boolean) {
        titlesInSystemSearch = on
    }

    override fun assistantNewNote(text: String, appLocked: Boolean, capturesWhileLocked: Boolean): LibraryItem {
        if (appLocked && !capturesWhileLocked) throw IllegalStateException("locked")
        return quickCapture("note", "assistant")
    }

    override fun assistantAddToNote(path: String, text: String, appLocked: Boolean, capturesWhileLocked: Boolean) {
        if (appLocked && !capturesWhileLocked) throw IllegalStateException("locked")
    }

    override fun assistantAddTask(text: String, due: String?, appLocked: Boolean, capturesWhileLocked: Boolean): String =
        assistantNewNote(text, appLocked, capturesWhileLocked).path

    companion object {
        const val TODO = "todo.txt"
        const val CALENDAR = "calendar.txt"
        const val BASE = "Reading list.base"
        const val TEMPLATES = "Templates"
        const val DAILY = "Daily notes"
        const val INBOX = "Inbox"
    }
}
