// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import org.inkstead.app.ink.InkLibraryHandle

/**
 * The M7 calls without the native core: a small sample deck kept in memory, so the study
 * screens work with the stub core and in unit tests. Ratings move a card out of today's
 * queue; there is no real scheduler.
 */
object StubStudy : StudyCore {
    override val isNative: Boolean = false

    override fun library(library: InkLibraryHandle): StudyLibrary = StubStudyLibrary()

    override fun defaultQuizSettings(): QuizSettings = QuizSettings()

    /** Case and the space around the answer do not count; one letter off is `almost`. */
    override fun checkAnswer(given: String, accepted: List<String>): String {
        val g = given.trim().lowercase()
        if (g.isEmpty()) return "wrong"
        val answers = accepted.map { it.trim().lowercase() }
        return when {
            g in answers -> "right"
            answers.any { it.length > 3 && oneEditApart(g, it) } -> "almost"
            else -> "wrong"
        }
    }

    private fun oneEditApart(a: String, b: String): Boolean {
        if (kotlin.math.abs(a.length - b.length) > 1) return false
        var i = 0
        while (i < minOf(a.length, b.length) && a[i] == b[i]) i++
        return a.drop(i + if (a.length >= b.length) 1 else 0) == b.drop(i + if (b.length >= a.length) 1 else 0)
    }
}

internal class StubStudyLibrary : StudyLibrary {
    private val cards = listOf(
        stubCard("c_1", "Biology.md", 2, "biology/cell", "What does the mitochondrion make?", "ATP"),
        stubCard("c_2", "Biology.md", 3, "biology/cell", "Where is the DNA of a cell?", "In the nucleus"),
        stubCard("c_3", "Biology.md", 4, "biology/cell", "The cell's ==membrane== keeps it apart.", "The cell's ==membrane== keeps it apart.", form = "cloze"),
        stubCard("c_4", "Words.md", 2, "dutch", "de appel", "the apple"),
    )
    private val rated = LinkedHashMap<String, Pair<Int, Long>>()
    private val suspended = mutableSetOf<String>()
    private val starred = mutableSetOf<String>()
    private val ratings = mutableListOf<Triple<String, Int, Long>>()
    private val presetStore = linkedMapOf(StudyPresetInfo.DEFAULT_PRESET to StudyPresetInfo())

    private fun presetForDeck(deck: String): StudyPresetInfo {
        val matching = presetStore.values.firstOrNull { p ->
            p.name != StudyPresetInfo.DEFAULT_PRESET && p.decks.any { d -> deck.equals(d, ignoreCase = true) || deck.startsWith("$d/", ignoreCase = true) }
        }
        return matching ?: presetStore[StudyPresetInfo.DEFAULT_PRESET] ?: StudyPresetInfo()
    }

    private fun waiting(deck: String) = cards.filter { (deck.isEmpty() || it.deck == deck || it.deck.startsWith("$deck/")) && it.id !in rated && it.id !in suspended }

    override fun cardMarks(path: String): List<CardMarkInfo> =
        cards.filter { it.path == path }.map { CardMarkInfo(it.id, it.line, it.line, it.form, it.deck, 1, null) }

    override fun overview(nowMs: Long): StudyOverviewInfo {
        val decks = cards.map { it.deck }.distinct().sorted()
        val all = (decks + decks.mapNotNull { d -> d.substringBeforeLast('/', "").takeIf { it.isNotEmpty() } }).distinct().sorted()
        return StudyOverviewInfo(
            decks = all.map { d ->
                val inDeck = cards.filter { it.deck == d || it.deck.startsWith("$d/") }
                DeckInfo(d, d.substringAfterLast('/'), d.count { it == '/' }, waiting(d).size, 0, 0, inDeck.size, presetForDeck(d).name)
            },
            streak = if (ratings.isEmpty()) 0 else 1,
            bestStreak = 1,
            studiedToday = ratings.size,
            dailyGoal = 20,
            nextDueMs = if (rated.isEmpty()) null else nowMs + DAY_MS,
        )
    }

