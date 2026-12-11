// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.R

internal enum class BuiltInStarter(val label: Int, val body: Int) {
    Daily(R.string.md_starter_daily, R.string.md_starter_daily_body),
    Cornell(R.string.md_starter_cornell, R.string.md_starter_cornell_body),
    Meeting(R.string.md_starter_meeting, R.string.md_starter_meeting_body),
    Book(R.string.md_starter_book, R.string.md_starter_book_body),
    Weekly(R.string.md_starter_weekly, R.string.md_starter_weekly_body),
    Project(R.string.md_starter_project, R.string.md_starter_project_body);

    fun source(title: String, body: String): String = "# $title\n\n$body\n"
}

/*
 * The new note gallery (flow 3, Templates A1): what each template card and the source beside the
 * grid show. Templates are the notes of the templates folder; a subfolder of it is a category.
 * Pure functions, tested on the JVM.
 */

/** A variable in a template's source, [start] to [end] with the braces; [name] is what it shows. */
data class TemplateField(val start: Int, val end: Int, val name: String)

/** One line of a card's small preview. [width] is a fraction of the card. */
data class PreviewLine(val kind: Kind, val width: Float) {
    enum class Kind { Heading, Task, Bullet, Quote, Table, Text }
}

object TemplateGallery {
    private val variable = Regex("(\\\\?)\\{\\{([^{}]+)\\}\\}")

    /** The `{{…}}` variables of [source], not the escaped `\{{…}}` ones. */
    fun fields(source: String): List<TemplateField> = variable.findAll(source).mapNotNull { m ->
        if (m.groupValues[1].isNotEmpty()) return@mapNotNull null
        TemplateField(m.range.first, m.range.last + 1, fieldName(m.groupValues[2]))
    }.toList()

    /**
     * What a variable shows: `title`, `cursor`, `date` for `{{date:YYYY}}` and `{{date+7d}}`, the
     * question of `{{prompt:Course}}` and `{{select:Rating|1,2}}`.
     */
    fun fieldName(inner: String): String {
        val t = inner.trim()
        val head = t.substringBefore(':')
        return when {
            head.equals("prompt", true) || head.equals("select", true) -> t.substringAfter(':').substringBefore('|').trim().ifEmpty { head.lowercase() }
            t.startsWith("date", true) -> "date"
            t.startsWith("time", true) -> "time"
            else -> head.trim()
        }
    }

    /** "N fields": the different variables. */
    fun fieldCount(source: String): Int = fields(source).map { it.name.lowercase() }.distinct().size

    /** The category of a template: the subfolder of [folder] it sits in, or null at the top. */
    fun category(path: String, folder: String): String? {
        val base = folder.trim('/')
        val rel = if (base.isEmpty()) path else path.removePrefix("$base/").takeIf { it != path } ?: return null
        val parts = rel.split('/')
        return if (parts.size > 1) parts.first() else null
    }

    /** The categories the templates really have, by name. */
    fun categories(paths: List<String>, folder: String): List<String> =
        paths.mapNotNull { category(it, folder) }.distinct().sortedWith(String.CASE_INSENSITIVE_ORDER)

    private fun body(source: String): List<String> {
        val lines = source.split('\n').map { it.trimEnd('\r') }
        if (lines.firstOrNull()?.trim() != "---") return lines
        val close = (1 until lines.size).firstOrNull { lines[it].trim() == "---" || lines[it].trim() == "..." } ?: return lines
        return lines.drop(close + 1)
    }

    /**
     * The picker's preview line: the template's first [lines] lines with its fields ({{date:MMM D}}, {{cursor}}) left
     * out, as a note made from it would never show them raw. A line that was only fields and Markdown marks is dropped.
     */
    fun plainPreview(source: String, lines: Int = 3): String =
        body(source).asSequence()
            .map { it.replace(Regex("\\{\\{[^}]*\\}\\}"), "").replace(Regex("\\s+"), " ").trim() }
            .filter { line -> line.isNotEmpty() && line.any { it.isLetterOrDigit() } }
            .take(lines)
            .joinToString(" · ")

    /** The card's one line: the template's headings ("Goal, Method, Data"), else its first line. */
    fun summary(source: String): String {
        val lines = body(source).map { it.trim() }.filter { it.isNotEmpty() }
        val headings = lines.filter { it.startsWith("#") && !it.contains("{{") }
            .map { it.trimStart('#').trim() }
            .filter { it.isNotEmpty() }
        if (headings.isNotEmpty()) return headings.take(4).joinToString(", ")
        return lines.firstOrNull { !it.contains("{{") }?.trimStart('#', '>', '-', ' ', '*').orEmpty()
    }

    /** The first lines of the template's body as a card's small preview. */
    fun preview(source: String, max: Int = 7): List<PreviewLine> =
        body(source).map { it.trim() }.filter { it.isNotEmpty() && !Regex("^\\|?\\s*:?-{3,}").containsMatchIn(it) }.take(max).map { line ->
            val kind = when {
                line.startsWith("#") -> PreviewLine.Kind.Heading
                Regex("^[-*+]\\s\\[.\\]").containsMatchIn(line) -> PreviewLine.Kind.Task
                Regex("^([-*+]|\\d+\\.)\\s").containsMatchIn(line) -> PreviewLine.Kind.Bullet
                line.startsWith(">") -> PreviewLine.Kind.Quote
                line.startsWith("|") -> PreviewLine.Kind.Table
                else -> PreviewLine.Kind.Text
            }
            PreviewLine(kind, (0.3f + line.length / 50f).coerceAtMost(1f))
        }
}
