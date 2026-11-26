// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The gallery's group 7 sections (Study and tasks), each with its own live state.

struct InkGalleryFlashcards: View {
    @State private var turned = false
    @State private var type = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkSessionSegments(count: 7, done: 3)
            InkFlashcard(questionLabel: Text("Question"), answerLabel: Text("Answer"),
                         question: Text("What does a pendulum's period depend on?"),
                         answer: Text("Only on its length and g, not on the mass."), isTurned: turned,
                         spoken: Text(turned ? "Card 4 of 7. Answer: Only on its length and g, not on the mass."
                                      : "Card 4 of 7. Question: What does a pendulum's period depend on?")) { turned.toggle() }
                .accessibilityIdentifier("gallery.flashcard")
            HStack {
                ForEach(Array(["Simple", "Both ways", "Cloze"].enumerated()), id: \.offset) { i, name in
                    InkCardTypeTile(Text(verbatim: name), line: Text("Card type"), isChosen: type == i) { type = i }
                }
            }
            Text("Card \(turned ? "turned" : "question"), type \(type)").font(.caption).accessibilityIdentifier("gallery.flashcard.log")
        }
    }
}

struct InkGalleryReviewButtons: View {
    @State private var rated = "none"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(spacing: Tokens.Spacing.s2) {
                InkReviewButton(Text("Again"), interval: Text(verbatim: "1 min"), spoken: Text("Again, again in 1 minute")) { rated = "again" }
                InkReviewButton(Text("Hard"), interval: Text(verbatim: "6 min"), spoken: Text("Hard, again in 6 minutes")) { rated = "hard" }
                InkReviewButton(Text("Good"), interval: Text(verbatim: "1 day"), spoken: Text("Good, again in 1 day"), isMain: true) { rated = "good" }
                InkReviewButton(Text("Easy"), interval: Text(verbatim: "4 days"), spoken: Text("Easy, again in 4 days")) { rated = "easy" }
            }
            InkReviewButton(Text("Good"), interval: Text(verbatim: "1 day"), spoken: Text("Good, dimmed"), isMain: true) {}.disabled(true)
            Text("Rated \(rated)").font(.caption).accessibilityIdentifier("gallery.review.log")
        }
    }
}

struct InkGalleryStatistics: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkStatsCard(title: Text("How the ratings went"), summary: Text("40 cards, 82 % right")) {
                InkRatingsBar(counts: [4, 3, 25, 8], names: [Text("Again"), Text("Hard"), Text("Good"), Text("Easy")])
            }
            .accessibilityIdentifier("gallery.stats")
        }
    }
}

struct InkGalleryStreak: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkStreak(count: Text("12 days in a row"), note: Text("Goal met: 34 of 30 cards"),
                      days: [InkStreakDay("M", studied: true), InkStreakDay("T", studied: true), InkStreakDay("W", studied: false),
                             InkStreakDay("T", studied: true), InkStreakDay("F", studied: true, isToday: true),
                             InkStreakDay("S", studied: false), InkStreakDay("S", studied: false)],
                      spoken: Text("12 days in a row. This week: Monday, studied. Tuesday, studied. Wednesday, not studied. Thursday, studied. Friday, today, studied."))
                .accessibilityIdentifier("gallery.streak")
            InkStreakPill(Text("12 days"))
        }
    }
}

struct InkGalleryTimer: View {
    @State private var preset = 0
    @State private var opened = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkTimerPill(progress: 0.25, time: Text(verbatim: InkTimerText.format(1122)),
                         spoken: Text("Study timer, 18 minutes 42 seconds left, block 2 of 4")) { opened += 1 }
                .accessibilityIdentifier("gallery.timer.pill")
            InkStudyTimer(progress: 0.25, time: Text(verbatim: InkTimerText.format(1122)), label: Text("Focus, block 2 of 4"),
                          spoken: Text("Focus, block 2 of 4, 18 minutes left"), side: 160)
            HStack {
                ForEach(Array(["25 / 5", "50 / 10", "Free"].enumerated()), id: \.offset) { i, name in
                    InkTimerPreset(Text(verbatim: name), isChosen: preset == i) { preset = i }
                }
            }
            Text("Preset \(preset), opened \(opened)").font(.caption).accessibilityIdentifier("gallery.timer.log")
        }
    }
}

