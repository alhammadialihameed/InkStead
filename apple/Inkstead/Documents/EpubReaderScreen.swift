// SPDX-License-Identifier: GPL-3.0-or-later

import Observation
import SwiftUI
import UIKit

/// The open EPUB: position, typography, highlights and search (DOC-08, DOC-09).
@MainActor
@Observable
final class EpubReaderModel: EpubNavigatorEvents {
    let library: LibraryBackend
    let backend: DocumentBackend
    let fileURL: URL
    let path: String
    let initialPosition: EpubPosition?

    private(set) var title: String
    private(set) var toc: [DocOutlineItem] = []
    private(set) var positionCount = 0
    private(set) var isRightToLeft = false
    private(set) var position: EpubPosition?
    private(set) var page: Int?
    private(set) var chapter: String?
    private(set) var highlights: [DocHighlight] = []
    private(set) var failure: String?
    var activeHighlight: DocHighlight?
    var searchQuery = ""
    private(set) var searchHits: [DocSearchHit] = []
    var toast: String?
    var errorMessage: String?

    /// DOC-08: 50 % to 300 % in 10 % steps; per book, with a default for all books.
    var fontScale: Double { didSet { remember(); applyTypography() } }
    /// The reader's pick in the "Aa" panel; `auto` until they pick one.
    /// Only a pick is stored, so changing the text size never fixes the theme.
    var theme: EpubTheme { didSet { rememberTheme(); applyTypography() } }
    var scroll: Bool { didSet { remember(); applyTypography() } }
    /// The app's appearance, which `auto` follows; kept current by the view.
    var appDark: Bool { didSet { if appDark != oldValue { applyTypography() } } }
    var darkPages: Bool { didSet { if darkPages != oldValue { applyTypography() } } }

    /// The theme the page is drawn in (never `auto`).
    var pageTheme: EpubTheme { theme.resolved(appDark: appDark, darkPages: darkPages) }

    @ObservationIgnored weak var navigator: EpubNavigating?
    @ObservationIgnored private var lastPositionWrite = Date.distantPast
    @ObservationIgnored private var lastSave = Date()
    @ObservationIgnored private var searchTask: Task<Void, Never>?

    init(library: LibraryBackend, backend: DocumentBackend, fileURL: URL, appDark: Bool, darkPages: Bool, defaults: UserDefaults = .standard) {
        self.library = library
        self.backend = backend
        self.fileURL = fileURL
        path = backend.path
        title = backend.title().isEmpty ? LibraryPath.stem(backend.path) : backend.title()
        initialPosition = backend.epubPosition()
        let book = Self.settingsKey(backend.path)
        let scale = defaults.object(forKey: book + ".font") as? Double ?? defaults.object(forKey: "epub.font") as? Double ?? 1
        fontScale = min(max(scale, 0.5), 3)
        // DOC-08: the theme follows the app's until the reader picks one.
        theme = Self.storedTheme(book: book, defaults: defaults)
        self.appDark = appDark
        self.darkPages = darkPages
        scroll = defaults.object(forKey: book + ".scroll") as? Bool ?? defaults.bool(forKey: "epub.scroll")
        highlights = (try? backend.highlights()) ?? []
    }

    static func settingsKey(_ path: String) -> String { "epub.book.\(path)" }

    /// The reader's own pick for this book, else their default pick, else `auto`.
    ///
    /// Older builds stored `.theme` whenever the text size or scrolling
    /// changed, so a stored value there was no pick: it is dropped and the
    /// book follows the app again. Picks are kept under `.themeChoice`.
    static func storedTheme(book: String, defaults: UserDefaults = .standard) -> EpubTheme {
        for prefix in [book, "epub"] {
            defaults.removeObject(forKey: prefix + ".theme")
        }
        let stored = defaults.string(forKey: book + ".themeChoice") ?? defaults.string(forKey: "epub.themeChoice")
        return stored.flatMap(EpubTheme.init(rawValue:)) ?? .auto
    }

