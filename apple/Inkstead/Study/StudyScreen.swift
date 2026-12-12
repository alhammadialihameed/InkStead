// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Study place of flow 6 (LRN-05): today's plan with the cards up next,
// the daily goal, the week and the last three months, and the decks as a
// shelf with their new, learning and due counts. Statistics are the second
// tab. A session runs full screen over it.

@MainActor
@Observable
final class StudyModel {
    let library: LibraryBackend
    private(set) var overview = StudyOverviewInfo()
    private(set) var upNext: [FlashcardEntry] = []
    private(set) var samples: [String: FlashcardEntry] = [:]
    /// The phase of each card up next: new, learning or review.
    private(set) var phases: [String: String] = [:]
    private(set) var stats = StudyStatsInfo()
    private(set) var loaded = false
    private(set) var canPractice = false
    var errorMessage: String?

    init(library: LibraryBackend) {
        self.library = library
    }

    func load() async {
        guard let study = library.study else { return }
        let now = Date().studyMs
        let result = await Task.detached { () -> (StudyOverviewInfo, StudyQueueInfo, StudyStatsInfo, [String: FlashcardEntry], [String: String], Bool)? in
            guard let overview = try? study.studyOverview(nowMs: now) else { return nil }
            let queue = (try? study.studyQueue(deck: "", extraNew: 0, nowMs: now)) ?? StudyQueueInfo()
            let stats = (try? study.studyStats(deck: "", days: 7, nowMs: now)) ?? StudyStatsInfo()
            // A card to show on each deck of the shelf.
            var samples: [String: FlashcardEntry] = [:]
            for deck in overview.decks where Self.isLeaf(deck, in: overview.decks) {
                let q = try? study.studyQueue(deck: deck.deck, extraNew: 0, nowMs: now)
                if let card = q?.cards.first ?? (try? study.studyPractice(deck: deck.deck, count: 1, nowMs: now))?.first {
                    samples[deck.deck] = card
                }
            }
            var phases: [String: String] = [:]
            for card in queue.cards.prefix(5) {
                phases[card.id] = (try? study.studyCardState(card: card.id, nowMs: now))?.phase
            }
            // The core can have due cards but no practice cards yet, for example in a new deck.
            let canPractice = (try? study.studyPractice(deck: "", count: 1, nowMs: now))?.isEmpty == false
            return (overview, queue, stats, samples, phases, canPractice)
        }.value
        if let (overview, queue, stats, samples, phases, canPractice) = result {
            self.canPractice = canPractice
            self.phases = phases
            self.overview = overview
            self.upNext = Array(queue.cards.prefix(5))
            self.stats = stats
            self.samples = samples
        }
        loaded = true
    }

    nonisolated static func isLeaf(_ deck: DeckEntry, in decks: [DeckEntry]) -> Bool {
        !decks.contains { $0.parent == deck.deck }
    }

    var shelf: [DeckEntry] {
        let parents = Set(overview.decks.compactMap(\.parent))
        return overview.decks.filter { !parents.contains($0.deck) }
    }

    /// About how long today's cards take, from the time per card so far.
    var minutes: Int {
        Self.minutes(waiting: overview.waiting, msPerCard: Double(stats.msPerCard))
    }

    nonisolated static func minutes(waiting: Int, msPerCard: Double) -> Int {
        let perCard = msPerCard > 0 ? msPerCard : 9_000
        return max(1, Int((Double(waiting) * perCard / 60_000).rounded()))
    }

    /// The New flashcard sheet's model (#185): the shelf decks' files first, each under its deck's name, then the
    /// deck files of `Flashcards/` (F8); on `initialDeck` when one was just made.
    func newCardModel(initialDeck: String? = nil, deckEntries: [LibraryEntry]? = nil) -> NewCardModel? {
        guard let study = library.study else { return nil }
        var files: [String] = []
        var names: [String: String] = [:]
        for deck in shelf {
            guard let path = samples[deck.deck]?.path, !path.isEmpty, names[path] == nil else { continue }
            files.append(path)
            names[path] = deck.name
        }
        let entries = deckEntries ?? (try? library.listFolder("Flashcards", sort: SortSpec())) ?? []
        files += entries.map(\.path).filter { $0.hasSuffix(".md") && !files.contains($0) }
        return NewCardModel(maker: .of(study), deckFiles: files, names: names, initialDeck: initialDeck)
    }

    /// Creates `Flashcards/<name>.md` with the deck tag and returns its path. It holds no card yet: New flashcard
    /// opens on it.
    nonisolated static func newDeck(named name: String, in library: LibraryBackend) throws -> String {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw StubError.invalid("name") }
        if (try? library.item("Flashcards")) == nil {
            _ = try library.createFolder(in: "", name: "Flashcards")
        }
        let entry = try library.createNote(in: "Flashcards", title: clean)
        let note = try library.openNote(entry.path)
        let tag = clean.components(separatedBy: .whitespaces).filter { !$0.isEmpty }.joined(separator: "-")
        try note.setText("#flashcards/\(tag)\n")
        try note.save()
        return entry.path
    }
}

/// What to study in a session.
struct StudySessionRequest: Identifiable, Hashable {
    var deck: String
    var title: String
    var practice = false
    /// Only the cards one call just made, rated as usual (tape's "Study them now").
    var only: MadeCardInfo?
    var id: String { deck + (practice ? "#practice" : "") + (only.map { "#only:" + $0.deckFile + "#" + $0.block } ?? "") }
}

