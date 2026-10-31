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
    private val ratings = mutableListOf<Triple<String, Int, Long>>()

    private fun waiting(deck: String) = cards.filter { (deck.isEmpty() || it.deck == deck || it.deck.startsWith("$deck/")) && it.id !in rated && it.id !in suspended }

    override fun cardMarks(path: String): List<CardMarkInfo> =
        cards.filter { it.path == path }.map { CardMarkInfo(it.id, it.line, it.line, it.form, it.deck, 1, null) }

    override fun overview(nowMs: Long): StudyOverviewInfo {
        val decks = cards.map { it.deck }.distinct().sorted()
        val all = (decks + decks.mapNotNull { d -> d.substringBeforeLast('/', "").takeIf { it.isNotEmpty() } }).distinct().sorted()
        return StudyOverviewInfo(
            decks = all.map { d ->
                val inDeck = cards.filter { it.deck == d || it.deck.startsWith("$d/") }
                DeckInfo(d, d.substringAfterLast('/'), d.count { it == '/' }, waiting(d).size, 0, 0, inDeck.size, "Default")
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

    override fun preview(card: String, nowMs: Long): List<RatingPreviewInfo> =
        listOf(MINUTE_MS, 6 * MINUTE_MS, 10 * MINUTE_MS, 4 * DAY_MS).mapIndexed { i, ms -> RatingPreviewInfo(i + 1, nowMs + ms, ms) }

    override fun cardState(card: String, nowMs: Long): CardStateInfo {
        val r = rated[card] ?: return CardStateInfo("new", dueMs = nowMs)
        return CardStateInfo("review", dueMs = r.second + DAY_MS, lastMs = r.second, ratings = ratings.count { it.first == card })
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

    private val made = mutableListOf<Pair<MadeCardInfo, PageCardMarkInfo?>>()

    override fun defaultDeckFile(notebook: String): String = "Flashcards/$notebook.md"

    override fun makeInkCard(card: NewInkCardInfo): MadeCardInfo {
        val q = card.question as? InkCardSide.Selection
        val file = card.deckFile.ifEmpty { q?.let { defaultDeckFile(it.selection.notebook) } ?: "Flashcards/Cards.md" }
        val m = MadeCardInfo(file, "c_stub${made.size + 1}", made.size)
        made += m to q?.let { PageCardMarkInfo(file, m.block, "question", it.selection.bbox) }
        return m
    }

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

    private companion object {
        const val MINUTE_MS = 60_000L
        const val DAY_MS = 86_400_000L

        fun stubCard(id: String, path: String, line: Int, deck: String, front: String, back: String, form: String = "inline") =
            Flashcard(id, id, path, line, deck, form, 0, if (form == "cloze") front.replace("==membrane==", "[...]") else front, back)
    }
}
