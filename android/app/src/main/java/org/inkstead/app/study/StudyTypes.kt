// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

/*
 * App-side types for the study API of the core (M7): flashcards, the FSRS schedule, study
 * sessions and statistics. They mirror the UniFFI records under their own names, as
 * KnowledgeTypes.kt does for M6; only NativeStudy converts. Times are Unix milliseconds.
 */

/** One card to review: a side of a card block in a note. */
data class Flashcard(
    /** `c_…`; `c_….r` for the other way round, `c_….g<n>` for a cloze gap. */
    val id: String,
    val block: String,
    val path: String,
    /** First line of the card in its note (from 0). */
    val line: Int,
    val deck: String,
    /** `inline`, `inline-both`, `multi`, `multi-both`, `cloze`, `occlusion`. */
    val form: String,
    val side: Int,
    /** Front and back as Markdown. */
    val front: String,
    val back: String,
    /** Occlusion cards: the image (item path), shapes, mode and asked id. */
    val image: String? = null,
    val masks: List<OcclusionShape> = emptyList(),
    val mode: String = "",
    val asked: Int = 0,
    /** A card made from handwriting: its page link (`Biology.ink#page=p-…`). */
    val source: String? = null,
) {
    val isOcclusion: Boolean get() = form == "occlusion"
    val isCloze: Boolean get() = form == "cloze"
}

/** A shape over an occlusion card's image, relative to it (0 to 1). */
data class OcclusionShape(
    val id: Int,
    /** `rect` or `path`. */
    val shape: String,
    val x: Double,
    val y: Double,
    val width: Double,
    val height: Double,
    val d: String = "",
    val label: String? = null,
)

/** A card block in a note, for the editor's card icon. */
data class CardMarkInfo(
    val id: String,
    val line: Int,
    val endLine: Int,
    val form: String,
    val deck: String,
    val sides: Int,
    /** `no-answer`, `duplicate` or null. */
    val warning: String?,
)

data class DeckInfo(
    /** `biology/cell`. */
    val deck: String,
    val name: String,
    val depth: Int,
    val new: Int,
    val learning: Int,
    val due: Int,
    val total: Int,
    val preset: String,
) {
    val waiting: Int get() = new + learning + due
    val parent: String? get() = deck.lastIndexOf('/').takeIf { it > 0 }?.let { deck.substring(0, it) }
}

data class StudyOverviewInfo(
    val decks: List<DeckInfo> = emptyList(),
    val streak: Int = 0,
    val bestStreak: Int = 0,
    val studiedToday: Int = 0,
    val dailyGoal: Int = 0,
    val nextDueMs: Long? = null,
) {
    /** Cards waiting today over all top decks. */
    val waiting: Int get() = decks.filter { it.depth == 0 }.sumOf { it.waiting }

    /** The decks without subdecks: the shelf. */
    val shelf: List<DeckInfo> get() = decks.filter { d -> decks.none { it.parent == d.deck } }
}

data class StudyQueueInfo(
    val cards: List<Flashcard> = emptyList(),
    val new: Int = 0,
    val learning: Int = 0,
    val due: Int = 0,
    val nextDueMs: Long? = null,
)

/** When a card comes back after each rating. */
data class RatingPreviewInfo(
    /** 1 Again, 2 Hard, 3 Good, 4 Easy. */
    val rating: Int,
    val dueMs: Long,
    val intervalMs: Long,
)

data class CardStateInfo(
    /** `new`, `learning`, `review`, `relearning`. */
    val phase: String,
    val step: Int = 0,
    val stability: Float? = null,
    val difficulty: Float? = null,
    val dueMs: Long = 0,
    val lastMs: Long? = null,
    val ratings: Int = 0,
    val lapses: Int = 0,
    val suspended: Boolean = false,
    val buriedUntilMs: Long? = null,
    /** Marked with the star in review (flow 6, Review A1); the schedule is not touched. */
    val starred: Boolean = false,
)

