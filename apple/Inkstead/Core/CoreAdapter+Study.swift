// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts the M7 part of the UniFFI-generated module `InksteadCore` to the
// types in StudyTypes.swift. Compiled only when the core framework is
// linked; otherwise StubStudy.swift stands in.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

private func s32(_ value: Int) -> UInt32 {
    UInt32(clamping: max(0, value))
}

private func rect(_ v: [Double]) -> CGRect {
    guard v.count == 4 else { return .zero }
    return CGRect(x: v[0], y: v[1], width: v[2] - v[0], height: v[3] - v[1])
}

private func box(_ r: CGRect) -> [Double] {
    [r.minX, r.minY, r.maxX, r.maxY]
}

// MARK: - Conversions

extension FlashcardEntry {
    init(_ c: StudyCard) {
        self.init(
            id: c.id, block: c.block, path: c.path, line: Int(c.line), deck: c.deck, form: c.form,
            side: Int(c.side), front: c.front, back: c.back, image: c.image,
            masks: c.masks.map(OcclusionShape.init), mode: c.mode, asked: Int(c.asked), source: c.source
        )
    }
}

extension OcclusionShape {
    init(_ m: OcclusionMask) {
        self.init(
            id: Int(m.id), shape: m.shape, rect: CGRect(x: m.x, y: m.y, width: m.width, height: m.height),
            d: m.d, label: m.label
        )
    }

    var core: OcclusionMask {
        OcclusionMask(
            id: s32(id), shape: shape, x: rect.minX, y: rect.minY, width: rect.width, height: rect.height,
            d: d, label: label
        )
    }
}

extension CardStateEntry {
    init(_ s: CardStateInfo) {
        self.init(
            phase: s.phase, step: Int(s.step), stability: s.stability, difficulty: s.difficulty,
            dueMs: s.dueMs, lastMs: s.lastMs, ratings: Int(s.ratings), lapses: Int(s.lapses),
            suspended: s.suspended, buriedUntilMs: s.buriedUntilMs, starred: s.starred
        )
    }
}

extension StudyPresetEntry {
    init(_ p: StudyPreset) {
        self.init(
            name: p.name, w: p.w, retention: p.retention, decks: p.decks, newPerDay: Int(p.newPerDay),
            reviewsPerDay: Int(p.reviewsPerDay), learningSteps: p.learningSteps.map { Int($0) },
            relearningSteps: p.relearningSteps.map { Int($0) }, maxInterval: Int(p.maxInterval), order: p.order,
            buttons: Int(p.buttons), autoTrain: p.autoTrain, trainedAtMs: p.trainedAtMs,
            errorBefore: p.errorBefore, errorAfter: p.errorAfter
        )
    }

    var core: StudyPreset {
        StudyPreset(
            name: name, w: w, retention: retention, decks: decks, newPerDay: s32(newPerDay),
            reviewsPerDay: s32(reviewsPerDay), learningSteps: learningSteps.map(s32),
            relearningSteps: relearningSteps.map(s32), maxInterval: s32(maxInterval), order: order,
            buttons: UInt8(clamping: buttons), autoTrain: autoTrain, trainedAtMs: trainedAtMs,
            errorBefore: errorBefore, errorAfter: errorAfter
        )
    }
}

extension InkSelectionInfo {
    init(_ s: InksteadCore.InkSelection) {
        self.init(notebook: s.notebook, page: s.page, strokes: s.strokes, bbox: rect(s.bbox), png: s.png)
    }

    var core: InksteadCore.InkSelection {
        InksteadCore.InkSelection(notebook: notebook, page: page, strokes: strokes, bbox: box(bbox), png: png)
    }
}

extension InkCardSide {
    var core: InkSide {
        switch self {
        case .selection(let sel, let text): .selection(selection: sel.core, text: text)
        case .text(let text): .text(text: text)
        case .written(let strokes):
            .written(strokes: strokes.map { InksteadCore.WrittenStroke(style: $0.style.core, points: $0.points.map(\.core)) })
        }
    }
}

