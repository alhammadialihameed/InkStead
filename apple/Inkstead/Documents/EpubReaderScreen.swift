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
    /// Bookmarked chapters (DOC-08), by href, kept in `Book.epub.md` by the core.
    private(set) var bookmarks: [DocumentBookmark] = []
    /// "Your outline" (flow 4, Nav A1), by chapter href.
    var ownOutline: [DocOwnOutlineEntry] = []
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
    /// Font, spacing, margins, alignment, hyphens and columns (flow 4, ePub A1).
    var layout: EpubLayout { didSet { if layout != oldValue { rememberLayout(); applyTypography() } } }
    private(set) var chapterPositions: [EpubChapterPositions] = []
    private(set) var author: String?
    private(set) var cover: UIImage?
    /// The footnote shown over the page (ePub A2).
    var footnote: EpubFootnote?
    /// The bars are hidden while reading; the middle of the page shows them.
    var chromeHidden = false
    /// Counts middle taps, so the view can react to each one.
    private(set) var middleTaps = 0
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
        layout = Self.storedLayout(book: book, defaults: defaults)
        highlights = (try? backend.highlights()) ?? []
        bookmarks = backend.bookmarks().filter { $0.href != nil }
    }

    /// The layout picked for this book, else the last one picked for any book.
    static func storedLayout(book: String, defaults: UserDefaults = .standard) -> EpubLayout {
        func value(_ key: String) -> Any? { defaults.object(forKey: book + key) ?? defaults.object(forKey: "epub" + key) }
        var layout = EpubLayout()
        if let raw = value(".layout.font") as? String, let font = EpubLayout.Font(rawValue: raw) { layout.font = font }
        if let raw = value(".layout.spacing") as? String, let spacing = EpubLayout.Spacing(rawValue: raw) { layout.spacing = spacing }
        if let raw = value(".layout.margins") as? String, let margins = EpubLayout.Margins(rawValue: raw) { layout.margins = margins }
        if let on = value(".layout.justify") as? Bool { layout.justify = on }
        if let on = value(".layout.hyphenate") as? Bool { layout.hyphenate = on }
        if let on = value(".layout.twoColumns") as? Bool { layout.twoColumns = on }
        return layout
    }

    private func rememberLayout() {
        let defaults = UserDefaults.standard
        for prefix in [Self.settingsKey(path), "epub"] {
            defaults.set(layout.font.rawValue, forKey: prefix + ".layout.font")
            defaults.set(layout.spacing.rawValue, forKey: prefix + ".layout.spacing")
            defaults.set(layout.margins.rawValue, forKey: prefix + ".layout.margins")
            defaults.set(layout.justify, forKey: prefix + ".layout.justify")
            defaults.set(layout.hyphenate, forKey: prefix + ".layout.hyphenate")
            defaults.set(layout.twoColumns, forKey: prefix + ".layout.twoColumns")
        }
    }

    // MARK: Time left (flow 4, ePub A1 and A3)

    /// Minutes one position takes at an easy reading pace: a position is
    /// about 1,024 characters, read at about 1,500 characters a minute.
    static let minutesPerPosition = 0.68

    /// "2 h 10 min" or "14 min".
    static func duration(minutes: Int) -> String {
        let minutes = max(1, minutes)
        if minutes < 60 { return L10n.tr("\(minutes) min") }
        return L10n.tr("\(minutes / 60) h \(minutes % 60) min")
    }

    var minutesLeftInBook: Int? {
        guard let page, positionCount > 0 else { return nil }
        return Int((Double(max(0, positionCount - page)) * Self.minutesPerPosition).rounded())
    }

    /// The positions of a table of contents entry, by its file.
    func positions(of item: DocOutlineItem) -> EpubChapterPositions? {
        guard let href = item.href else { return nil }
        let bare = Self.bare(href)
        return chapterPositions.first { Self.sameFile($0.href, bare) }
    }

    /// The top-level entry the reader is in.
    var currentChapter: DocOutlineItem? {
        guard let href = position?.href else { return nil }
        let bare = Self.bare(href)
        let entries = toc.filter { $0.href.map { Self.sameFile(Self.bare($0), bare) } ?? false }
        if let top = entries.first(where: { $0.level == 0 }) { return top }
        guard let any = entries.first else { return nil }
        return toc.last { $0.level == 0 && $0.index <= any.index }
    }

    /// "7 · The pendulum clock".
    var chapterLine: String? {
        guard let chapter = currentChapter else { return self.chapter }
        // Titles that carry their own number ("1 · Shadows and water") stay as they are.
        if chapter.title.first?.isNumber == true { return chapter.title }
        let number = toc.filter { $0.level == 0 && $0.index <= chapter.index }.count
        return "\(number) · \(chapter.title)"
    }

    /// "1 · Shadows and water" as ("1", "Shadows and water").
    static func splitNumber(_ title: String) -> (number: String?, rest: String) {
        let digits = title.prefix { $0.isNumber }
        guard !digits.isEmpty else { return (nil, title) }
        let rest = title.dropFirst(digits.count).drop { $0 == " " || $0 == "·" || $0 == "." || $0 == ":" }
        guard !rest.isEmpty, rest.count < title.count - digits.count else { return (nil, title) }
        return (String(digits), String(rest))
    }

    static func bare(_ href: String) -> String {
        href.split(separator: "#", maxSplits: 1).first.map(String.init) ?? href
    }

    static func sameFile(_ a: String, _ b: String) -> Bool {
        let a = bare(a), b = bare(b)
        return a == b || a.hasSuffix("/" + b) || b.hasSuffix("/" + a)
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
        navigator?.apply(fontScale: fontScale, theme: pageTheme, scroll: scroll, layout: layout)
    }

    // MARK: EpubNavigatorEvents

    func publicationOpened(title: String, toc: [DocOutlineItem], positionCount: Int, rightToLeft: Bool) {
        if !title.isEmpty { self.title = title }
        self.toc = toc.isEmpty ? ((try? backend.epubTOC()) ?? []) : toc
        self.positionCount = positionCount
        isRightToLeft = rightToLeft
        reloadOwnOutline()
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

    func positionsCounted(_ chapters: [EpubChapterPositions]) {
        chapterPositions = chapters
    }

    func detailsLoaded(author: String?, cover: UIImage?) {
        self.author = author
        self.cover = cover
    }

    func footnoteTapped(text: String, mark: String?, href: String) {
        footnote = EpubFootnote(text: text, mark: mark, href: href)
    }

    func middleTapped() {
        if footnote != nil {
            footnote = nil
            return
        }
        middleTaps += 1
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

    // MARK: Bookmarks

    /// The bookmark of the chapter on screen, if it has one.
    var currentBookmark: DocumentBookmark? {
        guard let href = position?.href else { return nil }
        return bookmarks.first { $0.href.map { Self.sameFile($0, href) } ?? false }
    }

    /// Bookmarks the chapter on screen under its title, or removes its bookmark.
    func toggleBookmark() {
        do {
            if let bookmark = currentBookmark {
                try backend.removeBookmark(id: bookmark.id)
                toast = L10n.tr("Bookmark removed")
            } else if let href = position?.href {
                let name = currentChapter?.title ?? chapter ?? self.title
                try backend.addBookmark(page: nil, href: Self.bare(href), title: name)
                toast = L10n.tr("Bookmarked")
            }
            bookmarks = backend.bookmarks().filter { $0.href != nil }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func remove(_ bookmark: DocumentBookmark) {
        do {
            try backend.removeBookmark(id: bookmark.id)
            bookmarks = backend.bookmarks().filter { $0.href != nil }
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
        bookmarks = backend.bookmarks().filter { $0.href != nil }
        reloadOwnOutline()
        reloadHighlights()
    }
}

/// A footnote of the book, shown over the page.
struct EpubFootnote: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var mark: String?
    var href: String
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

/// The EPUB reader (flow 4, ePub A1 to A3): the title bar, the book, and the
/// progress and time left at the bottom. The middle of the page hides the
/// bars for calm reading, with the book and chapter in a running head.
struct EpubReaderView: View {
    @Bindable var model: EpubReaderModel
    let backTitle: Text
    let onClose: () -> Void

    @State private var showsContents = false
    @State private var showsTypography = false
    @State private var contentsTab: EpubSidebarTab = .contents
    @State private var searching = false
    @State private var showsHint = false
    /// A left hand gets the contents panel on the other side (flow 11).
    @State private var hand = WritingHandSetting.shared
    @Environment(\.layoutDirection) private var direction
    @Environment(\.inkColors) private var colors
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// Absent in previews.
    @Environment(LibraryStore.self) private var store: LibraryStore?

    private var isCompact: Bool { sizeClass == .compact }
    private var panelTrails: Bool { HandLayout.panelTrails(hand: hand.hand, rightToLeft: direction == .rightToLeft) }

    private var contentsPanel: some View {
        EpubContentsPanel(model: model, tab: $contentsTab, searching: $searching) {
            withInkAnimation(Tokens.Motion.panel) { showsContents = false }
        }
        .frame(width: 360)
        .transition(.inkSlide(HandLayout.panelEdge(hand: hand.hand, rightToLeft: direction == .rightToLeft), Tokens.Motion.panel))
    }
    private var chrome: Color { model.pageTheme.background }
    private var ink: Color { model.pageTheme.text }
    private var muted: Color { model.pageTheme.text.opacity(0.62) }

    var body: some View {
        VStack(spacing: 0) {
            if model.chromeHidden {
                runningHead
                    .transition(.inkFade)
            } else {
                topBar
                    .transition(.inkSlide(.top))
            }
            HStack(spacing: 0) {
                if showsContents && !isCompact && !panelTrails {
                    contentsPanel
                    Rectangle().fill(colors.outline).frame(width: 1)
                }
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
                    VStack(spacing: Tokens.Spacing.s3) {
                        if let footnote = model.footnote {
                            EpubFootnoteCard(model: model, footnote: footnote)
                                .transition(.inkSlide(.bottom))
                        }
                        if let toast = model.toast {
                            ToastBar(toast: LibraryToast(message: toast)) { model.toast = nil }
                        }
                        if showsHint, model.chromeHidden, model.footnote == nil {
                            Text("Tap the middle of the page for controls")
                                .font(.footnote)
                                .foregroundStyle(ink.opacity(0.8))
                                .padding(.horizontal, Tokens.Spacing.s4)
                                .padding(.vertical, Tokens.Spacing.s2)
                                .background(Capsule().fill(chrome))
                                .overlay(Capsule().strokeBorder(ink.opacity(0.15), lineWidth: 1))
                                .transition(.inkFade)
                        }
                    }
                    .padding(.bottom, Tokens.Spacing.s3)
                    .padding(.horizontal, Tokens.Spacing.s4)
                    .inkAnimation(Tokens.Motion.bar, value: model.footnote)
                }
                if showsContents && !isCompact && panelTrails {
                    Rectangle().fill(colors.outline).frame(width: 1)
                    contentsPanel
                }
            }
            progressBar
        }
        .background(chrome)
        .sheet(isPresented: Binding(get: { showsContents && isCompact }, set: { showsContents = $0 })) {
            EpubContentsPanel(model: model, tab: $contentsTab, searching: $searching) { showsContents = false }
                .presentationDetents([.medium, .large])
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
        .onChange(of: model.middleTaps) { _, _ in
            guard !showsTypography, !showsContents else { return }
            withInkAnimation(Tokens.Motion.bar) {
                model.chromeHidden.toggle()
                showsHint = model.chromeHidden
            }
        }
        .task(id: showsHint) {
            guard showsHint else { return }
            try? await Task.sleep(for: .seconds(3))
            withInkAnimation(Tokens.Motion.bar) { showsHint = false }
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
            VStack(alignment: .leading, spacing: 0) {
                if let line = model.chapterLine {
                    Text(verbatim: line)
                        .font(.caption)
                        .foregroundStyle(muted)
                        .lineLimit(1)
                }
                Text(verbatim: model.title)
                    .font(.system(.headline, design: .serif))
                    .foregroundStyle(ink)
                    .lineLimit(1)
            }
            .padding(.leading, Tokens.Spacing.s1)
            .layoutPriority(1)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("epub.title")
            Spacer(minLength: Tokens.Spacing.s2)
            DocBarButton(label: "Contents", id: "epub.contents", isOn: showsContents && !searching) {
                withInkAnimation(Tokens.Motion.panel) {
                    if showsContents && !searching {
                        showsContents = false
                    } else {
                        contentsTab = .contents
                        searching = false
                        showsContents = true
                    }
                }
            } content: {
                Image(systemName: "list.bullet")
            }
            DocBarButton(label: "Search in this book", id: "epub.search", isOn: showsContents && searching) {
                withInkAnimation(Tokens.Motion.panel) {
                    contentsTab = .contents
                    searching = true
                    showsContents = true
                }
            } content: {
                Image(systemName: "magnifyingglass")
            }
            .keyboardShortcut("f", modifiers: .command)
            DocBarButton(label: "Text and display", id: "epub.typography", isOn: showsTypography) {
                showsTypography = true
            } content: {
                VStack(spacing: -3) {
                    Text(verbatim: "A").font(.system(size: 17, weight: .semibold, design: .serif))
                    Text(verbatim: "a").font(.system(size: 12, weight: .semibold, design: .serif))
                }
                .accessibilityHidden(true)
            }
            .popover(isPresented: $showsTypography, arrowEdge: .top) {
                // The panel reports its own height, so the popover hugs it
                // and only scrolls when the window is too short for it.
                EpubTypographyPanel(model: model)
                    .frame(minWidth: 340, idealWidth: 380)
                    .presentationCompactAdaptation(.sheet)
                    .inkThemed()
            }
            DocBarButton(
                text: model.currentBookmark == nil ? Text("Bookmark this page") : Text("Remove bookmark"), id: "epub.bookmark"
            ) {
                model.toggleBookmark()
            } content: {
                Image(systemName: model.currentBookmark == nil ? "bookmark" : "bookmark.fill")
                    .foregroundStyle(model.currentBookmark == nil ? ink : colors.accent)
            }
            .accessibilityAddTraits(model.currentBookmark == nil ? [] : .isSelected)
            .keyboardShortcut("d", modifiers: .command)
            moreMenu
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(minHeight: 60)
        .background(chrome)
        .foregroundStyle(ink)
        .environment(\.inkColors, barColors)
    }

    /// The bar's buttons on the page's own colors, so a sepia or dark page
    /// has a bar to match (ePub A1).
    private var barColors: Tokens.Color {
        model.pageTheme == .light || model.pageTheme == .auto ? colors : Tokens.Theme.current(model.pageTheme == .sepia ? .light : .dark).colors
    }

    private var moreMenu: some View {
        Menu {
            Toggle(isOn: $model.scroll) {
                Label("Scroll instead of pages", systemImage: "scroll")
            }
            if let store, let entry = try? store.backend?.item(model.path + ".md") {
                Divider()
                Button {
                    onClose()
                    store.open(entry, from: model.title)
                } label: {
                    Label("Open annotations", systemImage: "doc.text")
                }
            }
        } label: {
            InkIconView(icon: .more, size: 20)
                .foregroundStyle(ink)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("More"))
        .accessibilityIdentifier("epub.more")
    }

    /// The book on the leading side and the chapter on the trailing side (ePub A2).
    private var runningHead: some View {
        HStack {
            Text(verbatim: model.title)
                .lineLimit(1)
            Spacer(minLength: Tokens.Spacing.s4)
            if let line = model.chapterLine {
                Text(verbatim: line)
                    .lineLimit(1)
            }
        }
        .font(.footnote)
        .foregroundStyle(muted)
        .padding(.horizontal, Tokens.Spacing.s8 + Tokens.Spacing.s4)
        .frame(minHeight: 60)
        .background(chrome)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text("Show controls")) {
            withInkAnimation(Tokens.Motion.bar) { model.chromeHidden = false }
        }
        .accessibilityIdentifier("epub.runningHead")
    }

    /// "Page 112 of 340 · 33 % · 2 h 10 min left in book" over a thin bar (DOC-08).
    private var progressBar: some View {
        let progression = model.position?.progression ?? 0
        return VStack(spacing: Tokens.Spacing.s2) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(ink.opacity(0.12))
                    Capsule().fill(colors.accent)
                        .frame(width: max(0, proxy.size.width * progression))
                }
                .frame(height: 3)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onEnded { value in
                            let x = min(max(0, value.location.x / max(1, proxy.size.width)), 1)
                            model.navigator?.go(toProgression: model.isRightToLeft ? 1 - x : x)
                        }
                )
            }
            .frame(height: 20)
            .accessibilityElement()
            .accessibilityLabel(Text("Reading progress"))
            .accessibilityValue(Text(verbatim: progressLine(progression)))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: model.navigator?.goForward()
                case .decrement: model.navigator?.goBackward()
                @unknown default: break
                }
            }
            .accessibilityIdentifier("epub.progress")
            Text(verbatim: progressLine(progression))
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(muted)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, Tokens.Spacing.s12)
        .padding(.top, Tokens.Spacing.s1)
        .padding(.bottom, Tokens.Spacing.s3)
        .background(chrome)
        .environment(\.layoutDirection, model.isRightToLeft ? .rightToLeft : .leftToRight)
    }

    private func progressLine(_ progression: Double) -> String {
        let percent = DocumentUnits.percentLabel(progression)
        var line: String
        if let page = model.page, model.positionCount > 0 {
            line = L10n.tr("Page \(page) of \(model.positionCount) · \(percent)")
        } else {
            line = L10n.tr("\(percent) read")
        }
        if let minutes = model.minutesLeftInBook {
            line += " · " + L10n.tr("\(EpubReaderModel.duration(minutes: minutes)) left in book")
        }
        return line
    }
}

