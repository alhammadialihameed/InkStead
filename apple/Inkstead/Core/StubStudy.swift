// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// The stub's study API (M7). Without the core there are no cards: the
// screens show their empty states, and anything that would write a deck,
// a quiz or the timer says it needs the core.

extension StubLibraryBackend: StudyBackend {
    private func needsCore() -> Error { StubError.invalid("study needs the core") }

    func cardMarks(_ path: String) throws -> [CardMarkEntry] { [] }
    func studyOverview(nowMs: Int64) throws -> StudyOverviewInfo { StudyOverviewInfo() }
    func studyQueue(deck: String, extraNew: Int, nowMs: Int64) throws -> StudyQueueInfo { StudyQueueInfo() }
    func studyPractice(deck: String, count: Int, nowMs: Int64) throws -> [FlashcardEntry] { [] }
    func studyPreview(card: String, nowMs: Int64) throws -> [RatingPreviewInfo] { [] }
    func studyCardState(card: String, nowMs: Int64) throws -> CardStateEntry { throw StubError.notFound(card) }
    func studyRate(card: String, rating: Int, ms: Int, nowMs: Int64) throws -> CardStateEntry { throw StubError.notFound(card) }
    func studyUndo(nowMs: Int64) throws -> String? { nil }
    func studySuspend(card: String, suspend: Bool, nowMs: Int64) throws { throw StubError.notFound(card) }
    func studyStar(card: String, starred: Bool, nowMs: Int64) throws { throw StubError.notFound(card) }
    func studyBury(card: String, nowMs: Int64) throws { throw StubError.notFound(card) }
    func studyReset(card: String, nowMs: Int64) throws { throw StubError.notFound(card) }
    func studySpreadBacklog(deck: String, days: Int, nowMs: Int64) throws -> Int { 0 }
    func studySummary(deck: String, sinceMs: Int64) throws -> StudySummaryInfo { StudySummaryInfo() }
    func studyStats(deck: String, days: Int, nowMs: Int64) throws -> StudyStatsInfo {
        StudyStatsInfo(heatmap: Array(repeating: 0, count: 365), rightPerDay: Array(repeating: 0, count: days),
                       againPerDay: Array(repeating: 0, count: days), forecast: Array(repeating: 0, count: 30))
    }
    func studyPresets() throws -> [StudyPresetEntry] { [] }
    func setStudyPreset(_ preset: StudyPresetEntry) throws { throw needsCore() }
    func studyTrainingDue(preset: String, nowMs: Int64) throws -> Bool { false }
    func studyTrain(preset: String, nowMs: Int64) throws -> TrainReportInfo { throw needsCore() }
    func writesSrComments() -> Bool { false }

    func makeInkCard(_ card: NewInkCardInfo) throws -> MadeCardInfo { throw needsCore() }
    func removeCard(deckFile: String, block: String) throws -> Bool { false }
    func defaultDeckFile(notebook: String) throws -> String { "Flashcards/Cards.md" }
    func updateInkCard(deckFile: String, block: String) throws { throw needsCore() }
    func pageCardMarks(notebook: String, page: String) throws -> [PageCardMarkEntry] { [] }
    func cornellCards(notebook: String, page: String, cue: Double, summary: Double) throws -> [CornellBlockInfo] { [] }
    func makeOcclusionCard(
        image: OcclusionImageSource, masks: [OcclusionShape], mode: String, deckFile: String, notebook: String?
    ) throws -> MadeCardInfo { throw needsCore() }
    func setOcclusionMasks(deckFile: String, block: String, masks: [OcclusionShape], mode: String) throws { throw needsCore() }
    func pageTapeMasks(notebook: String, page: String, area: CGRect?) throws -> [OcclusionShape] { [] }
    func occlusionFromTape(notebook: String, page: String, deckFile: String, png: Data?) throws -> MadeCardInfo { throw needsCore() }

    func quizFromDeck(_ deck: String, settings: QuizSettings, nowMs: Int64) throws -> QuizInfo { throw needsCore() }
    func quizFromFile(_ path: String, settings: QuizSettings) throws -> QuizInfo { throw needsCore() }
    func quizFinish(quiz: String, answers: [QuizAnswerInfo], countsAsReview: Bool, nowMs: Int64) throws -> QuizResultInfo {
        QuizResultInfo(quiz: quiz, tMs: nowMs, score: answers.filter(\.right).count, of: answers.count,
                       wrong: answers.filter { !$0.right }.map(\.question))
    }
    func quizResults(_ quiz: String) throws -> [QuizResultInfo] { [] }
    func quizHTML(_ quiz: QuizInfo, lang: String) throws -> String { throw needsCore() }

    func timerSettings() -> TimerSettingsInfo { TimerSettingsInfo() }
    func timer(nowMs: Int64) throws -> TimerStateInfo { TimerStateInfo() }
    func timerStart(phase: String, subject: String, nowMs: Int64) throws -> TimerStateInfo { throw needsCore() }
    func timerPause(nowMs: Int64) throws -> TimerStateInfo { TimerStateInfo() }
    func timerResume(nowMs: Int64) throws -> TimerStateInfo { TimerStateInfo() }
    func timerStop(nowMs: Int64) throws -> StudySessionEntry? { nil }
    func timerSkip(nowMs: Int64) throws -> TimerStateInfo { TimerStateInfo() }
    func timerTick(nowMs: Int64) throws -> (TimerStateInfo, String?) { (TimerStateInfo(), nil) }
    func timerStats(days: Int, nowMs: Int64) throws -> TimerStatsInfo {
        TimerStatsInfo(minutesPerDay: Array(repeating: 0, count: days))
    }
    func focusBegin(dndBefore: Int32?, nowMs: Int64) throws {}
    func focusEnd() throws -> FocusRecordInfo? { nil }
    func focusStatus() -> FocusRecordInfo? { nil }
}