struct StudyScreen: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var model: StudyModel?
    @State private var tab = Tab.decks
    @State private var session: StudySessionRequest?
    @State private var settingUpQuiz = false
    @State private var runningQuiz: RunningQuiz?
    /// LRN-16: cards from a whole note, as drafts first.
    @State private var cardsFromNote: CardsFromNoteModel?
    /// "Study now" after keeping: the session starts once the sheet has gone.
    @State private var studyAfterCards: StudySessionRequest?
    @State private var naming = false
    @State private var newName = ""
    @State private var statsModel: StudyStatsModel?
    /// The New flashcard sheet (#185), and the one on screen, kept when it is swiped away with a card on it (F11).
    @State private var newCard: NewCardModel?
    @State private var shownCard: NewCardModel?
    /// The timer panel (F1, F2).
    @State private var showsTimer = false
    /// The width of the decks tab's content.
    @State private var width: CGFloat = 0
    @State private var lumenCardsService: AIService?
    @State private var preparingCard = false

    enum Tab: Hashable { case decks, statistics }

    /// The Lumen Study place (`LumenFlags.study`, off by default): the title, today's card with the goal and the
    /// streak, the ways to make cards, the last three months and the next seven days, and the decks as a list. Same
    /// model, same actions.
    private var lumen: Bool { LumenFlags.shared.study }

    struct RunningQuiz: Identifiable {
        let id = UUID()
        let quiz: QuizInfo
        let countsAsReview: Bool
    }

    var body: some View {
        Group {
            if let model {
                VStack(spacing: 0) {
                    header(model)
                    switch tab {
                    case .decks: decks(model)
                    case .statistics:
                        if let statsModel { StudyStatsView(model: statsModel) }
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(colors.surface)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if lumen, let model { moreMenu(model) }
                // The timer sits in the title bar while it runs (F1); a tap opens its panel.
                StudyTimerBarItem { showsTimer = true }
                InkBarButton(Text(s: "New flashcard"), systemImage: "plus") { openNewCard() }
                    .disabled(model == nil)
                    .accessibilityIdentifier("study.newCard")
            }
        }
        .onAppear { StudyTimer.shared.shownInBar += 1 }
        .onDisappear { StudyTimer.shared.shownInBar = max(0, StudyTimer.shared.shownInBar - 1) }
        .sheet(item: $newCard, onDismiss: {
            // A swipe-away keeps what was typed until Done or Close (F11).
            shownCard?.keep()
            shownCard = nil
            Task { await model?.load() }
        }) { card in
            if let backend = store.backend {
                NewCardSheet(model: card, library: backend) { _ in
                    // From handwriting and Picture with covers are made on a page.
                    Task { @MainActor in makeCards() }
                }
                .inkThemed()
            }
        }
        .sheet(item: $cardsFromNote, onDismiss: {
            Task { await model?.load() }
            if let request = studyAfterCards {
                studyAfterCards = nil
                session = request
            }
        }) { cards in
            CardsFromNoteSheet(model: cards, onStudy: { file in
                // The deck the cards went into, by the file that holds it; all decks when it has no card shown yet.
                let deck = model?.samples.first { $0.value.path == file }?.key ?? ""
                studyAfterCards = StudySessionRequest(deck: deck, title: cards.deckName)
                cardsFromNote = nil
            }, onClose: { cardsFromNote = nil })
        }
        .sheet(isPresented: $showsTimer) {
            StudyTimerPanel(library: model?.library)
                .presentationDetents([.medium, .large])
                .inkThemed()
        }
        .task {
            if model == nil, let backend = store.backend {
                model = StudyModel(library: backend)
                statsModel = StudyStatsModel(library: backend)
            }
            await model?.load()
        }
        .onChange(of: store.revision) { _, _ in Task { await model?.load() } }
        .onChange(of: store.studyRevision) { _, _ in Task { await model?.load() } }
        .fullScreenCover(item: $session, onDismiss: { Task { await model?.load() } }) { request in
            if let backend = store.backend {
                ReviewSessionView(library: backend, request: request, onOpen: { path, line in
                    session = nil
                    store.open(path: path, line: line)
                }, onOpenPage: { path, page in
                    session = nil
                    store.open(path: path, pageID: page)
                })
                .inkThemed()
            }
        }
        .sheet(isPresented: $settingUpQuiz) {
            if let model {
                QuizSetupSheet(library: model.library, decks: model.overview.decks) { quiz, counts in
                    runningQuiz = RunningQuiz(quiz: quiz, countsAsReview: counts)
                }
                .inkThemed()
            }
        }
        .fullScreenCover(item: $runningQuiz, onDismiss: { Task { await model?.load() } }) { running in
            if let backend = store.backend {
                QuizRunView(library: backend, quiz: running.quiz, countsAsReview: running.countsAsReview)
                    .inkThemed()
            }
        }
        // The Dialog element with its Text field.
        .inkAlert(Text(s: "New deck"), isPresented: $naming,
                  message: Text(s: "A deck is a note tagged #flashcards. Write a card as Question::Answer."),
                  actions: [
                      InkAlertAction(Text(verbatim: SL.tr("Cancel")), role: .cancel),
                      InkAlertAction(Text(verbatim: SL.tr("Create")), isEnabled: !newName.trimmingCharacters(in: .whitespaces).isEmpty) { createDeck() },
                  ],
                  field: AnyView(InkTextField(Text(verbatim: SL.tr("Name")), text: $newName)))
    }

    /// The AI service while cards from a note can be made: AI on and its card switch on.
    private var cardsService: AIService? { Self.enabledCardsService(store.backend) }

    nonisolated private static func enabledCardsService(_ backend: LibraryBackend?) -> AIService? {
        guard let service = libraryAI(backend) else { return nil }
        let state = service.aiState
        return state.enabled && (state.features[.generateCards] ?? true) ? service : nil
    }

    /// "Make cards from a note" (LRN-16): the decks as New flashcard lists them.
    private func openCardsFromNote(_ service: AIService, _ model: StudyModel) {
        withDeckFiles(model) { entries in
            let cards = model.newCardModel(deckEntries: entries)
            let decks = (cards?.decks ?? []).map { (file: $0, name: cards?.name(of: $0) ?? $0) }
            cardsFromNote = CardsFromNoteModel(service: service, library: model.library, decks: decks)
        }
    }

    private func withDeckFiles(_ model: StudyModel, show: @escaping ([LibraryEntry]?) -> Void) {
        guard lumen else { show(nil); return }
        guard !preparingCard else { return }
        preparingCard = true
        let access = LumenAccess(store), library = model.library
        Task {
            defer { preparingCard = false }
            let entries = await Task.detached {
                (try? library.listFolder("Flashcards", sort: SortSpec())) ?? []
            }.value
            guard !access.locked, access == LumenAccess(store) else { return }
            show(entries)
        }
    }

    nonisolated private static func firstNotebook(in library: LibraryBackend) -> LibraryEntry? {
        (try? library.recent(limit: 50))?.first { $0.kind == .notebook }
            ?? (try? library.quickSwitch("", limit: 200))?.first { $0.kind == .notebook }
    }

    private func makeCards() {
        guard let library = model?.library else { return }
        guard lumen else {
            if let notebook = Self.firstNotebook(in: library) {
                CardLasso.pending = notebook.path
                store.open(path: notebook.path)
            } else {
                naming = true
            }
            return
        }
        let access = LumenAccess(store)
        guard !access.locked else { return }
        Task {
            let notebook = await Task.detached { Self.firstNotebook(in: library) }.value
            guard access == LumenAccess(store) else { return }
            if let notebook {
                CardLasso.pending = notebook.path
                store.open(notebook)
            } else {
                naming = true
            }
        }
    }

    /// + in the title bar, or a deck just made: the sheet that was swiped away, else a new one.
    private func openNewCard(deck: String? = nil) {
        guard let model else { return }
        withDeckFiles(model) { entries in
            let card = NewCardModel.reopen(initialDeck: deck) { model.newCardModel(initialDeck: deck, deckEntries: entries) }
            shownCard = card
            newCard = card
        }
    }

    private func createDeck() {
        guard let model else { return }
        guard lumen else {
            do {
                let path = try StudyModel.newDeck(named: newName, in: model.library)
                newName = ""
                Task { @MainActor in openNewCard(deck: path) }
            } catch {
                model.errorMessage = error.localizedDescription
            }
            return
        }
        let library = model.library, name = newName, access = LumenAccess(store)
        guard !access.locked else { return }
        Task {
            do {
                let path = try await Task.detached { try StudyModel.newDeck(named: name, in: library) }.value
                guard access == LumenAccess(store) else { return }
                newName = ""
                openNewCard(deck: path)
            } catch {
                if access == LumenAccess(store) { model.errorMessage = error.localizedDescription }
            }
        }
    }

    // MARK: Header

    private func header(_ model: StudyModel) -> some View {
        // The prototype's header is the two tabs alone on the decks, and the
        // deck and the range at its end on the statistics. New deck and Quiz,
        // which the plan no longer holds, are in More.
        let narrow = sizeClass == .compact || dynamicTypeSize.isAccessibilitySize
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            if lumen { lumenTitle(model) }
            if !lumen || tab == .statistics {
                HStack(spacing: Tokens.Spacing.s3) {
                    StudyTabs(tab: $tab)
                    Spacer()
                    if tab == .statistics, !narrow, let statsModel {
                        StudyStatsFilters(model: statsModel)
                            .transition(.inkFade)
                    }
                    if !lumen { moreMenu(model) }
                }
            }
            // On a phone the deck and the range go on their own line.
            if tab == .statistics, narrow, let statsModel {
                StudyStatsFilters(model: statsModel)
            }
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.top, Tokens.Spacing.s4)
        .padding(.bottom, Tokens.Spacing.s2)
    }

    private func moreMenu(_ model: StudyModel) -> some View {
        InkMenuButton {
            if lumen, tab == .decks {
                InkMenuItemButton { tab = .statistics } label: { SLabel("Statistics", systemImage: "chart.bar") }
            }
            InkMenuItemButton { naming = true } label: { SLabel("New deck", systemImage: "plus") }
                .accessibilityIdentifier("study.newDeck")
            InkMenuItemButton { settingUpQuiz = true } label: { SLabel("Quiz", systemImage: "questionmark.square") }
                .disabled(model.overview.decks.isEmpty)
                .accessibilityIdentifier("study.quiz")
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .frame(width: 40, height: 40)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(s: "More"))
        .accessibilityIdentifier("study.menu")
    }

    // MARK: Decks tab

    @ViewBuilder
    private func decks(_ model: StudyModel) -> some View {
        if lumen, model.loaded, model.overview.decks.isEmpty {
            ScrollView {
                VStack(spacing: 14) {
                    LumenShellIcon.study.sidebarImage.resizable().scaledToFit()
                        .frame(width: 44, height: 44)
                        .foregroundStyle(colors.accent)
                        .accessibilityHidden(true)
                    Text(s: "No flashcards yet").font(.title2.bold())
                    Text(s: "Write cards in any note tagged #flashcards, as Question::Answer, or lasso handwriting and choose Make flashcard.")
                        .foregroundStyle(colors.onSurfaceMuted)
                    InkButton(Text(s: "New deck")) { naming = true }
                }
                .multilineTextAlignment(.center)
                .padding(24)
                .frame(maxWidth: 560)
                .background { LumenGlow() }
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .lumenCard(radius: 28, padding: 0)
                .padding(16)
                .frame(maxWidth: .infinity)
            }
            .background(sizeClass == .compact ? colors.surfaceGrouped : colors.surface)
        } else if model.loaded && model.overview.decks.isEmpty {
            ContentUnavailableView {
                SLabel("No flashcards yet", systemImage: "rectangle.on.rectangle")
            } description: {
                Text(s: "Write cards in any note tagged #flashcards, as Question::Answer, or lasso handwriting and choose Make flashcard.")
            } actions: {
                InkButton(Text(s: "New deck")) { naming = true }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if lumen {
            ScrollView {
                lumenHome(model)
                    .padding(.horizontal, sizeClass == .compact ? Tokens.Spacing.s4 : Tokens.Spacing.s6)
                    .padding(.vertical, Tokens.Spacing.s4)
                    .frame(maxWidth: 1100)
                    .frame(maxWidth: .infinity)
                    .onGeometryChange(for: CGFloat.self) { min($0.size.width, 1100) - 2 * Tokens.Spacing.s6 } action: { width = $0 }
            }
            .background(sizeClass == .compact ? colors.surfaceGrouped : colors.surface)
            .task(id: LumenReadKey(store)) {
                let key = LumenReadKey(store)
                lumenCardsService = nil
                guard !key.access.locked, let backend = store.backend else { return }
                let service = await Task.detached { Self.enabledCardsService(backend) }.value
                guard !Task.isCancelled, key == LumenReadKey(store) else { return }
                lumenCardsService = service
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s8) {
                    // At the accessibility text sizes the side column goes under the plan.
                    if sizeClass == .compact || dynamicTypeSize.isAccessibilitySize {
                        today(model)
                        sideColumn(model)
                    } else {
                        // Beside the plan when there is room for both (landscape),
                        // under it otherwise (portrait beside the sidebar). The
                        // width decides, not the title's unwrapped length.
                        if width >= 740 {
                            HStack(alignment: .top, spacing: Tokens.Spacing.s6) {
                                today(model).frame(maxWidth: .infinity, alignment: .leading)
                                sideColumn(model).frame(width: 260)
                            }
                        } else {
                            VStack(alignment: .leading, spacing: Tokens.Spacing.s8) {
                                today(model)
                                sideColumn(model)
                            }
                        }
                    }
                    shelf(model)
                }
                .padding(Tokens.Spacing.s6)
                .frame(maxWidth: 1100)
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { min($0.size.width, 1100) - 2 * Tokens.Spacing.s6 } action: { width = $0 }
            }
        }
    }

    private func today(_ model: StudyModel) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            HStack(spacing: Tokens.Spacing.s3) {
                Text(Date().formatted(Date.FormatStyle(date: .complete, time: .omitted).locale(AppSettings.shared.locale)))
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                if model.overview.streak > 0, AppSettings.shared.showStreak {
                    StreakChip(days: model.overview.streak)
                }
            }
            Group {
                if model.overview.waiting > 0 {
                    Text(SL.tr("\(model.overview.waiting) cards are waiting, about \(model.minutes) minutes."))
                } else {
                    Text(s: "All done for today.")
                }
            }
            .font(.reading(.largeTitle, weight: .semibold))
            .foregroundStyle(colors.onSurface)
            .fixedSize(horizontal: false, vertical: true)
            if model.overview.waiting == 0, let next = model.overview.nextDueMs {
                Text(SL.tr("The next card comes back \(SL.when(ms: next))."))
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Tokens.Spacing.s3) { actions(model) }
                VStack(alignment: .leading, spacing: Tokens.Spacing.s3) { actions(model) }
            }
            if !model.upNext.isEmpty {
                upNext(model)
            }
        }
    }

    @ViewBuilder
    private func actions(_ model: StudyModel) -> some View {
        InkButton(variant: .primary) {
            session = StudySessionRequest(deck: "", title: SL.tr("All decks"))
        } label: {
            SLabel("Start studying", systemImage: "play")
        }
        .disabled(model.overview.waiting == 0)
        .accessibilityIdentifier("study.start")
        InkButton(variant: .secondary) {
            showsTimer = true
        } label: {
            SLabel("Study timer", systemImage: "timer")
        }
        .accessibilityIdentifier("study.timer")
        // "Make cards": from a whole note as drafts first (LRN-16, f6-m12) while AI's card switch is on, or with the
        // lasso on the last notebook's page (a new deck when there is no notebook to lasso in).
        if let service = cardsService {
            InkMenuButton {
                InkMenuItemButton { openCardsFromNote(service, model) } label: {
                    Label { Text(s: "Make cards from a note"); Text(s: "Drafts you go through first") } icon: { Image(systemName: "sparkles.rectangle.stack") }
                }
                .accessibilityIdentifier("study.cardsFromNote")
                InkMenuItemButton { makeCards() } label: {
                    Label { Text(s: "From handwriting") } icon: { Image(systemName: "lasso") }
                }
                .accessibilityIdentifier("study.cardsLasso")
            } label: {
                SLabel("Make cards", systemImage: "rectangle.stack.badge.plus")
            }
            .accessibilityIdentifier("study.makeCards")
        } else {
            InkButton(variant: .secondary) { makeCards() } label: {
                SLabel("Make cards", systemImage: "lasso")
            }
            .accessibilityIdentifier("study.makeCards")
        }
        if model.overview.waiting == 0 && !model.overview.decks.isEmpty {
            InkButton(variant: .secondary) {
                session = StudySessionRequest(deck: "", title: SL.tr("Practice"), practice: true)
            } label: {
                SLabel("Practice more", systemImage: "arrow.clockwise")
            }
        }
    }

    private func upNext(_ model: StudyModel) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Text(s: "UP NEXT")
                .font(.caption.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .padding(.top, Tokens.Spacing.s4)
            ForEach(model.upNext) { card in
                HStack(spacing: Tokens.Spacing.s3) {
                    Circle().fill(color(of: card, model)).frame(width: 7, height: 7)
                    Text(firstLine(card.front))
                        .font(.reading(.body))
                        .lineLimit(1)
                        .foregroundStyle(colors.onSurface)
                        .layoutPriority(1)
                    Spacer(minLength: 0)
                    Text(card.deck.components(separatedBy: "/").last ?? card.deck)
                        .font(.caption)
                        .lineLimit(1)
                        .foregroundStyle(colors.onSurfaceMuted)
                    Text(s: phaseKey(of: card, model))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(color(of: card, model))
                        .frame(minWidth: 56, alignment: .trailing)
                }
                .padding(.horizontal, Tokens.Spacing.s4)
                .padding(.vertical, 10)
                .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: Tokens.Radius.m))
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m).stroke(colors.outline))
            }
        }
    }

    private func phaseKey(of card: FlashcardEntry, _ model: StudyModel) -> LocalizedStringKey {
        switch model.phases[card.id] {
        case "new": "New"
        case "learning", "relearning": "Learning"
        default: "Due"
        }
    }

    private func color(of card: FlashcardEntry, _ model: StudyModel) -> Color {
        switch model.phases[card.id] {
        case "new": StudyColors.of(colors).new
        case "learning", "relearning": StudyColors.of(colors).learning
        default: StudyColors.of(colors).due
        }
    }

    private func firstLine(_ markdown: String) -> String {
        for piece in CardPiece.parse(markdown) {
            if case .text(let t) = piece {
                return t.components(separatedBy: "\n").first?.replacingOccurrences(of: "[...]", with: "…") ?? t
            }
        }
        return SL.tr("Handwriting")
    }

    private func sideColumn(_ model: StudyModel) -> some View {
        VStack(spacing: Tokens.Spacing.s4) {
            // The goal and the week share one card, as in the prototype.
            VStack(alignment: .leading, spacing: 0) {
                if model.overview.dailyGoal > 0 {
                    GoalCard(done: model.overview.studiedToday, goal: model.overview.dailyGoal)
                    Rectangle().fill(colors.outline).frame(height: 1).padding(.vertical, 14)
                }
                WeekCard(days: Array(model.stats.rightPerDay.indices.map { model.stats.rightPerDay[$0] + model.stats.againPerDay[$0] }), best: model.overview.bestStreak)
            }
            .studyCard()
            HeatmapCard(counts: Array(model.stats.heatmap.suffix(91)), title: SL.tr("Last 3 months"), columns: 13)
        }
    }

    // MARK: Lumen

    /// "Study" over "3 decks · 402 cards" (board `title`).
    private func lumenTitle(_ model: StudyModel) -> some View {
        let top = model.overview.decks.filter { $0.depth == 0 }
        let cards = top.reduce(0) { $0 + $1.total }
        return VStack(alignment: .leading, spacing: 2) {
            if sizeClass == .compact {
                Text(verbatim: LumenTodayNoteHero.longDate(DayString.today))
                    .textCase(.uppercase).font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            Text(s: "Study")
                .font(.largeTitle.bold())
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            if sizeClass != .compact {
                Text(verbatim: LumenStudyStrings.tr("\(top.count) decks · \(cards) cards"))
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func lumenHome(_ model: StudyModel) -> some View {
        let wide = sizeClass != .compact && !dynamicTypeSize.isAccessibilitySize && width >= 740
        let top = model.overview.decks.filter { $0.depth == 0 }
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            LumenStudyHero(
                wide: wide, deck: top.count == 1 ? top.first?.name : nil,
                waiting: model.overview.waiting, minutes: model.minutes,
                new: top.reduce(0) { $0 + $1.new }, learning: top.reduce(0) { $0 + $1.learning }, due: top.reduce(0) { $0 + $1.due },
                nextLine: model.overview.nextDueMs.map { SL.tr("The next card comes back \(SL.when(ms: $0)).") },
                goalDone: model.overview.studiedToday, goal: model.overview.dailyGoal,
                streak: model.overview.streak, bestStreak: model.overview.bestStreak, showsStreak: AppSettings.shared.showStreak
            ) {
                InkButton(variant: .primary) {
                    session = StudySessionRequest(deck: "", title: SL.tr("All decks"))
                } label: {
                    SLabel("Start studying", systemImage: "play.fill")
                }
                .disabled(model.overview.waiting == 0)
                .accessibilityIdentifier("study.start")
                if top.contains(where: { $0.total > 0 }) {
                    InkTapArea {
                        session = StudySessionRequest(deck: "", title: SL.tr("Practice"), practice: true)
                    } label: {
                        Text(s: "Practice")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(colors.onSurface)
                            .padding(.horizontal, 18)
                            .frame(minHeight: Tokens.Size.hitTarget)
                            .background(colors.surfaceSunken, in: Capsule())
                            .opacity(model.canPractice ? 1 : 0.55)
                    }
                    .disabled(!model.canPractice)
                    .accessibilityIdentifier("study.practice")
                }
            }
            let shortcuts = Group {
                if let service = lumenCardsService {
                    LumenStudyTool(systemImage: "sparkles", hue: .purple, title: Text(s: "Make cards from a note"),
                                   detail: Text(s: "Drafts you go through first"), id: "study.cardsFromNote") {
                        openCardsFromNote(service, model)
                    }
                }
                LumenStudyTool(systemImage: "lasso", hue: .orange, title: Text(s: "From handwriting"),
                               detail: Text(verbatim: LumenStudyStrings.tr("Lasso a question and its answer")), id: "study.makeCards") {
                    makeCards()
                }
                if !model.overview.decks.isEmpty {
                    LumenStudyTool(systemImage: "questionmark.square", hue: .blue, title: Text(s: "Quiz"),
                                   detail: Text(verbatim: LumenStudyStrings.tr("Choice, true or false, typed, match")), id: "study.quiz") {
                        settingUpQuiz = true
                    }
                }
                LumenStudyTool(systemImage: "timer", hue: .green, title: Text(s: "Study timer"),
                               detail: Text(verbatim: LumenStudyStrings.tr("Focus, then a break")), id: "study.timer") {
                    showsTimer = true
                }
            }
            let statistics =
                InkTapArea { withInkAnimation(Tokens.Motion.crossfade) { tab = .statistics } } label: {
                    HStack(spacing: Tokens.Spacing.s1) {
                        Text(s: "Statistics")
                        Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).accessibilityHidden(true)
                    }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.accent)
                        .frame(minHeight: Tokens.Size.hitTarget)
                }
                .accessibilityIdentifier("study.statistics")
            let counts = Array(model.stats.heatmap.suffix(91))
            if wide {
                HStack(alignment: .top, spacing: 12) { shortcuts }
                    .fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .top, spacing: 16) {
                    HStack(spacing: 20) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(s: "Last 3 months").font(.headline)
                            Text(verbatim: LumenStudyStrings.tr("\(counts.filter { $0 > 0 }.count) study days"))
                                .font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                                .accessibilityIdentifier("study.heatmap.days")
                            statistics
                        }
                        Heatmap(counts: counts, rows: 7, edged: true)
                            .frame(maxWidth: .infinity).frame(height: 126)
                    }
                    .lumenCard(radius: 22, padding: 16)
                    LumenStudyForecast(counts: model.stats.forecast).frame(width: width * 0.37)
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s: "Last 3 months").font(.subheadline.weight(.semibold))
                            Text(verbatim: LumenStudyStrings.tr("\(counts.filter { $0 > 0 }.count) study days"))
                                .font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                                .accessibilityIdentifier("study.heatmap.days")
                        }
                        Spacer(minLength: 4)
                        statistics
                    }
                    Heatmap(counts: counts, rows: 7, edged: true)
                        .modifier(HeatmapSize(lumen: true, columns: 13))
                }
                .lumenCard(radius: 22, padding: 16)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) { shortcuts }
                LumenStudyForecast(counts: model.stats.forecast)
            }
            lumenDecks(model)
        }
    }

    /// The decks as a list in one card (board `decks`), New deck at its end.
    private func lumenDecks(_ model: StudyModel) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack {
                Text(s: "Decks")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                InkTapArea { naming = true } label: {
                    Text(s: "New deck")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.accent)
                        .frame(minHeight: Tokens.Size.hitTarget)
                }
                .accessibilityIdentifier("study.newDeck")
            }
            LazyVStack(spacing: 0) {
                ForEach(Array(model.shelf.enumerated()), id: \.element.id) { index, deck in
                    if index > 0 { Rectangle().fill(colors.outline).frame(height: 1).padding(.leading, 52) }
                    InkTapArea {
                        session = StudySessionRequest(deck: deck.deck, title: deck.deck.replacingOccurrences(of: "/", with: " / "))
                    } label: {
                        LumenDeckRow(deck: deck, index: index)
                    }
                    .accessibilityIdentifier("study.deck.\(deck.deck)")
                }
            }
            .padding(.horizontal, Tokens.Spacing.s4)
            .padding(.vertical, Tokens.Spacing.s1)
            .lumenCard(radius: 22, padding: 0)
        }
    }

    // MARK: Shelf

    private func shelf(_ model: StudyModel) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack {
                Text(s: "Decks")
                    .textCase(.uppercase)
                    .font(.caption.weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                CountLegend()
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 26)], spacing: 22) {
                ForEach(model.shelf) { deck in
                    InkTapArea {
                        session = StudySessionRequest(deck: deck.deck, title: deck.deck.replacingOccurrences(of: "/", with: " / "))
                    } label: {
                        DeckTile(deck: deck, parent: deck.parent, sample: model.samples[deck.deck], library: model.library)
                    }
                    .accessibilityIdentifier("study.deck.\(deck.deck)")
                }
            }
        }
    }
}