/// A footnote over the page with "Go to notes" and "Copy" (ePub A2).
private struct EpubFootnoteCard: View {
    @Bindable var model: EpubReaderModel
    let footnote: EpubFootnote

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack {
                Text(footnote.mark.map { L10n.tr("Note \($0)") } ?? L10n.tr("Note"))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button { model.footnote = nil } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(width: Tokens.Size.hitTarget, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Close"))
            }
            Text(verbatim: footnote.text)
                .font(.system(.body, design: .serif))
                .foregroundStyle(colors.onSurface)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            HStack(spacing: Tokens.Spacing.s2) {
                Button("Go to notes") {
                    model.navigator?.go(toHref: footnote.href)
                    model.footnote = nil
                }
                .buttonStyle(.inkSecondary)
                .accessibilityIdentifier("epub.footnote.go")
                Button("Copy") {
                    UIPasteboard.general.string = footnote.text
                    model.footnote = nil
                    model.toast = L10n.tr("Copied")
                }
                .buttonStyle(.inkSecondary)
                Spacer(minLength: 0)
            }
            .font(.subheadline.weight(.semibold))
        }
        .padding(Tokens.Spacing.s4)
        .frame(maxWidth: 440)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                .fill(colors.surfaceRaised)
                .shadow(color: .black.opacity(0.16), radius: 22, y: 12)
        )
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Footnote"))
        .accessibilityIdentifier("epub.footnote")
    }
}

