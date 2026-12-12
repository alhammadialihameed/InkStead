// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import SwiftUI
import UIKit

enum DocumentSidebarTab: String, CaseIterable, Identifiable {
    case contents, pages, bookmarks, notes

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .contents: "Contents"
        case .pages: "Pages"
        case .bookmarks: "Bookmarks"
        case .notes: "Notes"
        }
    }
}

/// The PDF sidebar (DOC-04, flow 4 Nav A1, A2 and A4): contents, page
/// thumbnails, and the highlights and ink. Search is its own panel.
struct DocumentSidebar: View {
    @Bindable var model: PDFReaderModel
    @Binding var tab: DocumentSidebarTab
    /// Opens `File.pdf.md`, when the reader can.
    var onOpenNotesFile: (() -> Void)?

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    ScrollView(.horizontal, showsIndicators: false) { tabRow(equal: false) }
                } else {
                    // The equal segments come last: they always fit, since a
                    // long label wraps, so ViewThatFits never measures past them.
                    ViewThatFits(in: .horizontal) {
                        tabRow(equal: false)
                        tabRow(equal: true)
                    }
                }
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 1).padding(.horizontal, Tokens.Spacing.s4) }
            Group {
                switch tab {
                case .contents: OutlineList(model: model)
                case .pages: PageGrid(model: model)
                case .bookmarks: BookmarkList(model: model)
                case .notes: AnnotationList(model: model, onOpenNotesFile: onOpenNotesFile)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .background(colors.surface)
    }

    /// The tabs at their natural width; when that is too wide (longer
    /// Arabic or Dutch labels) they share the row in equal segments, where
    /// a long label wraps to a second line (it never shrinks). At
    /// accessibility text sizes they scroll instead.
    private func tabRow(equal: Bool) -> some View {
        HStack(spacing: equal ? 0 : Tokens.Spacing.s1) {
            ForEach(DocumentSidebarTab.allCases) { item in
                InkTapArea { tab = item } label: {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tab == item ? colors.accent : colors.onSurfaceMuted)
                        .lineLimit(equal ? 2 : 1)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: !equal, vertical: equal)
                        .padding(.horizontal, equal ? Tokens.Spacing.s1 : Tokens.Spacing.s2)
                        .frame(maxWidth: equal ? .infinity : nil, minHeight: Tokens.Size.hitTarget)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(tab == item ? colors.accent : .clear).frame(height: 2)
                        }
                        .contentShape(Rectangle())
                }
                .accessibilityAddTraits(tab == item ? [.isSelected, .isButton] : .isButton)
                .accessibilityIdentifier("pdf.sidebar.\(item.rawValue)")
            }
            if !equal { Spacer(minLength: 0) }
        }
    }
}

// MARK: - The panels' logic

extension PDFReaderModel {
    /// "Mechanics.pdf.md": the notes file next to the PDF.
    var notesFileName: String { LibraryPath.lastComponent(path) + ".md" }
}

/// What the Notes tab shows (P6): every kind, or one of them.
enum NotesKindFilter: String, CaseIterable, Hashable {
    case all, highlights, notes, ink

    var title: LocalizedStringKey {
        switch self {
        case .all: "All"
        case .highlights: "Highlights"
        case .notes: "Notes"
        case .ink: "Ink"
        }
    }

    /// Highlights are the marks on the text (highlight, underline, strikethrough); notes are the marks with a note
    /// and the notes on their own; ink is the writing on the pages.
    func shows(_ highlight: DocHighlight) -> Bool {
        switch self {
        case .all: true
        case .highlights: highlight.kind != .note
        case .notes: highlight.kind == .note || !highlight.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .ink: false
        }
    }

    var showsInk: Bool { self == .all || self == .ink }

    /// The pages with something to show, in order.
    func pages(highlights: [DocHighlight], inkedPages: Set<Int>) -> [Int] {
        var set = Set(highlights.filter(shows).compactMap(\.page))
        if showsInk { set.formUnion(inkedPages) }
        return set.sorted()
    }
}

/// The pure parts of the panels: section ranges, chapter groups and the close spelling.
enum ReaderPanels {
    /// The pages of an outline entry at any level: up to the next entry at its level or above.
    static func pages(of item: DocOutlineItem, in outline: [DocOutlineItem], pageCount: Int) -> Range<Int> {
        let start = item.page ?? 0
        let end = outline.first { $0.index > item.index && $0.level <= item.level && ($0.page ?? 0) > start }?.page ?? pageCount
        return start..<max(start + 1, min(end, pageCount))
    }

    /// "4.2" for an entry titled "4.2  Damped oscillations", else the title.
    static func sectionLabel(_ title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        let number = trimmed.prefix { $0.isNumber || $0 == "." }
        let label = number.hasSuffix(".") ? String(number.dropLast()) : String(number)
        guard !label.isEmpty, label.contains(where: \.isNumber) else { return trimmed }
        return label
    }

    /// Page tiles in runs under the heading of the chapter they fall in; an inserted page goes with the page it follows.
    static func chapterGroups(_ entries: [ReaderPageEntry], heading: (Int) -> String?) -> [(heading: String?, entries: [ReaderPageEntry])] {
        var groups: [(heading: String?, entries: [ReaderPageEntry])] = []
        for entry in entries {
            let page: Int
            switch entry {
            case .pdf(let index): page = index
            case .inserted(_, let after, _): page = after
            }
            let title = heading(page)
            if let last = groups.last, last.heading == title {
                groups[groups.count - 1].entries.append(entry)
            } else {
                groups.append((heading: title, entries: [entry]))
            }
        }
        return groups
    }