extension MadeCardInfo {
    init(_ m: MadeCard) {
        self.init(deckFile: m.deckFile, block: m.block, line: Int(m.line))
    }
}

extension QuizQuestionEntry {
    init(_ q: QuizQuestion) {
        self.init(
            id: q.id, kind: q.kind, prompt: q.prompt, options: q.options, correct: q.correct.map { Int($0) },
            statement: q.statement, accepted: q.accepted, left: q.left, right: q.right,
            pairOf: q.pairOf.map { Int($0) }, cards: q.cards, imageAnswer: q.imageAnswer
        )
    }

    var core: QuizQuestion {
        QuizQuestion(
            id: id, kind: kind, prompt: prompt, options: options, correct: correct.map(s32), statement: statement,
            accepted: accepted, left: left, right: right, pairOf: pairOf.map(s32), cards: cards, imageAnswer: imageAnswer
        )
    }
}

extension QuizInfo {
    init(_ q: Quiz) {
        self.init(source: q.source, title: q.title, questions: q.questions.map(QuizQuestionEntry.init), timeLimit: Int(q.timeLimit))
    }

    var core: Quiz {
        Quiz(source: source, title: title, questions: questions.map(\.core), timeLimit: s32(timeLimit))
    }
}

extension QuizSettings {
    var core: QuizOptions {
        QuizOptions(count: s32(count), kinds: kinds, hardOnly: hardOnly, shuffle: shuffle, timeLimit: s32(timeLimit), seed: seed)
    }
}

extension QuizResultInfo {
    init(_ r: QuizResult) {
        self.init(quiz: r.quiz, tMs: r.tMs, score: Int(r.score), of: Int(r.of), wrong: r.wrong)
    }
}

extension TimerStateInfo {
    init(_ s: TimerState) {
        self.init(
            phase: s.phase, running: s.running, paused: s.paused, endsAtMs: s.endsAtMs, remainingMs: s.remainingMs,
            elapsedMs: s.elapsedMs, durationMs: s.durationMs, subject: s.subject, block: Int(s.block),
            longEvery: Int(s.longEvery), next: s.next, device: s.device
        )
    }
}

extension StudySessionEntry {
    init(_ s: StudySession) {
        self.init(subject: s.subject, startMs: s.startMs, minutes: Int(s.minutes), kind: s.kind)
    }
}

// MARK: - Backend

enum CoreStudyFunctions {
    static func checkAnswer(_ given: String, accepted: [String]) -> String {
        InksteadCore.checkQuizAnswer(given: given, accepted: accepted)
    }

    static func freeformPath(_ points: [CGPoint], size: CGSize) -> String {
        let samples = points.map { InkPoint(x: Float($0.x), y: Float($0.y), pressure: -1, altitude: -1, azimuth: .nan, tMs: 0) }
        return InksteadCore.occlusionFreeformPath(points: samples, width: size.width, height: size.height)
    }
}

extension CoreLibraryBackend: StudyBackend {
    func cardMarks(_ path: String) throws -> [CardMarkEntry] {
        try library.cardMarks(path: path).map {
            CardMarkEntry(
                id: $0.id, line: Int($0.line), endLine: Int($0.endLine), form: $0.form, deck: $0.deck,
                sides: Int($0.sides), warning: $0.warning
            )
        }
    }

    func studyOverview(nowMs: Int64) throws -> StudyOverviewInfo {
        let o = try library.studyOverview(nowMs: nowMs)
        return StudyOverviewInfo(
            decks: o.decks.map {
                DeckEntry(
                    deck: $0.deck, name: $0.name, depth: Int($0.depth), new: Int($0.new), learning: Int($0.learning),
                    due: Int($0.due), total: Int($0.total), preset: $0.preset
                )
            },
            streak: Int(o.streak), bestStreak: Int(o.bestStreak), studiedToday: Int(o.studiedToday),
            dailyGoal: Int(o.dailyGoal), nextDueMs: o.nextDueMs
        )
    }