    override fun queue(deck: String, extraNew: Int, nowMs: Long): StudyQueueInfo {
        val w = waiting(deck)
        return StudyQueueInfo(w, w.size, 0, 0, if (w.isEmpty() && rated.isNotEmpty()) nowMs + DAY_MS else null)
    }

    override fun practice(deck: String, count: Int, nowMs: Long): List<Flashcard> =
        cards.filter { deck.isEmpty() || it.deck == deck || it.deck.startsWith("$deck/") }.take(count)

    override fun preview(card: String, nowMs: Long): List<RatingPreviewInfo> {
        val deck = cards.firstOrNull { it.id == card }?.deck.orEmpty()
        val two = presetForDeck(deck).buttons == 2
        val all = listOf(MINUTE_MS, 6 * MINUTE_MS, 10 * MINUTE_MS, 4 * DAY_MS).mapIndexed { i, ms -> RatingPreviewInfo(i + 1, nowMs + ms, ms) }
        return if (two) listOf(all[0], all[2]) else all
    }

    override fun cardState(card: String, nowMs: Long): CardStateInfo {
        val r = rated[card] ?: return CardStateInfo("new", dueMs = nowMs, starred = card in starred)
        return CardStateInfo("review", dueMs = r.second + DAY_MS, lastMs = r.second, ratings = ratings.count { it.first == card }, starred = card in starred)
    }

    override fun rate(card: String, rating: Int, ms: Int, nowMs: Long): CardStateInfo {
        rated[card] = rating to nowMs
        ratings += Triple(card, rating, nowMs)
        return cardState(card, nowMs)
    }

    override fun undo(nowMs: Long): String? {
        val last = ratings.removeLastOrNull() ?: return null
        rated.remove(last.first)
        return last.first
    }

    override fun suspend(card: String, suspend: Boolean, nowMs: Long) {
        if (suspend) suspended += card else suspended -= card
    }

    override fun star(card: String, starred: Boolean, nowMs: Long) {
        if (starred) this.starred += card else this.starred -= card
    }

    override fun bury(card: String, nowMs: Long) {
        suspended += card
    }

    override fun summary(deck: String, sinceMs: Long): StudySummaryInfo {
        val mine = ratings.filter { it.third >= sinceMs }
        val by = (1..4).map { r -> mine.count { it.second == r } }
        val right = if (mine.isEmpty()) 0 else 100 * mine.count { it.second > 1 } / mine.size
        return StudySummaryInfo(mine.map { it.first }.distinct().size, mine.size, mine.size * 8_000L, right, by)
    }

    override fun stats(deck: String, days: Int, nowMs: Long): StudyStatsInfo = StudyStatsInfo(
        heatmap = List(365) { 0 } .let { it.dropLast(1) + ratings.size },
        rightPerDay = List(days) { 0 }.let { it.dropLast(1) + ratings.count { r -> r.second > 1 } },
        againPerDay = List(days) { 0 }.let { it.dropLast(1) + ratings.count { r -> r.second == 1 } },
        forecast = List(30) { if (it == 1) rated.size else 0 },
        ratingsPeriod = ratings.size,
        ratingsPerDay = ratings.size.toFloat() / days,
        msPerCard = if (ratings.isEmpty()) 0 else 8_000,
        streak = if (ratings.isEmpty()) 0 else 1,
        bestStreak = 1,
        totalCards = cards.size,
        newCards = cards.size - rated.size,
    )

    override fun trainedPreset(): TrainedPreset? = null

    override fun presets(): List<StudyPresetInfo> = presetStore.values.toList()

    override fun setPreset(preset: StudyPresetInfo) {
        val key = preset.name.ifBlank { StudyPresetInfo.DEFAULT_PRESET }
        val normalized = preset.copy(
            name = key,
            order = when (preset.order) {
                StudyPresetInfo.ORDER_NEW_FIRST, StudyPresetInfo.ORDER_MIXED -> preset.order
                else -> StudyPresetInfo.ORDER_REVIEWS_FIRST
            },
            buttons = if (preset.buttons == 2) 2 else 4,
        )
        presetStore[key] = normalized
    }