    /// The first spelling guess that the document's text holds, as a whole word; any first guess when the text is
    /// unknown (a scan). Only for one word.
    static func closeSpelling(for query: String, guesses: [String], in text: String?) -> String? {
        let word = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty, !word.contains(where: \.isWhitespace) else { return nil }
        let candidates = guesses.filter { $0.caseInsensitiveCompare(word) != .orderedSame && !$0.contains(where: \.isWhitespace) }
        guard let text, !text.isEmpty else { return candidates.first }
        return candidates.first { contains(word: $0, in: text) }
    }

    static func contains(word: String, in text: String) -> Bool {
        var searchRange = text.startIndex..<text.endIndex
        while let range = text.range(of: word, options: [.caseInsensitive, .diacriticInsensitive], range: searchRange) {
            let before = range.lowerBound == text.startIndex ? nil : text[text.index(before: range.lowerBound)]
            let after = range.upperBound == text.endIndex ? nil : text[range.upperBound]
            if !(before?.isLetter ?? false), !(after?.isLetter ?? false) { return true }
            searchRange = range.upperBound..<text.endIndex
        }
        return false
    }

    /// The system spell checker's guesses for a word, in the in-app language when it has one, else English.
    @MainActor
    static func spellingGuesses(for word: String) -> [String] {
        let available = UITextChecker.availableLanguages
        let locale = AppSettings.shared.locale
        let wanted = [locale.identifier, locale.language.languageCode?.identifier ?? "", "en_US", "en"].filter { !$0.isEmpty }
        let language = wanted.lazy.compactMap { want in
            available.first { $0 == want || $0.hasPrefix(want + "_") || $0.hasPrefix(want + "-") }
        }.first
        guard let language else { return [] }
        let checker = UITextChecker()
        let length = (word as NSString).length
        let range = checker.rangeOfMisspelledWord(in: word, range: NSRange(location: 0, length: length), startingAt: 0,
                                                  wrap: false, language: language)
        guard range.location != NSNotFound else { return [] }
        return checker.guesses(forWordRange: range, in: word, language: language) ?? []
    }
}

/// PDFKit's document, read off the main thread for its text.
private struct UncheckedDocument: @unchecked Sendable {
    let pdf: PDFDocument
}

/// "Go to page" with "of 486" beside it (Nav A1).
private struct GoToPageField: View {
    @Bindable var model: PDFReaderModel

    @State private var entry = ""
    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            // The Search field element, for a page number.
            InkSearchField(Text("Go to page"), text: $entry, cancelLabel: Text("Cancel"), onSubmit: go)
                .keyboardType(.numbersAndPunctuation)
                .submitLabel(.go)
                .autocorrectionDisabled()
                .accessibilityIdentifier("pdf.goToPage")
            Text("of \(model.pageCount)")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(colors.onSurfaceMuted)
                .padding(.horizontal, Tokens.Spacing.s3)
                .frame(minHeight: Tokens.Size.hitTarget)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceSunken))
                .fixedSize()
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
        .background(colors.surface)
    }

    private func go() {
        let typed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        if let page = model.pageIndex(for: typed) {
            model.jump(toPage: page)
            entry = ""
        } else {
            model.toast = L10n.tr("There is no page \(typed)")
        }
    }
}

/// The section heading over a run of rows or tiles ("CHAPTER 4 · OSCILLATIONS").
private struct PanelHeading: View {
    let text: String

    @Environment(\.inkColors) private var colors

    var body: some View {
        Text(verbatim: text.localizedUppercase)
            .font(.footnote.weight(.semibold))
            .tracking(0.6)
            .foregroundStyle(colors.onSurfaceMuted)
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(Text(verbatim: text))
            .accessibilityAddTraits(.isHeader)
    }
}

/// "Here": the current place in a list.
private struct HereBadge: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        Text("Here")
            .font(.caption.weight(.semibold))
            .foregroundStyle(colors.onAccent)
            .padding(.horizontal, Tokens.Spacing.s2)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).fill(colors.accent))
    }
}

// MARK: - Contents (Nav A1)

private struct OutlineList: View {
    @Bindable var model: PDFReaderModel

    /// Top-level entries that are folded open; the current chapter starts open.
    @State private var open: Set<Int> = []
    @State private var didOpenCurrent = false
    @Environment(\.inkColors) private var colors

