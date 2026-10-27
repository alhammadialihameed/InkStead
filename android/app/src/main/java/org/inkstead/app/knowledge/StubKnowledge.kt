// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.tasks.CalendarTxt
import org.inkstead.app.tasks.TodoTxt
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.TemporalAdjusters

/**
 * The M6 functions without the native core: enough for every screen to work and for previews
 * and UI tests (a few tasks, one base, a two-slide deck). Not a reference for any format.
 */
object StubKnowledge : KnowledgeCore {
    override val isNative: Boolean = false

    override fun markdownBlocks(text: String): List<MdBlock> = StubBlocks.blocks(text)

    private val keywords = setOf(
        "fun", "val", "var", "class", "object", "if", "else", "for", "while", "return", "def", "import", "from", "let",
        "const", "function", "fn", "pub", "struct", "enum", "impl", "match", "true", "false", "null", "None", "True",
        "False", "in", "is", "as", "new", "public", "private", "static", "void", "int", "string", "async", "await",
    )
    private val token = Regex("(\"(?:[^\"\\\\\\n]|\\\\.)*\"|'(?:[^'\\\\\\n]|\\\\.)*')|(//[^\\n]*|#[^\\n]*)|\\b(\\d+(?:\\.\\d+)?)\\b|\\b([A-Za-z_]\\w*)\\b")

    /** A rough highlighter: strings, comments, numbers and common keywords. */
    override fun highlightCode(lang: String, code: String, dark: Boolean, firstLine: Int, lastLine: Int): List<CodeSpan> {
        if (lang.isBlank() || lang !in codeLanguages()) return emptyList()
        val string = if (dark) "#A3BE8C" else "#183691"
        val comment = if (dark) "#65737E" else "#969896"
        val number = if (dark) "#D08770" else "#0086B3"
        val keyword = if (dark) "#B48EAD" else "#A71D5D"
        val hashComments = lang in setOf("python", "py", "sh", "bash", "ruby", "yaml", "r", "toml")
        val out = ArrayList<CodeSpan>()
        for (m in token.findAll(code)) {
            val r = m.range
            when {
                m.groups[1] != null -> out += CodeSpan(r.first, r.last + 1, string)
                m.groups[2] != null && (m.value.startsWith("//") || hashComments) -> out += CodeSpan(r.first, r.last + 1, comment, italic = true)
                m.groups[3] != null -> out += CodeSpan(r.first, r.last + 1, number)
                m.groups[4] != null && m.value in keywords -> out += CodeSpan(r.first, r.last + 1, keyword, bold = true)
            }
        }
        return out
    }

    override fun codeLanguages(): List<String> = listOf(
        "bash", "c", "cpp", "csharp", "css", "dart", "go", "html", "java", "javascript", "js", "json", "kotlin", "lua",
        "php", "py", "python", "r", "ruby", "rust", "sh", "sql", "swift", "toml", "ts", "typescript", "yaml",
    )

    /** No SVG renderer in the stub: an empty array, and the app shows the source instead. */
    override fun svgToPng(svg: String, scale: Float): ByteArray = ByteArray(0)

    override fun formatDate(pattern: String, ms: Long, lang: String): String = MomentFormat.format(pattern, ms, lang)

    private val weekdayWords = mapOf(
        DayOfWeek.MONDAY to listOf("monday", "maandag", "الاثنين", "الإثنين"),
        DayOfWeek.TUESDAY to listOf("tuesday", "dinsdag", "الثلاثاء"),
        DayOfWeek.WEDNESDAY to listOf("wednesday", "woensdag", "الأربعاء"),
        DayOfWeek.THURSDAY to listOf("thursday", "donderdag", "الخميس"),
        DayOfWeek.FRIDAY to listOf("friday", "vrijdag", "الجمعة"),
        DayOfWeek.SATURDAY to listOf("saturday", "zaterdag", "السبت"),
        DayOfWeek.SUNDAY to listOf("sunday", "zondag", "الأحد"),
    )

    /** A few phrases in English, Dutch and Arabic: today, tomorrow, weekdays, next week, every ... */
    override fun parseNaturalDate(text: String, lang: String, nowMs: Long): NaturalDate? {
        val today = Instant.ofEpochMilli(nowMs).atZone(ZoneId.systemDefault()).toLocalDate()
        val lower = text.lowercase()
        fun find(words: List<String>): IntRange? = words.firstNotNullOfOrNull { w ->
            Regex("(?<![\\p{L}])" + Regex.escape(w) + "(?![\\p{L}])").find(lower)?.range
        }
        var date: LocalDate? = null
        var range: IntRange? = null
        var recurrence: String? = null
        find(listOf("every day", "elke dag", "كل يوم"))?.let { range = it; date = today; recurrence = "every day" }
        if (range == null) {
            for ((day, words) in weekdayWords) {
                val every = find(words.flatMap { listOf("every $it", "elke $it", "كل $it") })
                if (every != null) {
                    range = every
                    date = today.with(TemporalAdjusters.nextOrSame(day))
                    recurrence = "every " + day.name.lowercase()
                    break
                }
            }
        }
        if (range == null) find(listOf("today", "vandaag", "اليوم"))?.let { range = it; date = today }
        if (range == null) find(listOf("tomorrow", "morgen", "غدا", "غداً"))?.let { range = it; date = today.plusDays(1) }
        if (range == null) find(listOf("next week", "volgende week", "الأسبوع القادم"))?.let { range = it; date = today.with(TemporalAdjusters.next(DayOfWeek.MONDAY)) }
        if (range == null) {
            for ((day, words) in weekdayWords) {
                val r = find(words) ?: continue
                range = r
                date = today.with(TemporalAdjusters.next(day))
                break
            }
        }
        val r = range ?: return null
        val d = date ?: return null
        // A time right after the phrase: "tomorrow 9:00", "morgen om 14:30".
        val after = Regex("^\\s*(?:at |om |الساعة )?(\\d{1,2})[:.](\\d{2})").find(text.substring(r.last + 1))
        val time = after?.let { "${it.groupValues[1].padStart(2, '0')}:${it.groupValues[2]}" }
        val end = if (after != null) r.last + 1 + after.range.last + 1 else r.last + 1
        return NaturalDate(r.first, end, d.toString(), time, recurrence)
    }

    override fun todoSpans(text: String, today: String): List<TxtSpan> = TodoTxt.spans(text, today)

    override fun calendarSpans(text: String, today: String): List<TxtSpan> = CalendarTxt.spans(text, today)

    override fun library(library: InkLibraryHandle): KnowledgeLibrary = StubKnowledgeLibrary(library)
}
