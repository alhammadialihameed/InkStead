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
    /// New cards learned and cards missed in this session (Stats A2).
    private(set) var tally = SessionTally()
    /// Ratings on each of the last 7 days, for the week on the summary.
    private(set) var week: [Int] = []
    /// Going over the missed cards again, without rating them.
    private(set) var reviewingMissed = false
    /// The card on screen carries the star (flow 6, Review A1).
    private(set) var starred = false

    init(library: LibraryBackend, request: StudySessionRequest) {
        self.library = library
        self.request = request
        if request.only != nil { extraNew = OnlyMade.extraNew }
    }

    var buttons: Int { previews.count == 2 ? 2 : 4 }

    /// A run that rates nothing: practice, or the missed cards again.
    var isPractice: Bool { request.practice || reviewingMissed }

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
        if isPractice {
            guard !practice.isEmpty else { return await finish() }
            let shown = practice.removeFirst()
            card = shown
            previews = []
            state = try? study.studyCardState(card: shown.id, nowMs: Date().studyMs)
            starred = state?.starred ?? false
            shownAt = Date()
            return
        }
        let deck = request.deck
        let extra = extraNew
        let only = request.only
        // A card mark's Review now (flow 6): a card not due yet comes once, at the start.
        let ahead = request.reviewAhead && done == 0
        let now = Date().studyMs
        let loaded = await Task.detached { () -> (StudyQueueInfo, [RatingPreviewInfo], CardStateEntry?) in
            var q = (try? study.studyQueue(deck: deck, extraNew: extra, nowMs: now)) ?? StudyQueueInfo()
            // Tape A3: only the cards the tape just made.
            if let only { q.cards = OnlyMade.filter(q.cards, only) }
            if let only, ahead, q.cards.isEmpty {
                q.cards = OnlyMade.filter((try? study.studyPractice(deck: "", count: 100_000, nowMs: now)) ?? [], only)
            }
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
        starred = loaded.2?.starred ?? false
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
            let now = Date().studyMs
            streak = (try? study.studyOverview(nowMs: now))?.streak ?? 0
            if let stats = try? study.studyStats(deck: "", days: 7, nowMs: now) {
                week = stats.rightPerDay.indices.map { stats.rightPerDay[$0] + (stats.againPerDay.indices.contains($0) ? stats.againPerDay[$0] : 0) }
            }
        }
    }

    func flip() {
        guard card != nil else { return }
        withInkAnimation(Tokens.Motion.disclosure) { flipped.toggle() }
    }

    func rate(_ rating: Int) async {
        // Practice turns the card first too, then Wrong or Right (F4).
        guard let card, flipped else {
            if card != nil { flip() }
            return
        }
        if isPractice {
            done += 1
            return await next()
        }
        let ms = Int(Date().timeIntervalSince(shownAt) * 1000)
        do {
            try library.study?.studyRate(card: card.id, rating: rating, ms: ms, nowMs: Date().studyMs)
            tally.record(card, phase: state?.phase, rating: rating)
            done += 1
        } catch {
            message = error.localizedDescription
        }
        await next()
    }

    func undo() async {
        guard !isPractice else { return }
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
        guard let card, !isPractice else { return }
        try? library.study?.studySuspend(card: card.id, suspend: true, nowMs: Date().studyMs)
        await next()
    }

    /// The star on the card, or off again. It goes into the review history
    /// and syncs; when the card comes back is not changed.
    func toggleStar() {
        guard let card, let study = library.study else { return }
        let on = !starred
        do {
            try study.studyStar(card: card.id, starred: on, nowMs: Date().studyMs)
            starred = on
            state?.starred = on
            UISelectionFeedbackGenerator().selectionChanged()
            AccessibilityNotification.Announcement(CG.tr(on ? "Card starred" : "Star taken off")).post()
        } catch {
            message = error.localizedDescription
        }
    }

    func bury() async {
        guard let card, !isPractice else { return }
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

    /// "Review the N cards you missed": the cards rated Again, once more,
    /// as practice (they are already scheduled again).
    func reviewMissed() async {
        guard !tally.missed.isEmpty else { return }
        practice = tally.missed
        reviewingMissed = true
        finished = false
        summary = nil
        done = 0
        total = practice.count
        await next()
    }

    func studyMoreNew() async {
        reviewingMissed = false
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
    /// Opens a notebook at a page: the source of a handwriting card.
    let onOpenPage: (String, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var model: ReviewModel?
    @AppStorage("study.showScratch") private var showScratch = true
    @AppStorage("study.showIntervals") private var showIntervals = true
    /// The card's page beside it (Review A3).
    @State private var showsSource = false

    init(
        library: LibraryBackend, request: StudySessionRequest, onOpen: @escaping (String, Int) -> Void,
        onOpenPage: @escaping (String, String) -> Void = { _, _ in }
    ) {
        self.library = library
        self.request = request
        self.onOpen = onOpen
        self.onOpenPage = onOpenPage
    }

    var body: some View {
        VStack(spacing: 0) {
            if let model {
                if FocusMode.shared.isActive {
                    focusBanner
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
            InkIconButton(Text(s: "Close"), systemImage: "xmark") { dismiss() }
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("study.close")
            VStack(alignment: .leading, spacing: 0) {
                Text(s: "Study").font(.caption).foregroundStyle(colors.onSurfaceMuted).lineLimit(1)
                Text(request.title).font(.headline).foregroundStyle(colors.onSurface).lineLimit(1)
            }
            .layoutPriority(1)
            .accessibilityElement(children: .combine)
            .accessibilityShowsLargeContentViewer { Text(request.title) }
            Spacer(minLength: 0)
            Text(SL.tr("\(min(model.done + 1, max(model.total, 1))) of \(max(model.total, 1))"))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(colors.onSurfaceMuted)
            // Source: the card's page beside it when it was made from
            // handwriting, its note otherwise.
            if sizeClass != .compact {
                Group {
                    if iconsOnly {
                        InkIconButton(Text(s: "Source"), systemImage: "arrow.up.right.square") { source(model) }
                    } else {
                        InkButton(variant: .quiet) { source(model) } label: { SLabel("Source", systemImage: "arrow.up.right.square") }
                    }
                }
                .disabled(model.card == nil)
                .accessibilityAddTraits(showsSource ? .isSelected : [])
                .accessibilityIdentifier("study.sourceButton")
            }
            // Focus sits in the bar with its name, as in the prototype; as an icon at the largest sizes, where the name
            // pushed the title out of the bar (Phase 5). Not on the iPhone, where the system's Focus does this (F3).
            if sizeClass != .compact {
                Group {
                    if iconsOnly {
                        InkIconButton(Text(s: "Focus"), systemImage: "scope") { FocusMode.shared.isActive = true }
                    } else {
                        InkButton(variant: .quiet) { FocusMode.shared.isActive = true } label: { SLabel("Focus", systemImage: "scope") }
                    }
                }
                .accessibilityIdentifier("study.focus")
            }
            // On the iPhone Undo is the first row of More (F5).
            if sizeClass != .compact {
                InkIconButton(Text(s: "Undo"), systemImage: "arrow.uturn.backward") { Task { await model.undo() } }
                    .keyboardShortcut("u", modifiers: [])
                    .disabled(model.done == 0 || model.isPractice)
                    .accessibilityIdentifier("study.undo")
            }
            InkIconButton(Text(s: "Edit card"), systemImage: "pencil") {
                if let card = model.card { onOpen(card.path, card.line) }
            }
                .keyboardShortcut("e", modifiers: [])
                .disabled(model.card == nil)
            InkMenuButton {
                if sizeClass == .compact {
                    InkMenuItemButton { Task { await model.undo() } } label: { SLabel("Undo", systemImage: "arrow.uturn.backward") }
                        .disabled(model.done == 0 || model.isPractice)
                        .accessibilityIdentifier("study.undo")
                    Divider()
                }
                InkMenuItemButton { Task { await model.bury() } } label: { SLabel("Bury until tomorrow", systemImage: "moon.zzz") }
                InkMenuItemButton { Task { await model.suspend() } } label: { SLabel("Suspend", systemImage: "pause.circle") }
                if let card = model.card {
                    InkMenuItemButton { onOpen(card.path, card.line) } label: { SLabel("Open source", systemImage: "arrow.up.right.square") }
                    if card.source != nil {
                        InkMenuItemButton { model.updateFromSource() } label: { SLabel("Update from source", systemImage: "arrow.clockwise") }
                    }
                }
                Divider()
                InkToggle(isOn: $showScratch, kind: .menuItem) { Text(s: "Show scratch area") }
                InkToggle(isOn: $showIntervals, kind: .menuItem) { Text(s: "Show next interval on buttons") }
            } label: {
                // A whole hit target, not the dots' own 7 pt height (batch 11, iPhone: 25 x 7.7 pt).
                Image(systemName: "ellipsis")
                    .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(s: "More"))
            .accessibilityIdentifier("study.more")
            .disabled(model.card == nil)
            // S suspends without opening the menu.
            InkTapArea { Task { await model.suspend() } } label: { EmptyView() }
                .keyboardShortcut("s", modifiers: [])
                .opacity(0)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
        .font(.body)
        .tint(colors.onSurface)
        // A bar: it stops growing at the largest standard size, with the Large Content Viewer (UI-21 item 3).
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, iconsOnly ? Tokens.Spacing.s3 : Tokens.Spacing.s6)
        .padding(.vertical, Tokens.Spacing.s3)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("study.topBar")
    }

    /// Source and Focus without their names: on a phone and at the accessibility sizes.
    private var iconsOnly: Bool { sizeClass == .compact || typeSize.isAccessibilitySize }

    /// Focus mode's one line (F3): what waits, and Leave focus at its end.
    private var focusBanner: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Label { Text(s: "Focus · Other tabs and notifications wait until you leave focus.") } icon: { Image(systemName: "scope") }
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .lineLimit(2)
            Spacer(minLength: Tokens.Spacing.s2)
            LeaveFocusButton()
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("study.focusBanner")
    }

    private func source(_ model: ReviewModel) {
        guard let card = model.card else { return }
        if CardSourceLink(card.source) != nil {
            withInkAnimation(Tokens.Motion.panel) { showsSource.toggle() }
        } else {
            onOpen(card.path, card.line)
        }
    }

    @ViewBuilder
    private func session(_ model: ReviewModel, card: FlashcardEntry) -> some View {
        if showsSource, sizeClass != .compact, let link = CardSourceLink(card.source) {
            HStack(spacing: 0) {
                cardColumn(model, card: card)
                    .frame(maxWidth: .infinity)
                Rectangle().fill(colors.outline).frame(width: 1)
                SourcePageView(
                    card: card, link: link, library: library,
                    onOpen: { onOpenPage(link.notebookPath, link.pageID) },
                    onClose: { withInkAnimation(Tokens.Motion.panel) { showsSource = false } }
                )
                .containerRelativeFrame(.horizontal) { w, _ in w * 0.45 }
                .transition(.inkSlide(.trailing, Tokens.Motion.panel))
            }
        } else {
            cardColumn(model, card: card)
        }
    }

    private func cardColumn(_ model: ReviewModel, card: FlashcardEntry) -> some View {
        ScrollView {
            VStack(spacing: Tokens.Spacing.s4) {
                FlashcardView(card: card, flipped: model.flipped, state: model.state, library: library,
                              starred: model.starred, onStar: { model.toggleStar() }) {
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
        .inkAlert(Text(s: "Could not save the rating"), isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } }),
                  message: Text(model.message ?? ""), actions: [InkAlertAction(Text(verbatim: SL.tr("OK")), role: .cancel)])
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
                InkButton(variant: .quiet) { model.scratch.clear() } label: { SLabel("Clear", systemImage: "eraser") }
                    .disabled(model.scratch.isEmpty)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(colors.onSurfaceMuted)
            .padding(.horizontal, Tokens.Spacing.s4)
            .padding(.vertical, Tokens.Spacing.s2)
        }
        .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(colors.outlineStrong, lineWidth: 1.5))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    @ViewBuilder
    private func buttons(_ model: ReviewModel) -> some View {
        // Practice too: Show answer first, then Wrong and Right with no intervals (F4).
        if !model.flipped {
            InkButton(variant: .primary) { model.flip() } label: {
                Text(s: "Show answer").padding(.horizontal, Tokens.Spacing.s6)
            }
            .keyboardShortcut(.space, modifiers: [])
            .accessibilityIdentifier("study.flip")
        } else {
            let ratings: [Int] = model.isPractice ? [1, 3] : model.previews.map(\.rating)
            // Four in a row, or two rows of two at the accessibility sizes, where a row of four cut the words off.
            let rows: [[Int]] = typeSize.isAccessibilitySize && ratings.count > 2
                ? [Array(ratings.prefix(2)), Array(ratings.dropFirst(2))] : [ratings]
            VStack(spacing: Tokens.Spacing.s3) {
                ForEach(rows, id: \.self) { row in
                    HStack(spacing: Tokens.Spacing.s3) {
                        ForEach(row, id: \.self) { rating in
                            RatingButton(
                                rating: rating, twoButtons: ratings.count == 2,
                                interval: showIntervals && !model.isPractice ? model.previews.first { $0.rating == rating }.map { SL.interval(ms: $0.intervalMs) } : nil
                            ) {
                                Task { await model.rate(rating) }
                            }
                            .keyboardShortcut(KeyEquivalent(Character("\(ratings.count == 2 ? (rating == 1 ? 1 : 2) : rating)")), modifiers: [])
                        }
                    }
                }
            }
            // Right to left: Again sits on the right, as the layout mirrors.
            InkTapArea { model.flip() } label: { EmptyView() }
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

    /// The Review buttons element: Good is the main one; the interval under the word when it is shown.
    var body: some View {
        InkReviewButton(Text(verbatim: title), interval: Text(verbatim: interval ?? ""),
                        spoken: Text(verbatim: interval.map { "\(title), \($0)" } ?? title), isMain: rating == 3, action: action)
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
    /// The star in the card's corner (flow 6, Review A1).
    var starred = false
    var onStar: (() -> Void)?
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
                InkIconButton(Text(s: "Read aloud"), systemImage: "speaker.wave.2") { CardSpeech.shared.speak(card, back: flipped) }
                if let onStar {
                    InkTapArea(action: onStar) {
                        Image(systemName: starred ? "star.fill" : "star")
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .foregroundStyle(starred ? colors.warning : colors.onSurfaceMuted)
                    .frame(minWidth: 32, minHeight: 32)
                    .contentShape(Rectangle())
                    .accessibilityLabel(Text(verbatim: CG.tr("Star")))
                    .accessibilityValue(Text(verbatim: starred ? CG.tr("Starred") : ""))
                    .accessibilityAddTraits(starred ? .isSelected : [])
                    .accessibilityIdentifier("study.star")
                }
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
                    InkTapArea { } label: {
                        SLabel("From handwriting", systemImage: "pencil")
                    }
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHint(Text(source))
                    .accessibilityIdentifier("study.fromHandwriting")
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
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(colors.outlineStrong))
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
                .accessibilityIdentifier("study.occlusionQuestion")
            if let target = card.image.map({ ($0 as NSString).lastPathComponent }),
               let image = CardImageCache.shared.image(card.image ?? target, note: "", library: library) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .overlay {
                        GeometryReader { geo in
                            ForEach(card.masks) { mask in
                                let asked = mask.id == card.asked
                                if revealed && asked {
                                    // The asked part, uncovered and named (Tape A3).
                                    OcclusionMaskShape(mask: mask)
                                        .stroke(colors.accent, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                                        .frame(width: geo.size.width, height: geo.size.height)
                                } else if card.mode != "hide-one-guess-one" || asked {
                                    OcclusionMaskShape(mask: mask)
                                        .fill(asked ? Color(hex: 0xC94A4A).opacity(0.9) : Color(hex: 0xB9C2C2)) // ink-content: the masks over the picture, the asked one in red
                                        .overlay(OcclusionMaskShape(mask: mask).stroke(.white.opacity(0.6), lineWidth: 1))
                                        .frame(width: geo.size.width, height: geo.size.height)
                                    if !asked, mask.shape == "rect" {
                                        Text("\(number(of: mask))")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(Color(hex: 0x1F2A2B)) // ink-content: the number on a mask over the picture
                                            .position(x: mask.rect.midX * geo.size.width, y: mask.rect.midY * geo.size.height)
                                    }
                                }
                            }
                        }
                        .environment(\.layoutDirection, .leftToRight)
                    }
                    .background(colors.page, in: RoundedRectangle(cornerRadius: Tokens.Radius.s))
                    .frame(maxHeight: 360)
                    .frame(maxWidth: .infinity)
            }
            HStack(spacing: Tokens.Spacing.s2) {
                if revealed {
                    Label(card.back.isEmpty ? SL.tr("No label") : card.back, systemImage: "checkmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onAccentContainer)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(colors.accentContainer, in: RoundedRectangle(cornerRadius: 8))
                }
                Text(shapeLine)
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
    }

    /// The shapes in reading order, numbered from 1.
    private func number(of mask: OcclusionShape) -> Int {
        (card.masks.firstIndex { $0.id == mask.id } ?? 0) + 1
    }

    /// "Shape 4 of 6 · the other covers stay on".
    private var shapeLine: String {
        let n = card.masks.firstIndex { $0.id == card.asked }.map { $0 + 1 } ?? card.asked
        let line = SL.tr("Shape \(n) of \(card.masks.count)")
        return card.mode == "hide-one-guess-one" ? line : line + " · " + SL.tr("the other covers stay on")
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

/// After the last card (flow 6 "Stats" A2): a card over the session with
/// the streak, the counts, the ratings, the week and what to do next.
struct SessionSummaryView: View {
    let model: ReviewModel
    let onDone: () -> Void
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let s = model.summary ?? StudySummaryInfo()
        ZStack {
            colors.scrim.ignoresSafeArea().accessibilityHidden(true)
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    if model.streak > 0, AppSettings.shared.showStreak {
                        HStack {
                            // The day's mark lands after the last card (design/motion.md, "Study streak").
                            StreakChip(days: model.streak).inkLands(Tokens.Motion.streak)
                            Text(s: "One more day on your streak").font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                        }
                    }
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                        Text(SL.tr("\(title), done for today"))
                            .font(.reading(.title, weight: .semibold))
                            .foregroundStyle(colors.onSurface)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        if let next = model.nextDueMs {
                            Text(SL.tr("The next card comes back \(SL.when(ms: next))."))
                                .font(.subheadline)
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                    }
                    figures(s)
                    RatingBar(counts: s.byRating)
                    if !model.week.isEmpty {
                        WeekDots(days: model.week)
                            .padding(.vertical, Tokens.Spacing.s3)
                            .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 14))
                    }
                    HStack(spacing: Tokens.Spacing.s3) {
                        InkButton(variant: .secondary) { Task { await model.studyMoreNew() } } label: {
                            SLabel("Study 10 more new", systemImage: "plus").frame(maxWidth: .infinity)
                        }
                        .disabled(model.request.practice)
                        InkButton(variant: .primary, action: onDone) {
                            Text(s: "Done").frame(maxWidth: .infinity)
                        }
                        .accessibilityIdentifier("study.done")
                    }
                    if !model.tally.missed.isEmpty && !model.isPractice {
                        InkButton(variant: .quiet) { Task { await model.reviewMissed() } } label: {
                            Text(SL.tr("Review the \(model.tally.missed.count) cards you missed")).frame(maxWidth: .infinity)
                        }
                        .accessibilityIdentifier("study.reviewMissed")
                    }
                }
                .padding(26)
                .frame(maxWidth: 420)
                .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(colors.outline))
                .shadow(color: .black.opacity(0.14), radius: 30, y: 18)
                .padding(Tokens.Spacing.s8)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .defaultScrollAnchor(.center)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("study.summary")
    }

    /// The deck's own name ("Oscillations"), or the session's title.
    private var title: String {
        model.request.deck.isEmpty ? model.request.title : (model.request.deck.components(separatedBy: "/").last ?? model.request.title)
    }

    @ViewBuilder
    private func figures(_ s: StudySummaryInfo) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s3)) : AnyLayout(HStackLayout(alignment: .top, spacing: Tokens.Spacing.s6))
        layout {
            figure(SL.tr("Cards"), "\(s.cards)")
            figure(SL.tr("Time"), SL.tr("\(max(1, Int((Double(s.ms) / 60_000).rounded()))) min"))
            figure(SL.tr("Right"), "\(s.rightPercent) %")
            if !model.request.practice {
                figure(SL.tr("New learned"), "+\(model.tally.newLearned)")
            }
        }
    }

    private func figure(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(colors.onSurfaceMuted)
            Text(value).font(.title2.bold()).foregroundStyle(colors.onSurface)
        }
        .accessibilityElement(children: .combine)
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
                            Rectangle().fill(StudyColors.of(colors).rating(i + 1))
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
                        RoundedRectangle(cornerRadius: 2).fill(StudyColors.of(colors).rating(i + 1)).frame(width: 8, height: 8)
                        Text(SL.tr(String.LocalizationValue(name)) + " \(counts.count > i ? counts[i] : 0)")
                    }
                }
            }
            .font(.caption)
            .foregroundStyle(colors.onSurfaceMuted)
        }
    }
}

/// What a session did beyond the core's summary: the new cards learned and
/// the cards missed, each counted once (flow 6 "Stats" A2).
struct SessionTally: Equatable {
    private(set) var learned: Set<String> = []
    private(set) var missed: [FlashcardEntry] = []

    var newLearned: Int { learned.count }

    /// A rating saved for `card`, which was in `phase` when shown.
    mutating func record(_ card: FlashcardEntry, phase: String?, rating: Int) {
        if phase == "new" { learned.insert(card.id) }
        if rating == 1, !missed.contains(where: { $0.id == card.id }) { missed.append(card) }
    }
}