/// Hosts the Readium page in SwiftUI.
struct EpubNavigatorRepresentable: UIViewControllerRepresentable {
    let model: EpubReaderModel

    func makeUIViewController(context: Context) -> EpubNavigatorController {
        let controller = EpubNavigatorController(
            fileURL: model.fileURL, initial: model.initialPosition, fontScale: model.fontScale,
            theme: model.pageTheme, scroll: model.scroll, layout: model.layout, events: model
        )
        model.navigator = controller
        return controller
    }

    func updateUIViewController(_ controller: EpubNavigatorController, context: Context) {}
}

// MARK: - Contents (ePub A3)

enum EpubSidebarTab: String, CaseIterable, Identifiable {
    case contents, highlights, bookmarks
    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .contents: "Contents"
        case .highlights: "Highlights"
        case .bookmarks: "Bookmarks"
        }
    }
}

/// The book with its cover, how far along the reader is, the chapters with
/// the time each takes, the highlights, and search (DOC-08, DOC-09).
struct EpubContentsPanel: View {
    @Bindable var model: EpubReaderModel
    @Binding var tab: EpubSidebarTab
    @Binding var searching: Bool
    let onClose: () -> Void

    @FocusState private var searchFocused: Bool
    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(spacing: 0) {
            header
            HStack(spacing: Tokens.Spacing.s1) {
                ForEach(EpubSidebarTab.allCases) { item in
                    Button { tab = item } label: {
                        Text(item.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(tab == item ? colors.accent : colors.onSurfaceMuted)
                            .padding(.horizontal, Tokens.Spacing.s3)
                            .frame(minHeight: 42)
                            .overlay(alignment: .bottom) {
                                Rectangle().fill(tab == item ? colors.accent : .clear).frame(height: 2)
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == item ? [.isSelected, .isButton] : .isButton)
                    .accessibilityIdentifier("epub.tab.\(item.rawValue)")
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 1).padding(.horizontal, Tokens.Spacing.s4) }
            if tab == .contents {
                searchField
                if model.searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                    chapters
                } else {
                    results
                }
            } else if tab == .highlights {
                notes
            } else {
                bookmarkList
            }
        }
        .background(colors.surface)
        .onAppear { if searching { searchFocused = true } }
        .onChange(of: searching) { _, on in if on { searchFocused = true } }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
            Group {
                if let cover = model.cover {
                    Image(uiImage: cover).resizable().scaledToFill()
                } else {
                    ZStack {
                        colors.accentContainer
                        Image(systemName: "book.closed").foregroundStyle(colors.onAccentContainer)
                    }
                }
            }
            .frame(width: 56, height: 84)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: model.title)
                    .font(.system(.headline, design: .serif))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(2)
                if let author = model.author {
                    Text(verbatim: author)
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(1)
                }
                Text(verbatim: progressLine)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    .padding(.top, Tokens.Spacing.s1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.body.weight(.medium))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Close"))
            .accessibilityIdentifier("epub.contents.close")
        }
        .padding(Tokens.Spacing.s4)
    }

    /// "33 % read · 2 h 10 min left".
    private var progressLine: String {
        let percent = DocumentUnits.percentLabel(model.position?.progression ?? 0)
        var line = L10n.tr("\(percent) read")
        if let minutes = model.minutesLeftInBook {
            line += " · " + L10n.tr("\(EpubReaderModel.duration(minutes: minutes)) left")
        }
        return line
    }

    private var searchField: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Image(systemName: "magnifyingglass").foregroundStyle(colors.onSurfaceMuted)
                .accessibilityHidden(true)
            TextField("Search in this book", text: $model.searchQuery)
                .focused($searchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onChange(of: model.searchQuery) { _, _ in model.search() }
                .accessibilityIdentifier("epub.search.field")
            if !model.searchQuery.isEmpty {
                Button { model.searchQuery = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(colors.onSurfaceMuted)
                        .frame(width: 32, height: Tokens.Size.hitTarget)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Clear"))
            }
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(minHeight: Tokens.Size.hitTarget)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
        .padding(Tokens.Spacing.s4)
    }

    private var chapters: some View {
        let current = model.currentChapter?.index
        var number = 0
        let numbers: [Int: Int] = Dictionary(uniqueKeysWithValues: model.toc.compactMap { item in
            guard item.level == 0 else { return nil }
            number += 1
            return (item.index, number)
        })
        return ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(model.toc) { item in
                    chapterRow(item, number: numbers[item.index], isCurrent: item.index == current)
                }
                if model.toc.isEmpty {
                    ContentUnavailableView("No contents", systemImage: "list.bullet.indent")
                }
                // Nav A1: your own outline, by chapter.
                OwnOutlineSection(model: model, onPicked: onClose)
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .padding(.bottom, Tokens.Spacing.s4)
        }
    }

    private func chapterRow(_ item: DocOutlineItem, number: Int?, isCurrent: Bool) -> some View {
        let meta = self.meta(for: item, isCurrent: isCurrent)
        let split = EpubReaderModel.splitNumber(item.title)
        let number = split.number ?? number.map(String.init)
        return Button {
            if let href = item.href { model.navigator?.go(toHref: href) }
            onClose()
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
                Text(verbatim: item.level == 0 ? (number ?? "") : "")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(isCurrent ? colors.accent : colors.onSurfaceMuted)
                    .frame(minWidth: 22, alignment: .leading)
                Text(verbatim: split.rest)
                    .font(.subheadline.weight(isCurrent ? .semibold : .regular))
                    .foregroundStyle(isCurrent ? colors.accent : (meta.done ? colors.onSurfaceMuted : colors.onSurface))
                    .lineLimit(2)
                    .padding(.leading, CGFloat(min(item.level, 3)) * 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let text = meta.text {
                    Text(verbatim: text)
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .padding(.horizontal, Tokens.Spacing.s2)
            .frame(minHeight: Tokens.Size.hitTarget)
            .background(
                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                    .fill(isCurrent ? colors.surfaceRaised : Color.clear)
                    .shadow(color: .black.opacity(isCurrent ? 0.08 : 0), radius: 2, y: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    /// "Read", "14 min left" or "38 min" for a top-level entry.
    private func meta(for item: DocOutlineItem, isCurrent: Bool) -> (text: String?, done: Bool) {
        guard item.level == 0, let positions = model.positions(of: item) else { return (nil, false) }
        let total = Int((Double(positions.count) * EpubReaderModel.minutesPerPosition).rounded())
        let page = model.page ?? 0
        if isCurrent {
            let left = Int((Double(max(0, positions.start + positions.count - page)) * EpubReaderModel.minutesPerPosition).rounded())
            return (L10n.tr("\(EpubReaderModel.duration(minutes: left)) left"), false)
        }
        if positions.start + positions.count <= page { return (L10n.tr("Read"), true) }
        return (EpubReaderModel.duration(minutes: total), false)
    }

    private var results: some View {
        List {
            // DOC-08: results grouped by chapter.
            let groups = Dictionary(grouping: model.searchHits) { model.chapterTitle(for: $0.href) ?? ($0.href ?? "") }
            ForEach(groups.keys.sorted { a, b in
                (groups[a]?.first?.index ?? 0) < (groups[b]?.first?.index ?? 0)
            }, id: \.self) { chapter in
                Section {
                    ForEach(groups[chapter] ?? []) { hit in
                        Button {
                            if let href = hit.href { model.navigator?.go(toHref: href) }
                            onClose()
                        } label: {
                            DocSnippetText(snippet: DocumentSearchPanel.context(hit.snippet), highlight: colors.accent)
                                .font(.subheadline)
                                .foregroundStyle(colors.onSurface)
                                .lineLimit(3)
                                .wholeRowTappable()
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    HStack {
                        Text(verbatim: chapter)
                        Spacer()
                        Text(verbatim: "\(groups[chapter]?.count ?? 0)").monospacedDigit()
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.vertical, Tokens.Spacing.s1)
                    .background(colors.surface.padding(.horizontal, -Tokens.Spacing.s6))
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private var bookmarkList: some View {
        List(model.bookmarks) { bookmark in
            Button {
                if let href = bookmark.href { model.navigator?.go(toHref: href) }
                onClose()
            } label: {
                HStack(spacing: Tokens.Spacing.s3) {
                    BookmarkRibbon(width: 12)
                    Text(verbatim: EpubReaderModel.splitNumber(bookmark.title).rest)
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: Tokens.Size.hitTarget)
                .wholeRowTappable()
            }
            .buttonStyle(.plain)
            .listRowBackground(Color.clear)
            .swipeActions {
                Button(role: .destructive) { model.remove(bookmark) } label: { Label("Remove bookmark", systemImage: "bookmark.slash") }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .overlay {
            if model.bookmarks.isEmpty {
                Text("No bookmarks yet. Tap the bookmark at the top to keep a page.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .multilineTextAlignment(.center)
                    .padding(Tokens.Spacing.s6)
            }
        }
    }

    private var notes: some View {
        List(model.highlights) { highlight in
            Button {
                model.navigator?.go(toHighlight: highlight)
                onClose()
            } label: {
                HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(HighlightPalette.entry(for: highlight.color)?.color ?? .yellow)
                        .frame(width: 4)
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                        Text(verbatim: highlight.quote)
                            .font(.system(.subheadline, design: .serif).italic())
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(3)
                        if !highlight.note.isEmpty {
                            Text(verbatim: highlight.note)
                                .font(.system(.subheadline, design: .serif))
                                .foregroundStyle(colors.onSurface)
                                .lineLimit(3)
                        }
                    }
                }
                .wholeRowTappable()
            }
            .buttonStyle(.plain)
            .listRowBackground(Color.clear)
            .swipeActions {
                Button(role: .destructive) { model.delete(highlight) } label: { Label("Delete", systemImage: "trash") }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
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
}

// MARK: - Text and display (ePub A1)

/// The "Aa" panel: text size, font, spacing, margins, alignment, columns and
/// theme (DOC-08).
struct EpubTypographyPanel: View {
    @Bindable var model: EpubReaderModel

    @Environment(\.inkColors) private var colors
    /// The content's height, so the popover can size to it.
    @State private var contentHeight: CGFloat = 0
    /// The narrowest font or theme card; it grows with the text size, so
    /// large text gets fewer, wider cards rather than cut names.
    @ScaledMetric(relativeTo: .caption) private var cardMinWidth: CGFloat = 62

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                Text("Text and display")
                    .font(.headline)
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                section("Text size") {
                    HStack(spacing: Tokens.Spacing.s3) {
                        sizeButton(smaller: true)
                        Text(verbatim: "\(Int((model.fontScale * 100).rounded())) %")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(colors.onSurface)
                            .frame(maxWidth: .infinity)
                        sizeButton(smaller: false)
                    }
                }
                section("Font") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: cardMinWidth), spacing: Tokens.Spacing.s2)], spacing: Tokens.Spacing.s2) {
                        ForEach(EpubLayout.Font.allCases) { font in
                            fontCard(font)
                        }
                    }
                }
                section("Line spacing") {
                    Picker(selection: $model.layout.spacing) {
                        Text("Tight").tag(EpubLayout.Spacing.tight)
                        Text("Normal").tag(EpubLayout.Spacing.normal)
                        Text("Loose").tag(EpubLayout.Spacing.loose)
                    } label: {
                        Text("Line spacing")
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("epub.spacing")
                }
                section("Margins") {
                    Picker(selection: $model.layout.margins) {
                        Text("Narrow").tag(EpubLayout.Margins.narrow)
                        Text("Normal").tag(EpubLayout.Margins.normal)
                        Text("Wide").tag(EpubLayout.Margins.wide)
                    } label: {
                        Text("Margins")
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("epub.margins")
                }
                VStack(spacing: 0) {
                    Toggle("Justify text", isOn: $model.layout.justify)
                        .frame(minHeight: Tokens.Size.hitTarget)
                    Divider()
                    Toggle("Hyphenation", isOn: $model.layout.hyphenate)
                        .frame(minHeight: Tokens.Size.hitTarget)
                    Divider()
                    Toggle("Two columns in landscape", isOn: $model.layout.twoColumns)
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .disabled(model.scroll)
                    Divider()
                    Toggle("Scroll instead of pages", isOn: $model.scroll)
                        .frame(minHeight: Tokens.Size.hitTarget)
                }
                .font(.subheadline)
                .foregroundStyle(colors.onSurface)
                section("Theme") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: cardMinWidth), spacing: Tokens.Spacing.s2)],
                              alignment: .leading, spacing: Tokens.Spacing.s2) {
                        ForEach([EpubTheme.light, .sepia, .dark, .black, .auto]) { theme in
                            themeCard(theme)
                        }
                    }
                }
            }
            .padding(.horizontal, Tokens.Spacing.s4)
            .padding(.vertical, Tokens.Spacing.s3)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(idealHeight: contentHeight > 0 ? contentHeight : 640)
        .background(colors.surfaceRaised)
        .accessibilityIdentifier("epub.typographyPanel")
    }

    private func section<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Text(title)
                .textCase(.uppercase)
                .font(.caption.weight(.semibold))
                .tracking(0.6)
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func sizeButton(smaller: Bool) -> some View {
        Button {
            let step = smaller ? -0.1 : 0.1
            model.fontScale = min(3, max(0.5, ((model.fontScale + step) * 10).rounded() / 10))
        } label: {
            Text(verbatim: "A")
                .font(.system(size: smaller ? 14 : 22, weight: .semibold, design: .serif))
                .foregroundStyle(colors.onSurface)
                .frame(width: 64, height: Tokens.Size.hitTarget)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceSunken))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(smaller ? Text("Smaller text") : Text("Larger text"))
        .accessibilityIdentifier(smaller ? "epub.size.smaller" : "epub.size.larger")
    }

    private func fontCard(_ font: EpubLayout.Font) -> some View {
        let selected = model.layout.font == font
        return Button { model.layout.font = font } label: {
            VStack(spacing: 2) {
                Text(verbatim: font == .arabic ? "أب" : "Ag")
                    .font(sample(font))
                    .foregroundStyle(colors.onSurface)
                    .frame(height: 30)
                Text(font.title)
                    .font(.caption2)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surface))
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                    .strokeBorder(selected ? colors.accent : colors.outline, lineWidth: selected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(font.title))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("epub.font.\(font.rawValue)")
    }

    private func sample(_ font: EpubLayout.Font) -> Font {
        switch font {
        case .publisher: .system(size: 20, weight: .regular, design: .serif).italic()
        case .serif: .system(size: 20, weight: .regular, design: .serif)
        case .sans: .system(size: 20, weight: .regular)
        case .dyslexia: .system(size: 20, weight: .heavy, design: .rounded)
        case .arabic: .system(size: 20)
        }
    }

    private func themeCard(_ theme: EpubTheme) -> some View {
        let selected = model.theme == theme
        let shown = theme.resolved(appDark: model.appDark, darkPages: model.darkPages)
        return Button { model.theme = theme } label: {
            VStack(spacing: Tokens.Spacing.s1) {
                Text(verbatim: "Aa")
                    .font(.system(.title3, design: .serif))
                    .foregroundStyle(shown.text)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(shown.background))
                    .overlay(
                        RoundedRectangle(cornerRadius: Tokens.Radius.m)
                            .strokeBorder(selected ? colors.accent : colors.outline, lineWidth: selected ? 2 : 1)
                    )
                // "Like the app" takes two lines rather than being cut.
                Text(theme.title)
                    .font(.caption)
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("epub.theme.\(theme.rawValue)")
    }
}

extension EpubLayout.Font {
    var title: LocalizedStringKey {
        switch self {
        case .publisher: "Publisher"
        case .serif: "Serif"
        case .sans: "Sans"
        case .dyslexia: "Dyslexia"
        case .arabic: "Arabic"
        }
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