// MARK: - Pieces

struct StreakChip: View {
    let days: Int
    @Environment(\.inkColors) private var colors

    var body: some View {
        Label {
            Text(SL.tr("\(days) days"))
        } icon: {
            Image(systemName: "flame")
        }
        .font(.footnote.weight(.semibold))
        .padding(.horizontal, Tokens.Spacing.s3)
        .padding(.vertical, Tokens.Spacing.s1 + 2)
        .background(colors.warningContainer, in: Capsule())
        .foregroundStyle(colors.onSurface)
        .accessibilityLabel(Text(SL.tr("Streak of \(days) days")))
    }
}

struct CountLegend: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            dot(StudyColors.of(colors).new, "New")
            dot(StudyColors.of(colors).learning, "Learning")
            dot(StudyColors.of(colors).due, "Due")
        }
        .font(.caption)
        .foregroundStyle(colors.onSurfaceMuted)
    }

    private func dot(_ color: Color, _ key: LocalizedStringKey) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(s: key)
        }
    }
}

struct DeckCounts: View {
    let deck: DeckEntry
    @Environment(\.inkColors) private var colors

    var body: some View {
        if deck.waiting == 0 {
            Label { Text(s: "All done today") } icon: { Image(systemName: "checkmark") }
                .font(.caption.weight(.medium))
                .foregroundStyle(StudyColors.of(colors).due)
        } else {
            HStack(spacing: 10) {
                count(deck.new, StudyColors.of(colors).new)
                count(deck.learning, StudyColors.of(colors).learning)
                count(deck.due, StudyColors.of(colors).due)
            }
            .font(.footnote.monospacedDigit().weight(.semibold))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(SL.tr("\(deck.new) new, \(deck.learning) learning, \(deck.due) due")))
        }
    }

    private func count(_ n: Int, _ color: Color) -> some View {
        Text(n == 0 ? "–" : "\(n)").foregroundStyle(n == 0 ? colors.onSurfaceMuted : color).inkRollingCount(n)
            .frame(minWidth: 20, alignment: .trailing)
    }
}