struct InkGalleryDecks: View {
    @State private var studied = "none"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: Tokens.Spacing.s4) {
                    InkDeckTile(name: Text(verbatim: "Physics"), size: Text("48 cards"), new: (12, Text("new")), learning: (5, Text("learning")),
                                due: (17, Text("due")), spoken: Text("Physics, 48 cards. 12 new, 5 learning, 17 due.")) { studied = "Physics" }
                        .accessibilityIdentifier("gallery.deck.physics")
                    InkDeckTile(name: Text(verbatim: "Arabic verbs"), size: Text("Downloading"), new: (0, Text("new")),
                                learning: (0, Text("learning")), due: (0, Text("due")), spoken: Text("Arabic verbs, downloading")) {}
                        .disabled(true)
                    InkNewDeckTile(Text("New deck")) { studied = "new" }
                }
            }
            Text("Studied \(studied)").font(.caption).accessibilityIdentifier("gallery.deck.log")
        }
    }
}

struct InkGalleryQuiz: View {
    @State private var chosen: Int?

    private let options = ["Its length", "The mass of the bob", "g"]

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkSessionSegments(count: 10, done: 2)
            Text("What does a pendulum's period not depend on?").font(.headline)
            ForEach(Array(options.enumerated()), id: \.offset) { i, option in
                InkQuizOption(key: ["A", "B", "C"][i], text: Text(verbatim: option), state: state(i),
                              stateWords: i == 1 ? Text("Right answer") : (i == chosen ? Text("Your answer, wrong") : nil)) {
                    if chosen == nil { chosen = i }
                }
                .accessibilityIdentifier("gallery.quiz.option\(i)")
            }
            InkQuizScore(right: 7, of: 10, label: Text("7 of 10 right, 70 percent"))
            Text("Chosen \(chosen.map { "\($0)" } ?? "none")").font(.caption).accessibilityIdentifier("gallery.quiz.log")
        }
    }

    private func state(_ i: Int) -> InkQuizOption.State {
        guard let chosen else { return .rest }
        if i == 1 { return .right }
        return i == chosen ? .wrong : .dimmed
    }
}

struct InkGalleryCardMark: View {
    @State private var open = false
    @State private var reviewed = false

    var body: some View {
        HStack(alignment: .top) {
            InkCardMark(spoken: Text("Flashcard, Physics, due tomorrow"), isOpen: open) { open.toggle() }
                .accessibilityIdentifier("gallery.cardMark")
            if open {
                InkCardMarkPanel(deck: Text(verbatim: "Physics"), status: Text("Due tomorrow. Last review: Good, 3 days ago."),
                                 reviewLabel: Text("Review now"), openLabel: Text("Open card"),
                                 onReview: { reviewed = true }, onOpen: {})
            }
            InkCardMark(spoken: Text("Flashcard, Physics, due tomorrow"), untinted: true) {}
            Text("Mark \(open ? "open" : "closed"), reviewed \(reviewed ? "yes" : "no")").font(.caption)
                .accessibilityIdentifier("gallery.cardMark.log")
        }
    }
}

struct InkGalleryWritingPad: View {
    @Environment(\.inkColors) private var colors
    @State private var empty = false

    var body: some View {
        InkWritingPad(title: Text("Scratch area"), notSaved: Text("Not saved"), placeholder: Text("Write here"),
                      clearLabel: Text("Clear"), isEmpty: empty, onClear: { empty = true }) {
            if !empty {
                Path { p in
                    p.move(to: CGPoint(x: 20, y: 40))
                    p.addCurve(to: CGPoint(x: 160, y: 30), control1: CGPoint(x: 60, y: 10), control2: CGPoint(x: 110, y: 60))
                }
                .stroke(WritingPadTokens.ink(colors), lineWidth: 2)
            }
        }
        .accessibilityIdentifier("gallery.pad")
    }
}

struct InkGalleryTaskRows: View {
    @State private var done = false
    @State private var opened = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            InkTaskRow(Text("Hand in the lab report"), isDone: $done, checkLabel: Text("Hand in the lab report"),
                       date: Text("Friday 21 November, overdue"), isOverdue: true, priority: Text(verbatim: "A"),
                       tags: ["+physics", "@lab"]) { opened += 1 }
                .accessibilityIdentifier("gallery.task")
            InkTaskRow(Text("Revise cell biology"), isDone: .constant(false), checkLabel: Text("Revise cell biology")) {}
                .disabled(true)
            Text("Task \(done ? "done" : "open"), opened \(opened)").font(.caption).accessibilityIdentifier("gallery.task.log")
        }
    }
}
