// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import SwiftUI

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
                    // The equal segments come last: they always fit, since
                    // their labels shrink, so ViewThatFits never measures past them.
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
    /// a long label shrinks a little or wraps to a second line. At
    /// accessibility text sizes they scroll instead.
    private func tabRow(equal: Bool) -> some View {
        HStack(spacing: equal ? 0 : Tokens.Spacing.s1) {
            ForEach(DocumentSidebarTab.allCases) { item in
                Button { tab = item } label: {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tab == item ? colors.accent : colors.onSurfaceMuted)
                        .lineLimit(equal ? 2 : 1)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(equal ? 0.85 : 1)
                        .fixedSize(horizontal: !equal, vertical: equal)
                        .padding(.horizontal, equal ? Tokens.Spacing.s1 : Tokens.Spacing.s2)
                        .frame(maxWidth: equal ? .infinity : nil, minHeight: 42)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(tab == item ? colors.accent : .clear).frame(height: 2)
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == item ? [.isSelected, .isButton] : .isButton)
                .accessibilityIdentifier("pdf.sidebar.\(item.rawValue)")
            }
            if !equal { Spacer(minLength: 0) }
        }
    }
}

/// "Go to page" with "of 486" beside it (Nav A1).
private struct GoToPageField: View {
    @Bindable var model: PDFReaderModel

    @State private var entry = ""
    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHidden(true)
                TextField("Go to page", text: $entry)
                    .keyboardType(.numbersAndPunctuation)
                    .submitLabel(.go)
                    .autocorrectionDisabled()
                    .onSubmit(go)
                    .accessibilityIdentifier("pdf.goToPage")
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(minHeight: Tokens.Size.hitTarget)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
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

// MARK: - Contents (Nav A1)

private struct OutlineList: View {
    @Bindable var model: PDFReaderModel

    /// Top-level entries that are folded open; the current chapter starts open.
    @State private var open: Set<Int> = []
    @State private var didOpenCurrent = false
    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(spacing: 0) {
            GoToPageField(model: model)
            if model.outline.isEmpty {
                ScrollView {
                    VStack(spacing: Tokens.Spacing.s2) {
                        ContentUnavailableView {
                            Label("No contents", systemImage: "list.bullet.indent")
                        } description: {
                            Text("This PDF has no table of contents.")
                        }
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
        return HStack(spacing: Tokens.Spacing.s2) {
            if folds {
                Button {
                    withInkAnimation(Tokens.Motion.select) {
                        if isOpen { open.remove(item.index) } else { open.insert(item.index) }
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                        .flipsForRightToLeftLayoutDirection(true)
                        .frame(width: 28, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: item.title.replacingOccurrences(of: "  ", with: " ")))
                .accessibilityValue(isOpen ? Text("Expanded") : Text("Collapsed"))
            } else {
                Color.clear.frame(width: 28, height: 1)
            }
            Button {
                if let page = item.page { model.jump(toPage: page) }
            } label: {
                HStack(spacing: Tokens.Spacing.s2) {
                    Text(verbatim: item.title.replacingOccurrences(of: "  ", with: " "))
                        .font(.subheadline.weight(current ? .semibold : (item.level == 0 ? .medium : .regular)))
                        .foregroundStyle(item.page == nil ? colors.onSurfaceMuted : (current ? colors.accent : colors.onSurface))
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if current {
                        Text("Here")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(colors.onAccent)
                            .padding(.horizontal, Tokens.Spacing.s2)
                            .padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).fill(colors.accent))
                    }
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
            .buttonStyle(.plain)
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

    private var chapter: DocOutlineItem? { model.chapter(forPage: model.currentPage) }

    private var pages: [Int] {
        switch filter {
        case .all: Array(0..<model.pageCount)
        case .annotated: (0..<model.pageCount).filter(hasNotes)
        case .bookmarked: model.bookmarkedPages.sorted()
        case .chapter: chapter.map { Array(model.pages(of: $0)) } ?? Array(0..<model.pageCount)
        }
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
                VStack(alignment: .leading, spacing: 0) {
                    ScrollView(.horizontal, showsIndicators: false) { filters }
                    chapterFilter
                }
            }
            .padding(.horizontal, Tokens.Spacing.s4)
            .padding(.bottom, Tokens.Spacing.s2)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: Tokens.Spacing.s3)], spacing: Tokens.Spacing.s3) {
                        if filter == .all {
                            // In reading order, with the pages inserted after a page (Nav A2).
                            ForEach(model.pageEntries) { entry in
                                switch entry {
                                case .pdf(let index): thumbnail(index)
                                case .inserted(let id, let after, _): InsertedPageTile(model: model, id: id, after: after).id(id)
                                }
                            }
                        } else {
                            ForEach(pages, id: \.self) { index in
                                thumbnail(index)
                            }
                        }
                    }
                    .padding(Tokens.Spacing.s4)
                }
                .onAppear { proxy.scrollTo(model.currentPage, anchor: .center) }
                .overlay {
                    if pages.isEmpty {
                        ContentUnavailableView {
                            Label("No notes yet", systemImage: "highlighter")
                        } description: {
                            Text("Highlights and ink you add show up here.")
                        }
                    }
                }
            }
        }
        .sheet(item: $shared) { file in
            ShareSheet(items: [file.url])
                .ignoresSafeArea()
        }
    }