data class StudySummaryInfo(
    val cards: Int = 0,
    val ratings: Int = 0,
    val ms: Long = 0,
    val rightPercent: Int = 0,
    /** Again, Hard, Good, Easy. */
    val byRating: List<Int> = listOf(0, 0, 0, 0),
)

data class StudyStatsInfo(
    val heatmap: List<Int> = emptyList(),
    val heatmapStart: String = "",
    val rightPerDay: List<Int> = emptyList(),
    val againPerDay: List<Int> = emptyList(),
    val retentionPeriod: Float? = null,
    val targetRetention: Float = 90f,
    val forecast: List<Int> = emptyList(),
    val ratingsPeriod: Int = 0,
    val ratingsPerDay: Float = 0f,
    val msPerCard: Int = 0,
    val minutesPerDay: Float = 0f,
    val streak: Int = 0,
    val bestStreak: Int = 0,
    val totalCards: Int = 0,
    val newCards: Int = 0,
    val learningCards: Int = 0,
    val youngCards: Int = 0,
    val matureCards: Int = 0,
    val suspendedCards: Int = 0,
    val reviewsPeriod: Int = 0,
)

/** A preset's training result, for the note under the statistics. */
data class TrainedPreset(val name: String, val trainedAtMs: Long, val errorBefore: Float?, val errorAfter: Float?)

/** A deck study preset, mirroring the core's `StudyPreset` record. */
data class StudyPresetInfo(
    val name: String = DEFAULT_PRESET,
    val w: List<Float> = emptyList(),
    val retention: Float = 0.9f,
    val decks: List<String> = emptyList(),
    val newPerDay: Int = 20,
    val reviewsPerDay: Int = 200,
    val learningSteps: List<Int> = listOf(1, 10),
    val relearningSteps: List<Int> = listOf(10),
    val maxInterval: Int = 36_500,
    /** `reviews-first`, `new-first`, or `mixed`. */
    val order: String = ORDER_REVIEWS_FIRST,
    /** 4 or 2 rating buttons. */
    val buttons: Int = 4,
    val autoTrain: Boolean = true,
    val trainedAtMs: Long = 0,
    val errorBefore: Float? = null,
    val errorAfter: Float? = null,
) {
    /** Reverts configurable study fields to core defaults while preserving identity and deck assignment. */
    fun withDefaults(): StudyPresetInfo = StudyPresetInfo(
        name = name,
        decks = decks,
        trainedAtMs = trainedAtMs,
        errorBefore = errorBefore,
        errorAfter = errorAfter,
    )

    val isDefaultConfig: Boolean
        get() = order == ORDER_REVIEWS_FIRST &&
            buttons == 4 &&
            newPerDay == 20 &&
            reviewsPerDay == 200 &&
            retention == 0.9f &&
            learningSteps == listOf(1, 10) &&
            relearningSteps == listOf(10) &&
            maxInterval == 36_500 &&
            autoTrain &&
            w.isEmpty()

    companion object {
        const val DEFAULT_PRESET = "Default"
        const val ORDER_REVIEWS_FIRST = "reviews-first"
        const val ORDER_NEW_FIRST = "new-first"
        const val ORDER_MIXED = "mixed"
    }
}

/** Part of a page picked with the lasso: what the core needs to draw it. */
data class InkSelectionInfo(
    val notebook: String,
    val page: String,
    val strokes: List<String>,
    val bbox: org.inkstead.app.ink.InkRect,
    /** The app's picture when a PDF or a picture is behind the ink. */
    val png: ByteArray? = null,
) {
    override fun equals(other: Any?): Boolean =
        other is InkSelectionInfo && other.notebook == notebook && other.page == page && other.strokes == strokes && other.bbox == bbox

    override fun hashCode(): Int = strokes.hashCode() * 31 + page.hashCode()
}

/** A stroke written in the card panel. */
data class WrittenInk(val style: org.inkstead.app.ink.StrokeStyle, val points: List<org.inkstead.app.ink.InkPoint>)

