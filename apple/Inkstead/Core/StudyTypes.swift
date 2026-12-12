// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// App-side types for the study API of the core (M7): flashcards, the FSRS
// schedule, study sessions and statistics, cards from handwriting,
// occlusion cards, quizzes, the study timer and focus mode. They mirror the
// UniFFI records under their own names, like KnowledgeTypes.swift does for
// M6. Only CoreAdapter+Study.swift converts. Times are Unix milliseconds.

// MARK: - Cards and decks (LRN-03 to LRN-05)

/// One card to review: a side of a card block in a note.
struct FlashcardEntry: Hashable, Identifiable {
    /// `c_…`; `c_….r` for the other way round, `c_….g<n>` for a cloze gap.
    var id: String
    var block: String
    var path: String
    /// First line of the card in its note (from 0).
    var line: Int
    var deck: String
    /// `inline`, `inline-both`, `multi`, `multi-both`, `cloze`, `occlusion`.
    var form: String
    var side: Int
    /// Front and back as Markdown.
    var front: String
    var back: String
    /// Occlusion cards: the image (item path), shapes, mode and asked id.
    var image: String?
    var masks: [OcclusionShape]
    var mode: String
    var asked: Int
    /// A card made from handwriting: its page link (`Biology.ink#page=p-…`).
    var source: String?

    var isOcclusion: Bool { form == "occlusion" }
    var isCloze: Bool { form == "cloze" }
}

/// A card block in a note, for the editor's margin icon.
struct CardMarkEntry: Hashable, Identifiable {
    var id: String
    var line: Int
    var endLine: Int
    var form: String
    var deck: String
    var sides: Int
    /// `no-answer`, `duplicate` or nil.
    var warning: String?
}

struct DeckEntry: Hashable, Identifiable {
    /// `biology/cell`.
    var deck: String
    var name: String
    var depth: Int
    var new: Int
    var learning: Int
    var due: Int
    var total: Int
    var preset: String

    var id: String { deck }
    var waiting: Int { new + learning + due }
    var parent: String? {
        guard let cut = deck.lastIndex(of: "/") else { return nil }
        return String(deck[..<cut])
    }
}

struct StudyOverviewInfo: Hashable {
    var decks: [DeckEntry] = []
    var streak = 0
    var bestStreak = 0
    var studiedToday = 0
    var dailyGoal = 0
    var nextDueMs: Int64?

    /// Cards waiting today over all top decks.
    var waiting: Int { decks.filter { $0.depth == 0 }.reduce(0) { $0 + $1.waiting } }
}

struct StudyQueueInfo: Hashable {
    var cards: [FlashcardEntry] = []
    var new = 0
    var learning = 0
    var due = 0
    var nextDueMs: Int64?
}

/// When a card comes back after each rating.
struct RatingPreviewInfo: Hashable {
    /// 1 Again, 2 Hard, 3 Good, 4 Easy.
    var rating: Int
    var dueMs: Int64
    var intervalMs: Int64
}

struct CardStateEntry: Hashable {
    /// `new`, `learning`, `review`, `relearning`.
    var phase: String
    var step: Int
    var stability: Float?
    var difficulty: Float?
    var dueMs: Int64
    var lastMs: Int64?
    var ratings: Int
    var lapses: Int
    var suspended: Bool
    var buriedUntilMs: Int64?
    /// Marked with the star in review (flow 6); the schedule is not touched.
    var starred = false
}

struct StudySummaryInfo: Hashable {
    var cards = 0
    var ratings = 0
    var ms: Int64 = 0
    var rightPercent = 0
    /// Again, Hard, Good, Easy.
    var byRating: [Int] = [0, 0, 0, 0]
}

struct StudyStatsInfo: Hashable {
    var heatmap: [Int] = []
    var heatmapStart = ""
    var rightPerDay: [Int] = []
    var againPerDay: [Int] = []
    var months: [String] = []
    var retention: [Float?] = []
    var retentionPeriod: Float?
    var reviewsPeriod = 0
    var targetRetention: Float = 90
    var forecast: [Int] = []
    var stability: [Int] = []
    var difficulty: [Int] = []
    var ratingsPeriod = 0
    var ratingsPerDay: Float = 0
    var msPerCard = 0
    var minutesPerDay: Float = 0
    var streak = 0
    var bestStreak = 0
    var totalCards = 0
    var newCards = 0
    var learningCards = 0
    var youngCards = 0
    var matureCards = 0
    var suspendedCards = 0
}

struct StudyPresetEntry: Hashable, Identifiable {
    var name: String
    var w: [Float]
    var retention: Float
    var decks: [String]
    var newPerDay: Int
    var reviewsPerDay: Int
    var learningSteps: [Int]
    var relearningSteps: [Int]
    var maxInterval: Int
    var order: String
    var buttons: Int
    var autoTrain: Bool
    var trainedAtMs: Int64
    var errorBefore: Float?
    var errorAfter: Float?

    var id: String { name }
}

struct TrainReportInfo: Hashable {
    var preset: String
    var reviews: Int
    var errorBefore: Float
    var errorAfter: Float
    var applied: Bool
}

