// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import org.inkstead.app.ink.InkLibraryHandle

/**
 * The M7 part of the core as the app sees it. [StudyBridge] picks the native one (UniFFI) or
 * [StubStudy].
 *
 * Calls can throw when a file cannot be read or written; the screens catch and show a message.
 */
interface StudyCore {
    val isNative: Boolean

    /** The M7 calls of an open library; [library] must come from the same core. */
    fun library(library: InkLibraryHandle): StudyLibrary

    /** The default quiz settings: 10 questions of multiple choice, type and mix and match. */
    fun defaultQuizSettings(): QuizSettings

    /** Compares a typed answer: `right`, `almost` (one letter off) or `wrong`. */
    fun checkAnswer(given: String, accepted: List<String>): String
}

/** The M7 calls on an open library. Paths are library paths; [nowMs] is the device clock. */
interface StudyLibrary {
    // Cards and decks (LRN-03, LRN-04)

    /** The card blocks of a note, for the editor's card icons. */
    fun cardMarks(path: String): List<CardMarkInfo>

    fun overview(nowMs: Long): StudyOverviewInfo

    /** The cards to review now in [deck] and its subdecks (`""` for all). */
    fun queue(deck: String, extraNew: Int, nowMs: Long): StudyQueueInfo

    /** "Practice more": cards most at risk first; they are not rated. */
    fun practice(deck: String, count: Int, nowMs: Long): List<Flashcard>

    fun preview(card: String, nowMs: Long): List<RatingPreviewInfo>

    fun cardState(card: String, nowMs: Long): CardStateInfo

    // Reviews (LRN-05)

    /** Records a rating (1 to 4) after [ms] on the card. */
    fun rate(card: String, rating: Int, ms: Int, nowMs: Long): CardStateInfo

    /** Takes back this device's last rating; returns the card. */
    fun undo(nowMs: Long): String?

    fun suspend(card: String, suspend: Boolean, nowMs: Long)

    /**
     * Puts the star on a card or takes it off (flow 6, Review A1). A star or unstar event in the
     * review history, so it syncs; when the card comes back is not changed.
     */
    fun star(card: String, starred: Boolean, nowMs: Long)

    /** Hides a card until tomorrow's study day. */
    fun bury(card: String, nowMs: Long)

    /** This device's ratings in [deck] since [sinceMs] (the session's start). */
    fun summary(deck: String, sinceMs: Long): StudySummaryInfo

    fun stats(deck: String, days: Int, nowMs: Long): StudyStatsInfo

    /** The preset trained last on the user's own reviews, if any. */
    fun trainedPreset(): TrainedPreset?

    /** All study presets in the library, including `Default`. */
    fun presets(): List<StudyPresetInfo>

    /** Saves a study preset by name (creates or updates). */
    fun setPreset(preset: StudyPresetInfo)

    /** Removes a non-default study preset by name. */
    fun removePreset(name: String)

    // Cards from handwriting and occlusion cards (LRN-06, LRN-07)

    /** The deck file a notebook's cards go to by default (`Flashcards/<notebook>.md`). */
    fun defaultDeckFile(notebook: String): String

    /** Makes a card from handwriting and adds it to its deck file. */
    fun makeInkCard(card: NewInkCardInfo): MadeCardInfo

    /**
     * Takes a card that was just made out of its deck file again (Undo on the "Added to …"
     * snackbar, #185). False when the file has no such card any more.
     */
    fun removeCard(deckFile: String, block: String): Boolean

    /** "Update from source": draws a card's images again from its strokes. */
    fun updateInkCard(deckFile: String, block: String)

    /** Cards made from strokes on a page, for their marks. */
    fun pageCardMarks(notebook: String, page: String): List<PageCardMarkInfo>

    /**
     * Makes an occlusion card over the lassoed [image]; [masks] are relative to the picture the
     * core draws (the ink with a margin of 4 pt). [mode] is `hide-all-guess-one` or
     * `hide-one-guess-one`.
     */
    fun makeOcclusionCard(image: InkSelectionInfo, masks: List<OcclusionShape>, mode: String, deckFile: String, notebook: String): MadeCardInfo

    /** The tape strips on a page as shapes relative to [area] (null for the whole page). */
    fun pageTapeMasks(notebook: String, page: String, area: org.inkstead.app.ink.InkRect?): List<OcclusionShape>

    /** "Make occlusion cards from tape" for a whole page. */
    fun occlusionFromTape(notebook: String, page: String, deckFile: String): MadeCardInfo

    // Quizzes (LRN-08)

    /** A quiz from the cards of [deck] and its subdecks (`""` for all). */
    fun quizFromDeck(deck: String, settings: QuizSettings, nowMs: Long): QuizInfo

    /** A quiz from a note tagged `#quiz`. */
    fun quizFromFile(path: String, settings: QuizSettings): QuizInfo

    /** Records a finished quiz; with [countsAsReview] the cards asked are rated Good or Again. */
    fun quizFinish(quiz: String, answers: List<QuizAnswerInfo>, countsAsReview: Boolean, nowMs: Long): QuizResultInfo

    /** Finished quizzes of a quiz file or deck (`""` for all). */
    fun quizResults(quiz: String): List<QuizResultInfo>

    /** "Export as HTML": one file that runs offline in any browser. */
    fun quizHtml(quiz: QuizInfo, lang: String): String

    // The study timer and focus mode (LRN-09, LRN-10)

    fun timerSettings(): TimerSettingsInfo

    fun timer(nowMs: Long): TimerStateInfo

    /** Starts `focus`, `short-break`, `long-break` or `stopwatch` for [subject]. */
    fun timerStart(phase: String, subject: String, nowMs: Long): TimerStateInfo

    fun timerPause(nowMs: Long): TimerStateInfo

    fun timerResume(nowMs: Long): TimerStateInfo

    /** Stops the timer; returns the session when it counted (a minute or more). */
    fun timerStop(nowMs: Long): StudySessionInfo?

    fun timerSkip(nowMs: Long): TimerStateInfo

    /** Settles a phase that ended; the second value is the phase that just ended, if any. */
    fun timerTick(nowMs: Long): Pair<TimerStateInfo, String?>

    fun timerStats(days: Int, nowMs: Long): TimerStatsInfo

    /** Focus mode starts on this device; [dndBefore] is the Do Not Disturb filter to restore. */
    fun focusBegin(dndBefore: Int?, nowMs: Long)

    /** Focus mode ends; returns the record, to restore Do Not Disturb. */
    fun focusEnd(): FocusRecordInfo?

    /** Focus mode as recorded on this device, e.g. after a crash. */
    fun focusStatus(): FocusRecordInfo?
}
