// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import org.inkstead.app.core.NativeLibrary
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.core.InkLibrary
import org.inkstead.core.CardStateInfo as FfiCardState
import org.inkstead.core.StudyCard as FfiStudyCard

/**
 * [StudyCore] on top of the M7 UniFFI bindings. Only translates types. StudyBridge finds this
 * object by name; it is compiled only when the bindings carry the M7 API (see
 * app/build.gradle.kts), and its libraries must have been opened by NativeCore.
 *
 * UniFFI names as in NativeCore: u32 is UInt, u8 is UByte, u64 is ULong.
 */
object NativeStudy : StudyCore {
    override val isNative: Boolean = true

    override fun library(library: InkLibraryHandle): StudyLibrary {
        val lib = (library as? NativeLibrary)?.lib ?: throw IllegalArgumentException("The M7 calls need a library opened by the native core")
        return NativeStudyLibrary(lib)
    }
}

private class NativeStudyLibrary(private val lib: InkLibrary) : StudyLibrary {
    override fun cardMarks(path: String): List<CardMarkInfo> = lib.cardMarks(path).map {
        CardMarkInfo(it.id, it.line.toInt(), it.endLine.toInt(), it.form, it.deck, it.sides.toInt(), it.warning)
    }

    override fun overview(nowMs: Long): StudyOverviewInfo = lib.studyOverview(nowMs).let { o ->
        StudyOverviewInfo(
            decks = o.decks.map { DeckInfo(it.deck, it.name, it.depth.toInt(), it.new.toInt(), it.learning.toInt(), it.due.toInt(), it.total.toInt(), it.preset) },
            streak = o.streak.toInt(),
            bestStreak = o.bestStreak.toInt(),
            studiedToday = o.studiedToday.toInt(),
            dailyGoal = o.dailyGoal.toInt(),
            nextDueMs = o.nextDueMs,
        )
    }

    override fun queue(deck: String, extraNew: Int, nowMs: Long): StudyQueueInfo = lib.studyQueue(deck, extraNew.u(), nowMs).let { q ->
        StudyQueueInfo(q.cards.map { it.toApp() }, q.new.toInt(), q.learning.toInt(), q.due.toInt(), q.nextDueMs)
    }

    override fun practice(deck: String, count: Int, nowMs: Long): List<Flashcard> =
        lib.studyPractice(deck, count.u(), nowMs).map { it.toApp() }

    override fun preview(card: String, nowMs: Long): List<RatingPreviewInfo> =
        lib.studyPreview(card, nowMs).map { RatingPreviewInfo(it.rating.toInt(), it.dueMs, it.intervalMs) }

    override fun cardState(card: String, nowMs: Long): CardStateInfo = lib.studyCardState(card, nowMs).toApp()

    override fun rate(card: String, rating: Int, ms: Int, nowMs: Long): CardStateInfo =
        lib.studyRate(card, rating.coerceIn(1, 4).toUByte(), ms.u(), nowMs).toApp()

    override fun undo(nowMs: Long): String? = lib.studyUndo(nowMs)

    override fun suspend(card: String, suspend: Boolean, nowMs: Long) = lib.studySuspend(card, suspend, nowMs)

    override fun bury(card: String, nowMs: Long) = lib.studyBury(card, nowMs)

    override fun summary(deck: String, sinceMs: Long): StudySummaryInfo = lib.studySummary(deck, sinceMs).let {
        StudySummaryInfo(it.cards.toInt(), it.ratings.toInt(), it.ms.toLong(), it.rightPercent.toInt(), it.byRating.map(UInt::toInt))
    }

    override fun stats(deck: String, days: Int, nowMs: Long): StudyStatsInfo = lib.studyStats(deck, days.u(), nowMs).let { s ->
        StudyStatsInfo(
            heatmap = s.heatmap.map(UInt::toInt),
            heatmapStart = s.heatmapStart,
            rightPerDay = s.rightPerDay.map(UInt::toInt),
            againPerDay = s.againPerDay.map(UInt::toInt),
            retentionPeriod = s.retentionPeriod,
            targetRetention = s.targetRetention,
            forecast = s.forecast.map(UInt::toInt),
            ratingsPeriod = s.ratingsPeriod.toInt(),
            ratingsPerDay = s.ratingsPerDay,
            msPerCard = s.msPerCard.toInt(),
            minutesPerDay = s.minutesPerDay,
            streak = s.streak.toInt(),
            bestStreak = s.bestStreak.toInt(),
            totalCards = s.totalCards.toInt(),
            newCards = s.newCards.toInt(),
            learningCards = s.learningCards.toInt(),
            youngCards = s.youngCards.toInt(),
            matureCards = s.matureCards.toInt(),
            suspendedCards = s.suspendedCards.toInt(),
        )
    }

    override fun trainedPreset(): TrainedPreset? = lib.studyPresets()
        .filter { it.trainedAtMs > 0 && it.errorAfter != null }
        .maxByOrNull { it.trainedAtMs }
        ?.let { TrainedPreset(it.name, it.trainedAtMs, it.errorBefore, it.errorAfter) }
}

private fun FfiStudyCard.toApp() = Flashcard(
    id = id,
    block = block,
    path = path,
    line = line.toInt(),
    deck = deck,
    form = form,
    side = side.toInt(),
    front = front,
    back = back,
    image = image,
    masks = masks.map { OcclusionShape(it.id.toInt(), it.shape, it.x, it.y, it.width, it.height, it.d, it.label) },
    mode = mode,
    asked = asked.toInt(),
    source = source,
)

private fun FfiCardState.toApp() = CardStateInfo(
    phase = phase,
    step = step.toInt(),
    stability = stability,
    difficulty = difficulty,
    dueMs = dueMs,
    lastMs = lastMs,
    ratings = ratings.toInt(),
    lapses = lapses.toInt(),
    suspended = suspended,
    buriedUntilMs = buriedUntilMs,
)

private fun Int.u(): UInt = coerceAtLeast(0).toUInt()
