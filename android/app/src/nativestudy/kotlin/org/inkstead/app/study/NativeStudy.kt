// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import org.inkstead.app.core.NativeLibrary
import org.inkstead.app.core.toFfi
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.core.InkLibrary
import org.inkstead.core.CardStateInfo as FfiCardState
import org.inkstead.core.InkSelection as FfiInkSelection
import org.inkstead.core.InkSide as FfiInkSide
import org.inkstead.core.MadeCard as FfiMadeCard
import org.inkstead.core.NewInkCard as FfiNewInkCard
import org.inkstead.core.NewOcclusionCard as FfiNewOcclusionCard
import org.inkstead.core.OcclusionImage as FfiOcclusionImage
import org.inkstead.core.OcclusionMask as FfiOcclusionMask
import org.inkstead.core.WrittenStroke as FfiWrittenStroke
import org.inkstead.core.StudyCard as FfiStudyCard
import org.inkstead.core.StudyPreset as FfiStudyPreset
import org.inkstead.core.Quiz as FfiQuiz
import org.inkstead.core.QuizAnswer as FfiQuizAnswer
import org.inkstead.core.QuizOptions as FfiQuizOptions
import org.inkstead.core.QuizQuestion as FfiQuizQuestion
import org.inkstead.core.QuizResult as FfiQuizResult
import org.inkstead.core.TimerState as FfiTimerState
import org.inkstead.core.checkQuizAnswer
import org.inkstead.core.defaultQuizOptions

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

    override fun defaultQuizSettings(): QuizSettings = defaultQuizOptions().let {
        QuizSettings(it.count.toInt(), it.kinds, it.hardOnly, it.shuffle, it.timeLimit.toInt(), it.seed.toLong())
    }

    override fun checkAnswer(given: String, accepted: List<String>): String = checkQuizAnswer(given, accepted)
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

    override fun star(card: String, starred: Boolean, nowMs: Long) = lib.studyStar(card, starred, nowMs)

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
            reviewsPeriod = s.reviewsPeriod.toInt(),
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

    override fun presets(): List<StudyPresetInfo> = lib.studyPresets().map { it.toApp() }

    override fun setPreset(preset: StudyPresetInfo) = lib.setStudyPreset(preset.toFfi())

    override fun removePreset(name: String) = lib.removeStudyPreset(name)

    override fun defaultDeckFile(notebook: String): String = lib.defaultDeckFile(notebook)

    override fun makeInkCard(card: NewInkCardInfo): MadeCardInfo =
        lib.makeInkCard(FfiNewInkCard(card.question.toFfi(), card.answer.toFfi(), card.deckFile, card.bothWays, card.includeBackground)).toApp()

    override fun removeCard(deckFile: String, block: String): Boolean = lib.removeCard(deckFile, block)

    override fun updateInkCard(deckFile: String, block: String) = lib.updateInkCard(deckFile, block)

    override fun pageCardMarks(notebook: String, page: String): List<PageCardMarkInfo> =
        lib.pageCardMarks(notebook, page).map { PageCardMarkInfo(it.deckFile, it.block, it.side, it.bbox.toRect()) }

    override fun makeOcclusionCard(image: InkSelectionInfo, masks: List<OcclusionShape>, mode: String, deckFile: String, notebook: String): MadeCardInfo =
        lib.makeOcclusionCard(
            FfiNewOcclusionCard(FfiOcclusionImage.Selection(image.toFfi()), masks.map { it.toFfi() }, mode, deckFile, notebook),
        ).toApp()

    override fun pageTapeMasks(notebook: String, page: String, area: InkRect?): List<OcclusionShape> =
        lib.pageTapeMasks(notebook, page, area?.toList().orEmpty()).map { it.toApp() }

    override fun occlusionFromTape(notebook: String, page: String, deckFile: String): MadeCardInfo =
        lib.occlusionFromTape(notebook, page, deckFile, null).toApp()

    override fun quizFromDeck(deck: String, settings: QuizSettings, nowMs: Long): QuizInfo =
        lib.quizFromDeck(deck, settings.toFfi(), nowMs).toApp()

    override fun quizFromFile(path: String, settings: QuizSettings): QuizInfo =
        lib.quizFromFile(path, settings.toFfi()).toApp()

    override fun quizFinish(quiz: String, answers: List<QuizAnswerInfo>, countsAsReview: Boolean, nowMs: Long): QuizResultInfo =
        lib.quizFinish(quiz, answers.map { FfiQuizAnswer(it.question, it.cards, it.right) }, countsAsReview, nowMs).toApp()

    override fun quizResults(quiz: String): List<QuizResultInfo> = lib.quizResults(quiz).map { it.toApp() }

    override fun quizHtml(quiz: QuizInfo, lang: String): String = lib.quizHtml(quiz.toFfi(), lang)

    override fun timerSettings(): TimerSettingsInfo = lib.timerSettings().let {
        TimerSettingsInfo(it.focusMin.toInt(), it.shortMin.toInt(), it.longMin.toInt(), it.longEvery.toInt(), it.autoContinue, it.dailyLine)
    }

    override fun timer(nowMs: Long): TimerStateInfo = lib.timer(nowMs).toApp()

    override fun timerStart(phase: String, subject: String, nowMs: Long): TimerStateInfo = lib.timerStart(phase, subject, nowMs).toApp()

    override fun timerPause(nowMs: Long): TimerStateInfo = lib.timerPause(nowMs).toApp()

    override fun timerResume(nowMs: Long): TimerStateInfo = lib.timerResume(nowMs).toApp()

    override fun timerStop(nowMs: Long): StudySessionInfo? =
        lib.timerStop(nowMs)?.let { StudySessionInfo(it.subject, it.startMs, it.minutes.toInt(), it.kind) }

    override fun timerSkip(nowMs: Long): TimerStateInfo = lib.timerSkip(nowMs).toApp()

    override fun timerTick(nowMs: Long): Pair<TimerStateInfo, String?> = lib.timerTick(nowMs).let { it.state.toApp() to it.ended }

    override fun timerStats(days: Int, nowMs: Long): TimerStatsInfo = lib.timerStats(days.u(), nowMs).let { s ->
        TimerStatsInfo(s.minutesPerDay.map(UInt::toInt), s.subjects.map { SubjectTimeInfo(it.subject, it.minutes.toInt(), it.blocks.toInt()) }, s.minutes.toInt(), s.blocks.toInt())
    }

    override fun focusBegin(dndBefore: Int?, nowMs: Long) = lib.focusBegin(dndBefore, nowMs)

    override fun focusEnd(): FocusRecordInfo? = lib.focusEnd()?.let { FocusRecordInfo(it.sinceMs, it.dndBefore) }

    override fun focusStatus(): FocusRecordInfo? = lib.focusStatus()?.let { FocusRecordInfo(it.sinceMs, it.dndBefore) }
}