struct DeckTile: View {
    let deck: DeckEntry
    let parent: String?
    let sample: FlashcardEntry?
    let library: LibraryBackend
    @Environment(\.inkColors) private var colors
    /// The card stack's height grows with the text, so the sample card's three lines fit at the larger sizes
    /// (UI-21); 110 at the default size, at most twice that.
    @ScaledMetric(relativeTo: .footnote) private var scaledStack: CGFloat = 110
    private var stackHeight: CGFloat { min(scaledStack, 220) }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            ZStack(alignment: .topTrailing) {
                // A small stack of three cards, 128 high, as in the prototype.
                RoundedRectangle(cornerRadius: Tokens.Radius.l)
                    .fill(colors.surfaceRaised)
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l).stroke(colors.outline))
                    .frame(height: stackHeight)
                    .padding(.horizontal, 18)
                    .frame(maxHeight: .infinity, alignment: .top)
                RoundedRectangle(cornerRadius: Tokens.Radius.l)
                    .fill(colors.surfaceRaised)
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l).stroke(colors.outline))
                    .frame(height: stackHeight)
                    .padding(.horizontal, 9)
                    .padding(.top, 7)
                    .frame(maxHeight: .infinity, alignment: .top)
                RoundedRectangle(cornerRadius: Tokens.Radius.l)
                    .fill(colors.surfaceRaised)
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l).stroke(colors.outlineStrong))
                    .shadow(color: .black.opacity(0.07), radius: 11, y: 8)
                    .overlay {
                        Group {
                            if let sample {
                                CardSideView(
                                    markdown: sample.front, notePath: sample.path, library: library,
                                    prominent: false, cloze: sample.isCloze, tile: true
                                )
                                .lineLimit(3)
                                .multilineTextAlignment(.center)
                            } else {
                                Image(systemName: "rectangle.on.rectangle").font(.title).foregroundStyle(colors.onSurfaceMuted)
                            }
                        }
                        .padding(.horizontal, Tokens.Spacing.s4)
                        .padding(.vertical, Tokens.Spacing.s3)
                        .allowsHitTesting(false)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.l))
                    .padding(.top, 14)
                if deck.due > 0 {
                    Text("\(deck.due)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .frame(minWidth: 12)
                        .padding(.horizontal, 7)
                        // At least 22 high: the count grows with the text (UI-21).
                        .frame(minHeight: 22)
                        .background(StudyColors.of(colors).due, in: Capsule())
                        .foregroundStyle(.white)
                        .padding(.top, 26)
                        .padding(.trailing, 10)
                }
            }
            .frame(height: stackHeight + 18)
            .padding(.bottom, 2)
            Text(deck.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .lineLimit(1)
            HStack {
                Text(parent.map { "\($0.components(separatedBy: "/").last ?? $0) · " } ?? "")
                    + Text(SL.tr("\(deck.total) cards"))
                Spacer()
                DeckCounts(deck: deck)
            }
            .font(.footnote)
            .foregroundStyle(colors.onSurfaceMuted)
        }
        .contentShape(Rectangle())
    }
}

