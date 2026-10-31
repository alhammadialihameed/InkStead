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

    /** Hides a card until tomorrow's study day. */
    fun bury(card: String, nowMs: Long)

    /** This device's ratings in [deck] since [sinceMs] (the session's start). */
    fun summary(deck: String, sinceMs: Long): StudySummaryInfo

    fun stats(deck: String, days: Int, nowMs: Long): StudyStatsInfo

    /** The preset trained last on the user's own reviews, if any. */
    fun trainedPreset(): TrainedPreset?

    // Cards from handwriting and occlusion cards (LRN-06, LRN-07)

    /** The deck file a notebook's cards go to by default (`Flashcards/<notebook>.md`). */
    fun defaultDeckFile(notebook: String): String

    /** Makes a card from handwriting and adds it to its deck file. */
    fun makeInkCard(card: NewInkCardInfo): MadeCardInfo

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
}
