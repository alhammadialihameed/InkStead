// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import SwiftUI

// A review session (LRN-05, flow 6 "Review" A1): the card with its
// question, a scratch area to write the answer first, the flip, and the
// rating buttons with the time until the card comes back. Space flips, 1
// to 4 rate, U undoes, E opens the card in its note, S suspends. After the
// last card a summary shows the session and the streak.

@MainActor
@Observable
final class ReviewModel {
    let library: LibraryBackend
    let request: StudySessionRequest
    private(set) var queue = StudyQueueInfo()
    private(set) var card: FlashcardEntry?
    private(set) var previews: [RatingPreviewInfo] = []
    private(set) var state: CardStateEntry?
    private(set) var flipped = false
    private(set) var done = 0
    private(set) var total = 0
    private(set) var finished = false
    private(set) var summary: StudySummaryInfo?
    private(set) var streak = 0
    private(set) var nextDueMs: Int64?
    var message: String?
    /// Bumped when card images were drawn again.
    private(set) var imageRevision = 0
    let scratch = ScratchModel()
    let startMs = Date().studyMs
    private var shownAt = Date()
    private var extraNew = 0
    private var practice: [FlashcardEntry] = []

    init(library: LibraryBackend, request: StudySessionRequest) {
        self.library = library
        self.request = request
    }

    var buttons: Int { previews.count == 2 ? 2 : 4 }

    func start() async {
        if request.practice {
            let now = Date().studyMs
            practice = (try? library.study?.studyPractice(deck: request.deck, count: 20, nowMs: now)) ?? []
            total = practice.count
        }
        await next()
        total = max(total, done + queue.cards.count)
    }

    /// Loads the queue and shows its first card, or the summary.
    func next() async {
        guard let study = library.study else { return }
        scratch.clear()
        flipped = false
        if request.practice {
            guard !practice.isEmpty else { return await finish() }
            card = practice.removeFirst()
            previews = []
            shownAt = Date()
            return
        }
        let deck = request.deck
        let extra = extraNew
        let now = Date().studyMs
        let loaded = await Task.detached { () -> (StudyQueueInfo, [RatingPreviewInfo], CardStateEntry?) in
            let q = (try? study.studyQueue(deck: deck, extraNew: extra, nowMs: now)) ?? StudyQueueInfo()
            guard let first = q.cards.first else { return (q, [], nil) }
            let p = (try? study.studyPreview(card: first.id, nowMs: now)) ?? []
            let s = try? study.studyCardState(card: first.id, nowMs: now)
            return (q, p, s)
        }.value
        queue = loaded.0
        total = max(total, done + queue.cards.count)
        guard let first = queue.cards.first else {
            nextDueMs = queue.nextDueMs
            return await finish()
        }
        card = first
        previews = loaded.1
        state = loaded.2
        shownAt = Date()
        CardSpeech.shared.cardShown(first)
    }

    private func finish() async {
        card = nil
        finished = true
        let since = startMs
        let deck = request.deck
        if let study = library.study {
            summary = try? study.studySummary(deck: deck, sinceMs: since)
            streak = (try? study.studyOverview(nowMs: Date().studyMs))?.streak ?? 0
        }
    }

    func flip() {
        guard card != nil else { return }
        withInkAnimation(Tokens.Motion.disclosure) { flipped.toggle() }
    }

    func rate(_ rating: Int) async {
        guard let card, flipped || request.practice else {
            if card != nil { flip() }
            return
        }
        if request.practice {
            done += 1
            return await next()
        }
        let ms = Int(Date().timeIntervalSince(shownAt) * 1000)
        do {
            try library.study?.studyRate(card: card.id, rating: rating, ms: ms, nowMs: Date().studyMs)
            done += 1
        } catch {
            message = error.localizedDescription
        }
        await next()
    }

    func undo() async {
        guard !request.practice else { return }
        do {
            if try library.study?.studyUndo(nowMs: Date().studyMs) != nil {
                done = max(0, done - 1)
                finished = false
                summary = nil
            }
        } catch {
            message = error.localizedDescription
        }
        await next()
    }