struct GoalCard: View {
    let done: Int
    let goal: Int
    @Environment(\.inkColors) private var colors

    var body: some View {
        let share = goal > 0 ? min(1, Double(done) / Double(goal)) : 0
        HStack(spacing: Tokens.Spacing.s4) {
            ZStack {
                Circle().stroke(colors.surfaceSunken, lineWidth: 7)
                Circle().trim(from: 0, to: share).stroke(colors.accent, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int(share * 100)) %").font(.subheadline.weight(.semibold))
            }
            .frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(s: "Daily goal").font(.subheadline.weight(.semibold))
                Text(SL.tr("\(done) of \(goal) cards done")).font(.footnote).foregroundStyle(colors.onSurfaceMuted)
            }
            Spacer()
        }
    }
}

struct WeekCard: View {
    /// Ratings on each of the last 7 days, today last.
    let days: [Int]
    let best: Int
    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack {
                Text(s: "This week").font(.subheadline.weight(.semibold))
                Spacer()
                Text(SL.tr("Best: \(best) days")).font(.caption).foregroundStyle(colors.onSurfaceMuted)
            }
            WeekDots(days: days)
        }
    }
}

/// The last seven days as circles, today last: ticked when studied, today
/// in the highlighter's yellow once studied.
struct WeekDots: View {
    /// Ratings on each of the last 7 days, today last.
    let days: [Int]
    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(days.suffix(7).enumerated()), id: \.offset) { index, count in
                let shown = min(days.count, 7)
                let date = Calendar.current.date(byAdding: .day, value: index - shown + 1, to: Date()) ?? Date()
                let today = index == shown - 1
                VStack(spacing: 6) {
                    ZStack {
                        // Today, once studied, is marked like the streak: in the highlight yellow.
                        Circle().fill(count > 0 ? (today ? Tokens.Ink.hlYellow : colors.accent) : Color.clear)
                        if count == 0 {
                            Circle().strokeBorder(colors.accent, style: StrokeStyle(lineWidth: today ? 2 : 1.2, dash: [3, 2]))
                        } else {
                            Image(systemName: "checkmark").font(.caption2.bold())
                                .foregroundStyle(today ? Tokens.Ink.inkBlack : colors.onAccent)
                        }
                    }
                    .frame(width: 30, height: 30)
                    Text(date.formatted(Date.FormatStyle().weekday(.narrow).locale(AppSettings.shared.locale)))
                        .font(today ? .caption.weight(.semibold) : .caption)
                        .foregroundStyle(today ? colors.onSurface : colors.onSurfaceMuted)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(SL.tr("Studied on \(days.suffix(7).filter { $0 > 0 }.count) of the last 7 days")))
    }
}