    var body: some View {
        Group {
            if model.outline.isEmpty {
                ScrollView {
                    VStack(spacing: Tokens.Spacing.s2) {
                        ContentUnavailableView {
                            Label("This PDF has no contents", systemImage: "list.bullet.indent")
                        } description: {
                            Text("Long press a page or a heading on it to add your own entry. Entries are saved in \(model.notesFileName), not in the PDF.")
                        }
                        .accessibilityIdentifier("pdf.contents.none")
                        // Nav A1: your own outline, beside the book's (here, none).
                        OwnOutlineSection(model: model)
                    }
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .padding(.bottom, Tokens.Spacing.s4)
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(visibleItems) { item in
                                row(item)
                                    .id(item.index)
                            }
                            // Nav A1: your own outline, under the book's contents.
                            OwnOutlineSection(model: model)
                        }
                        .padding(.horizontal, Tokens.Spacing.s3)
                        .padding(.bottom, Tokens.Spacing.s4)
                    }
                    .onAppear {
                        openCurrent()
                        if let current = model.currentSection?.index { proxy.scrollTo(current, anchor: .center) }
                    }
                }
            }
        }
        // Go to page stays on top while the contents scroll (also in the iPhone's sheet).
        .safeAreaInset(edge: .top, spacing: 0) { GoToPageField(model: model) }
        .onChange(of: model.outline.count) { _, _ in openCurrent() }
    }

    private func openCurrent() {
        guard !didOpenCurrent, let chapter = model.chapter(forPage: model.currentPage) else { return }
        didOpenCurrent = true
        open.insert(chapter.index)
    }

    /// Entries whose parents are all open.
    private var visibleItems: [DocOutlineItem] {
        var shown: [DocOutlineItem] = []
        var closedBelow: Int?
        for item in model.outline {
            if let level = closedBelow {
                if item.level > level { continue }
                closedBelow = nil
            }
            shown.append(item)
            if hasChildren(item), !open.contains(item.index) { closedBelow = item.level }
        }
        return shown
    }

    private func hasChildren(_ item: DocOutlineItem) -> Bool {
        let next = item.index + 1
        return next < model.outline.count && model.outline[next].level > item.level
    }

    private func row(_ item: DocOutlineItem) -> some View {
        let current = item.index == model.currentSection?.index
        let folds = hasChildren(item)
        let isOpen = open.contains(item.index)
        return HStack(spacing: Tokens.Spacing.s1) {
            if folds {
                InkTapArea {
                    withInkAnimation(Tokens.Motion.select) {
                        if isOpen { open.remove(item.index) } else { open.insert(item.index) }
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                        .flipsForRightToLeftLayoutDirection(true)
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(verbatim: item.title.replacingOccurrences(of: "  ", with: " ")))
                .accessibilityValue(isOpen ? Text("Expanded") : Text("Collapsed"))
            } else {
                Color.clear.frame(width: Tokens.Size.hitTarget, height: 1)
            }
            InkTapArea {
                if let page = item.page { model.jump(toPage: page) }
            } label: {
                HStack(spacing: Tokens.Spacing.s2) {
                    Text(verbatim: item.title.replacingOccurrences(of: "  ", with: " "))
                        .font(.subheadline.weight(current ? .semibold : (item.level == 0 ? .medium : .regular)))
                        .foregroundStyle(item.page == nil ? colors.onSurfaceMuted : (current ? colors.accent : colors.onSurface))
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if current { HereBadge() }
                    if let page = item.page {
                        Text(verbatim: model.pageLabel(page))
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                }
                .padding(.leading, CGFloat(min(item.level, 4)) * 14)
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
            }
            // DOC-04: an entry that points nowhere is grayed out.
            .disabled(item.page == nil)
            .accessibilityAddTraits(current ? .isSelected : [])
        }
        .padding(.trailing, Tokens.Spacing.s2)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                .fill(current ? colors.surfaceRaised : Color.clear)
                .shadow(color: .black.opacity(current ? 0.08 : 0), radius: 2, y: 1)
        )
    }
}

// MARK: - Pages (Nav A2)

private struct PageGrid: View {
    @Bindable var model: PDFReaderModel

    enum Filter: Hashable { case all, annotated, bookmarked, chapter }

    @State private var filter: Filter = .all
    @State private var shared: SharedFile?
    @Environment(\.inkColors) private var colors
    /// Decision 29 B: on a compact width each page has its menu under it; a long press works everywhere.
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var chapter: DocOutlineItem? { model.chapter(forPage: model.currentPage) }

    private func pages(_ annotated: LumenPageMarks) -> [ReaderPageEntry] {
        switch filter {
        case .all: return model.pageEntries
        case .annotated:
            if LumenFlags.shared.pdf { return LumenPageFilter.annotated.entries(in: model, annotated: annotated) }
            return (0..<model.pageCount).filter(hasNotes).map(ReaderPageEntry.pdf)
        case .bookmarked: return model.bookmarkedPages.sorted().map(ReaderPageEntry.pdf)
        case .chapter: return (chapter.map { Array(model.pages(of: $0)) } ?? Array(0..<model.pageCount)).map(ReaderPageEntry.pdf)
        }
    }

    /// The segmented filter's choice; the chapter chip sits beside it.
    private var segment: Binding<Filter> {
        Binding(get: { filter == .chapter ? .all : filter }, set: { filter = $0 })
    }