    override fun removePreset(name: String) {
        require(name != StudyPresetInfo.DEFAULT_PRESET) { "Cannot remove Default preset" }
        presetStore.remove(name)
    }

    private val made = mutableListOf<Pair<MadeCardInfo, PageCardMarkInfo?>>()

    override fun defaultDeckFile(notebook: String): String = "Flashcards/$notebook.md"

    override fun makeInkCard(card: NewInkCardInfo): MadeCardInfo {
        val q = card.question as? InkCardSide.Selection
        val file = card.deckFile.ifEmpty { q?.let { defaultDeckFile(it.selection.notebook) } ?: "Flashcards/Cards.md" }
        val m = MadeCardInfo(file, "c_stub${made.size + 1}", made.size)
        made += m to q?.let { PageCardMarkInfo(file, m.block, "question", it.selection.bbox) }
        return m
    }

    override fun removeCard(deckFile: String, block: String): Boolean =
        made.removeAll { it.first.deckFile == deckFile && it.first.block == block }

    override fun updateInkCard(deckFile: String, block: String) = Unit

    override fun pageCardMarks(notebook: String, page: String): List<PageCardMarkInfo> =
        made.mapNotNull { it.second }

    override fun makeOcclusionCard(image: InkSelectionInfo, masks: List<OcclusionShape>, mode: String, deckFile: String, notebook: String): MadeCardInfo {
        require(masks.isNotEmpty()) { "no shapes" }
        val m = MadeCardInfo(deckFile.ifEmpty { defaultDeckFile(notebook) }, "c_stub${made.size + 1}", made.size)
        made += m to PageCardMarkInfo(m.deckFile, m.block, "question", image.bbox)
        return m
    }

    override fun pageTapeMasks(notebook: String, page: String, area: org.inkstead.app.ink.InkRect?): List<OcclusionShape> = emptyList()

    override fun occlusionFromTape(notebook: String, page: String, deckFile: String): MadeCardInfo =
        throw IllegalStateException("No tape on this page")

    private val results = mutableListOf<QuizResultInfo>()

    /** Typed questions of the sample cards, without the core's choice and match questions. */
    override fun quizFromDeck(deck: String, settings: QuizSettings, nowMs: Long): QuizInfo {
        val asked = cards.filter { !it.isCloze && (deck.isEmpty() || it.deck == deck || it.deck.startsWith("$deck/")) }.take(settings.count)
        val questions = if ("type" in settings.kinds) asked.map { QuizQuestionInfo(it.id, "type", it.front, accepted = listOf(it.back), cards = listOf(it.id)) } else emptyList()
        return QuizInfo("deck:$deck", deck.ifEmpty { "All decks" }, questions, settings.timeLimit)
    }

    override fun quizFromFile(path: String, settings: QuizSettings): QuizInfo =
        throw IllegalStateException("Quiz files need the core")

    override fun quizFinish(quiz: String, answers: List<QuizAnswerInfo>, countsAsReview: Boolean, nowMs: Long): QuizResultInfo {
        if (countsAsReview) answers.forEach { a -> a.cards.forEach { rate(it, if (a.right) 3 else 1, 0, nowMs) } }
        return QuizResultInfo(quiz, nowMs, answers.count { it.right }, answers.size, answers.filter { !it.right }.map { it.question })
            .also { results += it }
    }

    override fun quizResults(quiz: String): List<QuizResultInfo> = results.filter { quiz.isEmpty() || it.quiz == quiz }

    override fun quizHtml(quiz: QuizInfo, lang: String): String =
        throw IllegalStateException("Export needs the core")

    private var timer = TimerStateInfo()
    private val sessions = mutableListOf<StudySessionInfo>()
    private var focus: FocusRecordInfo? = null
    private val settings = TimerSettingsInfo()

    override fun timerSettings(): TimerSettingsInfo = settings

    override fun timer(nowMs: Long): TimerStateInfo = timer.now(nowMs)