struct HeatmapCard: View {
    /// Ratings per day, oldest first, today last.
    let counts: [Int]
    let title: String
    let columns: Int
    /// Lumen (review 3): how many days were studied beside the title, and the empty days drawn with an edge, so a
    /// new heatmap reads as days to fill rather than an empty box.
    var lumen = false
    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack {
                if lumen {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.subheadline.weight(.semibold))
                        Text(verbatim: LumenStudyStrings.tr("\(counts.filter { $0 > 0 }.count) study days"))
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .accessibilityIdentifier("study.heatmap.days")
                    }
                } else {
                    Text(title).font(.subheadline.weight(.semibold))
                }
                Spacer()
                HeatLegend(edged: lumen)
            }
            // Lumen: the days grow with the card, so the heatmap fills its width (on an iPhone it used the left part).
            Heatmap(counts: counts, rows: 7, edged: lumen)
                .modifier(HeatmapSize(lumen: lumen, columns: columns))
        }
        .studyCard()
    }
}

/// The heatmap's size: 14 pt a row as before, or in Lumen the card's width with square days.
private struct HeatmapSize: ViewModifier {
    let lumen: Bool
    let columns: Int

    func body(content: Content) -> some View {
        if lumen {
            // Days of 20 with gaps of 3: the width over the height of the grid, so the days fill the width.
            content.aspectRatio(CGFloat(columns * 20 + (columns - 1) * 3) / CGFloat(7 * 20 + 6 * 3), contentMode: .fit)
        } else {
            content.frame(height: CGFloat(7) * 14)
        }
    }
}