    var body: some View {
        VStack(spacing: 0) {
            GoToPageField(model: model)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Tokens.Spacing.s2) {
                    filters
                    Spacer(minLength: Tokens.Spacing.s1)
                    chapterFilter
                }
                VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                    filters
                    chapterFilter
                }
            }
            .padding(.horizontal, Tokens.Spacing.s4)
            .padding(.bottom, Tokens.Spacing.s2)
            LumenAnnotatedPages(model: model, active: LumenFlags.shared.pdf && filter == .annotated) { annotated in
                pageGrid(pages(annotated))
            }
        }
        .sheet(item: AppLockController.shared.protectedPresentation($shared, blocked: nil)) { file in
            ShareSheet(items: [file.url])
                .ignoresSafeArea()
        }
    }

    private func pageGrid(_ pages: [ReaderPageEntry]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: Tokens.Spacing.s3)], spacing: Tokens.Spacing.s3) {
                    if filter == .all {
                        // In reading order, with the pages inserted after a page (Nav A2), under their chapter.
                        let groups = ReaderPanels.chapterGroups(pages) { page in
                            model.chapter(forPage: page).map { PDFReaderModel.chapterHeading($0.title) }
                        }
                        ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                            Section {
                                ForEach(group.entries) { entry in
                                    switch entry {
                                    case .pdf(let index): thumbnail(index)
                                    case .inserted(let id, let after, _): InsertedPageTile(model: model, id: id, after: after).id(id)
                                    }
                                }
                            } header: {
                                if let heading = group.heading {
                                    PanelHeading(text: heading)
                                        .padding(.top, Tokens.Spacing.s2)
                                }
                            }
                        }
                    } else {
                        ForEach(pages) { entry in
                            switch entry {
                            case .pdf(let index): thumbnail(index)
                            case .inserted(let id, let after, _): InsertedPageTile(model: model, id: id, after: after).id(id)
                            }
                        }
                    }
                }
                .padding(Tokens.Spacing.s4)
            }
            .onAppear { proxy.scrollTo(model.currentPage, anchor: .center) }
            .overlay {
                if pages.isEmpty { emptyState }
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if filter == .bookmarked {
            ContentUnavailableView {
                Label("No bookmarks yet", systemImage: "bookmark")
            } description: {
                Text("Tap the bookmark in the bar to keep your place")
            }
        } else {
            ContentUnavailableView {
                Label("No notes on this PDF yet", systemImage: "highlighter")
            } description: {
                Text("Highlights, notes and ink you add show up here by page. Select text to highlight it, or write with the pen.")
            }
        }
    }

    private var filters: some View {
        InkSegmentedControl(Text("Pages"), selection: segment, segments: [
            InkSegment(Filter.all, Text("All")),
            InkSegment(Filter.annotated, Text("Annotated")),
            InkSegment(Filter.bookmarked, Text("Bookmarked")),
        ])
        .fixedSize()
        .accessibilityIdentifier("pdf.pages.filter")
    }

    @ViewBuilder
    private var chapterFilter: some View {
        if let chapter {
            InkTapArea { filter = filter == .chapter ? .all : .chapter } label: {
                Text(verbatim: PDFReaderModel.chapterName(chapter.title))
                    .font(.subheadline.weight(filter == .chapter ? .semibold : .regular))
                    .foregroundStyle(filter == .chapter ? colors.accent : colors.onSurfaceMuted)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityAddTraits(filter == .chapter ? .isSelected : [])
            .accessibilityIdentifier("pdf.pages.chapter")
        }
    }

    private func thumbnail(_ index: Int) -> some View {
        let current = index == model.currentPage && model.insertedPageShown == nil
        let compact = sizeClass == .compact
        return VStack(spacing: 0) {
            InkTapArea {
                model.insertedPageShown = nil
                model.jump(toPage: index)
            } label: {
                VStack(spacing: Tokens.Spacing.s1) {
                    PDFPageThumbnail(pdf: model.pdf, index: index)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .strokeBorder(current ? colors.accent : colors.outlineStrong, lineWidth: current ? 2.5 : 1)
                        )
                        .overlay(alignment: .topTrailing) {
                            if model.isBookmarked(index) {
                                BookmarkRibbon(width: 14).padding(.trailing, 6)
                            } else if hasNotes(index) {
                                Circle().fill(colors.accent).frame(width: 8, height: 8).padding(4)
                            }
                        }
                    if !compact { number(index, current: current) }
                }
            }
            .accessibilityIdentifier("pdf.thumbnail.\(index)")
            .accessibilityLabel(Text("Page \(index + 1)"))
            .accessibilityValue(model.isBookmarked(index) ? Text("Bookmarked") : Text(verbatim: ""))
            .accessibilityAddTraits(current ? .isSelected : [])
            .contextMenu { pageMenu(index) }
            if compact {
                // Decision 29 B: the number and a 44 pt chevron that opens the page's menu.
                HStack(spacing: 0) {
                    number(index, current: current)
                        .accessibilityHidden(true)
                    InkMenuButton {
                        pageMenu(index)
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(colors.onSurfaceMuted)
                            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                            .contentShape(Rectangle())
                    }
                    // Its own 44 pt, not squeezed by the number beside it in a narrow tile (r18b iPhone: 42.25 pt).
                    .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                    .layoutPriority(1)
                    .accessibilityLabel(Text("Page \(model.pageLabel(index)) menu"))
                    .accessibilityIdentifier("pdf.pages.menu")
                }
            }
        }
        .id(index)
    }

    private func number(_ index: Int, current: Bool) -> some View {
        Text(verbatim: model.pageLabel(index))
            .font(.caption.weight(current ? .semibold : .regular))
            .monospacedDigit()
            .foregroundStyle(current ? colors.accent : colors.onSurfaceMuted)
    }

    /// The page's actions, in the long-press menu and the chevron's: titled with the page and its section.
    @ViewBuilder
    private func pageMenu(_ index: Int) -> some View {
        let section = model.section(forPage: index).map { PDFReaderModel.chapterHeading($0.title) }
        Section {
            InkMenuItemButton { model.toggleBookmark(page: index) } label: {
                Label(model.isBookmarked(index) ? "Remove bookmark" : "Bookmark page",
                      systemImage: model.isBookmarked(index) ? "bookmark.slash" : "bookmark")
            }
            InkMenuItemButton { model.insertPage(after: index) } label: {
                Label { Text(verbatim: CG.tr("Insert page after")) } icon: { Image(systemName: "plus.rectangle.portrait") }
            }
            InkMenuItemButton { model.copyPageImage(index) } label: { Label("Copy page as image", systemImage: "photo.on.rectangle") }
            InkMenuItemButton {
                if let url = model.exportPage(index) { shared = SharedFile(url: url) }
            } label: {
                Label("Export page…", systemImage: "square.and.arrow.up")
            }
        } header: {
            if let section {
                Text("Page \(model.pageLabel(index))") + Text(verbatim: " · " + section)
            } else {
                Text("Page \(model.pageLabel(index))")
            }
        }
    }

    /// Pages with annotations get a dot (DOC-04).
    private func hasNotes(_ index: Int) -> Bool {
        !(model.highlightsByPage[index]?.isEmpty ?? true) || model.inkedPages.contains(index)
    }
}