private fun FfiTimerState.toApp() = TimerStateInfo(
    phase = phase,
    running = running,
    paused = paused,
    endsAtMs = endsAtMs,
    remainingMs = remainingMs,
    elapsedMs = elapsedMs,
    durationMs = durationMs,
    subject = subject,
    block = block.toInt(),
    longEvery = longEvery.toInt(),
    next = next,
    device = device,
)

private fun QuizSettings.toFfi() = FfiQuizOptions(count.u(), kinds, hardOnly, shuffle, timeLimit.u(), seed.coerceAtLeast(0).toULong())

private fun FfiQuiz.toApp() = QuizInfo(
    source = source,
    title = title,
    questions = questions.map {
        QuizQuestionInfo(
            id = it.id,
            kind = it.kind,
            prompt = it.prompt,
            options = it.options,
            correct = it.correct.map(UInt::toInt),
            statement = it.statement,
            accepted = it.accepted,
            left = it.left,
            right = it.right,
            pairOf = it.pairOf.map(UInt::toInt),
            cards = it.cards,
            imageAnswer = it.imageAnswer,
        )
    },
    timeLimit = timeLimit.toInt(),
)

private fun QuizInfo.toFfi() = FfiQuiz(
    source,
    title,
    questions.map {
        FfiQuizQuestion(
            it.id, it.kind, it.prompt, it.options, it.correct.map { c -> c.u() }, it.statement, it.accepted,
            it.left, it.right, it.pairOf.map { p -> p.u() }, it.cards, it.imageAnswer,
        )
    },
    timeLimit.u(),
)

private fun FfiQuizResult.toApp() = QuizResultInfo(quiz, tMs, score.toInt(), of.toInt(), wrong)

private fun InkRect.toList(): List<Double> = listOf(x.toDouble(), y.toDouble(), right.toDouble(), bottom.toDouble())

private fun List<Double>.toRect(): InkRect {
    val g = { i: Int -> getOrElse(i) { 0.0 }.toFloat() }
    return InkRect(g(0), g(1), g(2) - g(0), g(3) - g(1))
}

private fun InkSelectionInfo.toFfi() = FfiInkSelection(notebook, page, strokes, bbox.toList(), png)

private fun InkCardSide.toFfi(): FfiInkSide = when (this) {
    is InkCardSide.Selection -> FfiInkSide.Selection(selection.toFfi(), text)
    is InkCardSide.Text -> FfiInkSide.Text(text)
    is InkCardSide.Written -> FfiInkSide.Written(strokes.map { w -> FfiWrittenStroke(w.style.toFfi(), w.points.map { it.toFfi() }) })
}

private fun FfiMadeCard.toApp() = MadeCardInfo(deckFile, block, line.toInt())

private fun FfiOcclusionMask.toApp() = OcclusionShape(id.toInt(), shape, x, y, width, height, d, label)

private fun OcclusionShape.toFfi() = FfiOcclusionMask(id.coerceAtLeast(0).toUInt(), shape, x, y, width, height, d, label)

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
    masks = masks.map { it.toApp() },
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
    starred = starred,
)

private fun FfiStudyPreset.toApp() = StudyPresetInfo(
    name = name,
    w = w,
    retention = retention,
    decks = decks,
    newPerDay = newPerDay.toInt(),
    reviewsPerDay = reviewsPerDay.toInt(),
    learningSteps = learningSteps.map(UInt::toInt),
    relearningSteps = relearningSteps.map(UInt::toInt),
    maxInterval = maxInterval.toInt(),
    order = order,
    buttons = buttons.toInt(),
    autoTrain = autoTrain,
    trainedAtMs = trainedAtMs,
    errorBefore = errorBefore,
    errorAfter = errorAfter,
)

private fun StudyPresetInfo.toFfi() = FfiStudyPreset(
    name = name,
    w = w,
    retention = retention,
    decks = decks,
    newPerDay = newPerDay.u(),
    reviewsPerDay = reviewsPerDay.u(),
    learningSteps = learningSteps.map { it.u() },
    relearningSteps = relearningSteps.map { it.u() },
    maxInterval = maxInterval.u(),
    order = order,
    buttons = buttons.coerceIn(2, 4).toUByte(),
    autoTrain = autoTrain,
    trainedAtMs = trainedAtMs,
    errorBefore = errorBefore,
    errorAfter = errorAfter,
)

private fun Int.u(): UInt = coerceAtLeast(0).toUInt()