    private func remember() {
        let defaults = UserDefaults.standard
        let book = Self.settingsKey(path)
        for prefix in [book, "epub"] {
            defaults.set(fontScale, forKey: prefix + ".font")
            defaults.set(scroll, forKey: prefix + ".scroll")
        }
    }

    private func rememberTheme() {
        let defaults = UserDefaults.standard
        for prefix in [Self.settingsKey(path), "epub"] {
            if theme == .auto {
                defaults.removeObject(forKey: prefix + ".themeChoice")
            } else {
                defaults.set(theme.rawValue, forKey: prefix + ".themeChoice")
            }
        }
    }

    private func applyTypography() {
        navigator?.apply(fontScale: fontScale, theme: pageTheme, scroll: scroll)
    }

    // MARK: EpubNavigatorEvents

    func publicationOpened(title: String, toc: [DocOutlineItem], positionCount: Int, rightToLeft: Bool) {
        if !title.isEmpty { self.title = title }
        self.toc = toc.isEmpty ? ((try? backend.epubTOC()) ?? []) : toc
        self.positionCount = positionCount
        isRightToLeft = rightToLeft
        navigator?.show(highlights)
    }

    func publicationFailed(_ message: String) {
        failure = message
    }

    func locationChanged(_ position: EpubPosition, page: Int?, chapter: String?) {
        self.position = position
        self.page = page
        if let chapter { self.chapter = chapter }
        // The live position goes to the core often; the `.md` is written on
        // close and at most every 5 minutes (Q-DOC-8), which `save()` decides.
        if Date().timeIntervalSince(lastPositionWrite) > 3 {
            lastPositionWrite = Date()
            try? backend.setEpubPosition(position)
        }
        if Date().timeIntervalSince(lastSave) > 300 { saveNow() }
    }