    private var filters: some View {
        HStack(spacing: 2) {
            chip("All", .all)
            chip("Annotated", .annotated)
            chip("Bookmarked", .bookmarked)
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceSunken))
    }

    @ViewBuilder
    private var chapterFilter: some View {
        if let chapter {
            Button { filter = filter == .chapter ? .all : .chapter } label: {
                Text(verbatim: PDFReaderModel.chapterName(chapter.title))
                    .font(.subheadline.weight(filter == .chapter ? .semibold : .regular))
                    .foregroundStyle(filter == .chapter ? colors.accent : colors.onSurfaceMuted)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minHeight: Tokens.Size.hitTarget)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(filter == .chapter ? .isSelected : [])
            .accessibilityIdentifier("pdf.pages.chapter")
        }
    }

    private func chip(_ title: LocalizedStringKey, _ value: Filter) -> some View {
        Button { filter = value } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(filter == value ? colors.accent : colors.onSurface)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, Tokens.Spacing.s2 + 2)
                .frame(minHeight: 36)
                .background(
                    RoundedRectangle(cornerRadius: Tokens.Radius.s + 2, style: .continuous)
                        .fill(filter == value ? colors.surfaceRaised : Color.clear)
                        .shadow(color: .black.opacity(filter == value ? 0.08 : 0), radius: 2, y: 1)
                )
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(filter == value ? .isSelected : [])
    }

    private func thumbnail(_ index: Int) -> some View {
        let current = index == model.currentPage && model.insertedPageShown == nil
        return Button {
            model.insertedPageShown = nil
            model.jump(toPage: index)
        } label: {
            VStack(spacing: Tokens.Spacing.s1) {
                PDFPageThumbnail(pdf: model.pdf, index: index)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .strokeBorder(current ? colors.accent : colors.outline, lineWidth: current ? 2.5 : 1)
                    )
                    .overlay(alignment: .topTrailing) {
                        if model.isBookmarked(index) {
                            BookmarkRibbon(width: 14).padding(.trailing, 6)
                        } else if hasNotes(index) {
                            Circle().fill(colors.accent).frame(width: 8, height: 8).padding(4)
                        }
                    }
                Text(verbatim: model.pageLabel(index))
                    .font(.caption.weight(current ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(current ? colors.accent : colors.onSurfaceMuted)
            }
        }
        .buttonStyle(.plain)
        .id(index)
        .accessibilityLabel(Text("Page \(index + 1)"))
        .accessibilityValue(model.isBookmarked(index) ? Text("Bookmarked") : Text(verbatim: ""))
        .accessibilityAddTraits(current ? .isSelected : [])
        .contextMenu {
            Button { model.toggleBookmark(page: index) } label: {
                Label(model.isBookmarked(index) ? "Remove bookmark" : "Bookmark page",
                      systemImage: model.isBookmarked(index) ? "bookmark.slash" : "bookmark")
            }
            Button { model.insertPage(after: index) } label: {
                Label { Text(verbatim: CG.tr("Insert page after")) } icon: { Image(systemName: "plus.rectangle.portrait") }
            }
            Button { model.copyPageImage(index) } label: { Label("Copy page as image", systemImage: "photo.on.rectangle") }
            Button {
                if let url = model.exportPage(index) { shared = SharedFile(url: url) }
            } label: {
                Label("Export page", systemImage: "square.and.arrow.up")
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
            Color.white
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
                Text("No bookmarks yet. Tap the bookmark at the top to keep a page.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Tokens.Spacing.s4)
                    .padding(.vertical, Tokens.Spacing.s6)
                Spacer(minLength: 0)
            } else {
                List {
                    ForEach(model.bookmarks) { bookmark in
                        let page = bookmark.page ?? 0
                        Button { model.jump(toPage: page) } label: {
                            HStack(spacing: Tokens.Spacing.s3) {
                                BookmarkRibbon(width: 12)
                                Text(verbatim: bookmark.title)
                                    .font(.subheadline.weight(page == model.currentPage ? .semibold : .regular))
                                    .foregroundStyle(page == model.currentPage ? colors.accent : colors.onSurface)
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text(verbatim: model.pageLabel(page))
                                    .font(.subheadline)
                                    .monospacedDigit()
                                    .foregroundStyle(colors.onSurfaceMuted)
                            }
                            .frame(minHeight: Tokens.Size.hitTarget)
                            .wholeRowTappable()
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Color.clear)
                        .accessibilityLabel(Text(verbatim: bookmark.title) + Text(verbatim: ", ") + Text("Page \(page + 1)"))
                        .swipeActions {
                            Button(role: .destructive) { model.remove(bookmark) } label: { Label("Remove bookmark", systemImage: "bookmark.slash") }
                        }
                        .contextMenu {
                            Button(role: .destructive) { model.remove(bookmark) } label: { Label("Remove bookmark", systemImage: "bookmark.slash") }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
    }
}

// MARK: - Notes (Nav A4)

private struct AnnotationList: View {
    @Bindable var model: PDFReaderModel
    var onOpenNotesFile: (() -> Void)?

    /// Colors shown; all when empty.
    @State private var colorsShown: Set<String> = []
    @State private var showsInk = true
    @Environment(\.inkColors) private var colors

    private var notesFileName: String { LibraryPath.lastComponent(model.path) + ".md" }

    private var shownHighlights: [DocHighlight] {
        guard !colorsShown.isEmpty else { return model.highlights }
        return model.highlights.filter { colorsShown.contains(InkColor.normalized($0.color)) }
    }

    private var pages: [Int] {
        var set = Set(shownHighlights.compactMap(\.page))
        if showsInk { set.formUnion(model.inkedPages) }
        return set.sorted()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Tokens.Spacing.s1) {
                ForEach(HighlightPalette.all) { entry in
                    let on = colorsShown.contains(entry.hex)
                    Button {
                        if on { colorsShown.remove(entry.hex) } else { colorsShown.insert(entry.hex) }
                    } label: {
                        Circle()
                            .fill(entry.color)
                            .frame(width: 26, height: 26)
                            .padding(3)
                            .overlay(Circle().strokeBorder(on ? colors.accent : Color.clear, lineWidth: 2))
                            .frame(width: 40, height: Tokens.Size.hitTarget)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("\(entry.title) highlight"))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
                Spacer(minLength: Tokens.Spacing.s1)
                Button { showsInk.toggle() } label: {
                    Label("Ink", systemImage: "pencil")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(showsInk ? colors.onSurface : colors.onSurfaceMuted)
                        .padding(.horizontal, Tokens.Spacing.s3)
                        .frame(minHeight: 32)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.s + 2).fill(colors.surfaceRaised))
                        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s + 2).strokeBorder(showsInk ? colors.outlineStrong : colors.outline, lineWidth: 1))
                        .frame(minHeight: Tokens.Size.hitTarget)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(showsInk ? .isSelected : [])
                .accessibilityIdentifier("pdf.notes.ink")
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .padding(.vertical, Tokens.Spacing.s2)

            if pages.isEmpty {
                ContentUnavailableView {
                    Label("No notes yet", systemImage: "highlighter")
                } description: {
                    Text("Highlights and ink you add show up here.")
                }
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
                            if showsInk, model.inkedPages.contains(page) {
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
        Button { model.show(highlight) } label: {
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
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button { model.activeHighlight = highlight } label: { Label("Edit", systemImage: "pencil") }
            Button(role: .destructive) { model.delete(highlight) } label: { Label("Delete", systemImage: "trash") }
        }
    }

    private func inkCard(_ page: Int) -> some View {
        Button { model.jump(toPage: page) } label: {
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
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// "Mechanics.pdf.md · 23 notes, kept next to the PDF · Open".
    private var notesFileCard: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: "doc.text")
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: notesFileName)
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
                Button("Open", action: onOpenNotesFile)
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.inkSecondary)
                    .accessibilityIdentifier("pdf.notes.open")
            }
        }
        .padding(Tokens.Spacing.s3)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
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

    enum Scope: Hashable { case book, chapter, notes }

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
    @FocusState private var fieldFocused: Bool
    @Environment(\.inkColors) private var colors

    private var rows: [Row] {
        let query = model.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        switch scope {
        case .book, .chapter:
            let range = model.chapter(forPage: model.currentPage).map { model.pages(of: $0) }
            return model.searchHits.compactMap { hit in
                guard let page = hit.page else { return nil }
                if scope == .chapter, let range, !range.contains(page) { return nil }
                return Row(id: "h\(hit.index)", page: page, snippet: hit.snippet, hit: hit)
            }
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

    private var groups: [(title: String, rows: [Row])] {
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

    var body: some View {
        let rows = rows
        VStack(spacing: 0) {
            HStack(spacing: Tokens.Spacing.s2) {
                HStack(spacing: Tokens.Spacing.s2) {
                    Image(systemName: "magnifyingglass").foregroundStyle(colors.onSurfaceMuted)
                        .accessibilityHidden(true)
                    TextField("Search in this document", text: $model.searchQuery)
                        .focused($fieldFocused)
                        .textInputAutocapitalization(.never)
                        .submitLabel(.search)
                        .autocorrectionDisabled()
                        .onChange(of: model.searchQuery) { _, _ in
                            focused = nil
                            model.search()
                        }
                        .accessibilityIdentifier("pdf.search.field")
                    if !model.searchQuery.isEmpty {
                        Button { model.clearSearch() } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(colors.onSurfaceMuted)
                                .frame(width: 32, height: Tokens.Size.hitTarget)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Clear"))
                    }
                }
                .padding(.horizontal, Tokens.Spacing.s3)
                .frame(minHeight: Tokens.Size.hitTarget)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(colors.surfaceSunken))
                if let onClose {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.body.weight(.medium))
                            .foregroundStyle(colors.onSurface)
                            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Close"))
                    .accessibilityIdentifier("pdf.search.close")
                }
            }
            .padding([.horizontal, .top], Tokens.Spacing.s3)

            Picker(selection: $scope) {
                Text("Whole book").tag(Scope.book)
                Text("This chapter").tag(Scope.chapter)
                Text("My notes").tag(Scope.notes)
            } label: {
                EmptyView()
            }
            .pickerStyle(.segmented)
            .padding(Tokens.Spacing.s3)
            .accessibilityIdentifier("pdf.search.scope")

            if model.isSearching && scope != .notes {
                ProgressView().padding()
                Spacer(minLength: 0)
            } else if !model.searchQuery.isEmpty && rows.isEmpty {
                ContentUnavailableView.search(text: model.searchQuery)
            } else if !rows.isEmpty {
                HStack {
                    Text(rows.count == 1 ? L10n.tr("1 result") : L10n.tr("\(rows.count) results"))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                    Spacer()
                }
                .padding(.horizontal, Tokens.Spacing.s4)
                .padding(.bottom, Tokens.Spacing.s1)
                ScrollViewReader { proxy in
                    List {
                        ForEach(groups, id: \.title) { group in
                            Section {
                                ForEach(group.rows) { row in
                                    resultRow(row)
                                        .id(row.id)
                                        .listRowBackground(focused == row.id ? colors.accentContainer.opacity(0.5) : Color.clear)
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
    }

    private func resultRow(_ row: Row) -> some View {
        Button { show(row) } label: {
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
            .wholeRowTappable()
        }
        .buttonStyle(.plain)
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
            Button {
                let i = ((index ?? 0) - 1 + rows.count) % rows.count
                show(rows[i])
            } label: {
                Image(systemName: "chevron.up")
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text("Previous result"))
            .accessibilityIdentifier("pdf.search.previous")
            Button {
                let i = index.map { ($0 + 1) % rows.count }
                    ?? rows.firstIndex { $0.page >= model.currentPage } ?? 0
                show(rows[i])
            } label: {
                Image(systemName: "chevron.down")
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text("Next result"))
            .accessibilityIdentifier("pdf.search.next")
        }
        .buttonStyle(.plain)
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