    func studyQueue(deck: String, extraNew: Int, nowMs: Int64) throws -> StudyQueueInfo {
        let q = try library.studyQueue(deck: deck, extraNew: s32(extraNew), nowMs: nowMs)
        return StudyQueueInfo(
            cards: q.cards.map(FlashcardEntry.init), new: Int(q.new), learning: Int(q.learning), due: Int(q.due),
            nextDueMs: q.nextDueMs
        )
    }

    func studyPractice(deck: String, count: Int, nowMs: Int64) throws -> [FlashcardEntry] {
        try library.studyPractice(deck: deck, count: s32(count), nowMs: nowMs).map(FlashcardEntry.init)
    }

    func studyPreview(card: String, nowMs: Int64) throws -> [RatingPreviewInfo] {
        try library.studyPreview(card: card, nowMs: nowMs).map {
            RatingPreviewInfo(rating: Int($0.rating), dueMs: $0.dueMs, intervalMs: $0.intervalMs)
        }
    }

    func studyCardState(card: String, nowMs: Int64) throws -> CardStateEntry {
        CardStateEntry(try library.studyCardState(card: card, nowMs: nowMs))
    }

    func studyRate(card: String, rating: Int, ms: Int, nowMs: Int64) throws -> CardStateEntry {
        CardStateEntry(try library.studyRate(card: card, rating: UInt8(clamping: rating), ms: s32(ms), nowMs: nowMs))
    }

    func studyUndo(nowMs: Int64) throws -> String? {
        try library.studyUndo(nowMs: nowMs)
    }

    func studySuspend(card: String, suspend: Bool, nowMs: Int64) throws {
        try library.studySuspend(card: card, suspend: suspend, nowMs: nowMs)
    }

    func studyStar(card: String, starred: Bool, nowMs: Int64) throws {
        try library.studyStar(card: card, starred: starred, nowMs: nowMs)
    }

    func studyBury(card: String, nowMs: Int64) throws {
        try library.studyBury(card: card, nowMs: nowMs)
    }

    func studyReset(card: String, nowMs: Int64) throws {
        try library.studyReset(card: card, nowMs: nowMs)
    }

    func studySpreadBacklog(deck: String, days: Int, nowMs: Int64) throws -> Int {
        Int(try library.studySpreadBacklog(deck: deck, days: s32(days), nowMs: nowMs))
    }

    func studySummary(deck: String, sinceMs: Int64) throws -> StudySummaryInfo {
        let s = try library.studySummary(deck: deck, sinceMs: sinceMs)
        return StudySummaryInfo(
            cards: Int(s.cards), ratings: Int(s.ratings), ms: Int64(s.ms), rightPercent: Int(s.rightPercent),
            byRating: s.byRating.map { Int($0) }
        )
    }

    func studyStats(deck: String, days: Int, nowMs: Int64) throws -> StudyStatsInfo {
        let x = try library.studyStats(deck: deck, days: s32(days), nowMs: nowMs)
        let ints = { (v: [UInt32]) in v.map { Int($0) } }
        return StudyStatsInfo(
            heatmap: ints(x.heatmap), heatmapStart: x.heatmapStart, rightPerDay: ints(x.rightPerDay),
            againPerDay: ints(x.againPerDay), months: x.months, retention: x.retention,
            retentionPeriod: x.retentionPeriod, reviewsPeriod: Int(x.reviewsPeriod), targetRetention: x.targetRetention, forecast: ints(x.forecast),
            stability: ints(x.stability), difficulty: ints(x.difficulty), ratingsPeriod: Int(x.ratingsPeriod),
            ratingsPerDay: x.ratingsPerDay, msPerCard: Int(x.msPerCard), minutesPerDay: x.minutesPerDay,
            streak: Int(x.streak), bestStreak: Int(x.bestStreak), totalCards: Int(x.totalCards),
            newCards: Int(x.newCards), learningCards: Int(x.learningCards), youngCards: Int(x.youngCards),
            matureCards: Int(x.matureCards), suspendedCards: Int(x.suspendedCards)
        )
    }