/// A page thumbnail, made when it scrolls into view (DOC-14).
struct PDFPageThumbnail: View {
    let pdf: PDFDocument
    let index: Int

    @State private var image: UIImage?

    var body: some View {
        let ratio = aspect
        ZStack {
            Color.white // ink-content: the paper of a PDF page
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
            }
        }
        .aspectRatio(ratio, contentMode: .fit)
        .task(id: index) {
            guard image == nil, let page = pdf.page(at: index) else { return }
            let box = UncheckedPage(page: page)
            image = await Task.detached(priority: .utility) {
                box.page.thumbnail(of: CGSize(width: 220, height: 300), for: .cropBox)
            }.value
        }
    }

    private var aspect: CGFloat {
        guard let page = pdf.page(at: index) else { return 0.71 }
        let size = PageSpace(crop: page.bounds(for: .cropBox), rotation: page.rotation).visibleSize
        return size.height > 0 ? size.width / size.height : 0.71
    }
}

/// PDFKit pages can be drawn off the main thread.
struct UncheckedPage: @unchecked Sendable {
    let page: PDFPage
}

// MARK: - Bookmarks (Nav A1)

private struct BookmarkList: View {
    @Bindable var model: PDFReaderModel

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(spacing: 0) {
            GoToPageField(model: model)
            if model.bookmarks.isEmpty {
                ContentUnavailableView {
                    Label("No bookmarks yet", systemImage: "bookmark")
                } description: {
                    Text("Tap the bookmark in the bar to keep your place")
                }
                .accessibilityIdentifier("pdf.bookmarks.none")
                .frame(maxHeight: .infinity)
            } else {
                List {
                    Section {
                        ForEach(model.bookmarks) { bookmark in
                            row(bookmark)
                        }
                    } footer: {
                        Text("Swipe a bookmark to remove it.")
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
    }

    private func row(_ bookmark: DocumentBookmark) -> some View {
        let page = bookmark.page ?? 0
        let current = page == model.currentPage
        // The heading the page falls under.
        let section = model.section(forPage: page).map { PDFReaderModel.chapterHeading($0.title) }
        return InkTapArea(inList: true) { model.jump(toPage: page) } label: {
            HStack(spacing: Tokens.Spacing.s3) {
                BookmarkRibbon(width: 12)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: bookmark.title)
                        .font(.subheadline.weight(current ? .semibold : .regular))
                        .foregroundStyle(current ? colors.accent : colors.onSurface)
                        .lineLimit(2)
                    if let section {
                        Text(verbatim: section)
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if current { HereBadge() }
                Text(verbatim: model.pageLabel(page))
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .frame(minHeight: Tokens.Size.hitTarget)
            .wholeRowTappable()
        }
        .listRowBackground(Color.clear)
        .accessibilityLabel(Text(verbatim: [bookmark.title, section].compactMap { $0 }.joined(separator: ", ") + ", ")
            + Text("Page \(page + 1)"))
        .accessibilityAddTraits(current ? .isSelected : [])
        .accessibilityIdentifier("pdf.bookmarks.row")
        .swipeActions {
            InkBarButton("Remove bookmark", systemImage: "bookmark.slash", role: .destructive) { model.remove(bookmark) }
        }
        .contextMenu {
            InkMenuItemButton("Remove bookmark", systemImage: "bookmark.slash", role: .destructive) { model.remove(bookmark) }
        }
    }
}

// MARK: - Notes (Nav A4)

private struct AnnotationList: View {
    @Bindable var model: PDFReaderModel
    var onOpenNotesFile: (() -> Void)?

    /// P6: the kind of marks shown.
    @State private var filter: NotesKindFilter = .all
    @Environment(\.inkColors) private var colors

    private var shownHighlights: [DocHighlight] { model.highlights.filter(filter.shows) }

    private var pages: [Int] { filter.pages(highlights: model.highlights, inkedPages: model.inkedPages) }

    private var hasAnything: Bool { !model.highlights.isEmpty || !model.inkedPages.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            InkSegmentedControl(Text("Show"), selection: $filter, segments: NotesKindFilter.allCases.map { InkSegment($0, $0.title) })
                .accessibilityIdentifier("pdf.notes.filter")
                .padding(.horizontal, Tokens.Spacing.s3)
                .padding(.vertical, Tokens.Spacing.s2)

            if !hasAnything {
                ContentUnavailableView {
                    Label("No notes on this PDF yet", systemImage: "highlighter")
                } description: {
                    Text("Highlights, notes and ink you add show up here by page. Select text to highlight it, or write with the pen.")
                }
                .accessibilityIdentifier("pdf.notes.none")
                .frame(maxHeight: .infinity)
            } else if pages.isEmpty {
                ContentUnavailableView {
                    Label("Nothing found", systemImage: "line.3.horizontal.decrease")
                }
                .accessibilityIdentifier("pdf.notes.none")
                .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                        ForEach(pages, id: \.self) { page in
                            Text("Page \(model.pageLabel(page))")
                                .textCase(.uppercase)
                                .font(.footnote.weight(.semibold))
                                .tracking(0.8)
                                .foregroundStyle(colors.onSurfaceMuted)
                                .padding(.top, Tokens.Spacing.s3)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(shownHighlights.filter { $0.page == page }) { highlight in
                                card(highlight)
                            }
                            if filter.showsInk, model.inkedPages.contains(page) {
                                inkCard(page)
                            }
                        }
                    }
                    .padding(.horizontal, Tokens.Spacing.s4)
                    .padding(.bottom, Tokens.Spacing.s4)
                }
            }
            notesFileCard
        }
    }

    private func card(_ highlight: DocHighlight) -> some View {
        InkTapArea { model.show(highlight) } label: {
            HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(HighlightPalette.entry(for: highlight.color)?.color ?? InkColor(hex: highlight.color)?.color ?? .yellow)
                    .frame(width: 4)
                VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                    if !highlight.quote.isEmpty {
                        Text(verbatim: highlight.quote)
                            .font(.system(.subheadline, design: .serif).italic())
                            .underline(highlight.kind == .underline, color: InkColor(hex: highlight.color)?.color)
                            .strikethrough(highlight.kind == .strikethrough, color: InkColor(hex: highlight.color)?.color)
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(4)
                    }
                    if !highlight.note.isEmpty {
                        Text(verbatim: highlight.note)
                            .font(.system(.body, design: .serif))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(4)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(Tokens.Spacing.s3)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous).fill(colors.surfaceRaised))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous).strokeBorder(colors.outlineStrong, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("pdf.notes.mark")
        .contextMenu {
            InkMenuItemButton("Edit", systemImage: "pencil") { model.activeHighlight = highlight }
            InkMenuItemButton("Delete", systemImage: "trash", role: .destructive) { model.delete(highlight) }
        }
    }

    private func inkCard(_ page: Int) -> some View {
        InkTapArea { model.jump(toPage: page) } label: {
            HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(colors.accent)
                    .frame(width: 4)
                Label {
                    Text("Ink on page \(model.pageLabel(page))")
                        .font(.system(.subheadline, design: .serif).italic())
                } icon: {
                    InkIconView(icon: .pen, size: 16)
                }
                .foregroundStyle(colors.onSurface)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(Tokens.Spacing.s3)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous).fill(colors.surfaceRaised))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous).strokeBorder(colors.outlineStrong, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("pdf.notes.ink")
    }

