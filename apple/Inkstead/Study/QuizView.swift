// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UniformTypeIdentifiers

// Quizzes (LRN-08): set up a quiz from a deck or a quiz file, answer it
// full screen (multiple choice, true or false, typed, written, mix and
// match), see the score and the mistakes, practise them, export the quiz
// as an HTML file that works offline.

/// Where a quiz comes from.
enum QuizSource: Hashable, Identifiable {
    case deck(String)
    case file(String)

    var id: String {
        switch self {
        case .deck(let d): "deck:" + d
        case .file(let p): p
        }
    }
}

struct QuizSetupSheet: View {
    let library: LibraryBackend
    let decks: [DeckEntry]
    let onStart: (QuizInfo, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var source: QuizSource = .deck("")
    @State private var files: [LibraryEntry] = []
    @State private var settings = QuizSettings()
    @AppStorage("quiz.countsAsReview") private var countsAsReview = false
    @State private var message: String?

    private let kinds: [(String, LocalizedStringKey)] = [
        ("choice", "Multiple choice"), ("true-false", "True or false"), ("type", "Type the answer"),
        ("write", "Write the answer"), ("match", "Mix and match"),
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(selection: $source) {
                        Text(s: "All decks").tag(QuizSource.deck(""))
                        ForEach(decks) { deck in
                            Text(deck.deck.replacingOccurrences(of: "/", with: " / ")).tag(QuizSource.deck(deck.deck))
                        }
                        ForEach(files, id: \.path) { file in
                            Label(LibraryPath.stem(file.path), systemImage: "doc.text").tag(QuizSource.file(file.path))
                        }
                    } label: {
                        Text(s: "Questions from")
                    }
                }
                Section {
                    Stepper(value: $settings.count, in: 3...50) {
                        Text(SL.tr("\(settings.count) questions"))
                    }
                    ForEach(kinds, id: \.0) { kind in
                        Toggle(isOn: Binding(
                            get: { settings.kinds.contains(kind.0) },
                            set: { on in
                                if on { settings.kinds.append(kind.0) } else { settings.kinds.removeAll { $0 == kind.0 } }
                            }
                        )) { Text(s: kind.1) }
                    }
                } header: {
                    Text(s: "Questions")
                }
                Section {
                    Picker(selection: $settings.timeLimit) {
                        Text(s: "None").tag(0)
                        ForEach([5, 10, 20, 30], id: \.self) { m in Text(SL.tr("\(m) min")).tag(m * 60) }
                    } label: { Text(s: "Time limit") }
                    Toggle(isOn: $settings.hardOnly) { Text(s: "Hard cards only") }
                    Toggle(isOn: $settings.shuffle) { Text(s: "Shuffle answers") }
                    Toggle(isOn: $countsAsReview) {
                        VStack(alignment: .leading) {
                            Text(s: "Counts as review")
                            Text(s: "Right answers count as Good, wrong ones as Again.").font(.caption).foregroundStyle(colors.onSurfaceMuted)
                        }
                    }
                } footer: {
                    if settings.timeLimit > 0 {
                        Text(s: "The time keeps running when you leave the app, as in a real exam.")
                    }
                }
                if let message {
                    Text(message).foregroundStyle(colors.danger)
                }
            }
            .navigationTitle(SL.tr("Quiz"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(SL.tr("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(SL.tr("Start")) { start() }
                        .disabled(settings.kinds.isEmpty)
                        .accessibilityIdentifier("quiz.start")
                }
            }
            .task { files = (try? library.items(withTag: "quiz")) ?? [] }
        }
    }

    private func start() {
        guard let study = library.study else { return }
        var s = settings
        s.seed = UInt64(Date().studyMs)
        do {
            let quiz: QuizInfo = switch source {
            case .deck(let deck): try study.quizFromDeck(deck, settings: s, nowMs: Date().studyMs)
            case .file(let path): try study.quizFromFile(path, settings: s)
            }
            guard !quiz.questions.isEmpty else {
                message = SL.tr("This deck has too few cards for a quiz.")
                return
            }
            dismiss()
            onStart(quiz, countsAsReview)
        } catch {
            message = error.localizedDescription
        }
    }
}

// MARK: - Running a quiz

@MainActor
@Observable
final class QuizModel {
    let library: LibraryBackend
    private(set) var quiz: QuizInfo
    let countsAsReview: Bool
    private(set) var index = 0
    private(set) var answers: [QuizAnswerInfo] = []
    /// The answer to the current question: nil until checked.
    private(set) var checked: Bool?
    var chosen: Int?
    var typed = ""
    var almost = false
    var pairs: [Int: Int] = [:]
    var pickedLeft: Int?
    let writing = ScratchModel()
    private(set) var result: QuizResultInfo?
    let started = Date()