    func studyPresets() throws -> [StudyPresetEntry] {
        try library.studyPresets().map(StudyPresetEntry.init)
    }

    func setStudyPreset(_ preset: StudyPresetEntry) throws {
        try library.setStudyPreset(preset: preset.core)
    }

    func studyTrainingDue(preset: String, nowMs: Int64) throws -> Bool {
        try library.studyTrainingDue(preset: preset, nowMs: nowMs)
    }

    func studyTrain(preset: String, nowMs: Int64) throws -> TrainReportInfo {
        let r = try library.studyTrain(preset: preset, nowMs: nowMs)
        return TrainReportInfo(
            preset: r.preset, reviews: Int(r.reviews), errorBefore: r.errorBefore, errorAfter: r.errorAfter,
            applied: r.applied
        )
    }

    func writesSrComments() -> Bool {
        library.writesSrComments()
    }

    func makeInkCard(_ card: NewInkCardInfo) throws -> MadeCardInfo {
        MadeCardInfo(try library.makeInkCard(card: NewInkCard(
            question: card.question.core, answer: card.answer.core, deckFile: card.deckFile,
            bothWays: card.bothWays, includeBackground: card.includeBackground
        )))
    }

    func removeCard(deckFile: String, block: String) throws -> Bool {
        try library.removeCard(deckFile: deckFile, block: block)
    }

    func defaultDeckFile(notebook: String) throws -> String {
        try library.defaultDeckFile(notebook: notebook)
    }

    func updateInkCard(deckFile: String, block: String) throws {
        try library.updateInkCard(deckFile: deckFile, block: block)
    }

    func pageCardMarks(notebook: String, page: String) throws -> [PageCardMarkEntry] {
        try library.pageCardMarks(notebook: notebook, page: page).map {
            PageCardMarkEntry(deckFile: $0.deckFile, block: $0.block, side: $0.side, bbox: rect($0.bbox))
        }
    }

    func cornellCards(notebook: String, page: String, cue: Double, summary: Double) throws -> [CornellBlockInfo] {
        try library.cornellCards(notebook: notebook, page: page, cue: cue, summary: summary).map {
            CornellBlockInfo(question: InkSelectionInfo($0.question), answer: InkSelectionInfo($0.answer))
        }
    }

    func makeOcclusionCard(
        image: OcclusionImageSource, masks: [OcclusionShape], mode: String, deckFile: String, notebook: String?
    ) throws -> MadeCardInfo {
        let source: OcclusionImage = switch image {
        case .png(let data): .png(png: data)
        case .selection(let sel): .selection(selection: sel.core)
        case .existing(let path): .existing(path: path)
        }
        return MadeCardInfo(try library.makeOcclusionCard(card: NewOcclusionCard(
            image: source, masks: masks.map(\.core), mode: mode, deckFile: deckFile, notebook: notebook
        )))
    }

    func setOcclusionMasks(deckFile: String, block: String, masks: [OcclusionShape], mode: String) throws {
        try library.setOcclusionMasks(deckFile: deckFile, block: block, masks: masks.map(\.core), mode: mode)
    }

    func pageTapeMasks(notebook: String, page: String, area: CGRect?) throws -> [OcclusionShape] {
        try library.pageTapeMasks(notebook: notebook, page: page, area: area.map(box) ?? []).map(OcclusionShape.init)
    }

    func occlusionFromTape(notebook: String, page: String, deckFile: String, png: Data?) throws -> MadeCardInfo {
        MadeCardInfo(try library.occlusionFromTape(notebook: notebook, page: page, deckFile: deckFile, png: png))
    }

