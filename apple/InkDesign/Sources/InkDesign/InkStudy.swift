// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Group 7 Study and tasks, the first seven: Flashcard, Review buttons, Study statistics, Streak, Study timer, Deck tile
// and Quiz (design/elements/*.json). iOS has no control for any of them; they are our own views from the element
// tokens (the statistics' charts are Swift Charts in the screen, inside our card). The numbers (the timer's text,
// the score's share) are plain functions, checked on the Mac too. The same names as on Android and HarmonyOS.

// MARK: Flashcard

/// The session's segments above a card: one per card, the ones done in the accent. Decoration: the count beside it
/// ("Card 4 of 7") carries it.
public struct InkSessionSegments: View {
    let count: Int
    let done: Int

    @Environment(\.inkColors) private var colors

    public init(count: Int, done: Int) {
        self.count = count
        self.done = done
    }

    public var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<max(1, count), id: \.self) { i in
                Capsule().fill(i < done ? FlashcardTokens.segmentDone(colors) : FlashcardTokens.segment(colors)).frame(height: 4)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Flashcard (group 7, element 1): the question on the paper-like face under its label, and once turned the dashed rule
/// with the answer below it. A tap turns it. VoiceOver: "Card 4 of 7. Question: …, button. Double-tap to show the answer."
/// (`spoken`).
public struct InkFlashcard: View {
    let questionLabel: Text
    let answerLabel: Text
    let question: Text
    let answer: Text
    let isTurned: Bool
    let spoken: Text
    let onTurn: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused

    public init(questionLabel: Text, answerLabel: Text, question: Text, answer: Text, isTurned: Bool, spoken: Text,
                onTurn: @escaping () -> Void) {
        self.questionLabel = questionLabel
        self.answerLabel = answerLabel
        self.question = question
        self.answer = answer
        self.isTurned = isTurned
        self.spoken = spoken
        self.onTurn = onTurn
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        Button(action: onTurn) {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                questionLabel.font(.caption.weight(.semibold)).foregroundStyle(FlashcardTokens.label(colors))
                question.font(.title3).foregroundStyle(FlashcardTokens.text(colors))
                if isTurned {
                    Line().stroke(FlashcardTokens.rule(colors), style: StrokeStyle(lineWidth: 1, dash: [4, 4])).frame(height: 1)
                    answerLabel.font(.caption.weight(.semibold)).foregroundStyle(FlashcardTokens.label(colors))
                    answer.font(.title3).foregroundStyle(FlashcardTokens.text(colors))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading)
            .padding(Tokens.Spacing.s6)
            .background(shape.fill(FlashcardTokens.face(colors)))
            .overlay(shape.strokeBorder(FlashcardTokens.edge(colors), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(InkPressButtonStyle())
        .modifier(InkFocusRing(shape: shape, color: FlashcardTokens.focus(colors), isFocused: isFocused))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { p in
                p.move(to: CGPoint(x: rect.minX, y: rect.midY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            }
        }
    }
}

/// A card type to choose from (Simple, Both ways, Cloze): the chosen one on the accent container with its 2 pt edge and
/// the check badge. VoiceOver: "Cloze, selected, button."
public struct InkCardTypeTile: View {
    let title: Text
    let line: Text
    let isChosen: Bool
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    public init(_ title: Text, line: Text, isChosen: Bool, action: @escaping () -> Void) {
        self.title = title
        self.line = line
        self.isChosen = isChosen
        self.action = action
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                title.font(.subheadline.weight(.semibold))
                    .foregroundStyle(isChosen ? FlashcardTokens.typeChosenText(colors) : FlashcardTokens.typeTitle(colors))
                line.font(.caption).foregroundStyle(isChosen ? FlashcardTokens.typeChosenText(colors) : FlashcardTokens.typeLine(colors))
            }
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
            .padding(Tokens.Spacing.s3)
            .background(shape.fill(isChosen ? FlashcardTokens.typeChosenFill(colors) : FlashcardTokens.typeFill(colors)))
            .overlay(shape.strokeBorder(isChosen ? FlashcardTokens.typeChosenEdge(colors) : FlashcardTokens.typeEdge(colors),
                                        lineWidth: isChosen ? 2 : 1))
            .overlay(alignment: .topTrailing) {
                if isChosen {
                    Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(FlashcardTokens.check(colors))
                        .frame(width: 18, height: 18).background(Circle().fill(FlashcardTokens.checkFill(colors)))
                        .padding(6)
                }
            }
        }
        .buttonStyle(InkPressButtonStyle())
        // "Cloze, selected, button": the name is the label, the line under it is the hint.
        .accessibilityLabel(title)
        .accessibilityHint(line)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

// MARK: Review buttons

/// Review buttons (group 7, element 2), one rating: its word and when the card comes back ("1 day"). Good is the main
/// one on the accent; Again, Hard and Easy are raised with their edge. VoiceOver: "Good, again in 1 day, button."
/// (`spoken`).
public struct InkReviewButton: View {
    let label: Text
    let interval: Text
    let spoken: Text
    let isMain: Bool
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @Environment(\.inkEInk) private var eink

    public init(_ label: Text, interval: Text, spoken: Text, isMain: Bool = false, action: @escaping () -> Void) {
        self.label = label
        self.interval = interval
        self.spoken = spoken
        self.isMain = isMain
        self.action = action
    }

    public var body: some View {
        let shape = Capsule()
        let main = isMain && isEnabled
        Button(action: action) {
            VStack(spacing: 2) {
                label.font(.subheadline.weight(.semibold))
                    .foregroundStyle(!isEnabled ? ReviewButtonsTokens.disabledLabel(colors) : main ? ReviewButtonsTokens.mainLabel(colors)
                                     : ReviewButtonsTokens.label(colors))
                interval.font(.caption.monospacedDigit())
                    .foregroundStyle(!isEnabled ? ReviewButtonsTokens.disabledLabel(colors) : main ? ReviewButtonsTokens.mainLabel(colors)
                                     : ReviewButtonsTokens.interval(colors))
            }
            .frame(maxWidth: .infinity, minHeight: (eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget) + Tokens.Spacing.s3)
            .background(shape.fill(!isEnabled ? ReviewButtonsTokens.disabledFill(colors) : main ? ReviewButtonsTokens.mainFill(colors)
                                   : ReviewButtonsTokens.fill(colors)))
            .overlay {
                if !main {
                    shape.strokeBorder(isEnabled ? ReviewButtonsTokens.edge(colors) : ReviewButtonsTokens.disabledEdge(colors), lineWidth: 1)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(InkPressButtonStyle())
        .modifier(InkFocusRing(shape: shape, color: ReviewButtonsTokens.focus(colors), isFocused: isFocused))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: Streak

/// One day of the week in a streak.
public struct InkStreakDay: Hashable, Sendable {
    public let letter: String
    public let studied: Bool
    public let isToday: Bool

    public init(_ letter: String, studied: Bool, isToday: Bool = false) {
        self.letter = letter
        self.studied = studied
        self.isToday = isToday
    }
}

/// Streak (group 7, element 4): the count in words, a note, and this week as one mark per day, filled with a check on a
/// day studied and ringed on today; no flame, no badge. One element for VoiceOver: `spoken` ("12 days in a row. This
/// week: Monday, studied. …").
public struct InkStreak: View {
    let count: Text
    let note: Text?
    let days: [InkStreakDay]
    let spoken: Text

    @Environment(\.inkColors) private var colors

    public init(count: Text, note: Text? = nil, days: [InkStreakDay], spoken: Text) {
        self.count = count
        self.note = note
        self.days = days
        self.spoken = spoken
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            count.font(.headline).foregroundStyle(StreakTokens.count(colors))
            if let note { note.font(.footnote).foregroundStyle(StreakTokens.note(colors)) }
            HStack(spacing: Tokens.Spacing.s2) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    VStack(spacing: 4) {
                        ZStack {
                            if day.studied {
                                Circle().fill(StreakTokens.dayFill(colors))
                                Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(StreakTokens.check(colors))
                            } else {
                                Circle().strokeBorder(StreakTokens.dayEdge(colors), lineWidth: 1)
                            }
                            if day.isToday {
                                Circle().strokeBorder(StreakTokens.todayRing(colors), lineWidth: 2).padding(-4)
                            }
                        }
                        .frame(width: 24, height: 24)
                        Text(verbatim: day.letter).font(.caption2)
                            .foregroundStyle(day.isToday ? StreakTokens.todayLetter(colors) : StreakTokens.dayLetter(colors))
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}

/// The short streak next to the date in Study's header: "12 days" on its sunken pill.
public struct InkStreakPill: View {
    let text: Text

    @Environment(\.inkColors) private var colors

    public init(_ text: Text) {
        self.text = text
    }

    public var body: some View {
        text.font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(StreakTokens.pillText(colors))
            .padding(.horizontal, Tokens.Spacing.s2).padding(.vertical, 3)
            .background(Capsule().fill(StreakTokens.pillFill(colors)))
    }
}

// MARK: Study statistics

/// Study statistics (group 7, element 3), a chart's card: the title, the numbers in words, and the screen's chart
/// (Swift Charts, colored with `InkStatsColors`). VoiceOver reads the title and summary, then the chart's own
/// description.
public struct InkStatsCard<Chart: View>: View {
    let title: Text
    let summary: Text
    let chart: Chart

    @Environment(\.inkColors) private var colors

    public init(title: Text, summary: Text, @ViewBuilder chart: () -> Chart) {
        self.title = title
        self.summary = summary
        self.chart = chart()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            VStack(alignment: .leading, spacing: 2) {
                title.font(.headline).foregroundStyle(StudyStatisticsTokens.title(colors))
                summary.font(.footnote).foregroundStyle(StudyStatisticsTokens.summary(colors))
            }
            .accessibilityElement(children: .combine)
            chart
        }
        .padding(Tokens.Spacing.s4)
        .background(shape.fill(StudyStatisticsTokens.card(colors)))
        .overlay(shape.strokeBorder(StudyStatisticsTokens.cardEdge(colors), lineWidth: 1))
    }
}

/// The ratings bar of a session summary: Again, Hard, Good and Easy as parts of one bar in their colors, each also
/// named in the legend under it (never color alone).
public struct InkRatingsBar: View {
    let counts: [Int]
    let names: [Text]

    @Environment(\.inkColors) private var colors

    public init(counts: [Int], names: [Text]) {
        self.counts = counts
        self.names = names
    }

    /// The four ratings' colors, Again to Easy.
    static func color(_ i: Int, _ c: Tokens.Color) -> Color {
        switch i {
        case 0: StudyStatisticsTokens.again(c)
        case 1: StudyStatisticsTokens.hard(c)
        case 2: StudyStatisticsTokens.good(c)
        default: StudyStatisticsTokens.easy(c)
        }
    }

    public var body: some View {
        let total = max(1, counts.reduce(0, +))
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            GeometryReader { proxy in
                HStack(spacing: 2) {
                    ForEach(Array(counts.enumerated()), id: \.offset) { i, n in
                        if n > 0 {
                            Rectangle().fill(Self.color(i, colors))
                                .frame(width: max(2, proxy.size.width * CGFloat(n) / CGFloat(total) - 2))
                        }
                    }
                }
            }
            .frame(height: 10)
            .clipShape(Capsule())
            HStack(spacing: Tokens.Spacing.s3) {
                ForEach(Array(zip(counts.indices, names)), id: \.0) { i, name in
                    HStack(spacing: 4) {
                        Circle().fill(Self.color(i, colors)).frame(width: 8, height: 8)
                        (name + Text(verbatim: " \(counts[i])")).font(.caption).foregroundStyle(StudyStatisticsTokens.legend(colors))
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Study timer

/// The study timer's numbers: the time left as text. Pure, for the tests.
public enum InkTimerText {
    /// 1122 seconds as "18:42"; an hour or more as "1:02:03".
    public static func format(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let h = s / 3600, m = (s % 3600) / 60, r = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, r) : String(format: "%d:%02d", m, r)
    }
}

/// Study timer (group 7, element 5), the ring: the track, the progress in the accent, the time in large numbers and
/// what it counts toward. VoiceOver: "Focus, block 2 of 4, 18 minutes left." (`spoken`).
public struct InkStudyTimer: View {
    let progress: Double
    let time: Text
    let label: Text
    let spoken: Text
    let side: CGFloat

    @Environment(\.inkColors) private var colors

    public init(progress: Double, time: Text, label: Text, spoken: Text, side: CGFloat = 200) {
        self.progress = progress
        self.time = time
        self.label = label
        self.spoken = spoken
        self.side = side
    }

    public var body: some View {
        ZStack {
            Circle().stroke(StudyTimerTokens.track(colors), lineWidth: side / 16)
            Circle().trim(from: 0, to: min(1, max(0, progress)))
                .stroke(StudyTimerTokens.progress(colors), style: StrokeStyle(lineWidth: side / 16, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                time.font(.system(size: side / 5, weight: .semibold).monospacedDigit()).foregroundStyle(StudyTimerTokens.time(colors))
                label.font(.footnote).foregroundStyle(StudyTimerTokens.label(colors))
            }
        }
        .frame(width: side, height: side)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}

/// The timer while it runs: a pill in the title bar with a small ring and the time left; a tap opens the ring.
/// VoiceOver: "Study timer, 18 minutes 42 seconds left, block 2 of 4, button." (`spoken`).
public struct InkTimerPill: View {
    let progress: Double
    let time: Text
    let spoken: Text
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused

    public init(progress: Double, time: Text, spoken: Text, action: @escaping () -> Void) {
        self.progress = progress
        self.time = time
        self.spoken = spoken
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Spacing.s2) {
                ZStack {
                    Circle().stroke(StudyTimerTokens.track(colors), lineWidth: 2.5)
                    Circle().trim(from: 0, to: min(1, max(0, progress)))
                        .stroke(StudyTimerTokens.progress(colors), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 16, height: 16)
                time.font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(StudyTimerTokens.time(colors))
            }
            .padding(.horizontal, Tokens.Spacing.s3).frame(minHeight: 32)
            .background(Capsule().fill(StudyTimerTokens.pillFill(colors)))
            .overlay(Capsule().strokeBorder(StudyTimerTokens.pillEdge(colors), lineWidth: 1))
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(InkPressButtonStyle())
        .modifier(InkFocusRing(shape: Capsule(), color: StudyTimerTokens.focus(colors), isFocused: isFocused))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
    }
}

/// A timer preset (25 / 5, 50 / 10, Free): the chosen one on the accent container with its edge.
public struct InkTimerPreset: View {
    let label: Text
    let isChosen: Bool
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    public init(_ label: Text, isChosen: Bool, action: @escaping () -> Void) {
        self.label = label
        self.isChosen = isChosen
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            label.font(.subheadline.monospacedDigit())
                .foregroundStyle(isChosen ? StudyTimerTokens.chosenText(colors) : StudyTimerTokens.chipText(colors))
                .padding(.horizontal, Tokens.Spacing.s3).frame(minHeight: 32)
                .background(Capsule().fill(isChosen ? StudyTimerTokens.chosenFill(colors) : .clear))
                .overlay(Capsule().strokeBorder(isChosen ? StudyTimerTokens.chosenEdge(colors) : StudyTimerTokens.chipEdge(colors),
                                                lineWidth: isChosen ? 1.5 : 1))
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(InkPressButtonStyle())
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

// MARK: Deck tile

/// Deck tile (group 7, element 6): a stack of three cards with the deck's name and size on the front one, and under it
/// what waits today as new, learning and due, each a number with its word. VoiceOver: "Physics, 48 cards. 12 new,
/// 5 learning, 17 due. Button." (`spoken`).
public struct InkDeckTile: View {
    let name: Text
    let size: Text
    let counts: [(number: Int, word: Text)]
    let spoken: Text
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    public init(name: Text, size: Text, new: (Int, Text), learning: (Int, Text), due: (Int, Text), spoken: Text,
                action: @escaping () -> Void) {
        self.name = name
        self.size = size
        self.counts = [(new.0, new.1), (learning.0, learning.1), (due.0, due.1)]
        self.spoken = spoken
        self.action = action
    }

    private func countColor(_ i: Int) -> Color {
        guard isEnabled else { return DeckTileTokens.disabled(colors) }
        switch i {
        case 0: return DeckTileTokens.new(colors)
        case 1: return DeckTileTokens.learning(colors)
        default: return DeckTileTokens.due(colors)
        }
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                ZStack(alignment: .bottomLeading) {
                    shape.fill(DeckTileTokens.cardBack(colors)).overlay(shape.strokeBorder(DeckTileTokens.edge(colors), lineWidth: 1))
                        .offset(x: 8, y: -8)
                    shape.fill(DeckTileTokens.cardBack(colors)).overlay(shape.strokeBorder(DeckTileTokens.edge(colors), lineWidth: 1))
                        .offset(x: 4, y: -4)
                    VStack(alignment: .leading, spacing: 2) {
                        name.font(.headline).foregroundStyle(isEnabled ? DeckTileTokens.name(colors) : DeckTileTokens.disabled(colors))
                            .lineLimit(2)
                        size.font(.caption).foregroundStyle(isEnabled ? DeckTileTokens.meta(colors) : DeckTileTokens.disabled(colors))
                    }
                    .padding(Tokens.Spacing.s3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .background(shape.fill(DeckTileTokens.card(colors)))
                    .overlay(shape.strokeBorder(DeckTileTokens.edge(colors), lineWidth: 1))
                }
                .frame(width: 140, height: 96)
                .padding(.top, 8)
                HStack(spacing: Tokens.Spacing.s2) {
                    ForEach(0..<3, id: \.self) { i in
                        (Text(verbatim: "\(counts[i].number) ").font(.caption.weight(.semibold).monospacedDigit())
                            + counts[i].word.font(.caption))
                            .foregroundStyle(countColor(i))
                    }
                }
            }
        }
        .buttonStyle(InkPressButtonStyle())
        .modifier(InkFocusRing(shape: shape, color: DeckTileTokens.focus(colors), isFocused: isFocused))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
    }
}

/// The last tile on the shelf: New deck, a dashed card with the plus in the accent.
public struct InkNewDeckTile: View {
    let label: Text
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    public init(_ label: Text, action: @escaping () -> Void) {
        self.label = label
        self.action = action
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        Button(action: action) {
            VStack(spacing: Tokens.Spacing.s1) {
                Image(systemName: "plus").font(.title3)
                label.font(.subheadline)
            }
            .foregroundStyle(DeckTileTokens.add(colors))
            .frame(width: 140, height: 96)
            .overlay(shape.strokeBorder(DeckTileTokens.addEdge(colors), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
            .padding(.top, 8)
        }
        .buttonStyle(InkPressButtonStyle())
    }
}

// MARK: Quiz

/// Quiz (group 7, element 7), an answer option: its key (A, B …) and words; after answering, the right one in success
/// and a wrong pick in danger, each with an icon and words (never color alone), the others dimmed.
public struct InkQuizOption: View {
    /// What an option shows after answering.
    public enum State: Sendable { case rest, chosen, right, wrong, dimmed }

    let key: String
    let text: Text
    let state: State
    let stateWords: Text?
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused

    public init(key: String, text: Text, state: State = .rest, stateWords: Text? = nil, action: @escaping () -> Void) {
        self.key = key
        self.text = text
        self.state = state
        self.stateWords = stateWords
        self.action = action
    }

    /// The fill, edge and mark of a state, from the Quiz tokens. Pure, for the tests.
    static func look(_ state: State, _ c: Tokens.Color) -> (fill: Color, edge: Color, mark: Color?) {
        switch state {
        case .rest: (QuizTokens.optionFill(c), QuizTokens.optionEdge(c), nil)
        case .chosen: (QuizTokens.optionFill(c), QuizTokens.nextFill(c), nil)
        case .right: (QuizTokens.rightFill(c), QuizTokens.rightEdge(c), QuizTokens.rightMark(c))
        case .wrong: (QuizTokens.wrongFill(c), QuizTokens.wrongEdge(c), QuizTokens.wrongMark(c))
        case .dimmed: (QuizTokens.optionFill(c), QuizTokens.optionEdge(c), nil)
        }
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        let look = Self.look(state, colors)
        let dim = state == .dimmed
        Button(action: action) {
            HStack(spacing: Tokens.Spacing.s3) {
                Text(verbatim: key).font(.subheadline.weight(.semibold))
                    .foregroundStyle(dim ? QuizTokens.disabled(colors) : QuizTokens.optionKey(colors))
                text.font(.body).foregroundStyle(dim ? QuizTokens.disabled(colors) : QuizTokens.optionText(colors))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let mark = look.mark {
                    HStack(spacing: 4) {
                        Image(systemName: state == .right ? "checkmark.circle.fill" : "xmark.circle.fill")
                        stateWords
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(mark)
                }
            }
            .padding(Tokens.Spacing.s3)
            .frame(minHeight: Tokens.Size.hitTarget)
            .background(shape.fill(look.fill))
            .overlay(shape.strokeBorder(look.edge, lineWidth: state == .rest || dim ? 1 : 2))
            .contentShape(shape)
        }
        .buttonStyle(InkPressButtonStyle())
        .modifier(InkFocusRing(shape: shape, color: QuizTokens.focus(colors), isFocused: isFocused))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(state == .chosen ? .isSelected : [])
    }
}

/// The quiz's result: the score ring and "7 of 10 right, 70 percent" (`label`).
public struct InkQuizScore: View {
    let right: Int
    let total: Int
    let label: Text

    @Environment(\.inkColors) private var colors

    public init(right: Int, of total: Int, label: Text) {
        self.right = right
        self.total = total
        self.label = label
    }

    /// The share right, 0…1.
    public static func share(_ right: Int, of total: Int) -> Double {
        total <= 0 ? 0 : min(1, max(0, Double(right) / Double(total)))
    }

    public var body: some View {
        VStack(spacing: Tokens.Spacing.s2) {
            ZStack {
                Circle().stroke(QuizTokens.scoreTrack(colors), lineWidth: 10)
                Circle().trim(from: 0, to: Self.share(right, of: total))
                    .stroke(QuizTokens.scoreRing(colors), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(verbatim: "\(Int((Self.share(right, of: total) * 100).rounded())) %")
                    .font(.title2.weight(.semibold).monospacedDigit()).foregroundStyle(QuizTokens.scoreText(colors))
            }
            .frame(width: 120, height: 120)
            label.font(.headline).foregroundStyle(QuizTokens.scoreText(colors))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}