// MARK: - Handwriting and occlusion cards (LRN-06, LRN-07)

/// A shape over an occlusion card's image, relative to it (0 to 1).
struct OcclusionShape: Hashable, Identifiable {
    var id: Int
    /// `rect` or `path`.
    var shape: String
    var rect: CGRect
    var d: String
    var label: String?
}

/// Part of a page picked with the lasso.
struct InkSelectionInfo: Hashable {
    var notebook: String
    var page: String
    var strokes: [String]
    var bbox: CGRect
    /// The app's picture when a PDF or picture is behind the ink.
    var png: Data?
}

/// One side of a new card from handwriting.
enum InkCardSide: Hashable {
    case selection(InkSelectionInfo, text: String?)
    case text(String)
    case written([WrittenStroke])
}

struct WrittenStroke: Hashable {
    var style: InkStyle
    var points: [InkSample]

    static func == (a: WrittenStroke, b: WrittenStroke) -> Bool {
        a.style == b.style && a.points == b.points
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(style)
        hasher.combine(points.count)
    }
}

struct NewInkCardInfo: Hashable {
    var question: InkCardSide
    var answer: InkCardSide
    /// Empty for the notebook's deck file.
    var deckFile = ""
    var bothWays = false
    var includeBackground = false
}

struct MadeCardInfo: Hashable {
    var deckFile: String
    var block: String
    var line: Int
}

struct PageCardMarkEntry: Hashable, Identifiable {
    var deckFile: String
    var block: String
    /// `question` or `answer`.
    var side: String
    var bbox: CGRect

    var id: String { block + side }
}

struct CornellBlockInfo: Hashable {
    var question: InkSelectionInfo
    var answer: InkSelectionInfo
}

enum OcclusionImageSource: Hashable {
    case png(Data)
    case selection(InkSelectionInfo)
    case existing(String)
}

// MARK: - Quizzes (LRN-08)

struct QuizQuestionEntry: Hashable, Identifiable {
    var id: String
    /// `choice`, `true-false`, `type`, `write`, `match`.
    var kind: String
    var prompt: String
    var options: [String]
    var correct: [Int]
    var statement: String?
    var accepted: [String]
    var left: [String]
    var right: [String]
    var pairOf: [Int]
    var cards: [String]
    var imageAnswer: Bool
}

struct QuizInfo: Hashable {
    var source: String
    var title: String
    var questions: [QuizQuestionEntry]
    /// Seconds, 0 for none.
    var timeLimit: Int
}

struct QuizSettings: Hashable, Codable {
    var count = 10
    var kinds = ["choice", "type", "match"]
    var hardOnly = false
    var shuffle = true
    var timeLimit = 0
    var seed: UInt64 = 1
}

struct QuizAnswerInfo: Hashable {
    var question: String
    var cards: [String]
    var right: Bool
}

struct QuizResultInfo: Hashable {
    var quiz: String
    var tMs: Int64
    var score: Int
    var of: Int
    var wrong: [String]
}

// MARK: - Study timer and focus mode (LRN-09, LRN-10)

struct TimerStateInfo: Hashable {
    /// `focus`, `short-break`, `long-break`, `stopwatch`, or empty.
    var phase = ""
    var running = false
    var paused = false
    var endsAtMs: Int64 = 0
    var remainingMs: Int64 = 0
    var elapsedMs: Int64 = 0
    var durationMs: Int64 = 0
    var subject = ""
    var block = 0
    var longEvery = 4
    var next = ""
    var device = ""
}

struct TimerSettingsInfo: Hashable {
    var focusMin = 25
    var shortMin = 5
    var longMin = 15
    var longEvery = 4
    var autoContinue = false
    var dailyLine = false
}

struct StudySessionEntry: Hashable {
    var subject: String
    var startMs: Int64
    var minutes: Int
    var kind: String
}

struct TimerStatsInfo: Hashable {
    var minutesPerDay: [Int] = []
    var subjects: [(String, Int, Int)] = []
    var minutes = 0
    var blocks = 0

    static func == (a: TimerStatsInfo, b: TimerStatsInfo) -> Bool {
        a.minutesPerDay == b.minutesPerDay && a.minutes == b.minutes && a.blocks == b.blocks
            && a.subjects.map(\.0) == b.subjects.map(\.0)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(minutesPerDay)
        hasher.combine(minutes)
    }
}

struct FocusRecordInfo: Hashable {
    var sinceMs: Int64
    var dndBefore: Int32?
}

// MARK: - Backend