    init(library: LibraryBackend, quiz: QuizInfo, countsAsReview: Bool) {
        self.library = library
        self.quiz = quiz
        self.countsAsReview = countsAsReview
    }

    var question: QuizQuestionEntry? { quiz.questions.indices.contains(index) ? quiz.questions[index] : nil }

    var remaining: Int? {
        guard quiz.timeLimit > 0 else { return nil }
        return max(0, quiz.timeLimit - Int(Date().timeIntervalSince(started)))
    }

    func check() async {
        guard let q = question, checked == nil else { return }
        switch q.kind {
        case "choice":
            guard let chosen else { return }
            finish(q.correct.contains(chosen))
        case "true-false":
            guard let chosen else { return }
            finish(q.correct.first == chosen)
        case "match":
            finish(q.pairOf.enumerated().allSatisfy { pairs[$0.offset] == $0.element })
        case "write":
            if q.imageAnswer { return }
            var text = ""
            if let image = NotebookEditorModel.snapshotWritten(writing) {
                text = await NotebookEditorModel.readText(image)
            }
            typed = text
            grade(text, q)
        default:
            grade(typed, q)
        }
    }

    private func grade(_ text: String, _ q: QuizQuestionEntry) {
        switch StudyCore.checkAnswer(text, accepted: q.accepted) {
        case "right": finish(true)
        case "almost": almost = true
        default: finish(false)
        }
    }

    /// The user's own verdict: "Almost right: count it?" or a drawing.
    func finish(_ right: Bool) {
        guard let q = question else { return }
        almost = false
        checked = right
        answers.append(QuizAnswerInfo(question: q.prompt, cards: q.kind == "match" ? q.cards : [q.id], right: right))
    }

    func next() {
        index += 1
        checked = nil
        chosen = nil
        typed = ""
        pairs = [:]
        pickedLeft = nil
        writing.clear()
        if index >= quiz.questions.count || remaining == 0 { end() }
    }

    func end() {
        index = quiz.questions.count
        let isDeck = quiz.source.hasPrefix("deck:")
        result = try? library.study?.quizFinish(
            quiz: quiz.source, answers: answers, countsAsReview: countsAsReview && isDeck, nowMs: Date().studyMs
        )
    }

    /// A new quiz of the questions answered wrong.
    func practiceMistakes() {
        let wrong = Set(answers.filter { !$0.right }.map(\.question))
        quiz.questions = quiz.questions.filter { wrong.contains($0.prompt) }
        index = 0
        answers = []
        result = nil
        checked = nil
    }
}

extension NotebookEditorModel {
    /// A written quiz answer as a picture, for Vision.
    @MainActor
    static func snapshotWritten(_ model: ScratchModel) -> UIImage? {
        let strokes = zip(model.strokes, model.outlines).enumerated().map { i, pair in
            InkStroke(id: "w\(i)", style: pair.0.style, bbox: InkGeometry.path(outline: pair.1).boundingBox, outline: pair.1, opacity: 1)
        }
        return snapshot(strokes)
    }
}

struct QuizRunView: View {
    let library: LibraryBackend
    let quiz: QuizInfo
    let countsAsReview: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var model: QuizModel?
    @State private var exportURL: URL?