    func quizFromDeck(_ deck: String, settings: QuizSettings, nowMs: Int64) throws -> QuizInfo {
        QuizInfo(try library.quizFromDeck(deck: deck, options: settings.core, nowMs: nowMs))
    }

    func quizFromFile(_ path: String, settings: QuizSettings) throws -> QuizInfo {
        QuizInfo(try library.quizFromFile(path: path, options: settings.core))
    }

    func quizFinish(quiz: String, answers: [QuizAnswerInfo], countsAsReview: Bool, nowMs: Int64) throws -> QuizResultInfo {
        QuizResultInfo(try library.quizFinish(
            quiz: quiz, answers: answers.map { QuizAnswer(question: $0.question, cards: $0.cards, right: $0.right) },
            countsAsReview: countsAsReview, nowMs: nowMs
        ))
    }

    func quizResults(_ quiz: String) throws -> [QuizResultInfo] {
        try library.quizResults(quiz: quiz).map(QuizResultInfo.init)
    }

    func quizHTML(_ quiz: QuizInfo, lang: String) throws -> String {
        try library.quizHtml(quiz: quiz.core, lang: lang)
    }

    func timerSettings() -> TimerSettingsInfo {
        let s = library.timerSettings()
        return TimerSettingsInfo(
            focusMin: Int(s.focusMin), shortMin: Int(s.shortMin), longMin: Int(s.longMin), longEvery: Int(s.longEvery),
            autoContinue: s.autoContinue, dailyLine: s.dailyLine
        )
    }

    func timer(nowMs: Int64) throws -> TimerStateInfo {
        TimerStateInfo(try library.timer(nowMs: nowMs))
    }

    func timerStart(phase: String, subject: String, nowMs: Int64) throws -> TimerStateInfo {
        TimerStateInfo(try library.timerStart(phase: phase, subject: subject, nowMs: nowMs))
    }

    func timerPause(nowMs: Int64) throws -> TimerStateInfo {
        TimerStateInfo(try library.timerPause(nowMs: nowMs))
    }

    func timerResume(nowMs: Int64) throws -> TimerStateInfo {
        TimerStateInfo(try library.timerResume(nowMs: nowMs))
    }

    func timerStop(nowMs: Int64) throws -> StudySessionEntry? {
        try library.timerStop(nowMs: nowMs).map(StudySessionEntry.init)
    }

    func timerSkip(nowMs: Int64) throws -> TimerStateInfo {
        TimerStateInfo(try library.timerSkip(nowMs: nowMs))
    }

    func timerTick(nowMs: Int64) throws -> (TimerStateInfo, String?) {
        let t = try library.timerTick(nowMs: nowMs)
        return (TimerStateInfo(t.state), t.ended)
    }

    func timerStats(days: Int, nowMs: Int64) throws -> TimerStatsInfo {
        let s = try library.timerStats(days: s32(days), nowMs: nowMs)
        return TimerStatsInfo(
            minutesPerDay: s.minutesPerDay.map { Int($0) },
            subjects: s.subjects.map { ($0.subject, Int($0.minutes), Int($0.blocks)) },
            minutes: Int(s.minutes), blocks: Int(s.blocks)
        )
    }

    func focusBegin(dndBefore: Int32?, nowMs: Int64) throws {
        try library.focusBegin(dndBefore: dndBefore, nowMs: nowMs)
    }

    func focusEnd() throws -> FocusRecordInfo? {
        try library.focusEnd().map { FocusRecordInfo(sinceMs: $0.sinceMs, dndBefore: $0.dndBefore) }
    }

    func focusStatus() -> FocusRecordInfo? {
        library.focusStatus().map { FocusRecordInfo(sinceMs: $0.sinceMs, dndBefore: $0.dndBefore) }
    }
}
#endif