/// The M7 part of the library. Implemented by the core adapter and by the
/// stub; reach it through `LibraryBackend.study`. Every method may be
/// called from a background thread.
protocol StudyBackend: AnyObject {
    // Cards and decks.
    func cardMarks(_ path: String) throws -> [CardMarkEntry]
    func studyOverview(nowMs: Int64) throws -> StudyOverviewInfo
    func studyQueue(deck: String, extraNew: Int, nowMs: Int64) throws -> StudyQueueInfo
    func studyPractice(deck: String, count: Int, nowMs: Int64) throws -> [FlashcardEntry]
    func studyPreview(card: String, nowMs: Int64) throws -> [RatingPreviewInfo]
    func studyCardState(card: String, nowMs: Int64) throws -> CardStateEntry
    @discardableResult func studyRate(card: String, rating: Int, ms: Int, nowMs: Int64) throws -> CardStateEntry
    func studyUndo(nowMs: Int64) throws -> String?
    func studySuspend(card: String, suspend: Bool, nowMs: Int64) throws
    /// Puts the star on a card or takes it off (flow 6, Review A1).
    func studyStar(card: String, starred: Bool, nowMs: Int64) throws
    func studyBury(card: String, nowMs: Int64) throws
    func studyReset(card: String, nowMs: Int64) throws
    @discardableResult func studySpreadBacklog(deck: String, days: Int, nowMs: Int64) throws -> Int
    func studySummary(deck: String, sinceMs: Int64) throws -> StudySummaryInfo
    func studyStats(deck: String, days: Int, nowMs: Int64) throws -> StudyStatsInfo
    func studyPresets() throws -> [StudyPresetEntry]
    func setStudyPreset(_ preset: StudyPresetEntry) throws
    func studyTrainingDue(preset: String, nowMs: Int64) throws -> Bool
    func studyTrain(preset: String, nowMs: Int64) throws -> TrainReportInfo
    func writesSrComments() -> Bool

    // Handwriting and occlusion cards.
    func makeInkCard(_ card: NewInkCardInfo) throws -> MadeCardInfo
    /// Takes a card that was just made out of its deck file again (Undo on the "Added to …" toast, #185).
    /// False when the file has no such card any more.
    @discardableResult func removeCard(deckFile: String, block: String) throws -> Bool
    func defaultDeckFile(notebook: String) throws -> String
    func updateInkCard(deckFile: String, block: String) throws
    func pageCardMarks(notebook: String, page: String) throws -> [PageCardMarkEntry]
    func cornellCards(notebook: String, page: String, cue: Double, summary: Double) throws -> [CornellBlockInfo]
    func makeOcclusionCard(image: OcclusionImageSource, masks: [OcclusionShape], mode: String, deckFile: String, notebook: String?) throws -> MadeCardInfo
    func setOcclusionMasks(deckFile: String, block: String, masks: [OcclusionShape], mode: String) throws
    func pageTapeMasks(notebook: String, page: String, area: CGRect?) throws -> [OcclusionShape]
    func occlusionFromTape(notebook: String, page: String, deckFile: String, png: Data?) throws -> MadeCardInfo

    // Quizzes.
    func quizFromDeck(_ deck: String, settings: QuizSettings, nowMs: Int64) throws -> QuizInfo
    func quizFromFile(_ path: String, settings: QuizSettings) throws -> QuizInfo
    @discardableResult func quizFinish(quiz: String, answers: [QuizAnswerInfo], countsAsReview: Bool, nowMs: Int64) throws -> QuizResultInfo
    func quizResults(_ quiz: String) throws -> [QuizResultInfo]
    func quizHTML(_ quiz: QuizInfo, lang: String) throws -> String

    // Study timer and focus mode.
    func timerSettings() -> TimerSettingsInfo
    func timer(nowMs: Int64) throws -> TimerStateInfo
    @discardableResult func timerStart(phase: String, subject: String, nowMs: Int64) throws -> TimerStateInfo
    @discardableResult func timerPause(nowMs: Int64) throws -> TimerStateInfo
    @discardableResult func timerResume(nowMs: Int64) throws -> TimerStateInfo
    @discardableResult func timerStop(nowMs: Int64) throws -> StudySessionEntry?
    @discardableResult func timerSkip(nowMs: Int64) throws -> TimerStateInfo
    func timerTick(nowMs: Int64) throws -> (TimerStateInfo, String?)
    func timerStats(days: Int, nowMs: Int64) throws -> TimerStatsInfo
    func focusBegin(dndBefore: Int32?, nowMs: Int64) throws
    @discardableResult func focusEnd() throws -> FocusRecordInfo?
    func focusStatus() -> FocusRecordInfo?
}

extension LibraryBackend {
    /// The M7 API of this library. Both the core adapter and the stub have it.
    var study: StudyBackend? { self as? StudyBackend }
}

/// Free study functions: answer checking and freeform shapes.
enum StudyCore {
    /// `right`, `almost` or `wrong`.
    static func checkAnswer(_ given: String, accepted: [String]) -> String {
        #if canImport(InksteadCore)
        return CoreStudyFunctions.checkAnswer(given, accepted: accepted)
        #else
        let fold = { (s: String) in
            s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
        }
        return accepted.contains { fold($0) == fold(given) } ? "right" : "wrong"
        #endif
    }
}

extension Date {
    /// Unix milliseconds.
    var studyMs: Int64 { Int64((timeIntervalSince1970 * 1000).rounded()) }

    init(studyMs: Int64) {
        self.init(timeIntervalSince1970: TimeInterval(studyMs) / 1000)
    }
}