struct HeatLegend: View {
    var edged = false
    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: 3) {
            Text(s: "Less")
            ForEach(0..<5) { level in
                RoundedRectangle(cornerRadius: 2).fill(Heatmap.color(level: level, colors: colors)).frame(width: 9, height: 9)
                    .overlay {
                        if edged && level == 0 {
                            RoundedRectangle(cornerRadius: 2).strokeBorder(colors.outline, lineWidth: 1)
                        }
                    }
            }
            Text(s: "More")
        }
        .fixedSize()
        .font(.caption2)
        .foregroundStyle(colors.onSurfaceMuted)
    }
}

/// Days as squares in columns of a week, today at the bottom right.
struct Heatmap: View {
    let counts: [Int]
    let rows: Int
    /// The days without study get an edge (Lumen), so they show on the raised card.
    var edged = false
    @Environment(\.inkColors) private var colors

    static func color(level: Int, colors: Tokens.Color) -> Color {
        switch level {
        case 0: colors.surfaceSunken
        case 1: colors.surfaceSunken.mix(with: colors.accent, by: 0.25)
        case 2: colors.surfaceSunken.mix(with: colors.accent, by: 0.45)
        case 3: colors.surfaceSunken.mix(with: colors.accent, by: 0.7)
        default: colors.accent
        }
    }