/** One side of a new card from handwriting. */
sealed interface InkCardSide {
    /** Lassoed strokes; with [text], recognized text goes on the card instead. */
    data class Selection(val selection: InkSelectionInfo, val text: String? = null) : InkCardSide
    data class Text(val text: String) : InkCardSide
    data class Written(val strokes: List<WrittenInk>) : InkCardSide
}

data class NewInkCardInfo(
    val question: InkCardSide,
    val answer: InkCardSide,
    /** Empty for the notebook's deck file. */
    val deckFile: String = "",
    val bothWays: Boolean = false,
    val includeBackground: Boolean = false,
)

data class MadeCardInfo(val deckFile: String, val block: String, val line: Int)

/** A card made from strokes on a page, for its mark there. */
data class PageCardMarkInfo(
    val deckFile: String,
    val block: String,
    /** `question` or `answer`. */
    val side: String,
    val bbox: org.inkstead.app.ink.InkRect,
)

/** One question of a quiz (LRN-08). */
data class QuizQuestionInfo(
    val id: String,
    /** `choice`, `true-false`, `type`, `write` or `match`. */
    val kind: String,
    val prompt: String,
    val options: List<String> = emptyList(),
    /** Choice: the right options. True or false: `[0]` true, `[1]` false. */
    val correct: List<Int> = emptyList(),
    val statement: String? = null,
    val accepted: List<String> = emptyList(),
    val left: List<String> = emptyList(),
    val right: List<String> = emptyList(),
    /** Match: `right[pairOf[i]]` belongs to `left[i]`. */
    val pairOf: List<Int> = emptyList(),
    val cards: List<String> = emptyList(),
    val imageAnswer: Boolean = false,
)

data class QuizInfo(
    /** The quiz file, or `deck:<deck>`. */
    val source: String,
    val title: String,
    val questions: List<QuizQuestionInfo>,
    /** Seconds, 0 for none. */
    val timeLimit: Int = 0,
) {
    val isDeck: Boolean get() = source.startsWith("deck:")
}

data class QuizSettings(
    val count: Int = 10,
    val kinds: List<String> = listOf("choice", "type", "match"),
    val hardOnly: Boolean = false,
    val shuffle: Boolean = true,
    /** Seconds, 0 for none. */
    val timeLimit: Int = 0,
    val seed: Long = 0,
)

data class QuizAnswerInfo(val question: String, val cards: List<String>, val right: Boolean)

data class QuizResultInfo(val quiz: String, val tMs: Long, val score: Int, val of: Int, val wrong: List<String>)

/** The study timer now (LRN-09). One timer runs per library; its times are in the synced state. */
data class TimerStateInfo(
    /** `focus`, `short-break`, `long-break`, `stopwatch`, or empty. */
    val phase: String = "",
    val running: Boolean = false,
    val paused: Boolean = false,
    val endsAtMs: Long = 0,
    val remainingMs: Long = 0,
    val elapsedMs: Long = 0,
    val durationMs: Long = 0,
    /** The notebook, folder or tag the time goes to. */
    val subject: String = "",
    val block: Int = 0,
    val longEvery: Int = 4,
    /** The phase to start next, when a phase ended without auto-continue. */
    val next: String = "",
    val device: String = "",
) {
    /** Shown while running, or while a next phase waits to be started. */
    val visible: Boolean get() = running || next.isNotEmpty()
}

data class TimerSettingsInfo(
    val focusMin: Int = 25,
    val shortMin: Int = 5,
    val longMin: Int = 15,
    val longEvery: Int = 4,
    val autoContinue: Boolean = false,
    val dailyLine: Boolean = false,
)

data class StudySessionInfo(val subject: String, val startMs: Long, val minutes: Int, val kind: String)

data class SubjectTimeInfo(val subject: String, val minutes: Int, val blocks: Int)

data class TimerStatsInfo(
    val minutesPerDay: List<Int> = emptyList(),
    val subjects: List<SubjectTimeInfo> = emptyList(),
    val minutes: Int = 0,
    val blocks: Int = 0,
)

/** Focus mode on this device (LRN-10), kept by the core so it is still known after a crash. */
data class FocusRecordInfo(val sinceMs: Long, val dndBefore: Int?)