    func highlightRequested(quote: String, cfi: String, color: String?, withNote: Bool) {
        do {
            let made = try backend.addHighlight(
                page: nil, rects: [], cfi: cfi, quote: quote, color: color ?? HighlightPalette.defaultHex, note: ""
            )
            reloadHighlights()
            if withNote { activeHighlight = made }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func highlightTapped(id: String) {
        activeHighlight = highlights.first { $0.id == id }
    }

    // MARK: Highlights

    func update(_ highlight: DocHighlight, color: String? = nil, note: String? = nil) {
        do {
            try backend.updateHighlight(id: highlight.id, color: color, note: note, fallback: highlight)
            reloadHighlights()
            if activeHighlight?.id == highlight.id { activeHighlight = highlights.first { $0.id == highlight.id } }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func delete(_ highlight: DocHighlight) {
        do {
            try backend.deleteHighlight(id: highlight.id)
            if activeHighlight?.id == highlight.id { activeHighlight = nil }
            reloadHighlights()
            toast = L10n.tr("Highlight removed")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func reloadHighlights() {
        highlights = (try? backend.highlights()) ?? highlights
        navigator?.show(highlights)
    }

    // MARK: Search (DOC-08)

    func search() {
        searchTask?.cancel()
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            searchHits = []
            return
        }
        let backend = backend
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let hits = await Task.detached(priority: .userInitiated) { (try? backend.search(query, limit: 300)) ?? [] }.value
            guard !Task.isCancelled else { return }
            self?.searchHits = hits
        }
    }

    /// The chapter title for an href, from the table of contents.
    func chapterTitle(for href: String?) -> String? {
        guard let href else { return nil }
        let bare = href.split(separator: "#").first.map(String.init) ?? href
        return toc.first { ($0.href?.split(separator: "#").first.map(String.init) ?? "") == bare }?.title
    }

    // MARK: Saving

    func saveNow() {
        lastSave = Date()
        // Off the main thread: the core may be busy syncing, and a tap
        // right after closing must not wait for it (item 14c).
        let position = position
        let backend = backend
        Task.detached(priority: .utility) {
            if let position { try? backend.setEpubPosition(position) }
            try? backend.save()
        }
    }

    /// Like `saveNow`, and puts the reading position in `Book.epub.md`; when the reader closes.
    func closeNow() {
        lastSave = Date()
        let position = position
        let backend = backend
        Task.detached(priority: .utility) {
            if let position { try? backend.setEpubPosition(position) }
            try? backend.close()
        }
    }

    func pullRemoteChanges() {
        reloadHighlights()
    }
}

/// Opens an EPUB from the library.
struct EpubReaderScreen: View {
    let path: String
    let library: LibraryBackend
    var origin: String?
    let onClose: () -> Void

    @State private var model: EpubReaderModel?
    @State private var failure: String?
    @Environment(\.inkColors) private var colors
    @Environment(\.colorScheme) private var scheme

    private var backTitle: Text { origin.map { Text(verbatim: $0) } ?? Text("Back") }

    var body: some View {
        Group {
            if let model {
                EpubReaderView(model: model, backTitle: backTitle, onClose: close)
            } else if let failure {
                ContentUnavailableView {
                    Label("This book can't be opened", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(verbatim: failure)
                } actions: {
                    Button(action: onClose) { backTitle }
                }
                .background(colors.surface)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(colors.surface)
            }
        }
        .task {
            guard model == nil, failure == nil else { return }
            let library = library
            let path = path
            let result: Result<(DocumentBackend, URL), Error> = await Task.detached(priority: .userInitiated) {
                do {
                    guard let documents = library.documents else { throw DocumentError.unsupported }
                    let backend = try documents.openDocument(path)
                    guard let url = library.fileURL(for: path) else { throw StubError.notFound(path) }
                    return .success((backend, url))
                } catch {
                    return .failure(error)
                }
            }.value
            switch result {
            case .success(let (backend, url)):
                let settings = AppSettings.shared
                model = EpubReaderModel(
                    library: library, backend: backend, fileURL: url,
                    appDark: (settings.theme.colorScheme ?? scheme) == .dark, darkPages: settings.darkPages
                )
            case .failure(let error):
                failure = error.localizedDescription
            }
        }
    }

    private func close() {
        model?.closeNow()
        onClose()
    }
}

/// The EPUB reader (flow 4): title bar, the book, progress at the bottom.
struct EpubReaderView: View {
    @Bindable var model: EpubReaderModel
    let backTitle: Text
    let onClose: () -> Void

    @State private var showsContents = false
    @State private var showsTypography = false
    @State private var contentsTab: EpubSidebarTab = .contents
    @Environment(\.inkColors) private var colors
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    /// Absent in previews.
    @Environment(LibraryStore.self) private var store: LibraryStore?

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ZStack(alignment: .bottom) {
                if let failure = model.failure {
                    ContentUnavailableView {
                        Label("This book can't be opened", systemImage: "book.closed")
                    } description: {
                        Text(verbatim: failure)
                    }
                } else {
                    EpubNavigatorRepresentable(model: model)
                        .ignoresSafeArea(edges: .bottom)
                        .accessibilityIdentifier("epub.book")
                }
                if let toast = model.toast {
                    ToastBar(toast: LibraryToast(message: toast)) { model.toast = nil }
                        .padding(.bottom, 56)
                }
            }
            progressBar
        }
        .background(colors.surface)
        .sheet(isPresented: $showsContents) {
            EpubSidebar(model: model, tab: $contentsTab) { showsContents = false }
                .inkThemed()
        }
        .sheet(isPresented: $showsTypography) {
            EpubTypographyPanel(model: model)
                .inkThemed()
        }
        .sheet(item: $model.activeHighlight) { highlight in
            EpubHighlightSheet(model: model, highlight: highlight)
                .inkThemed()
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: model.errorMessage ?? "")
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.saveNow() }
        }
        .onDisappear { model.saveNow() }
        // `auto` follows the app's theme and the dark-pages setting live.
        .onChange(of: appDark, initial: true) { _, dark in model.appDark = dark }
        .onChange(of: AppSettings.shared.darkPages, initial: true) { _, on in model.darkPages = on }
        .onChange(of: store?.remoteDocument) { _, change in
            guard let change, change.concerns(model.path) || change.concerns(model.path + ".md") else { return }
            model.pullRemoteChanges()
        }
        .task(id: model.toast) {
            guard model.toast != nil else { return }
            try? await Task.sleep(for: .seconds(2.5))
            model.toast = nil
        }
    }

    private var appDark: Bool { (AppSettings.shared.theme.colorScheme ?? scheme) == .dark }

    private var topBar: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            DocBarButton(text: backTitle, id: "epub.back", action: onClose) {
                Image(systemName: "chevron.left").font(.body.weight(.semibold))
            }
            DocBarButton(label: "Contents, bookmarks and notes", id: "epub.contents") {
                contentsTab = .contents
                showsContents = true
            } content: {
                InkIconView(icon: .sidebar, size: 20)
            }
            VStack(alignment: .leading, spacing: 0) {
                if let chapter = model.chapter {
                    Text(verbatim: chapter)
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(1)
                }
                Text(verbatim: model.title)
                    .font(.system(.headline, design: .serif))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)
            }
            .padding(.leading, Tokens.Spacing.s1)
            Spacer(minLength: Tokens.Spacing.s2)
            DocBarButton(label: "Search in this book", id: "epub.search") {
                contentsTab = .search
                showsContents = true
            } content: {
                Image(systemName: "magnifyingglass")
            }
            .keyboardShortcut("f", modifiers: .command)
            DocBarButton(label: "Text and display", id: "epub.typography", isOn: showsTypography) {
                showsTypography = true
            } content: {
                Text(verbatim: "Aa").font(.system(.body, design: .serif).weight(.semibold))
            }
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(height: 60)
        .background(colors.surface)
        .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 1) }
    }

    /// "Page 112 of 340 · 33 %" from Readium's stable positions (DOC-08).
    private var progressBar: some View {
        let progression = model.position?.progression ?? 0
        return VStack(spacing: Tokens.Spacing.s1) {
            Slider(value: Binding(get: { progression }, set: { model.navigator?.go(toProgression: $0) }), in: 0...1)
                .accessibilityLabel(Text("Reading progress"))
                .accessibilityIdentifier("epub.progress")
            Text(progressLine(progression))
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(colors.onSurfaceMuted)
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s2)
        .background(colors.surface)
        .overlay(alignment: .top) { Rectangle().fill(colors.outline).frame(height: 1) }
        .environment(\.layoutDirection, model.isRightToLeft ? .rightToLeft : .leftToRight)
    }

    private func progressLine(_ progression: Double) -> String {
        let percent = progression.formatted(.percent.precision(.fractionLength(0)))
        if let page = model.page, model.positionCount > 0 {
            return L10n.tr("Page \(page) of \(model.positionCount) · \(percent)")
        }
        return L10n.tr("\(percent) read")
    }
}