    var body: some View {
        Canvas { ctx, size in
            let cols = Int((Double(counts.count) / Double(rows)).rounded(.up))
            guard cols > 0 else { return }
            let gap: CGFloat = 3
            let side = min((size.width - gap * CGFloat(cols - 1)) / CGFloat(cols), (size.height - gap * CGFloat(rows - 1)) / CGFloat(rows))
            let top = counts.max() ?? 0
            for (i, n) in counts.enumerated() {
                let col = i / rows
                let row = i % rows
                let level = n == 0 || top == 0 ? 0 : min(4, 1 + Int(Double(n) / Double(top) * 3.99))
                let r = CGRect(x: CGFloat(col) * (side + gap), y: CGFloat(row) * (side + gap), width: side, height: side)
                ctx.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(Self.color(level: level, colors: colors)))
                if edged && level == 0 {
                    ctx.stroke(Path(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 2), with: .color(colors.outline), lineWidth: 1)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(SL.tr("Studied on \(counts.filter { $0 > 0 }.count) of \(counts.count) days")))
    }
}

/// Decks and Statistics as the prototype draws them: two tabs on a sunken
/// track, the open one raised.
struct StudyTabs: View {
    @Binding var tab: StudyScreen.Tab
    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: 2) {
            item(.decks, "Decks", id: "study.tab.decks")
            item(.statistics, "Statistics", id: "study.tab.statistics")
        }
        .padding(3)
        .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 12))
        // A container, so the tabs keep their own ids.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("study.tabs")
    }

    private func item(_ value: StudyScreen.Tab, _ key: LocalizedStringKey, id: String) -> some View {
        let selected = tab == value
        return InkTapArea {
            withInkAnimation(Tokens.Motion.select) { tab = value }
        } label: {
            Text(s: key)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(selected ? colors.accent : colors.onSurfaceMuted)
                .padding(.horizontal, Tokens.Spacing.s4)
                .frame(minHeight: 34)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 9)
                            .fill(colors.surfaceRaised)
                            .shadow(color: .black.opacity(0.08), radius: 1.5, y: 1)
                    }
                }
                .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier(id)
    }
}

extension View {
    /// A raised card of the study screens.
    func studyCard() -> some View {
        modifier(StudyCardStyle())
    }
}

private struct StudyCardStyle: ViewModifier {
    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        content
            .padding(Tokens.Spacing.s4)
            .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: Tokens.Radius.l))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l).stroke(colors.outline))
    }
}

struct LumenDeckRetention: View {
    let deck: String
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    var body: some View {
        LumenLibraryRead(load: { backend in
            guard let study = backend.study else { throw LumenReadError.unavailable }
            return try study.studyStats(deck: deck, days: 7, nowMs: Date().studyMs)
        }, showsLoading: false) { stats in
            Text(verbatim: Self.label(stats))
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .id(store.studyRevision)
        .id(deck)
    }

    static func label(_ stats: StudyStatsInfo) -> String {
        guard stats.reviewsPeriod > 0 else { return LumenStudyStrings.tr("No reviews in the last 7 days") }
        let rate = stats.retentionPeriod.map {
            (Double($0) / 100).formatted(.percent.precision(.fractionLength(0)).locale(AppSettings.shared.locale))
        } ?? "–"
        return LumenStudyStrings.tr("7 days · Retention \(rate) · Reviews \(stats.reviewsPeriod)")
    }
}