    /// "Mechanics.pdf.md · 23 notes, kept next to the PDF · Open"; it opens to read (P7).
    private var notesFileCard: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: "doc.text")
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: model.notesFileName)
                    .font(.system(.subheadline, design: .monospaced).weight(.medium))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text("\(model.highlights.count) notes, kept next to the PDF")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let onOpenNotesFile {
                InkButton("Open", variant: .secondary, action: onOpenNotesFile)
                    .accessibilityIdentifier("pdf.notes.open")
            }
        }
        .padding(Tokens.Spacing.s3)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous).strokeBorder(colors.outlineStrong, lineWidth: 1))
        .padding(Tokens.Spacing.s4)
        .background(colors.surface)
        .overlay(alignment: .top) { Rectangle().fill(colors.outline).frame(height: 1) }
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Search (Nav A3)

/// Search with scopes, results by chapter with their context, and the way
/// through them one by one.
struct DocumentSearchPanel: View {
    @Bindable var model: PDFReaderModel
    var onClose: (() -> Void)?

    /// Whole book (or This document, when it has no contents), This section, My notes.
    enum Scope: Hashable { case book, section, notes }

    /// A result: a hit in the text or a highlight with its note.
    struct Row: Identifiable {
        let id: String
        let page: Int
        let snippet: String
        var hit: DocSearchHit?
        var highlight: DocHighlight?
    }

    @State private var scope: Scope = .book
    @State private var focused: String?
    /// The close spelling for a search without results ("Did you mean “pendulum”?").
    @State private var suggestion: String?
    /// The document's text, read once for the close spelling.
    @State private var documentText: String?
    @FocusState private var fieldFocused: Bool
    @Environment(\.inkColors) private var colors