/// Hosts the Readium page in SwiftUI.
struct EpubNavigatorRepresentable: UIViewControllerRepresentable {
    let model: EpubReaderModel

    func makeUIViewController(context: Context) -> EpubNavigatorController {
        let controller = EpubNavigatorController(
            fileURL: model.fileURL, initial: model.initialPosition, fontScale: model.fontScale,
            theme: model.pageTheme, scroll: model.scroll, events: model
        )
        model.navigator = controller
        return controller
    }

    func updateUIViewController(_ controller: EpubNavigatorController, context: Context) {}
}

// MARK: - Sidebar

enum EpubSidebarTab: String, CaseIterable, Identifiable {
    case contents, notes, search
    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .contents: "Contents"
        case .notes: "Notes"
        case .search: "Search"
        }
    }
}

/// Table of contents, highlights and search, by chapter (DOC-08, DOC-09).
struct EpubSidebar: View {
    @Bindable var model: EpubReaderModel
    @Binding var tab: EpubSidebarTab
    let onDone: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker(selection: $tab) {
                    ForEach(EpubSidebarTab.allCases) { Text($0.title).tag($0) }
                } label: {
                    EmptyView()
                }
                .pickerStyle(.segmented)
                .padding(Tokens.Spacing.s3)
                switch tab {
                case .contents: contents
                case .notes: notes
                case .search: search
                }
            }
            .navigationTitle(Text(verbatim: model.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDone)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var contents: some View {
        List(model.toc) { item in
            Button {
                if let href = item.href { model.navigator?.go(toHref: href) }
                onDone()
            } label: {
                Text(verbatim: item.title)
                    .font(.subheadline.weight(item.level == 0 ? .semibold : .regular))
                    .foregroundStyle(colors.onSurface)
                    .padding(.leading, CGFloat(min(item.level, 4)) * 16)
                    .wholeRowTappable()
            }
            .buttonStyle(.plain)
        }
        .listStyle(.plain)
        .overlay {
            if model.toc.isEmpty {
                ContentUnavailableView("No contents", systemImage: "list.bullet.indent")
            }
        }
    }

    private var notes: some View {
        List(model.highlights) { highlight in
            Button {
                model.navigator?.go(toHighlight: highlight)
                onDone()
            } label: {
                HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(HighlightPalette.entry(for: highlight.color)?.color ?? .yellow)
                        .frame(width: 4)
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                        Text(verbatim: highlight.quote)
                            .font(.subheadline)
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(3)
                        if !highlight.note.isEmpty {
                            Text(verbatim: highlight.note)
                                .font(.subheadline.italic())
                                .foregroundStyle(colors.onSurfaceMuted)
                                .lineLimit(3)
                        }
                    }
                }
            }
            .buttonStyle(.plain)
            .swipeActions {
                Button(role: .destructive) { model.delete(highlight) } label: { Label("Delete", systemImage: "trash") }
            }
        }
        .listStyle(.plain)
        .overlay {
            if model.highlights.isEmpty {
                ContentUnavailableView {
                    Label("No notes yet", systemImage: "highlighter")
                } description: {
                    Text("Select text and choose Highlight or Add note.")
                }
            }
        }
    }

    private var search: some View {
        List {
            // DOC-08: results grouped by chapter.
            let groups = Dictionary(grouping: model.searchHits) { model.chapterTitle(for: $0.href) ?? ($0.href ?? "") }
            ForEach(groups.keys.sorted { a, b in
                (groups[a]?.first?.index ?? 0) < (groups[b]?.first?.index ?? 0)
            }, id: \.self) { chapter in
                Section(chapter) {
                    ForEach(groups[chapter] ?? []) { hit in
                        Button {
                            if let href = hit.href { model.navigator?.go(toHref: href) }
                            onDone()
                        } label: {
                            DocSnippetText(snippet: hit.snippet, highlight: colors.accent)
                                .font(.subheadline)
                                .foregroundStyle(colors.onSurface)
                                .lineLimit(3)
                                .wholeRowTappable()
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .listStyle(.plain)
        .searchable(text: $model.searchQuery, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search this book"))
        .onChange(of: model.searchQuery) { _, _ in model.search() }
    }
}

// MARK: - Typography and highlights

/// The "Aa" panel: text size and theme (DOC-08).
struct EpubTypographyPanel: View {
    @Bindable var model: EpubReaderModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    var body: some View {
        NavigationStack {
            Form {
                Section("Text size") {
                    HStack {
                        Button {
                            model.fontScale = max(0.5, ((model.fontScale - 0.1) * 10).rounded() / 10)
                        } label: {
                            Text(verbatim: "A").font(.footnote)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(Text("Smaller text"))
                        Spacer()
                        Text(verbatim: "\(Int((model.fontScale * 100).rounded())) %")
                            .monospacedDigit()
                        Spacer()
                        Button {
                            model.fontScale = min(3, ((model.fontScale + 0.1) * 10).rounded() / 10)
                        } label: {
                            Text(verbatim: "A").font(.title2)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(Text("Larger text"))
                    }
                }
                Section("Theme") {
                    HStack(spacing: Tokens.Spacing.s2) {
                        ForEach(EpubTheme.allCases) { theme in
                            Button { model.theme = theme } label: {
                                VStack(spacing: Tokens.Spacing.s1) {
                                    let shown = theme.resolved(appDark: model.appDark, darkPages: model.darkPages)
                                    Text(verbatim: "Aa")
                                        .font(.system(.title3, design: .serif))
                                        .foregroundStyle(shown.text)
                                        .frame(maxWidth: .infinity, minHeight: 56)
                                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(shown.background))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: Tokens.Radius.m)
                                                .strokeBorder(model.theme == theme ? colors.accent : colors.outline, lineWidth: model.theme == theme ? 2 : 1)
                                        )
                                    Text(theme.title).font(.caption)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.center)
                                        .minimumScaleFactor(0.8)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(model.theme == theme ? .isSelected : [])
                            .accessibilityIdentifier("epub.theme.\(theme.rawValue)")
                        }
                    }
                }
                Section {
                    Toggle("Scroll instead of pages", isOn: $model.scroll)
                }
            }
            .navigationTitle("Text and display")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

extension EpubTheme {
    var title: LocalizedStringKey {
        switch self {
        case .auto: "Like the app"
        case .light: "Light"
        case .sepia: "Sepia"
        case .dark: "Dark"
        case .black: "Black"
        }
    }

    var background: Color { Color(hex: UInt32(pageHex)) }

    var text: Color { Color(hex: UInt32(textHex)) }
}

/// Color and note of an EPUB highlight (DOC-09).
struct EpubHighlightSheet: View {
    @Bindable var model: EpubReaderModel
    let highlight: DocHighlight

    @State private var note: String
    @FocusState private var noteFocused: Bool
    /// The note as the sheet loaded it: only a note typed here is saved.
    private let loadedNote: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    init(model: EpubReaderModel, highlight: DocHighlight) {
        self.model = model
        self.highlight = highlight
        // Fresh from the document: another device may have changed the note
        // since the reader loaded its highlights.
        let fresh = model.backend.currentHighlight(id: highlight.id)?.note ?? highlight.note
        loadedNote = fresh
        _note = State(initialValue: fresh)
    }

    private var current: DocHighlight { model.highlights.first { $0.id == highlight.id } ?? highlight }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(verbatim: current.quote)
                        .font(.system(.body, design: .serif))
                        .lineLimit(4)
                }
                // Right after the quote: on screen at the sheet's first height.
                Section("Note") {
                    TextField("Add a note", text: $note, axis: .vertical)
                        .lineLimit(3...10)
                        .focused($noteFocused)
                        .accessibilityIdentifier("epub.highlight.note")
                }
                Section("Color") {
                    HStack(spacing: Tokens.Spacing.s3) {
                        ForEach(HighlightPalette.all) { entry in
                            let selected = InkColor.normalized(current.color) == entry.hex
                            Button { model.update(current, color: entry.hex) } label: {
                                Circle()
                                    .fill(entry.color)
                                    .frame(width: Tokens.Size.swatch, height: Tokens.Size.swatch)
                                    .padding(3)
                                    .overlay(Circle().strokeBorder(selected ? colors.accent : colors.outline, lineWidth: selected ? 2 : 1))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(verbatim: entry.title))
                        }
                    }
                }
                Section {
                    Button {
                        UIPasteboard.general.string = current.quote
                        model.toast = L10n.tr("Copied")
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                    }
                    Button(role: .destructive) {
                        model.delete(current)
                        dismiss()
                    } label: {
                        Label("Delete highlight", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("Highlight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        if note != loadedNote { model.update(current, note: note) }
                        dismiss()
                    }
                }
            }
        }
        .highlightSheetPresentation(noteFocused: noteFocused)
    }
}