    private fun TimerStateInfo.now(nowMs: Long): TimerStateInfo = when {
        !running -> this
        // A stopwatch keeps its start (less the paused time) in endsAtMs.
        phase == "stopwatch" -> if (paused) this else copy(elapsedMs = nowMs - endsAtMs)
        paused -> this
        else -> copy(remainingMs = (endsAtMs - nowMs).coerceAtLeast(0))
    }

    private fun minutesOf(phase: String) = when (phase) {
        "short-break" -> settings.shortMin
        "long-break" -> settings.longMin
        else -> settings.focusMin
    }

    override fun timerStart(phase: String, subject: String, nowMs: Long): TimerStateInfo {
        val block = if (phase == "focus") (if (timer.block >= settings.longEvery) 1 else timer.block + 1) else timer.block
        val ms = if (phase == "stopwatch") 0L else minutesOf(phase) * MINUTE_MS
        timer = TimerStateInfo(phase, true, false, if (phase == "stopwatch") nowMs else nowMs + ms, ms, 0, ms, subject, block.coerceAtLeast(1), settings.longEvery)
        return timer
    }

    override fun timerPause(nowMs: Long): TimerStateInfo {
        timer = timer.now(nowMs).copy(paused = true)
        return timer
    }

    override fun timerResume(nowMs: Long): TimerStateInfo {
        timer = timer.copy(paused = false, endsAtMs = if (timer.phase == "stopwatch") nowMs - timer.elapsedMs else nowMs + timer.remainingMs)
        return timer
    }

    override fun timerStop(nowMs: Long): StudySessionInfo? {
        val t = timer.now(nowMs)
        timer = TimerStateInfo()
        val ms = if (t.phase == "stopwatch") t.elapsedMs else t.durationMs - t.remainingMs
        if (!t.running || t.phase.endsWith("break") || ms < MINUTE_MS) return null
        return StudySessionInfo(t.subject, nowMs - ms, (ms / MINUTE_MS).toInt(), if (t.phase == "stopwatch") "stopwatch" else "focus").also { sessions += it }
    }

    override fun timerSkip(nowMs: Long): TimerStateInfo {
        val next = nextPhase(timer)
        timer = timer.copy(running = false, paused = false, next = next)
        return timer
    }

    private fun nextPhase(t: TimerStateInfo) = when {
        t.phase != "focus" -> "focus"
        t.block >= t.longEvery -> "long-break"
        else -> "short-break"
    }

    override fun timerTick(nowMs: Long): Pair<TimerStateInfo, String?> {
        val t = timer.now(nowMs)
        if (!t.running || t.paused || t.phase == "stopwatch" || t.endsAtMs > nowMs) return t to null
        if (t.phase == "focus") sessions += StudySessionInfo(t.subject, t.endsAtMs - t.durationMs, (t.durationMs / MINUTE_MS).toInt(), "focus")
        timer = t.copy(running = false, remainingMs = 0, next = nextPhase(t))
        return timer to t.phase
    }

    override fun timerStats(days: Int, nowMs: Long): TimerStatsInfo {
        val bySubject = sessions.groupBy { it.subject }.map { (s, l) -> SubjectTimeInfo(s, l.sumOf { it.minutes }, l.size) }
        return TimerStatsInfo(List(days) { 0 }.dropLast(1) + sessions.sumOf { it.minutes }, bySubject, sessions.sumOf { it.minutes }, sessions.size)
    }

    override fun focusBegin(dndBefore: Int?, nowMs: Long) {
        focus = FocusRecordInfo(nowMs, dndBefore)
    }

    override fun focusEnd(): FocusRecordInfo? = focus.also { focus = null }

    override fun focusStatus(): FocusRecordInfo? = focus

    private companion object {
        const val MINUTE_MS = 60_000L
        const val DAY_MS = 86_400_000L

        fun stubCard(id: String, path: String, line: Int, deck: String, front: String, back: String, form: String = "inline") =
            Flashcard(id, id, path, line, deck, form, 0, if (form == "cloze") front.replace("==membrane==", "[...]") else front, back)
    }
}