    private var query: String { model.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The section the reader is in, when the PDF has contents.
    private var section: DocOutlineItem? { model.section(forPage: model.currentPage) }

    private var sectionPages: Range<Int>? {
        section.map { ReaderPanels.pages(of: $0, in: model.outline, pageCount: model.pageCount) }
    }

    private var hasContents: Bool { !model.outline.isEmpty }

    private var bookRows: [Row] {
        guard !query.isEmpty else { return [] }
        return model.searchHits.compactMap { hit in
            guard let page = hit.page else { return nil }
            return Row(id: "h\(hit.index)", page: page, snippet: hit.snippet, hit: hit)
        }
    }

    private var rows: [Row] {
        guard !query.isEmpty else { return [] }
        switch scope {
        case .book:
            return bookRows
        case .section:
            guard let range = sectionPages else { return bookRows }
            return bookRows.filter { range.contains($0.page) }
        case .notes:
            return model.highlights.compactMap { highlight in
                guard let page = highlight.page else { return nil }
                let text = [highlight.quote, highlight.note].filter { !$0.isEmpty }.joined(separator: " · ")
                guard let snippet = Self.mark(query, in: text) else { return nil }
                return Row(id: "n\(highlight.id)", page: page, snippet: snippet, highlight: highlight)
            }
        }
    }

    /// The snippet as one line with "…" where it was cut from the text.
    static func context(_ snippet: String) -> String {
        var words = snippet.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let first = words.first?.first, let last = words.last?.last else { return words.joined(separator: " ") }
        let opens = !(first.isUppercase || first == "\u{2}")
        let closes = !".!?".contains(last)
        // A word cut off at either end is dropped, unless it holds the match.
        if opens, words.count > 3, !words[0].contains("\u{2}") { words.removeFirst() }
        if closes, words.count > 3, !(words.last?.contains("\u{3}") ?? false) { words.removeLast() }
        return (opens ? "…" : "") + words.joined(separator: " ") + (closes ? "…" : "")
    }

    /// The text with the first match between the snippet marks, or nil.
    static func mark(_ query: String, in text: String) -> String? {
        guard let range = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) else { return nil }
        return String(text[..<range.lowerBound]) + "\u{2}" + String(text[range]) + "\u{3}" + String(text[range.upperBound...])
    }

    private func groups(_ rows: [Row]) -> [(title: String, rows: [Row])] {
        var out: [(String, [Row])] = []
        for row in rows {
            let title = model.chapter(forPage: row.page).map { PDFReaderModel.chapterHeading($0.title) } ?? ""
            if let last = out.last, last.0 == title {
                out[out.count - 1].1.append(row)
            } else {
                out.append((title, [row]))
            }
        }
        return out.map { (title: $0.0, rows: $0.1) }
    }

    private var scopes: [InkSegment<Scope>] {
        if hasContents {
            [InkSegment(Scope.book, Text("Whole book")), InkSegment(Scope.section, Text("This section")),
             InkSegment(Scope.notes, Text("My notes"))]
        } else {
            [InkSegment(Scope.book, Text("This document")), InkSegment(Scope.notes, Text("My notes"))]
        }
    }

