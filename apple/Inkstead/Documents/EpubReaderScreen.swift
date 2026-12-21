// SPDX-License-Identifier: GPL-3.0-or-later

import Observation
import os
import SwiftUI
import UIKit

/// Read with the publication on the same background task, before presenting the book.
struct EpubOpeningState {
    let title: String
    let position: EpubPosition?
    let highlights: [DocHighlight]
    let bookmarks: [DocumentBookmark]

    init(_ backend: DocumentBackend) {
        title = backend.title()
        position = backend.epubPosition()
        highlights = (try? backend.highlights()) ?? []
        bookmarks = backend.bookmarks().filter { $0.href != nil }
    }
}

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
    private(set) var failure: EpubOpenFailure?
    var activeHighlight: DocHighlight?
    var searchQuery = ""
    private(set) var searchHits: [DocSearchHit] = []
    var toast: String? {
        didSet { if toast != oldValue { toastSeconds = nil } }
    }
    /// How long the toast stays: 3 s for Copy; nil is the usual hold.
    var toastSeconds: Double?
    var errorMessage: String?
    /// The words selected on the page; the selection bar shows while there are some.
    var selection: EpubSelection?
    /// Where the highlight editor and Look up point: the words, or the highlight tapped (the page's space).
    var anchorFrame: CGRect?
    /// Clip to note: the words waiting for Send to… to pick a note.
    var clipping: EpubSelection?
    /// Bumped by "Search the book": the reader opens the search panel.
    var searchRequest = 0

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

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored weak var navigator: EpubNavigating?
    // A throttled scroll update must never overtake the final position on close.
    @ObservationIgnored private let positionQueue = DispatchQueue(label: "org.inkstead.epub.position", qos: .utility)
    @ObservationIgnored private var closing = false
    @ObservationIgnored private var lastPositionWrite = Date.distantPast
    @ObservationIgnored private var lastSave = Date()
    @ObservationIgnored private var searchTask: Task<Void, Never>?

    init(library: LibraryBackend, backend: DocumentBackend, fileURL: URL, appDark: Bool, darkPages: Bool, defaults: UserDefaults = .standard,
         opening: EpubOpeningState? = nil) {
        self.library = library
        self.backend = backend
        self.defaults = defaults
        self.fileURL = fileURL
        path = backend.path
        let initial = opening ?? EpubOpeningState(backend)
        title = initial.title.isEmpty ? LibraryPath.stem(backend.path) : initial.title
        initialPosition = initial.position
        let book = Self.settingsKey(backend.path)
        fontScale = Self.initialFontScale(book: book, defaults: defaults)
        // DOC-08: the theme follows the app's until the reader picks one.
        theme = Self.storedTheme(book: book, defaults: defaults)
        self.appDark = appDark
        self.darkPages = darkPages
        scroll = defaults.flag(book + ".scroll", default: defaults.bool(forKey: "epub.scroll"))
        layout = Self.storedLayout(book: book, defaults: defaults)
        highlights = initial.highlights
        bookmarks = initial.bookmarks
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

    /// "1 · Shadows and water" as ("1", "Shadows and water"). Pure, and nonisolated: EpubPlace reads chapters off the
    /// main actor (Swift 6).
    nonisolated static func splitNumber(_ title: String) -> (number: String?, rest: String) {
        let digits = title.prefix { $0.isNumber }
        guard !digits.isEmpty else { return (nil, title) }
        let rest = title.dropFirst(digits.count).drop { $0 == " " || $0 == "·" || $0 == "." || $0 == ":" }
        guard !rest.isEmpty, rest.count < title.count - digits.count else { return (nil, title) }
        return (String(digits), String(rest))
    }

    nonisolated static func bare(_ href: String) -> String {
        href.split(separator: "#", maxSplits: 1).first.map(String.init) ?? href
    }

    nonisolated static func sameFile(_ a: String, _ b: String) -> Bool {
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

    static func initialFontScale(book: String, defaults: UserDefaults) -> Double {
        let key = book + ".font"
        if let stored = defaults.object(forKey: key) as? Double, stored.isFinite {
            return min(max(stored, 0.5), 3)
        }
        let initial = DocumentPreferences.bookFontScale(in: defaults)
        defaults.set(initial, forKey: key)
        return initial
    }

    private func remember() {
        let book = Self.settingsKey(path)
        defaults.set(fontScale, forKey: book + ".font")
        for prefix in [book, "epub"] {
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

    func publicationFailed(_ reason: EpubOpenFailure) {
        failure = reason
    }

    func locationChanged(_ position: EpubPosition, page: Int?, chapter: String?) {
        self.position = position
        self.page = page
        if let chapter { self.chapter = chapter }
        // The live position goes to the core often; the `.md` is written on
        // close and at most every 5 minutes (Q-DOC-8), which `save()` decides.
        guard !closing else { return }
        if Date().timeIntervalSince(lastPositionWrite) > 3 {
            lastPositionWrite = Date()
            let document = UncheckedSendable(backend)
            positionQueue.async { try? document.value.setEpubPosition(position) }
        }
        if Date().timeIntervalSince(lastSave) > 300 { saveNow() }
    }

    func selectionChanged(_ selection: EpubSelection?) {
        guard self.selection != selection else { return }
        self.selection = selection
        if selection != nil { footnote = nil }
    }

    func highlightTapped(id: String, frame: CGRect?) {
        guard let highlight = highlights.first(where: { $0.id == id }) else { return }
        anchorFrame = frame
        activeHighlight = highlight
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
        // A tap with words selected takes the selection away; the bars stay as they are.
        if selection != nil { return }
        if footnote != nil {
            footnote = nil
            return
        }
        middleTaps += 1
    }

    // MARK: Highlights

    /// Returns whether the change is in the file; on failure `errorMessage` says why.
    @discardableResult
    func update(_ highlight: DocHighlight, color: String? = nil, note: String? = nil) -> Bool {
        do {
            try write(highlight, color: color, note: note)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private func write(_ highlight: DocHighlight, color: String?, note: String?) throws {
        try backend.updateHighlight(id: highlight.id, color: color, note: note, fallback: highlight)
        reloadHighlights()
        if activeHighlight?.id == highlight.id { activeHighlight = highlights.first { $0.id == highlight.id } }
    }

    /// Notes typed in the highlight sheet that couldn't be saved: the sheet shows them again (#1224).
    @ObservationIgnored var noteDrafts = HighlightNoteDrafts()

    /// Saves the note typed in the highlight sheet (#1224). "Note saved" shows only once the note is in the file; a
    /// failed save returns its message for the sheet to show, and keeps the note for the next time the sheet opens.
    /// nil: saved, or nothing to save.
    @discardableResult
    func saveNote(_ highlight: DocHighlight, note: String, loaded: String) -> String? {
        guard note != loaded else {
            noteDrafts.clear(highlight.id)
            return nil
        }
        do {
            try write(highlight, color: nil, note: note)
        } catch {
            noteDrafts.keep(note, for: highlight.id)
            return error.localizedDescription
        }
        noteDrafts.clear(highlight.id)
        toast = note.isEmpty ? nil : L10n.tr("Note saved")
        return nil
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
        guard !closing else { return }
        lastSave = Date()
        // Off the main thread: the core may be busy syncing, and a tap
        // right after closing must not wait for it (item 14c).
        let position = position
        let document = UncheckedSendable(backend)
        positionQueue.async {
            let backend = document.value
            if let position { try? backend.setEpubPosition(position) }
            try? backend.save()
        }
    }

    /// Like `saveNow`, and puts the reading position in `Book.epub.md`; when the reader closes.
    func closeNow() {
        guard !closing else { return }
        closing = true
        lastSave = Date()
        let position = position
        let document = UncheckedSendable(backend)
        positionQueue.async {
            let backend = document.value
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

/// Opens an EPUB from the library. While it opens, and when it can't, the title bar names the book (flow 4: the
/// opening card, epub-drm).
struct EpubReaderScreen: View {
    let path: String
    let library: LibraryBackend
    var origin: String?
    let onClose: () -> Void

    @State private var model: EpubReaderModel?
    @State private var failed = false
    @Environment(\.inkColors) private var colors
    @Environment(\.colorScheme) private var scheme

    /// A4-4: Back names where it goes: the folder, or Library from the root.
    private var backTitle: Text { origin.map { Text(verbatim: $0) } ?? Text("Library") }
    private var bookName: String { LibraryPath.stem(path) }

    var body: some View {
        Group {
            if let model {
                EpubReaderView(model: model, backTitle: backTitle, onClose: close)
            } else {
                NavigationStack {
                    Group {
                        if failed {
                            EpubFailureCard(book: bookName, reason: .damaged, onClose: onClose)
                        } else {
                            opening
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(colors.surface)
                    .navigationBarTitleDisplayMode(.inline)
                    .navigationBarBackButtonHidden(true)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            DocBarButton(text: backTitle, id: "epub.back", action: onClose) {
                                Image(systemName: "chevron.backward").font(.body.weight(.semibold))
                            }
                        }
                        ToolbarItem(placement: .principal) {
                            Text(verbatim: bookName)
                                .font(.headline)
                                .foregroundStyle(colors.onSurface)
                                .lineLimit(1)
                                .accessibilityAddTraits(.isHeader)
                                .accessibilityIdentifier("epub.state.title")
                        }
                    }
                }
            }
        }
        .task { await open() }
    }

    /// "Opening A Short History of Timekeeping" over a quiet spinner.
    private var opening: some View {
        VStack(spacing: Tokens.Spacing.s2) {
            Text("Opening \(bookName)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .multilineTextAlignment(.center)
            ProgressView()
                .tint(colors.accent)
        }
        .padding(Tokens.Spacing.s4)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
        .padding(Tokens.Spacing.s6)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("epub.opening")
    }

    private func open() async {
        guard model == nil, !failed else { return }
        let library = library
        let path = path
        let result: Result<(DocumentBackend, URL, EpubOpeningState), Error> = await Task.detached(priority: .userInitiated) {
            do {
                guard let documents = library.documents else { throw DocumentError.unsupported }
                let backend = try documents.openDocument(path)
                guard let url = library.fileURL(for: path) else { throw StubError.notFound(path) }
                return .success((backend, url, EpubOpeningState(backend)))
            } catch {
                return .failure(error)
            }
        }.value
        switch result {
        case .success(let (backend, url, opening)):
            let settings = AppSettings.shared
            model = EpubReaderModel(
                library: library, backend: backend, fileURL: url,
                appDark: (settings.theme.colorScheme ?? scheme) == .dark, darkPages: settings.darkPages, opening: opening
            )
        case .failure(let error):
            // The error names the core's types; it goes to the log, never on screen.
            Self.log.error("ePub did not open: \(error.localizedDescription, privacy: .private)")
            failed = true
        }
    }

    private static let log = Logger(subsystem: "org.inkstead.app", category: "documents")

    private func close() {
        model?.closeNow()
        onClose()
    }
}

/// A book that can't be opened, by name, with why in plain words and what to do instead (epub-drm). A damaged file
/// gets the same card with "The file is damaged".
struct EpubFailureCard: View {
    let book: String
    let reason: EpubOpenFailure
    let onClose: () -> Void

    @Environment(\.inkColors) private var colors

    private var identifier: String {
        switch reason {
        case .drm: "epub.drm"
        case .damaged: "epub.damaged"
        case .noReader: "epub.unavailable"
        }
    }

    var body: some View {
        ContentUnavailableView {
            Label {
                Text("\("“\(book)”") can't be opened")
            } icon: {
                Image(systemName: reason == .drm ? "lock" : "exclamationmark.triangle")
            }
            .accessibilityIdentifier(identifier)
        } description: {
            VStack(spacing: Tokens.Spacing.s2) {
                switch reason {
                case .drm:
                    Text("It is protected with DRM by the store it came from. Inkstead can only open ePub files without DRM.")
                    Text("Read it in the store's app, or import a copy without DRM.")
                case .damaged:
                    Text("The file is damaged: Inkstead couldn't read it.")
                    Text("If you have the file somewhere else, import it again.")
                case .noReader:
                    Text("This build of Inkstead has no ePub reader")
                }
            }
        } actions: {
            // iPhone: full width (the design's stacked button).
            InkButton("Close", action: onClose)
                .frame(maxWidth: 360)
                .accessibilityIdentifier("epub.state.close")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.surface)
    }
}

/// A flashcard on its way from the words, with the chapter it names as its source.
struct EpubCardPick: Identifiable {
    let id = UUID()
    let draft: FlashcardDraft
    let href: String?
}

/// The EPUB reader (flow 4, ePub A1 to A3): the system title bar (Liquid Glass on iOS 26) with the book over the
/// chapter, the book, and the progress and time left at the bottom. From 560 pt wide the tools are in the title bar
/// (A4-1, the open Duo too); below it in the "Reader tools" bottom bar. The middle of the page hides the bars for
/// calm reading, with the book and chapter in a running head. Selected words get the selection bar (the system edit
/// menu stays off); the highlight editor, Look up and Text and display pop over on iPad and are sheets on iPhone.
struct EpubReaderView: View {
    @Bindable var model: EpubReaderModel
    let backTitle: Text
    let onClose: () -> Void

    @Environment(\.workspacePane) private var workspacePane
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var showsContents = false
    @State private var showsTypography = false
    @State private var showsSearch = false
    @State private var showsInkMargin = false
    @State private var inkMargin: EpubInkMarginController?
    @State private var contentsTab: EpubSidebarTab = .contents
    @State private var showsHint = false
    @State private var lookUp: LookUpTerm?
    @State private var flashcard: EpubCardPick?
    /// The reader's own width: the layout follows the space it has, not the size class (A4-1).
    @State private var width: CGFloat = 0
    @State private var bookSize: CGSize = .zero
    /// A left hand gets the contents panel on the other side (flow 11).
    @State private var hand = WritingHandSetting.shared
    @Environment(\.layoutDirection) private var direction
    @Environment(\.inkColors) private var colors
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    /// On the open iPhone Duo: where the hinge is. Nothing of the reader's own sits on it.
    @Environment(\.foldOffset) private var foldOffset
    /// Absent in previews.
    @Environment(LibraryStore.self) private var store: LibraryStore?

    /// A4-1: the iPhone layout below 560 pt (iPhone, Slide Over, a third of Split View, the folded Duo).
    private var isNarrow: Bool { width > 0 ? width < 560 : sizeClass == .compact }
    private var panelTrails: Bool { HandLayout.panelTrails(hand: hand.hand, rightToLeft: direction == .rightToLeft) }
    private var barsHidden: Bool { model.chromeHidden }
    @State private var readerFiles: LumenReaderFiles?

    private var fileRequest: LumenReaderFiles.Request? {
        guard lumen else { return nil }
        return LumenReaderFiles.Request(store: store, library: model.library, path: model.path,
                                        annotations: model.highlights.count, bookmarks: model.bookmarks.count)
    }

    private var currentFiles: LumenReaderFiles? {
        readerFiles?.request == fileRequest ? readerFiles : nil
    }

    private var lumen: Bool { LumenEpub.isOn }

    private var contentsPanel: some View {
        EpubContentsPanel(model: model, tab: $contentsTab, onSearch: openSearch) {
            withInkAnimation(Tokens.Motion.panel) { showsContents = false }
        }
        // Wider at the accessibility sizes, so its rows wrap less (UI-21: the sidebar widens).
        .frame(width: typeSize.isAccessibilitySize ? 460 : 360)
        .transition(.inkSlide(HandLayout.panelEdge(hand: hand.hand, rightToLeft: direction == .rightToLeft), Tokens.Motion.panel))
    }
    private var chrome: Color { model.pageTheme.background }
    private var ink: Color { model.pageTheme.text }
    private var muted: Color { model.pageTheme.text.opacity(0.62) }
    private var pageIsDark: Bool { model.pageTheme == .dark || model.pageTheme == .black }

    var body: some View {
        NavigationStack {
            readerBody
                .navigationBarTitleDisplayMode(.inline)
                .navigationBarBackButtonHidden(true)
                .toolbar { if !lumen { classicTitleBarItems } }
                .toolbar(lumen || barsHidden ? .hidden : .visible, for: .navigationBar)
                .toolbar(lumen || barsHidden || !isNarrow ? .hidden : .visible, for: .bottomBar)
                // The bars take the page's light or dark, so a sepia or black page has a bar to match (ePub A1).
                .toolbarColorScheme(pageIsDark ? .dark : .light, for: .navigationBar, .bottomBar)
                .modifier(EpubBarFill(color: chrome))
                .statusBarHidden(barsHidden)
                // Search in its own panel from the trailing edge (the side-panel element; a sheet on iPhone).
                .inspector(isPresented: $showsSearch) {
                    EpubSearchPanel(model: model) {
                        if isNarrow { showsSearch = false }
                    } onClose: {
                        withInkAnimation(Tokens.Motion.panel) { showsSearch = false }
                    }
                    .inspectorColumnWidth(min: 320, ideal: 380, max: 440)
                    .presentationDetents([.medium, .large])
                    .inkThemed()
                }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .sheet(isPresented: Binding(get: { showsContents && isNarrow }, set: { showsContents = $0 })) {
            EpubContentsPanel(model: model, tab: $contentsTab, onSearch: openSearch) { showsContents = false }
                .presentationDetents([.medium, .large])
                .inkThemed()
        }
        // Clip to note: Send to… with the notes opened lately first and New note… in the book's folder.
        .sheet(item: $model.clipping) { clip in
            NavigationStack {
                NotePicker(library: model.library, title: "Send to…", newNoteFolder: LibraryPath.parent(model.path)) { path in
                    model.clipping = nil
                    model.clip(clip, toNote: path)
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        InkBarButton("Cancel") { model.clipping = nil }
                    }
                }
            }
            .inkThemed()
        }
        .sheet(item: $flashcard) { pick in
            FlashcardSheet(draft: pick.draft, source: model.sourceLine(href: pick.href)) { front, back in
                model.addFlashcard(front: front, back: back, href: pick.href)
            }
            .inkThemed()
        }
        .inkAlert(
            Text("Something went wrong"),
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } }),
            message: Text(verbatim: model.errorMessage ?? ""),
            actions: [InkAlertAction(Text("OK"), role: .cancel)]
        )
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                model.saveNow()
                inkMargin?.saveNow()
            }
        }
        .onDisappear {
            model.saveNow()
            inkMargin?.saveNow()
        }
        .task(id: fileRequest) {
            guard let request = fileRequest else { readerFiles = nil; return }
            let result = await LumenReaderFiles.read(request, in: model.library)
            guard !Task.isCancelled, request == fileRequest else { return }
            readerFiles = result
        }
        .onChange(of: model.position?.href) { _, _ in
            syncInkMarginChapter()
        }
        // `auto` follows the app's theme and the dark-pages setting live.
        .onChange(of: appDark, initial: true) { _, dark in model.appDark = dark }
        .onChange(of: AppSettings.shared.darkPages, initial: true) { _, on in model.darkPages = on }
        .onChange(of: store?.remoteDocument) { _, change in
            guard let change, change.concerns(model.path) || change.concerns(model.path + ".md") else { return }
            model.pullRemoteChanges()
        }
        .onChange(of: model.middleTaps) { _, _ in
            guard !showsTypography, !showsContents, model.selection == nil else { return }
            withInkAnimation(Tokens.Motion.bar) {
                model.chromeHidden.toggle()
                showsHint = model.chromeHidden
            }
        }
        // Search the book (Look up, the selection's More) opens the search panel with the words.
        .onChange(of: model.searchRequest) { _, _ in
            showsContents = false
            withInkAnimation(Tokens.Motion.panel) { showsSearch = true }
        }
        .task(id: showsHint) {
            guard showsHint else { return }
            try? await Task.sleep(for: .seconds(3))
            withInkAnimation(Tokens.Motion.bar) { showsHint = false }
        }
        .task(id: model.toast) {
            guard model.toast != nil else { return }
            if let seconds = model.toastSeconds { try? await Task.sleep(for: .seconds(seconds)) } else { await InkMotion.toastHold() }
            guard !Task.isCancelled else { return }
            withInkExit(Tokens.Motion.toast) { model.toast = nil }
        }
    }

    private var appDark: Bool { (AppSettings.shared.theme.colorScheme ?? scheme) == .dark }

    private var readerBody: some View {
        VStack(spacing: 0) {
            if lumen, !barsHidden { lumenHeader }
            if barsHidden {
                runningHead
                    .transition(.inkFade)
            }
            HStack(spacing: 0) {
                if showsContents && !isNarrow && !panelTrails {
                    contentsPanel
                    Rectangle().fill(colors.outline).frame(width: 1)
                }
                book
                if showsInkMargin && !isNarrow, let inkMargin {
                    Rectangle().fill(colors.outline).frame(width: 1)
                    EpubInkMarginPanel(controller: inkMargin) {
                        withInkAnimation(Tokens.Motion.panel) { showsInkMargin = false }
                    }
                    .frame(width: typeSize.isAccessibilitySize ? 420 : 340)
                    .transition(.inkSlide(.trailing, Tokens.Motion.panel))
                }
                if showsContents && !isNarrow && panelTrails {
                    Rectangle().fill(colors.outline).frame(width: 1)
                    contentsPanel
                }
            }
            progressBar
            if lumen, isNarrow, !barsHidden { lumenPhoneTools }
        }
        .background(chrome)
    }

    // MARK: The book

    /// Where a popover from the words points: the words or the highlight, else the upper middle of the page.
    private var popoverAnchor: CGRect {
        if let frame = model.anchorFrame, frame.width > 0 || frame.height > 0 { return frame }
        return CGRect(x: bookSize.width / 2 - 1, y: bookSize.height / 3, width: 2, height: 2)
    }

    private var book: some View {
        ZStack(alignment: .bottom) {
            if let failure = model.failure {
                EpubFailureCard(book: model.title, reason: failure, onClose: onClose)
            } else {
                EpubNavigatorRepresentable(model: model)
                    .ignoresSafeArea(edges: .bottom)
                    .accessibilityAction(named: barsHidden ? Text("Show controls") : Text("Hide controls")) {
                        withInkAnimation(Tokens.Motion.bar) { model.chromeHidden.toggle() }
                    }
                    .accessibilityIdentifier("epub.book")
            }
            if let selection = model.selection, model.failure == nil {
                GeometryReader { proxy in
                    let barWidth = min(720, proxy.size.width - 2 * Tokens.Spacing.s4)
                    SelectionMenu(
                        model: model,
                        onLookUp: { text in
                            model.anchorFrame = model.selection?.frame
                            lookUp = LookUpTerm(text: text)
                        },
                        onFlashcard: { text, _ in
                            flashcard = EpubCardPick(draft: FlashcardDraft(back: text, page: 0), href: model.selection?.href)
                        }
                    )
                    .frame(width: barWidth)
                    .fixedSize(horizontal: false, vertical: true)
                    .position(EpubPlace.barCenter(
                        selection: selection.frame, in: proxy.size, barWidth: barWidth,
                        barHeight: typeSize.isAccessibilitySize ? 200 : 128, narrow: isNarrow
                    ))
                }
                .transition(.inkFade)
            }
            bottomBars
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { bookSize = $0 }
        .inkAnimation(Tokens.Motion.select, value: model.selection == nil)
        // The highlight editor and Look up pop from the words on iPad; on iPhone they are sheets (popover and
        // look-up-card elements).
        .popover(item: $model.activeHighlight, attachmentAnchor: .rect(.rect(popoverAnchor))) { highlight in
            EpubHighlightSheet(model: model, highlight: highlight)
                .frame(idealWidth: 380, idealHeight: 560)
                .presentationCompactAdaptation(.sheet)
                .inkThemed()
        }
        .popover(item: $lookUp, attachmentAnchor: .rect(.rect(popoverAnchor))) { term in
            LookUpView(term: term.text, model: model)
                .frame(idealWidth: 400, idealHeight: 520)
                .presentationCompactAdaptation(.sheet)
        }
    }

    /// The footnote card, the toast and the hint over the bottom of the page; on the open Duo in the half after the
    /// hinge.
    private var bottomBars: some View {
        VStack(spacing: Tokens.Spacing.s3) {
            if let footnote = model.footnote {
                EpubFootnoteCard(model: model, footnote: footnote)
                    .transition(.inkSlide(.bottom))
            }
            if let toast = model.toast {
                ToastBar(toast: LibraryToast(message: toast)) { model.toast = nil }
                    .transition(.inkSlide(.bottom))
            }
            if showsHint, barsHidden, model.footnote == nil, lumen {
                LumenEpubHint(text: Text("Tap the middle of the page for controls")) {
                    withInkAnimation(Tokens.Motion.bar) { showsHint = false }
                }
                .transition(.inkFade)
            } else if showsHint, barsHidden, model.footnote == nil {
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
        .inFoldHalf()
        .inkAnimation(Tokens.Motion.bar, value: model.footnote)
    }

    // MARK: Title bar (the toolbar element: native, Liquid Glass on iOS 26)

    private var lumenHeader: some View {
        LumenReaderHeader {
            backButton
        } title: {
            if !isNarrow { contentsButton }
            LumenEpubTitle(title: model.title,
                           subtitle: LumenEpub.subtitle(chapter: model.chapterLine, author: isNarrow ? nil : model.author),
                           centred: isNarrow, colors: barColors)
                .accessibilityIdentifier("epub.title")
                .beforeFold()
        } actions: {
            searchButton
            typographyButton
            if !isNarrow {
                bookmarkButton
                highlightsButton
            }
            moreMenu
        }
        .environment(\.inkColors, barColors)
        .environment(\.colorScheme, pageIsDark ? .dark : .light)
    }

    private var lumenPhoneTools: some View {
        HStack(spacing: 0) {
            contentsButton
            bookmarkButton
            highlightsButton
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 52)
        .lumenGlass(in: Capsule())
        .environment(\.inkColors, barColors)
        .environment(\.colorScheme, pageIsDark ? .dark : .light)
    }

    /// Highlights and notes, in the bar under the Lumen look (the same panel as More's first line).
    private var highlightsButton: some View {
        DocBarButton(label: "Highlights and notes", id: "epub.highlights",
                     isOn: showsContents && contentsTab == .highlights) {
            if showsContents && contentsTab == .highlights {
                withInkAnimation(Tokens.Motion.panel) { showsContents = false }
            } else {
                openContents(.highlights)
            }
        } content: {
            Image(systemName: "highlighter")
        }
        .environment(\.inkColors, barColors)
    }

    @ToolbarContentBuilder
    private var classicTitleBarItems: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarLeading) {
            backButton
            // The open Duo: the title ends before the hinge instead of sitting on it in the middle.
            if foldOffset != nil {
                titleView.beforeFold()
            }
        }
        if foldOffset == nil {
            ToolbarItem(placement: .principal) {
                titleView
            }
        }
        if !isNarrow {
            ToolbarItemGroup(placement: .topBarTrailing) {
                contentsButton
                searchButton
                typographyButton
                bookmarkButton
                moreMenu
            }
        } else {
            // The iPhone's "Reader tools" bar (epub-phone).
            ToolbarItemGroup(placement: .bottomBar) {
                contentsButton
                Spacer()
                searchButton
                Spacer()
                typographyButton
                Spacer()
                bookmarkButton
                Spacer()
                moreMenu
            }
        }
    }

    /// The bar's buttons on the page's light or dark (ePub A1).
    private var barColors: Tokens.Color {
        pageIsDark == appDark ? colors : Tokens.Theme.current(pageIsDark ? .dark : .light).colors
    }

    /// Back names where it goes: the folder, or Library from the root (A4-4).
    private var backButton: some View {
        let library = lumen && LumenFlags.shared.shell ? workspacePane?.onLibrary : nil
        return DocBarButton(text: library == nil ? backTitle : Text(verbatim: WSL.tr("Library")), id: "epub.back",
                            action: library ?? onClose) {
            Image(systemName: "chevron.backward").font(.body.weight(.semibold))
        }
        .environment(\.inkColors, barColors)
    }

    /// The book (the context line) over the chapter (the title), as the toolbar element has them. The title wraps at
    /// large text sizes; it never shrinks.
    private var titleView: some View {
        VStack(alignment: foldOffset == nil ? .center : .leading, spacing: 0) {
            if let line = model.chapterLine {
                Text(verbatim: model.title)
                    .font(.caption)
                    .foregroundStyle(barColors.onSurfaceMuted)
                    .lineLimit(1)
                Text(verbatim: line)
                    .font(.headline)
                    .foregroundStyle(barColors.onSurface)
                    .lineLimit(2)
                    .multilineTextAlignment(foldOffset == nil ? .center : .leading)
            } else {
                Text(verbatim: model.title)
                    .font(.headline)
                    .foregroundStyle(barColors.onSurface)
                    .lineLimit(2)
                    .multilineTextAlignment(foldOffset == nil ? .center : .leading)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("epub.title")
    }

    private var contentsButton: some View {
        DocBarButton(label: "Contents", id: "epub.contents", isOn: showsContents) {
            withInkAnimation(Tokens.Motion.panel) {
                if showsContents {
                    showsContents = false
                } else {
                    contentsTab = .contents
                    showsContents = true
                }
            }
        } content: {
            Image(systemName: "list.bullet")
        }
        .environment(\.inkColors, barColors)
    }

    private var searchButton: some View {
        DocBarButton(label: "Search in this book", id: "epub.search", isOn: showsSearch) {
            withInkAnimation(Tokens.Motion.panel) { showsSearch.toggle() }
        } content: {
            Image(systemName: "magnifyingglass")
        }
        .keyboardShortcut("f", modifiers: .command)
        .environment(\.inkColors, barColors)
    }

    /// Aa: Text and display, a popover on iPad and a sheet with detents on iPhone (epub-reader-settings element).
    private var typographyButton: some View {
        DocBarButton(label: "Text and display", id: "epub.typography", isOn: showsTypography) {
            showsTypography = true
        } content: {
            Image(systemName: "textformat.size")
        }
        .environment(\.inkColors, barColors)
        .popover(isPresented: $showsTypography, arrowEdge: isNarrow ? .bottom : .top) {
            // The panel reports its own height, so the popover hugs it and only scrolls when the window is too
            // short for it.
            EpubTypographyPanel(model: model)
                .frame(minWidth: 340, idealWidth: 380)
                .presentationCompactAdaptation(.sheet)
                .presentationDetents([.medium, .large])
                .inkThemed()
        }
    }

    private var bookmarkButton: some View {
        let on = model.currentBookmark != nil
        return DocBarButton(text: on ? Text("Remove bookmark") : Text("Bookmark this page"), id: "epub.bookmark") {
            model.toggleBookmark()
        } content: {
            Image(systemName: on ? "bookmark.fill" : "bookmark")
                .foregroundStyle(on ? barColors.accent : barColors.onSurface)
        }
        .accessibilityAddTraits(on ? .isSelected : [])
        .keyboardShortcut("d", modifiers: .command)
        .environment(\.inkColors, barColors)
    }

    /// Opens `Book.epub.md` in place of the reader, when it exists (P7: it opens to read).
    private var openNotesFile: (() -> Void)? {
        guard let store else { return nil }
        let notes = lumen ? currentFiles?.notes : try? store.backend?.item(model.path + ".md")
        guard let entry = notes else { return nil }
        return {
            onClose()
            store.open(entry, from: model.title)
        }
    }

    /// More, in the design's order (epub-more): Highlights and notes, Search in book, Text and display, then Open
    /// annotations. On iPhone the same system menu (A4-2) with the iPad-only line under it.
    private var moreMenu: some View {
        InkMenuButton {
            if lumen { LumenReaderTabActions(close: onClose) }
            InkMenuItemButton { openContents(.highlights) } label: {
                Label("Highlights and notes", systemImage: "highlighter")
            }
            .accessibilityIdentifier("epub.more.highlights")
            InkMenuItemButton { openSearch() } label: {
                Label("Search in book", systemImage: "magnifyingglass")
            }
            .accessibilityIdentifier("epub.more.search")
            InkMenuItemButton { showsTypography = true } label: {
                Label("Text and display", systemImage: "textformat.size")
            }
            .accessibilityIdentifier("epub.more.display")
            if !isNarrow {
                InkMenuItemButton(action: toggleInkMargin) {
                    Label(
                        "Ink notes beside the text",
                        systemImage: showsInkMargin ? "checkmark" : "pencil.tip.crop.circle"
                    )
                }
                .accessibilityIdentifier("epub.more.inkNotes")
            }
            if let openNotesFile {
                Divider()
                InkMenuItemButton(action: openNotesFile) {
                    Label("Open annotations", systemImage: "doc.text")
                }
                .accessibilityIdentifier("epub.more.annotations")
            }
            if isNarrow {
                Section {
                    Text("Ink notes beside the text are on iPad.")
                }
            }
        } label: {
            InkIconView(icon: .more, size: 20)
                .foregroundStyle(barColors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("More"))
        .accessibilityIdentifier("epub.more")
    }

    private func openContents(_ tab: EpubSidebarTab) {
        showsSearch = false
        withInkAnimation(Tokens.Motion.panel) {
            contentsTab = tab
            showsContents = true
        }
    }

    private func openSearch() {
        showsContents = false
        withInkAnimation(Tokens.Motion.panel) { showsSearch = true }
    }

    private func toggleInkMargin() {
        if showsInkMargin {
            inkMargin?.saveNow()
            withInkAnimation(Tokens.Motion.panel) { showsInkMargin = false }
            return
        }
        if inkMargin == nil {
            inkMargin = EpubInkMarginController(library: model.library, bookPath: model.path)
        }
        syncInkMarginChapter()
        withInkAnimation(Tokens.Motion.panel) { showsInkMargin = true }
    }

    private func syncInkMarginChapter() {
        guard let inkMargin else { return }
        inkMargin.selectChapter(href: model.position?.href, title: model.chapterLine ?? model.title)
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
    @ViewBuilder
    private var progressBar: some View {
        if lumen {
            lumenProgressBar
        } else {
            classicProgressBar
        }
    }

    /// The Lumen progress line (board `eprog`): a 4 pt bar in the page's own ink, at most 520 wide (330 on iPhone),
    /// and the line under it in medium 12.5. Tapping the bar still goes there; it fills from the book's first side.
    private var lumenProgressBar: some View {
        let progression = model.position?.progression ?? 0
        let strong = contrast == .increased
        return VStack(spacing: 8) {
            LumenEpubProgressBar(progression: progression, rightToLeft: model.isRightToLeft,
                                 track: ink.opacity(strong ? 0.26 : 0.14), fill: ink.opacity(strong ? 1 : 0.65))
                .frame(height: 4)
            Text(verbatim: progressLine(progression))
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(ink.opacity(strong ? 1 : 0.78))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .environment(\.layoutDirection, model.isRightToLeft ? .rightToLeft : .leftToRight)
        }
        .frame(maxWidth: LumenEpub.progressWidth(isNarrow: isNarrow), minHeight: 44)
        .overlay {
            GeometryReader { proxy in
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onEnded { value in
                        let x = min(max(0, value.location.x / max(1, proxy.size.width)), 1)
                        model.navigator?.go(toProgression: model.isRightToLeft ? 1 - x : x)
                    })
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .accessibilityElement(children: .ignore)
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
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.bottom, isNarrow ? 4 : 12)
        .background(chrome)
    }

    private var classicProgressBar: some View {
        let progression = model.position?.progression ?? 0
        return VStack(spacing: Tokens.Spacing.s2) {
            GeometryReader { proxy in
                // Drawn and read in screen points, so the book's direction decides once: an Arabic book fills from
                // the right, a left-to-right book from the left, in any app language (UI-08.6).
                ZStack(alignment: model.isRightToLeft ? .trailing : .leading) {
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
            .environment(\.layoutDirection, .leftToRight)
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

/// The system's bar fill before iOS 26, in the page's color; from iOS 26 the title bar has none (Liquid Glass,
/// PLATFORM-G).
private struct EpubBarFill: ViewModifier {
    let color: Color

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content
        } else {
            content
                .toolbarBackground(color, for: .navigationBar, .bottomBar)
                .toolbarBackground(.visible, for: .navigationBar, .bottomBar)
        }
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
                InkTapArea { model.footnote = nil } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(width: Tokens.Size.hitTarget, height: 32)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text("Close"))
            }
            Text(verbatim: footnote.text)
                .font(.system(.body, design: .serif))
                .foregroundStyle(colors.onSurface)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            HStack(spacing: Tokens.Spacing.s2) {
                InkButton("Go to notes", variant: .secondary) {
                    model.navigator?.go(toHref: footnote.href)
                    model.footnote = nil
                }
                .accessibilityIdentifier("epub.footnote.go")
                InkButton("Copy", variant: .secondary) {
                    UIPasteboard.general.string = footnote.text
                    model.footnote = nil
                    model.toast = L10n.tr("Copied")
                    model.toastSeconds = ReaderToast.copySeconds
                }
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

/// The book with its cover, how far along the reader is, the chapters with the time each takes, the highlights and
/// the bookmarks (DOC-08, DOC-09). Search has its own panel; the row under the tabs opens it.
struct EpubContentsPanel: View {
    @Bindable var model: EpubReaderModel
    @Binding var tab: EpubSidebarTab
    let onSearch: () -> Void
    let onClose: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(spacing: 0) {
            header
            HStack(spacing: Tokens.Spacing.s1) {
                ForEach(EpubSidebarTab.allCases) { item in
                    InkTapArea { tab = item } label: {
                        Text(item.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(tab == item ? colors.accent : colors.onSurfaceMuted)
                            .padding(.horizontal, Tokens.Spacing.s3)
                            .frame(minHeight: Tokens.Size.hitTarget)
                            .overlay(alignment: .bottom) {
                                Rectangle().fill(tab == item ? colors.accent : .clear).frame(height: 2)
                            }
                            .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(tab == item ? [.isSelected, .isButton] : .isButton)
                    .accessibilityIdentifier("epub.tab.\(item.rawValue)")
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 1).padding(.horizontal, Tokens.Spacing.s4) }
            if tab == .contents {
                searchRow
                chapters
            } else if tab == .highlights {
                notes
            } else {
                bookmarkList
            }
        }
        .background(colors.surface)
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
            InkTapArea(action: onClose) {
                Image(systemName: "xmark")
                    .font(.body.weight(.medium))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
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

    /// "Search in this book": opens the search panel (epub-contents' search link).
    private var searchRow: some View {
        InkTapArea(action: onSearch) {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHidden(true)
                Text("Search in this book")
                    .foregroundStyle(colors.onSurfaceMuted)
                Spacer(minLength: 0)
            }
            .font(.subheadline)
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(minHeight: Tokens.Size.hitTarget)
            .background(Capsule().fill(colors.surfaceSunken))
            .contentShape(Capsule())
        }
        .accessibilityIdentifier("epub.contents.search")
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
        return InkTapArea {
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

    private var bookmarkList: some View {
        List(model.bookmarks) { bookmark in
            InkTapArea(inList: true) {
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
            .listRowBackground(Color.clear)
            .swipeActions {
                InkBarButton("Remove bookmark", systemImage: "bookmark.slash", role: .destructive) { model.remove(bookmark) }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .overlay {
            if model.bookmarks.isEmpty {
                Text("Tap the bookmark in the bar to keep your place")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .multilineTextAlignment(.center)
                    .padding(Tokens.Spacing.s6)
            }
        }
    }

    /// Every highlight and note in book order, with its color, chapter and page (epub-highlights); a row turns to it.
    private var notes: some View {
        List(model.highlightsInBookOrder) { highlight in
            InkTapArea(inList: true) {
                model.navigator?.go(toHighlight: highlight)
                onClose()
            } label: {
                HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(HighlightPalette.entry(for: highlight.color)?.color ?? .yellow)
                        .frame(width: 4)
                        .accessibilityHidden(true)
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
                        if let place = model.placeLine(for: highlight) {
                            Text(verbatim: place)
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                    }
                }
                .wholeRowTappable()
            }
            .listRowBackground(Color.clear)
            .swipeActions {
                InkBarButton("Delete", systemImage: "trash", role: .destructive) { model.delete(highlight) }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .overlay {
            if model.highlights.isEmpty {
                ContentUnavailableView {
                    Label("No notes yet", systemImage: "highlighter")
                } description: {
                    Text("Select text, then tap a color or Add note.")
                }
            }
        }
    }
}

/// Search in a book (epub-search): its own panel from the trailing edge on iPad and a sheet on iPhone, the results
/// grouped by chapter under "4 RESULTS IN 3 CHAPTERS"; a row turns to the words.
struct EpubSearchPanel: View {
    @Bindable var model: EpubReaderModel
    /// A row was picked: on iPhone the sheet goes.
    let onPicked: () -> Void
    let onClose: () -> Void

    @FocusState private var focused: Bool
    @Environment(\.inkColors) private var colors

    private var query: String { model.searchQuery.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Tokens.Spacing.s2) {
                InkSearchField(Text("Search in this book"), text: $model.searchQuery, cancelLabel: Text("Cancel"), focus: $focused,
                               fieldIdentifier: "epub.search.field")
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .onChange(of: model.searchQuery) { _, _ in model.search() }
                InkTapArea(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.body.weight(.medium))
                        .foregroundStyle(colors.onSurface)
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text("Close"))
                .accessibilityIdentifier("epub.search.close")
            }
            .padding(Tokens.Spacing.s4)
            if !query.isEmpty {
                if model.searchHits.isEmpty {
                    Text("No results for “\(query)”")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .multilineTextAlignment(.center)
                        .padding(Tokens.Spacing.s6)
                    Spacer(minLength: 0)
                } else {
                    results
                }
            } else {
                Spacer(minLength: 0)
            }
        }
        .background(colors.surface)
        .accessibilityIdentifier("epub.searchPanel")
        .onAppear { if query.isEmpty { focused = true } }
    }

    /// The hits of one chapter.
    private struct ChapterHits: Identifiable {
        let chapter: String
        let hits: [DocSearchHit]
        var id: String { chapter }
    }

    private var groups: [ChapterHits] {
        let grouped = Dictionary(grouping: model.searchHits) { model.chapterTitle(for: $0.href) ?? ($0.href ?? "") }
        return grouped.keys
            .sorted { (grouped[$0]?.first?.index ?? 0) < (grouped[$1]?.first?.index ?? 0) }
            .map { ChapterHits(chapter: $0, hits: grouped[$0] ?? []) }
    }

    private var results: some View {
        let groups = self.groups
        return List {
            Section {
                EmptyView()
            } header: {
                Text("\(model.searchHits.count) results in \(groups.count) chapters")
                    .textCase(.uppercase)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityIdentifier("epub.search.count")
            }
            // DOC-08: results grouped by chapter.
            ForEach(groups) { group in
                Section {
                    ForEach(group.hits) { hit in
                        InkTapArea(inList: true) {
                            if let href = hit.href { model.navigator?.go(toHref: href) }
                            onPicked()
                        } label: {
                            DocSnippetText(snippet: DocumentSearchPanel.context(hit.snippet), highlight: colors.accent)
                                .font(.subheadline)
                                .foregroundStyle(colors.onSurface)
                                .lineLimit(3)
                                .wholeRowTappable()
                        }
                    }
                } header: {
                    HStack {
                        Text(verbatim: group.chapter)
                        Spacer()
                        Text(verbatim: L10n.number(group.hits.count)).monospacedDigit()
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.vertical, Tokens.Spacing.s1)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

// MARK: - Text and display (ePub A1)

/// The "Aa" panel (epub-reader-settings element): text size on a slider, font, line spacing and margins as S, M and
/// L, justify, hyphenation, columns and scrolling, then the page color with Match app last (DOC-08). Changes apply
/// live behind the panel.
struct EpubTypographyPanel: View {
    @Bindable var model: EpubReaderModel

    @Environment(\.inkColors) private var colors
    /// The content's height, so the popover can size to it.
    @State private var contentHeight: CGFloat = 0
    /// The slider's value while the finger is on it; the book reflows once it lifts.
    @State private var size: Double = 1
    /// The narrowest font or page color card; it grows with the text size, so large text gets fewer, wider cards
    /// rather than cut names.
    @ScaledMetric(relativeTo: .caption) private var cardMinWidth: CGFloat = 62

    var body: some View {
        Group {
            if LumenEpub.isOn {
                lumenPanel
            } else {
                classicPanel
            }
        }
        .frame(idealHeight: contentHeight > 0 ? contentHeight : 640)
        .background(colors.surfaceRaised)
        .accessibilityIdentifier("epub.typographyPanel")
        .onAppear { size = model.fontScale }
        .onChange(of: model.fontScale) { _, scale in size = scale }
    }

    // MARK: Lumen (board epub.js `aaBody`)

    /// The fonts as chips, the size between two round buttons with its value under it, line spacing and margins in
    /// words, the page colours as round swatches, and the switches in one grouped card. The same settings as before.
    private var lumenPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                Text("Text and display")
                    .font(.headline)
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Tokens.Spacing.s2) {
                        ForEach(EpubLayout.Font.allCases) { font in
                            LumenEpubFontChoice(title: Text(font.title), selected: model.layout.font == font) {
                                model.layout.font = font
                            }
                            .accessibilityIdentifier("epub.font.\(font.rawValue)")
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text("Font"))
                VStack(spacing: Tokens.Spacing.s1) {
                    HStack(spacing: Tokens.Spacing.s3) {
                        lumenSizeButton(small: true)
                        InkSlider(
                            Text("Text size"), value: $size, in: EpubTextSize.range, step: EpubTextSize.step,
                            valueText: Text(verbatim: LumenEpub.textSize(size)),
                            onValueEnd: { model.fontScale = EpubTextSize.clamped($0) },
                            labelHidden: true
                        )
                        .accessibilityIdentifier("epub.size")
                        lumenSizeButton(small: false)
                    }
                    Text(verbatim: LumenEpubStrings.tr("Text size \(LumenEpub.textSize(size))"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .monospacedDigit()
                        .accessibilityHidden(true)
                }
                LumenEpubSettingsLabel(text: Text("Line spacing"))
                InkSegmentedControl(Text("Line spacing"), selection: $model.layout.spacing, segments: [
                    InkSegment(EpubLayout.Spacing.tight, Text(verbatim: LumenEpubStrings.tr("Tight"))),
                    InkSegment(EpubLayout.Spacing.normal, Text(verbatim: LumenEpubStrings.tr("Normal"))),
                    InkSegment(EpubLayout.Spacing.loose, Text(verbatim: LumenEpubStrings.tr("Loose"))),
                ])
                .accessibilityIdentifier("epub.spacing")
                LumenEpubSettingsLabel(text: Text("Margins"))
                InkSegmentedControl(Text("Margins"), selection: $model.layout.margins, segments: [
                    InkSegment(EpubLayout.Margins.narrow, Text(verbatim: LumenEpubStrings.tr("Narrow"))),
                    InkSegment(EpubLayout.Margins.normal, Text(verbatim: LumenEpubStrings.tr("Medium"))),
                    InkSegment(EpubLayout.Margins.wide, Text(verbatim: LumenEpubStrings.tr("Wide"))),
                ])
                .accessibilityIdentifier("epub.margins")
                LumenEpubSettingsLabel(text: Text(verbatim: LumenEpubStrings.tr("Theme")))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: cardMinWidth), spacing: Tokens.Spacing.s1)],
                          alignment: .center, spacing: Tokens.Spacing.s2) {
                    ForEach(LumenEpubThemeOrder.themes) { theme in
                        LumenEpubThemeDot(name: Text(theme.title), isOn: model.theme == theme,
                                          action: { model.theme = theme }) { swatch(theme) }
                            .accessibilityIdentifier("epub.theme.\(theme.rawValue)")
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: LumenEpubStrings.tr("Theme")))
                VStack(spacing: 0) {
                    InkToggle("Justify text", isOn: $model.layout.justify)
                        .frame(minHeight: Tokens.Size.hitTarget)
                    Divider()
                    InkToggle("Hyphenation", isOn: $model.layout.hyphenate)
                        .frame(minHeight: Tokens.Size.hitTarget)
                    Divider()
                    InkToggle("Two columns in landscape", isOn: $model.layout.twoColumns)
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .disabled(model.scroll)
                    Divider()
                    InkToggle("Scroll instead of pages", isOn: $model.scroll)
                        .frame(minHeight: Tokens.Size.hitTarget)
                }
                .font(.subheadline)
                .foregroundStyle(colors.onSurface)
                .padding(.horizontal, Tokens.Spacing.s3)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(colors.surfaceSunken))
            }
            .padding(.horizontal, 18)
            .padding(.vertical, Tokens.Spacing.s4)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    /// The smaller and the larger text button either side of the slider (board `btn-gray btn-icon`): a round button
    /// with a small or a large "Aa".
    private func lumenSizeButton(small: Bool) -> some View {
        InkTapArea {
            model.fontScale = EpubTextSize.clamped(model.fontScale + (small ? -EpubTextSize.step : EpubTextSize.step))
        } label: {
            Image(systemName: "textformat.size")
                .font(.system(size: small ? 12 : 18, weight: .semibold))
                .foregroundStyle(colors.onSurface)
                .frame(width: 36, height: 36)
                .background(Circle().fill(colors.surfaceSunken))
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(small ? Text("Smaller text") : Text("Larger text"))
        .accessibilityIdentifier(small ? "epub.size.smaller" : "epub.size.larger")
    }

    // MARK: Classic

    private var classicPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                Text("Text and display")
                    .font(.headline)
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                section("Text size") {
                    HStack(spacing: Tokens.Spacing.s3) {
                        sizeLetter(small: true)
                        InkSlider(
                            Text("Text size"), value: $size, in: EpubTextSize.range, step: EpubTextSize.step,
                            valueText: Text(verbatim: EpubTextSize.percent(size)),
                            onValueEnd: { model.fontScale = EpubTextSize.clamped($0) },
                            labelHidden: true
                        )
                        .accessibilityIdentifier("epub.size")
                        sizeLetter(small: false)
                    }
                }
                section("Font") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: cardMinWidth), spacing: Tokens.Spacing.s2)], spacing: Tokens.Spacing.s2) {
                        ForEach(EpubLayout.Font.allCases) { font in
                            fontCard(font)
                        }
                    }
                }
                row("Line spacing") {
                    InkSegmentedControl(Text("Line spacing"), selection: $model.layout.spacing, segments: [
                        sizeSegment(EpubLayout.Spacing.tight, .small), sizeSegment(EpubLayout.Spacing.normal, .medium),
                        sizeSegment(EpubLayout.Spacing.loose, .large),
                    ])
                    .accessibilityIdentifier("epub.spacing")
                }
                row("Margins") {
                    InkSegmentedControl(Text("Margins"), selection: $model.layout.margins, segments: [
                        sizeSegment(EpubLayout.Margins.narrow, .small), sizeSegment(EpubLayout.Margins.normal, .medium),
                        sizeSegment(EpubLayout.Margins.wide, .large),
                    ])
                    .accessibilityIdentifier("epub.margins")
                }
                VStack(spacing: 0) {
                    InkToggle("Justify text", isOn: $model.layout.justify)
                        .frame(minHeight: Tokens.Size.hitTarget)
                    Divider()
                    InkToggle("Hyphenation", isOn: $model.layout.hyphenate)
                        .frame(minHeight: Tokens.Size.hitTarget)
                    Divider()
                    InkToggle("Two columns in landscape", isOn: $model.layout.twoColumns)
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .disabled(model.scroll)
                    Divider()
                    InkToggle("Scroll instead of pages", isOn: $model.scroll)
                        .frame(minHeight: Tokens.Size.hitTarget)
                }
                .font(.subheadline)
                .foregroundStyle(colors.onSurface)
                section("Page color") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: cardMinWidth), spacing: Tokens.Spacing.s2)],
                              alignment: .leading, spacing: Tokens.Spacing.s2) {
                        ForEach(EpubTheme.pageColorOrder) { theme in
                            themeCard(theme)
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text("Page color"))
                }
            }
            .padding(.horizontal, Tokens.Spacing.s4)
            .padding(.vertical, Tokens.Spacing.s3)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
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

    /// A name with its control on one line; the control goes under the name when they don't fit.
    private func row<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        let control = content()
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Spacing.s3) {
                Text(title).font(.subheadline).foregroundStyle(colors.onSurface)
                Spacer(minLength: Tokens.Spacing.s2)
                control.fixedSize()
            }
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                Text(title).font(.subheadline).foregroundStyle(colors.onSurface)
                control
            }
        }
    }

    /// "S", "M" or "L", read out as Small, Medium or Large.
    private func sizeSegment<Value: Hashable>(_ value: Value, _ size: EpubTextSize.Step) -> InkSegment<Value> {
        switch size {
        case .small: InkSegment(value, Text("S").accessibilityLabel(Text("Small")))
        case .medium: InkSegment(value, Text("M").accessibilityLabel(Text("Medium")))
        case .large: InkSegment(value, Text("L").accessibilityLabel(Text("Large")))
        }
    }

    /// The small and the large "A" either side of the slider; each steps the size by 10 %.
    private func sizeLetter(small: Bool) -> some View {
        InkTapArea {
            model.fontScale = EpubTextSize.clamped(model.fontScale + (small ? -EpubTextSize.step : EpubTextSize.step))
        } label: {
            Text(verbatim: "A")
                .font(.system(size: small ? 14 : 22, weight: .semibold, design: .serif))
                .foregroundStyle(colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(small ? Text("Smaller text") : Text("Larger text"))
        .accessibilityIdentifier(small ? "epub.size.smaller" : "epub.size.larger")
    }

    private func fontCard(_ font: EpubLayout.Font) -> some View {
        let selected = model.layout.font == font
        return InkTapArea { model.layout.font = font } label: {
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
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surface))
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                    .strokeBorder(selected ? colors.accent : colors.outlineStrong, lineWidth: selected ? 2 : 1)
            )
        }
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

    /// A page color by its name; Match app shows the light and the dark page side by side.
    private func themeCard(_ theme: EpubTheme) -> some View {
        let selected = model.theme == theme
        return InkTapArea { model.theme = theme } label: {
            VStack(spacing: Tokens.Spacing.s1) {
                swatch(theme)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.m))
                    .overlay(
                        RoundedRectangle(cornerRadius: Tokens.Radius.m)
                            .strokeBorder(selected ? colors.accent : colors.outlineStrong, lineWidth: selected ? 2 : 1)
                    )
                // "Match app" takes two lines rather than being cut.
                Text(theme.title)
                    .font(.caption)
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .accessibilityLabel(Text(theme.title))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("epub.theme.\(theme.rawValue)")
    }

    @ViewBuilder
    private func swatch(_ theme: EpubTheme) -> some View {
        if theme == .auto {
            HStack(spacing: 0) {
                Text(verbatim: "A")
                    .foregroundStyle(EpubTheme.light.text)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(EpubTheme.light.background)
                Text(verbatim: "a")
                    .foregroundStyle(EpubTheme.dark.text)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(EpubTheme.dark.background)
            }
            .font(.system(.title3, design: .serif))
        } else {
            Text(verbatim: "Aa")
                .font(.system(.title3, design: .serif))
                .foregroundStyle(theme.text)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.background)
        }
    }
}

/// The text size of a book (DOC-08): 50 % to 300 % in 10 % steps.
enum EpubTextSize {
    static let range: ClosedRange<Double> = 0.5...3
    static let step = 0.1

    /// The three sizes line spacing and margins offer.
    enum Step { case small, medium, large }

    /// On the range, rounded to a step.
    static func clamped(_ scale: Double) -> Double {
        min(range.upperBound, max(range.lowerBound, (scale / step).rounded() * step))
    }

    /// "110 %".
    static func percent(_ scale: Double) -> String {
        DocumentUnits.percentLabel(clamped(scale))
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

/// The page colours in the Lumen order (board `th-dot`): Like the app first, then Light, Sepia, Dark and Black.
enum LumenEpubThemeOrder {
    static let themes: [EpubTheme] = [.auto, .light, .sepia, .dark, .black]
}

extension EpubTheme {
    /// The page colors in the design's order: Light, Sepia, Dark, Black, then Match app.
    static let pageColorOrder: [EpubTheme] = [.light, .sepia, .dark, .black, .auto]

    var title: LocalizedStringKey {
        switch self {
        case .auto: "Match app"
        case .light: "Light"
        case .sepia: "Sepia"
        case .dark: "Dark"
        case .black: "Black"
        }
    }

    var background: Color { Color(hex: UInt32(pageHex)) } // ink-content: the reader theme's page color

    var text: Color { Color(hex: UInt32(textHex)) } // ink-content: the reader theme's text color
}

/// The highlight editor in a book (epub-highlight): the same editor as on a PDF. The style first (Highlight or
/// Underline), the five colors as named rows (highlight-colors element), the note, and Delete, Copy, Flashcard and Done
/// pinned at the bottom. A popover from the highlight on iPad, a sheet with detents on iPhone.
struct EpubHighlightSheet: View {
    @Bindable var model: EpubReaderModel
    let highlight: DocHighlight

    @State private var note: String
    @State private var flashcard: EpubCardPick?
    @FocusState private var noteFocused: Bool
    /// The note as the sheet loaded it: only a note typed here is saved.
    private let loadedNote: String
    /// Why the last Done could not save the note; the sheet stays open with the note in it.
    @State private var saveError: String?
    /// Done or Delete closed the sheet: nothing is left to save when it goes.
    @State private var closed = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    init(model: EpubReaderModel, highlight: DocHighlight) {
        self.model = model
        self.highlight = highlight
        // Fresh from the document: another device may have changed the note
        // since the reader loaded its highlights.
        let fresh = model.backend.currentHighlight(id: highlight.id)?.note ?? highlight.note
        loadedNote = fresh
        // A note that couldn't be saved last time comes back, to be saved with Done (#1224).
        _note = State(initialValue: model.noteDrafts.note(for: highlight.id) ?? fresh)
    }

    private var current: DocHighlight { model.highlights.first { $0.id == highlight.id } ?? highlight }
    private var href: String? { EpubPlace.locatorInfo(current.cfi).href }

    var body: some View {
        NavigationStack {
            Form {
                if !current.quote.isEmpty {
                    Section {
                        Text(verbatim: current.quote)
                            .font(.system(.body, design: .serif))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(4)
                    } footer: {
                        Text(verbatim: model.sourceLine(href: href))
                    }
                }
                // Mark A2: the same words as a highlight or an underline. Strikethrough comes with its own page
                // decoration.
                if current.kind == .highlight || current.kind == .underline {
                    Section {
                        InkSegmentedControl(Text(verbatim: CG.tr("Mark as")), selection: Binding(get: { current.kind }, set: { model.setKind(current, $0) }), segments: [
                            InkSegment(DocMarkKind.highlight, Text(verbatim: CG.tr("Highlight"))),
                            InkSegment(DocMarkKind.underline, Text(verbatim: CG.tr("Underline"))),
                        ])
                        .accessibilityIdentifier("epub.highlight.kind")
                    }
                }
                Section("Color") {
                    let entries = HighlightPalette.all
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        InkHighlightColorRow(
                            InkHighlightColor(entry.title, color: entry.color),
                            style: HighlightEditorRules.swatchStyle(for: current.kind),
                            isSelected: HighlightPalette.matches(current.color, entry),
                            position: Text("\(index + 1) of \(entries.count)")
                        ) {
                            model.update(current, color: entry.hex)
                        }
                        .accessibilityIdentifier("epub.highlight.color.\(entry.name.lowercased())")
                    }
                }
                Section {
                    InkTextField(Text("Note"), text: $note, prompt: Text("Add a note"), kind: .multiline, focus: $noteFocused)
                        .accessibilityIdentifier("epub.highlight.note")
                } header: {
                    Text("Note · shows as an icon in the margin")
                } footer: {
                    if let saveError {
                        Text(verbatim: saveError)
                            .foregroundStyle(colors.danger)
                            .accessibilityIdentifier("epub.highlight.noteError")
                    }
                }
            }
            .navigationTitle("Edit highlight")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        }
        .highlightSheetPresentation(noteFocused: noteFocused)
        .onDisappear {
            // A swipe down or a tap outside closes the sheet too: keep what was typed (#1224).
            guard !closed, let error = model.saveNote(current, note: note, loaded: loadedNote) else { return }
            model.errorMessage = error
        }
        .accessibilityIdentifier("epub.highlightEditor")
        .sheet(item: $flashcard) { pick in
            FlashcardSheet(draft: pick.draft, source: model.sourceLine(href: pick.href)) { front, back in
                model.addFlashcard(front: front, back: back, href: pick.href)
            }
            .inkThemed()
        }
    }

    /// Delete (a trash icon in danger, named for VoiceOver), Copy, Flashcard, then Done.
    private var actions: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            InkButton(variant: .quietDanger, role: .destructive) {
                closed = true
                model.delete(current)
                dismiss()
            } label: {
                Image(systemName: "trash")
                    .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
            }
            .accessibilityLabel(Text("Delete highlight"))
            .accessibilityIdentifier("epub.highlight.delete")
            if !current.quote.isEmpty {
                InkButton(variant: .secondary) { copy() } label: { Text("Copy") }
                    .accessibilityIdentifier("epub.highlight.copy")
                InkButton(variant: .secondary) {
                    flashcard = EpubCardPick(draft: FlashcardDraft(back: current.quote, page: 0), href: href)
                } label: {
                    Text("Flashcard")
                }
                .accessibilityIdentifier("epub.highlight.flashcard")
            }
            Spacer(minLength: 0)
            InkButton(variant: .primary) { save() } label: { Text("Done") }
                .accessibilityIdentifier("epub.highlight.done")
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
        .background(colors.surface)
        .overlay(alignment: .top) { Rectangle().fill(colors.outline).frame(height: 1) }
    }

    /// The words with a link back to the chapter, as Copy in the selection bar does.
    private func copy() {
        UIPasteboard.general.items = [[
            "public.utf8-plain-text": current.quote,
            "net.daringfireball.markdown": EpubPlace.quoteBlock(current.quote, link: model.sourceLink(href: href)),
        ]]
        model.showCopiedToast(href: href)
    }

    private func save() {
        if let error = model.saveNote(current, note: note, loaded: loadedNote) {
            saveError = error
            return
        }
        closed = true
        dismiss()
    }
}