    var body: some View {
        VStack(spacing: 0) {
            if let model {
                header(model)
                if model.result != nil || model.question == nil {
                    results(model)
                } else if let q = model.question {
                    ScrollView {
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                            CardSideView(markdown: q.prompt, notePath: notePath, library: library)
                            body(of: q, model)
                            footer(q, model)
                        }
                        .padding(Tokens.Spacing.s8)
                        .frame(maxWidth: 760)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .background(colors.surface)
        .persistentSystemOverlays(.hidden)
        .studyTimerOverlay()
        .task {
            if model == nil { model = QuizModel(library: library, quiz: quiz, countsAsReview: countsAsReview) }
        }
    }

    /// Image embeds of a quiz file sit next to it.
    private var notePath: String { quiz.source.hasPrefix("deck:") ? "" : quiz.source }

    private func header(_ model: QuizModel) -> some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: { Image(systemName: "xmark") }
                    .accessibilityLabel(Text(s: "Close"))
                Text(quiz.title).font(.headline)
                Spacer()
                if model.result == nil {
                    Text(SL.tr("\(min(model.index + 1, quiz.questions.count)) of \(quiz.questions.count)"))
                        .foregroundStyle(colors.onSurfaceMuted)
                    if quiz.timeLimit > 0 {
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            let left = model.remaining ?? 0
                            Label(String(format: "%d:%02d", left / 60, left % 60), systemImage: "timer")
                                .monospacedDigit()
                                .foregroundStyle(left < 60 ? colors.danger : colors.onSurface)
                                .onChange(of: left) { _, value in if value == 0 && model.result == nil { model.end() } }
                        }
                    }
                }
            }
            .padding(.horizontal, Tokens.Spacing.s6)
            .padding(.vertical, Tokens.Spacing.s3)
            ProgressView(value: Double(model.index), total: Double(max(quiz.questions.count, 1))).tint(colors.accent)
        }
    }

    @ViewBuilder
    private func body(of q: QuizQuestionEntry, _ model: QuizModel) -> some View {
        switch q.kind {
        case "choice":
            VStack(spacing: Tokens.Spacing.s3) {
                ForEach(Array(q.options.enumerated()), id: \.offset) { i, option in
                    optionButton(option, index: i, q: q, model: model)
                }
            }
        case "true-false":
            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                if let statement = q.statement {
                    CardSideView(markdown: statement, notePath: notePath, library: library, prominent: false)
                        .padding(Tokens.Spacing.s4)
                        .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: Tokens.Radius.m))
                }
                HStack(spacing: Tokens.Spacing.s3) {
                    optionButton(SL.tr("True"), index: 0, q: q, model: model)
                    optionButton(SL.tr("False"), index: 1, q: q, model: model)
                }
            }
        case "match":
            matchView(q, model)
        case "write":
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                ScratchPad(model: model.writing, library: library, revision: model.writing.revision,
                           ink: UIColor(colors.onSurface), line: UIColor(colors.outline))
                    .frame(height: 200)
                    .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: Tokens.Radius.m))
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m).stroke(colors.outline))
                    .disabled(model.checked != nil)
                if model.checked != nil && !model.typed.isEmpty {
                    Text(SL.tr("Read as: \(model.typed)")).font(.caption).foregroundStyle(colors.onSurfaceMuted)
                }
            }
        default:
            TextField(SL.tr("Your answer"), text: Binding(get: { model.typed }, set: { model.typed = $0 }))
                .textFieldStyle(.roundedBorder)
                .font(.title3)
                .disabled(model.checked != nil)
                .onSubmit { Task { await model.check() } }
                .accessibilityIdentifier("quiz.answer")
        }
    }

    private func optionButton(_ text: String, index: Int, q: QuizQuestionEntry, model: QuizModel) -> some View {
        let right = q.kind == "true-false" ? q.correct.first == index : q.correct.contains(index)
        let state: Color? = model.checked == nil ? nil : (right ? StudyColors.good : (model.chosen == index ? StudyColors.again : nil))
        return Button {
            guard model.checked == nil else { return }
            model.chosen = index
            Task { await model.check() }
        } label: {
            CardSideView(markdown: text, notePath: notePath, library: library, prominent: false)
                .padding(Tokens.Spacing.s4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background((state ?? colors.surfaceRaised).opacity(state == nil ? 1 : 0.15), in: RoundedRectangle(cornerRadius: Tokens.Radius.m))
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m).stroke(state ?? (model.chosen == index ? colors.accent : colors.outline)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("quiz.option.\(index)")
    }

    /// Questions on one side, answers on the other: tap one of each to pair
    /// them. Mirrored right to left.
    private func matchView(_ q: QuizQuestionEntry, _ model: QuizModel) -> some View {
        HStack(alignment: .top, spacing: Tokens.Spacing.s6) {
            VStack(spacing: Tokens.Spacing.s2) {
                ForEach(Array(q.left.enumerated()), id: \.offset) { i, text in
                    matchCell(text, selected: model.pickedLeft == i, paired: model.pairs[i] != nil,
                              wrong: model.checked != nil && model.pairs[i] != q.pairOf[i]) {
                        model.pickedLeft = i
                    }
                }
            }
            VStack(spacing: Tokens.Spacing.s2) {
                ForEach(Array(q.right.enumerated()), id: \.offset) { j, text in
                    matchCell(text, selected: false, paired: model.pairs.values.contains(j), wrong: false) {
                        if let i = model.pickedLeft {
                            model.pairs = model.pairs.filter { $0.value != j }
                            model.pairs[i] = j
                            model.pickedLeft = nil
                        }
                    }
                }
            }
        }
        .disabled(model.checked != nil)
    }

    private func matchCell(_ text: String, selected: Bool, paired: Bool, wrong: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            CardSideView(markdown: text, notePath: notePath, library: library, prominent: false)
                .padding(Tokens.Spacing.s3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(paired ? colors.accentContainer : colors.surfaceRaised, in: RoundedRectangle(cornerRadius: Tokens.Radius.m))
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m).stroke(wrong ? StudyColors.again : (selected ? colors.accent : colors.outline), lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func footer(_ q: QuizQuestionEntry, _ model: QuizModel) -> some View {
        if model.almost {
            HStack {
                Text(s: "Almost right: count it?")
                Spacer()
                Button(SL.tr("No")) { model.finish(false) }.buttonStyle(.bordered)
                Button(SL.tr("Yes")) { model.finish(true) }.buttonStyle(.borderedProminent).tint(colors.accent)
            }
        } else if let checked = model.checked {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                Label(checked ? SL.tr("Right") : SL.tr("Wrong"), systemImage: checked ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.headline)
                    .foregroundStyle(checked ? StudyColors.good : StudyColors.again)
                if !checked && !q.accepted.isEmpty {
                    Text(SL.tr("The answer: \(q.accepted.joined(separator: " | "))"))
                }
                Button { model.next() } label: {
                    Text(s: "Next").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(colors.accent)
                .keyboardShortcut(.return, modifiers: [])
                .accessibilityIdentifier("quiz.next")
            }
        } else if q.kind == "write" && q.imageAnswer {
            // A drawing is graded by the one who drew it.
            HStack {
                Text(s: "Compare with the answer, then grade yourself.")
                Spacer()
                Button(SL.tr("Wrong")) { model.finish(false) }.buttonStyle(.bordered)
                Button(SL.tr("Right")) { model.finish(true) }.buttonStyle(.borderedProminent).tint(colors.accent)
            }
        } else if ["type", "write", "match"].contains(q.kind) {
            Button { Task { await model.check() } } label: {
                Text(s: "Check").frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(colors.accent)
            .accessibilityIdentifier("quiz.check")
        }
    }

    private func results(_ model: QuizModel) -> some View {
        let right = model.answers.filter(\.right).count
        let wrong = model.answers.filter { !$0.right }
        return ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                Text(SL.tr("\(right) of \(model.answers.count) right"))
                    .font(.reading(.largeTitle, weight: .semibold))
                    .accessibilityIdentifier("quiz.score")
                if !wrong.isEmpty {
                    Text(s: "Answered wrong").font(.headline)
                    ForEach(Array(wrong.enumerated()), id: \.offset) { _, a in
                        let q = quiz.questions.first { $0.prompt == a.question }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(q?.kind == "match" ? SL.tr("Mix and match") : (a.question.components(separatedBy: "\n").first ?? a.question))
                                .font(.reading(.body, weight: .semibold))
                            if let q {
                                Text(answerText(q)).foregroundStyle(StudyColors.good)
                            }
                        }
                        .padding(Tokens.Spacing.s3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: Tokens.Radius.m))
                    }
                }
                HStack(spacing: Tokens.Spacing.s3) {
                    if !wrong.isEmpty {
                        Button { model.practiceMistakes() } label: { SLabel("Practice mistakes", systemImage: "arrow.counterclockwise") }
                            .buttonStyle(.bordered)
                    }
                    Button { export(model) } label: { SLabel("Export as HTML", systemImage: "square.and.arrow.up") }
                        .buttonStyle(.bordered)
                    Spacer()
                    Button { dismiss() } label: { Text(s: "Done").frame(minWidth: 100, minHeight: 36) }
                        .buttonStyle(.borderedProminent)
                        .tint(colors.accent)
                        .accessibilityIdentifier("quiz.done")
                }
                if let exportURL {
                    ShareLink(item: exportURL) { SLabel("Share the quiz file", systemImage: "square.and.arrow.up") }
                }
            }
            .padding(Tokens.Spacing.s8)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
    }

    private func answerText(_ q: QuizQuestionEntry) -> String {
        switch q.kind {
        case "choice": q.correct.map { q.options[$0] }.joined(separator: ", ")
        case "true-false": q.correct.first == 0 ? SL.tr("True") : SL.tr("False")
        case "match": zip(q.left, q.pairOf.map { q.right[$0] }).map { "\($0) → \($1)" }.joined(separator: "\n")
        default: q.accepted.joined(separator: " | ")
        }
    }

    private func export(_ model: QuizModel) {
        guard let html = try? library.study?.quizHTML(quiz, lang: AppSettings.shared.languageCode) else { return }
        let name = quiz.title.components(separatedBy: CharacterSet(charactersIn: "/\\:")).joined(separator: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).html")
        try? html.write(to: url, atomically: true, encoding: .utf8)
        exportURL = url
    }
}