    func suspend() async {
        guard let card, !request.practice else { return }
        try? library.study?.studySuspend(card: card.id, suspend: true, nowMs: Date().studyMs)
        await next()
    }

    func bury() async {
        guard let card, !request.practice else { return }
        try? library.study?.studyBury(card: card.id, nowMs: Date().studyMs)
        await next()
    }

    /// Draws a handwriting card's images again from its strokes (LRN-06).
    func updateFromSource() {
        guard let card else { return }
        do {
            try library.study?.updateInkCard(deckFile: card.path, block: card.block)
            CardImageCache.shared.clear()
            message = nil
            imageRevision += 1
        } catch {
            message = error.localizedDescription
        }
    }

    func studyMoreNew() async {
        extraNew += 10
        finished = false
        summary = nil
        await next()
    }
}

struct ReviewSessionView: View {
    let library: LibraryBackend
    let request: StudySessionRequest
    let onOpen: (String, Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var model: ReviewModel?
    @AppStorage("study.showScratch") private var showScratch = true
    @AppStorage("study.showIntervals") private var showIntervals = true

    init(library: LibraryBackend, request: StudySessionRequest, onOpen: @escaping (String, Int) -> Void) {
        self.library = library
        self.request = request
        self.onOpen = onOpen
    }

    var body: some View {
        VStack(spacing: 0) {
            if let model {
                if FocusMode.shared.isActive {
                    HStack { LeaveFocusButton(); Spacer() }.padding(Tokens.Spacing.s3)
                } else {
                    topBar(model)
                }
                ProgressView(value: Double(model.done), total: Double(max(model.total, 1)))
                    .tint(colors.accent)
                    .accessibilityLabel(Text(SL.tr("\(model.done) of \(model.total)")))
                if model.finished {
                    SessionSummaryView(model: model) { dismiss() }
                } else if let card = model.card {
                    session(model, card: card)
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .background(colors.surface)
        .task {
            if model == nil {
                let m = ReviewModel(library: library, request: request)
                model = m
                await m.start()
            }
        }
        .onDisappear { CardImageCache.shared.clear() }
        .statusBarHidden(FocusMode.shared.isActive)
        .studyTimerOverlay()
    }

    private func topBar(_ model: ReviewModel) -> some View {
        HStack(spacing: Tokens.Spacing.s4) {
            Button { dismiss() } label: { Image(systemName: "xmark") }
                .accessibilityLabel(Text(s: "Close"))
                .keyboardShortcut(.cancelAction)
            VStack(alignment: .leading, spacing: 0) {
                Text(s: "Study").font(.caption).foregroundStyle(colors.onSurfaceMuted)
                Text(request.title).font(.headline).foregroundStyle(colors.onSurface).lineLimit(1)
            }
            Spacer()
            Text(SL.tr("\(min(model.done + 1, max(model.total, 1))) of \(max(model.total, 1))"))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(colors.onSurfaceMuted)
            // Focus sits in the bar with its name, as in the prototype.
            Button { FocusMode.shared.isActive = true } label: { SLabel("Focus", systemImage: "scope") }
                .font(.subheadline.weight(.medium))
                .accessibilityIdentifier("study.focus")
            Button { Task { await model.undo() } } label: { Image(systemName: "arrow.uturn.backward") }
                .accessibilityLabel(Text(s: "Undo"))
                .keyboardShortcut("u", modifiers: [])
                .disabled(model.done == 0 || request.practice)
            Button {
                if let card = model.card { onOpen(card.path, card.line) }
            } label: { Image(systemName: "pencil") }
                .accessibilityLabel(Text(s: "Edit card"))
                .keyboardShortcut("e", modifiers: [])
                .disabled(model.card == nil)
            Menu {
                Button { Task { await model.bury() } } label: { SLabel("Bury until tomorrow", systemImage: "moon.zzz") }
                Button { Task { await model.suspend() } } label: { SLabel("Suspend", systemImage: "pause.circle") }
                if let card = model.card {
                    Button { onOpen(card.path, card.line) } label: { SLabel("Open source", systemImage: "arrow.up.right.square") }
                    if card.source != nil {
                        Button { model.updateFromSource() } label: { SLabel("Update from source", systemImage: "arrow.clockwise") }
                    }
                }
                Divider()
                Toggle(isOn: $showScratch) { Text(s: "Show scratch area") }
                Toggle(isOn: $showIntervals) { Text(s: "Show next interval on buttons") }
            } label: {
                Image(systemName: "ellipsis")
            }
            .accessibilityLabel(Text(s: "More"))
            .accessibilityIdentifier("study.more")
            .disabled(model.card == nil)
            // S suspends without opening the menu.
            Button { Task { await model.suspend() } } label: { EmptyView() }
                .keyboardShortcut("s", modifiers: [])
                .opacity(0)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
        .font(.body)
        .tint(colors.onSurface)
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.vertical, Tokens.Spacing.s3)
    }

    private func session(_ model: ReviewModel, card: FlashcardEntry) -> some View {
        ScrollView {
            VStack(spacing: Tokens.Spacing.s4) {
                FlashcardView(card: card, flipped: model.flipped, state: model.state, library: library) {
                    model.flip()
                }
                .id("\(card.id)-\(model.imageRevision)")
                .frame(maxWidth: 720)
                if showScratch && !model.flipped {
                    scratchArea(model)
                        .frame(maxWidth: 720)
                }
                buttons(model)
                    .frame(maxWidth: 720)
                shortcuts
            }
            .padding(Tokens.Spacing.s6)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .alert(Text(s: "Could not save the rating"), isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button(SL.tr("OK"), role: .cancel) {}
        } message: {
            Text(model.message ?? "")
        }
    }

    private func scratchArea(_ model: ReviewModel) -> some View {
        // Lined paper with its label and Clear on top of the lines and a
        // hint in the middle until something is written.
        ScratchPad(
            model: model.scratch, library: library, revision: model.scratch.revision,
            ink: UIColor(colors.onSurface), line: UIColor(colors.outline)
        )
        .frame(height: 190)
        .overlay {
            if model.scratch.isEmpty {
                Text(s: "Write your answer here with the pen or a finger first")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Tokens.Spacing.s4)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .top) {
            HStack {
                SLabel("Scratch area, not saved", systemImage: "pencil")
                    .allowsHitTesting(false)
                Spacer()
                Button { model.scratch.clear() } label: { SLabel("Clear", systemImage: "eraser") }
                    .disabled(model.scratch.isEmpty)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(colors.onSurfaceMuted)
            .padding(.horizontal, Tokens.Spacing.s4)
            .padding(.vertical, Tokens.Spacing.s2)
        }
        .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(colors.outline, lineWidth: 1.5))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    @ViewBuilder
    private func buttons(_ model: ReviewModel) -> some View {
        if !model.flipped && !request.practice {
            Button { model.flip() } label: {
                Text(s: "Show answer")
                    .font(.headline)
                    .foregroundStyle(colors.onAccent)
                    .padding(.horizontal, 44)
                    .frame(minHeight: 58)
                    .background(colors.accent, in: RoundedRectangle(cornerRadius: Tokens.Radius.l))
                    .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.l))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.space, modifiers: [])
            .accessibilityIdentifier("study.flip")
        } else {
            let ratings: [Int] = request.practice ? [1, 3] : model.previews.map(\.rating)
            HStack(spacing: Tokens.Spacing.s3) {
                ForEach(ratings, id: \.self) { rating in
                    RatingButton(
                        rating: rating, twoButtons: ratings.count == 2,
                        interval: showIntervals ? model.previews.first { $0.rating == rating }.map { SL.interval(ms: $0.intervalMs) } : nil
                    ) {
                        Task { await model.rate(rating) }
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(ratings.count == 2 ? (rating == 1 ? 1 : 2) : rating)")), modifiers: [])
                }
            }
            // Right to left: Again sits on the right, as the layout mirrors.
            Button { model.flip() } label: { EmptyView() }
                .keyboardShortcut(.space, modifiers: [])
                .opacity(0)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
    }

    private var shortcuts: some View {
        HStack(spacing: Tokens.Spacing.s4) {
            key("1 – 4", "rate")
            key("U", "undo")
            key("E", "edit")
            key("S", "suspend")
        }
        .font(.caption)
        .foregroundStyle(colors.onSurfaceMuted)
        .opacity(sizeClass == .compact ? 0 : 1)
        .accessibilityHidden(true)
    }

    private func key(_ k: String, _ what: LocalizedStringKey) -> some View {
        HStack(spacing: 4) {
            Text(k)
                .font(.caption.monospaced())
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(colors.outline))
            Text(s: what)
        }
    }
}

struct RatingButton: View {
    let rating: Int
    let twoButtons: Bool
    let interval: String?
    let action: () -> Void
    @Environment(\.inkColors) private var colors

    private var title: String {
        if twoButtons { return rating == 1 ? SL.tr("Wrong") : SL.tr("Right") }
        switch rating {
        case 1: return SL.tr("Again")
        case 2: return SL.tr("Hard")
        case 4: return SL.tr("Easy")
        default: return SL.tr("Good")
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Text(title).font(twoButtons ? .title3.weight(.semibold) : .callout.weight(.semibold))
                if let interval {
                    Text(interval).font(.caption).opacity(0.85)
                }
            }
            .frame(maxWidth: .infinity, minHeight: twoButtons ? 64 : 60)
            .foregroundStyle(StudyColors.rating(rating))
            .background(StudyColors.rating(rating).opacity(0.14), in: RoundedRectangle(cornerRadius: twoButtons ? 18 : Tokens.Radius.l))
            .overlay(RoundedRectangle(cornerRadius: twoButtons ? 18 : Tokens.Radius.l).stroke(StudyColors.rating(rating).opacity(0.45)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(interval.map { "\(title), \($0)" } ?? title))
        .accessibilityIdentifier("study.rate.\(rating)")
    }
}

/// The card itself: question, then the answer fading in below a rule once
/// turned (cards do not turn over, `motion.md`).
struct FlashcardView: View {
    let card: FlashcardEntry
    let flipped: Bool
    let state: CardStateEntry?
    let library: LibraryBackend
    let onTap: () -> Void
    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            HStack(spacing: Tokens.Spacing.s2) {
                Text(card.deck.replacingOccurrences(of: "/", with: " · ").uppercased())
                    .font(.caption.weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(colors.onSurfaceMuted)
                Text("· " + kind).font(.caption).foregroundStyle(colors.onSurfaceMuted)
                Spacer()
                Button { CardSpeech.shared.speak(card, back: flipped) } label: { Image(systemName: "speaker.wave.2") }
                    .buttonStyle(.plain)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityLabel(Text(s: "Read aloud"))
            }
            if card.isOcclusion {
                OcclusionCardView(card: card, revealed: flipped, library: library)
            } else {
                CardSideView(markdown: flipped && card.isCloze ? card.back : card.front, notePath: card.path, library: library, cloze: card.isCloze)
                    // Clear of the buttons in the corner, as in the prototype.
                    .padding(.trailing, CardSideView.direction(of: card.front) == .leftToRight ? 70 : 0)
                if flipped && !card.isCloze {
                    HStack(spacing: Tokens.Spacing.s2) {
                        Text(s: "ANSWER").font(.caption.weight(.semibold)).foregroundStyle(colors.accent)
                        Rectangle().fill(colors.outline).frame(height: 1)
                    }
                    CardSideView(markdown: card.back, notePath: card.path, library: library, prominent: false)
                        .transition(.inkFade)
                }
            }
            Spacer(minLength: 0)
            HStack {
                if let source = card.source {
                    Button { } label: {
                        SLabel("From handwriting", systemImage: "pencil")
                    }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHint(Text(source))
                }
                if let state, state.ratings > 0, let last = state.lastMs {
                    Text(SL.tr("Seen \(state.ratings) times · last \(Date(studyMs: last).formatted(.relative(presentation: .named).locale(AppSettings.shared.locale)))"))
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                Spacer()
                if !flipped {
                    Text(s: "Tap the card to turn it")
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
        }
        .padding(.horizontal, 26)
        .padding(.top, Tokens.Spacing.s4)
        .padding(.bottom, 22)
        .frame(maxWidth: .infinity, minHeight: 320, alignment: .topLeading)
        // The shadow belongs to the card, not to its text.
        .background(
            RoundedRectangle(cornerRadius: 22)
                .fill(colors.surfaceRaised)
                .shadow(color: .black.opacity(0.08), radius: 22, y: 18)
        )
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(colors.outline))
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text(s: "Turn the card"), onTap)
        .accessibilityIdentifier("study.card")
    }

    private var kind: String {
        switch card.form {
        case "cloze": SL.tr("Cloze")
        case "occlusion": SL.tr("Tape")
        case "inline-both", "multi-both": SL.tr("Both ways")
        default: card.front.contains("![[") ? SL.tr("Handwriting") : SL.tr("Basic")
        }
    }
}

/// An occlusion card: the image with its shapes covered, the asked one in
/// red; turned, the asked shapes come off.
struct OcclusionCardView: View {
    let card: FlashcardEntry
    let revealed: Bool
    let library: LibraryBackend
    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text(s: "What is under the red cover?")
                .font(.reading(.title3, weight: .semibold))
                .foregroundStyle(colors.onSurface)
            if let target = card.image.map({ ($0 as NSString).lastPathComponent }),
               let image = CardImageCache.shared.image(card.image ?? target, note: "", library: library) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .overlay {
                        GeometryReader { geo in
                            ForEach(card.masks) { mask in
                                let asked = mask.id == card.asked
                                if !(revealed && asked) && (card.mode != "hide-one-guess-one" || asked) {
                                    OcclusionMaskShape(mask: mask)
                                        .fill(asked ? Color.red.opacity(0.85) : Color.gray.opacity(0.85))
                                        .overlay(OcclusionMaskShape(mask: mask).stroke(.white.opacity(0.6), lineWidth: 1))
                                        .frame(width: geo.size.width, height: geo.size.height)
                                }
                            }
                        }
                    }
                    .background(colors.page, in: RoundedRectangle(cornerRadius: Tokens.Radius.s))
                    .frame(maxHeight: 360)
            }
            if revealed {
                Text(card.back.isEmpty ? SL.tr("No label") : card.back)
                    .font(.reading(.title3))
                    .foregroundStyle(colors.onSurface)
            }
        }
    }
}

/// A shape in coordinates relative to its frame.
struct OcclusionMaskShape: Shape {
    let mask: OcclusionShape

    func path(in rect: CGRect) -> Path {
        if mask.shape == "path" {
            var p = Path()
            let tokens = mask.d.replacingOccurrences(of: "M", with: " M ").replacingOccurrences(of: "L", with: " L ")
                .replacingOccurrences(of: "Z", with: " Z ").split(separator: " ")
            var i = 0
            var cmd = "M"
            while i < tokens.count {
                let t = String(tokens[i])
                if t == "M" || t == "L" { cmd = t; i += 1; continue }
                if t == "Z" { p.closeSubpath(); i += 1; continue }
                guard i + 1 < tokens.count, let x = Double(t), let y = Double(tokens[i + 1]) else { i += 1; continue }
                let pt = CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
                if cmd == "M" { p.move(to: pt); cmd = "L" } else { p.addLine(to: pt) }
                i += 2
            }
            return p
        }
        let r = CGRect(
            x: rect.minX + mask.rect.minX * rect.width, y: rect.minY + mask.rect.minY * rect.height,
            width: mask.rect.width * rect.width, height: mask.rect.height * rect.height
        )
        return Path(roundedRect: r, cornerRadius: 3)
    }
}

/// Reading cards aloud with the system voice (LRN-05 step 8).
@MainActor
final class CardSpeech {
    static let shared = CardSpeech()
    private let synth = AVSpeechSynthesizer()

    func speak(_ card: FlashcardEntry, back: Bool) {
        let text = (back ? card.back : card.front)
            .components(separatedBy: "\n").filter { CardPiece.embedTarget($0.trimmingCharacters(in: .whitespaces)) == nil }
            .joined(separator: " ")
            .replacingOccurrences(of: "[...]", with: "…").replacingOccurrences(of: "==", with: "")
        guard !text.isEmpty else { return }
        synth.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        let rtl = CardSideView.direction(of: text) == .rightToLeft
        utterance.voice = AVSpeechSynthesisVoice(language: rtl ? "ar-SA" : AVSpeechSynthesisVoice.currentLanguageCode())
        synth.speak(utterance)
    }

    func cardShown(_ card: FlashcardEntry) {
        guard UserDefaults.standard.bool(forKey: "study.readAloud") else { return }
        speak(card, back: false)
    }
}

/// After the last card (flow 6 "Stats" A2).
struct SessionSummaryView: View {
    let model: ReviewModel
    let onDone: () -> Void
    @Environment(\.inkColors) private var colors

    var body: some View {
        let s = model.summary ?? StudySummaryInfo()
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                if model.streak > 0, AppSettings.shared.showStreak {
                    HStack {
                        // The day's mark lands after the last card (design/motion.md, "Study streak").
                        StreakChip(days: model.streak).inkLands(Tokens.Motion.streak)
                        Text(s: "One more day on your streak").font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                    }
                }
                Text(SL.tr("\(model.request.title), done for today"))
                    .font(.reading(.title, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                if let next = model.nextDueMs {
                    Text(SL.tr("The next card comes back \(SL.when(ms: next))."))
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                HStack(spacing: Tokens.Spacing.s8) {
                    figure(SL.tr("Cards"), "\(s.cards)")
                    figure(SL.tr("Time"), SL.tr("\(max(1, Int((Double(s.ms) / 60_000).rounded()))) min"))
                    figure(SL.tr("Right"), "\(s.rightPercent) %")
                }
                RatingBar(counts: s.byRating)
                HStack(spacing: Tokens.Spacing.s3) {
                    Button { Task { await model.studyMoreNew() } } label: {
                        SLabel("Study 10 more new", systemImage: "plus").frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .disabled(model.request.practice)
                    Button(action: onDone) {
                        Text(s: "Done").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(colors.accent)
                    .accessibilityIdentifier("study.done")
                }
            }
            .padding(Tokens.Spacing.s8)
            .frame(maxWidth: 520)
            .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: Tokens.Radius.xl))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.xl).stroke(colors.outline))
            .padding(Tokens.Spacing.s8)
            .frame(maxWidth: .infinity)
        }
    }

    private func figure(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(colors.onSurfaceMuted)
            Text(value).font(.title.bold()).foregroundStyle(colors.onSurface)
        }
    }
}

struct RatingBar: View {
    let counts: [Int]
    @Environment(\.inkColors) private var colors

    var body: some View {
        let total = max(counts.reduce(0, +), 1)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(Array(counts.enumerated()), id: \.offset) { i, n in
                        if n > 0 {
                            Rectangle().fill(StudyColors.rating(i + 1))
                                .frame(width: max(4, geo.size.width * CGFloat(n) / CGFloat(total) - 2))
                        }
                    }
                }
            }
            .frame(height: 8)
            .clipShape(Capsule())
            HStack(spacing: Tokens.Spacing.s3) {
                ForEach(Array(["Again", "Hard", "Good", "Easy"].enumerated()), id: \.offset) { i, name in
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 2).fill(StudyColors.rating(i + 1)).frame(width: 8, height: 8)
                        Text(SL.tr(String.LocalizationValue(name)) + " \(counts.count > i ? counts[i] : 0)")
                    }
                }
            }
            .font(.caption)
            .foregroundStyle(colors.onSurfaceMuted)
        }
    }
}