    var body: some View {
        let rows = rows
        VStack(spacing: 0) {
            HStack(spacing: Tokens.Spacing.s2) {
                // The Search field element, with the focus when the search opens; clearing it clears the hits too.
                InkSearchField(Text("Search in this document"), text: $model.searchQuery, cancelLabel: Text("Cancel"),
                               focus: $fieldFocused, fieldIdentifier: "pdf.search.field")
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .onChange(of: model.searchQuery) { _, query in
                        focused = nil
                        suggestion = nil
                        if query.isEmpty { model.clearSearch() } else { model.search() }
                    }
                if let onClose {
                    InkIconButton("Close", systemImage: "xmark", action: onClose)
                        .accessibilityIdentifier("pdf.search.close")
                }
            }
            .padding([.horizontal, .top], Tokens.Spacing.s3)

            InkSegmentedControl(Text("Search"), selection: $scope, segments: scopes)
                .padding(Tokens.Spacing.s3)
                .accessibilityIdentifier("pdf.search.scope")

            if model.isSearching && scope != .notes {
                ProgressView().padding()
                Spacer(minLength: 0)
            } else if !query.isEmpty && rows.isEmpty {
                noResults
                    .frame(maxHeight: .infinity)
                    .task(id: query) { await findCloseSpelling() }
            } else if !rows.isEmpty {
                header(rows)
                ScrollViewReader { proxy in
                    List {
                        ForEach(groups(rows), id: \.title) { group in
                            Section {
                                ForEach(group.rows) { row in
                                    resultRow(row)
                                        .id(row.id)
                                        .listRowBackground(focused == row.id ? colors.surface.mix(with: colors.accentContainer, by: 0.5) : Color.clear)
                                }
                            } header: {
                                HStack {
                                    Text(verbatim: group.title)
                                    Spacer()
                                    Text(verbatim: L10n.number(group.rows.count))
                                        .monospacedDigit()
                                }
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(colors.onSurfaceMuted)
                                .padding(.vertical, Tokens.Spacing.s2)
                                .padding(.horizontal, Tokens.Spacing.s4)
                                .frame(maxWidth: .infinity)
                                // Opaque and edge to edge, so the rows scrolling
                                // under the pinned header don't show through.
                                .background(colors.surfaceRaised)
                                .listRowInsets(EdgeInsets())
                            }
                        }
                        moreInTheBook(shown: rows.count)
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .onChange(of: focused) { _, id in
                        if let id { withInkAnimation(Tokens.Motion.select) { proxy.scrollTo(id, anchor: .center) } }
                    }
                }
                stepper(rows)
            } else {
                Spacer(minLength: 0)
            }
        }
        .background(colors.surfaceRaised)
        .onAppear { fieldFocused = model.searchQuery.isEmpty }
        .onChange(of: hasContents) { _, has in
            if !has, scope == .section { scope = .book }
        }
    }

    /// "4 results in 4.2" for the section, else "4 results".
    private func header(_ rows: [Row]) -> some View {
        HStack {
            Group {
                if scope == .section, let section {
                    Text("\(rows.count) results in \(ReaderPanels.sectionLabel(section.title))")
                } else {
                    Text(rows.count == 1 ? L10n.tr("1 result") : L10n.tr("\(rows.count) results"))
                }
            }
            .textCase(.uppercase)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(colors.onSurfaceMuted)
            .accessibilityIdentifier("pdf.search.count")
            Spacer()
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.bottom, Tokens.Spacing.s1)
    }

    /// "23 more in the whole book.", when This section hides hits; a tap widens the search.
    @ViewBuilder
    private func moreInTheBook(shown: Int) -> some View {
        let more = bookRows.count - shown
        if scope == .section, more > 0 {
            InkTapArea(inList: true) { scope = .book } label: {
                Text("\(more) more in the whole book.")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .wholeRowTappable()
            }
            .listRowBackground(Color.clear)
            .accessibilityIdentifier("pdf.search.more")
        }
    }

    /// Our empty state: what was searched, where, and the close spelling when the book has it.
    @ViewBuilder
    private var noResults: some View {
        if !hasContents, model.pageCount == 1, scope != .notes {
            ContentUnavailableView {
                Label { Text("No results for “\(query)” in \(LibraryPath.lastComponent(model.path))") } icon: {
                    Image(systemName: "magnifyingglass")
                }
            } description: {
                Text("This form has one page and the word isn't on it. Your notes are the other place to look.")
            }
            // A container with the id: set on the view alone, the id went to every child, Search for "…" included
            // (r18b iPhone: the suggestion read as pdf.search.none).
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("pdf.search.none")
        } else {
            ContentUnavailableView {
                Label { Text("No results for “\(query)”") } icon: { Image(systemName: "magnifyingglass") }
            } description: {
                if let suggestion {
                    Text("Nothing in the book or your notes matches. Did you mean “\(suggestion)”?")
                } else {
                    Text("Nothing in the book or your notes matches.")
                }
            } actions: {
                if let suggestion {
                    InkButton(Text("Search for “\(suggestion)”"), variant: .secondary) {
                        model.searchQuery = suggestion
                    }
                    .accessibilityIdentifier("pdf.search.suggestion")
                }
            }
            // A container with the id: set on the view alone, the id went to every child, Search for "…" included
            // (r18b iPhone: the suggestion read as pdf.search.none).
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("pdf.search.none")
        }
    }

    /// The spell checker's guesses, kept to a word the document has.
    private func findCloseSpelling() async {
        let word = query
        let guesses = ReaderPanels.spellingGuesses(for: word)
        guard !guesses.isEmpty else { return }
        if documentText == nil {
            let box = UncheckedDocument(pdf: model.pdf)
            documentText = await Task.detached(priority: .utility) { box.pdf.string ?? "" }.value
        }
        guard !Task.isCancelled, word == query else { return }
        suggestion = ReaderPanels.closeSpelling(for: word, guesses: guesses, in: documentText)
    }

    private func resultRow(_ row: Row) -> some View {
        InkTapArea(inList: true) { show(row) } label: {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
                Text(verbatim: model.pageLabel(row.page))
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(minWidth: 32, alignment: .leading)
                DocSnippetText(snippet: Self.context(row.snippet), highlight: colors.accent)
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(3)
            }
            .frame(minHeight: Tokens.Size.hitTarget)
            .wholeRowTappable()
        }
        .accessibilityLabel(Text("Page \(row.page + 1)") + Text(verbatim: ", " + DocSnippet.plain(row.snippet)))
    }

    /// "3 of 27" with previous and next.
    private func stepper(_ rows: [Row]) -> some View {
        let index = rows.firstIndex { $0.id == focused }
        return HStack(spacing: Tokens.Spacing.s2) {
            Text(index.map { L10n.tr("\($0 + 1) of \(rows.count)") } ?? L10n.tr("\(rows.count) results"))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(colors.onSurface)
            Spacer()
            InkIconButton("Previous result", systemImage: "chevron.up") {
                let i = ((index ?? 0) - 1 + rows.count) % rows.count
                show(rows[i])
            }
            .accessibilityIdentifier("pdf.search.previous")
            InkIconButton("Next result", systemImage: "chevron.down") {
                let i = index.map { ($0 + 1) % rows.count }
                    ?? rows.firstIndex { $0.page >= model.currentPage } ?? 0
                show(rows[i])
            }
            .accessibilityIdentifier("pdf.search.next")
        }
        .foregroundStyle(colors.onSurface)
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s1)
        .overlay(alignment: .top) { Rectangle().fill(colors.outline).frame(height: 1) }
    }

    private func show(_ row: Row) {
        focused = row.id
        if let hit = row.hit { model.show(hit) }
        if let highlight = row.highlight { model.show(highlight) }
    }
}

/// A snippet with its matches in bold and the accent color.
struct DocSnippetText: View {
    let snippet: String
    let highlight: Color

    var body: some View {
        DocSnippet.parts(snippet).reduce(Text(verbatim: "")) { text, part in
            text + (part.isMatch ? Text(verbatim: part.text).bold().foregroundStyle(highlight) : Text(verbatim: part.text))
        }
    }
}

extension View {
    /// A plain-style button in a list row only takes taps on its text; this
    /// makes the empty part of the row count too.
    func wholeRowTappable() -> some View {
        frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
    }
}
