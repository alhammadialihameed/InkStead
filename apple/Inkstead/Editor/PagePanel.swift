// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The document panel (PAG-08, PAG-10): page thumbnails and bookmarks, with
/// Add page at the foot. Drag a thumbnail onto another to move it; the context
/// menu duplicates, deletes, bookmarks or changes the paper.
struct PagePanel: View {
    @Bindable var model: NotebookEditorModel
    let onAddPage: () -> Void
    let onChangePaper: (String) -> Void
    /// Opens the page overview, every page full screen (PAG-08, `e2-overview`).
    var onOverview: (() -> Void)?

    @State private var tab: PanelTab = .pages
    @State private var showsDeleted = false
    /// Pages as a list instead of the grid (flow 2, Pages A1); kept on this device.

    @Environment(\.inkColors) private var colors

    enum PanelTab: String, CaseIterable, Identifiable {
        // The prototype's order (flow 2, Pages A1 and A4); layers come last.
        case pages, outline, bookmarks, layers
        var id: String { rawValue }
        var title: String {
            switch self {
            case .pages: L10n.tr("Pages")
            case .bookmarks: L10n.tr("Bookmarks")
            case .outline: CanvasL10n.tr("Outline")
            case .layers: CanvasL10n.tr("Layers")
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            tabs
                .padding(.horizontal, Tokens.Spacing.s3 + 2)
                .padding(.top, Tokens.Spacing.s3 + 2)
                .padding(.bottom, Tokens.Spacing.s3)

            switch tab {
            case .pages:
                // Ali, 2026-11-26 (decision 10): the grid only, without a grid or list switch.
                pagesGrid
            case .bookmarks: bookmarksList
            case .outline: CanvasOutlinePanel(model: model)
            case .layers: LayersPanel(model: model)
            }

            if tab == .pages {
                // Add page and Overview side by side at the foot (e2-panel-pages).
                HStack(spacing: Tokens.Spacing.s2) {
                    footButton("Add page", systemImage: "plus", id: "pages.add", action: onAddPage)
                    if let onOverview {
                        footButton("Overview", systemImage: "square.grid.2x2", id: "pages.overview", action: onOverview)
                    }
                }
                .padding(Tokens.Spacing.s3 + 2)
                .overlay(alignment: .top) { Rectangle().fill(colors.surfaceSunken).frame(height: 1) }
            }
        }
        .background(colors.surface)
        .sheet(isPresented: $showsDeleted) {
            DeletedPagesSheet(model: model)
        }
        .onAppear {
            model.saveNow()
            model.refreshHandwritingHeadings()
        }
    }

    /// The tabs on a sunken track, the open one raised in the accent.
    private var tabs: some View {
        HStack(spacing: 2) {
            ForEach(PanelTab.allCases) { item in
                let selected = tab == item
                InkTapArea {
                    withInkAnimation(Tokens.Motion.select) { tab = item }
                } label: {
                    Text(verbatim: item.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(selected ? colors.accent : colors.onSurface)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(colors.surfaceRaised)
                                    .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .accessibilityAddTraits(selected ? [.isSelected] : [])
                .accessibilityIdentifier("pages.tab.\(item.rawValue)")
            }
        }
        .padding(3)
        .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    /// The pages under the outline's headings; empty without headings.
    private var groups: [PageGroup] { PageGrouping.groups(pages: model.pages, outline: model.pageGroupHeadings) }

    private func footButton(_ title: LocalizedStringKey, systemImage: String, id: String, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                .background(
                    RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                        .fill(colors.surfaceRaised)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                        .strokeBorder(colors.outline, lineWidth: 1) // outline-ok: a card around the panel's section, not a control
                )
        }
        .accessibilityIdentifier(id)
    }

    /// A heading in the hand's face with its first page ("p. 47").
    private func groupHeader(_ group: PageGroup) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
            Text(verbatim: group.heading ?? "")
                .font(.reading(.subheadline, weight: .semibold))
                .foregroundStyle(colors.onSurface)
                .lineLimit(1)
            Spacer(minLength: 0)
            Text(verbatim: L10n.tr("p. \(group.firstNumber)"))
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(colors.onSurfaceMuted)
        }
        .padding(.top, Tokens.Spacing.s2)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var pageColumns: [GridItem] {
        [GridItem(.flexible(), spacing: Tokens.Spacing.s3), GridItem(.flexible(), spacing: Tokens.Spacing.s3)]
    }

    private var pagesGrid: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if groups.isEmpty {
                    LazyVGrid(columns: pageColumns, spacing: Tokens.Spacing.s4) {
                        ForEach(model.pages) { page in
                            PageCell(model: model, page: page, onChangePaper: onChangePaper)
                                .appDirection()
                                .id(page.id)
                        }
                    }
                    .notebookPageOrder(rightToLeft: model.isRightToLeft)
                    .padding(.horizontal, Tokens.Spacing.s3 + 2)
                    .padding(.bottom, Tokens.Spacing.s3)
                } else {
                    LazyVStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                        ForEach(groups) { group in
                            if group.heading != nil { groupHeader(group) }
                            LazyVGrid(columns: pageColumns, spacing: Tokens.Spacing.s4) {
                                ForEach(group.pages) { page in
                                    PageCell(model: model, page: page, onChangePaper: onChangePaper)
                                        .appDirection()
                                        .id(page.id)
                                }
                            }
                            .notebookPageOrder(rightToLeft: model.isRightToLeft)
                        }
                    }
                    .padding(.horizontal, Tokens.Spacing.s3 + 2)
                    .padding(.bottom, Tokens.Spacing.s3)
                }
                deletedRow
            }
            .onAppear {
                if let id = model.currentPage?.id { proxy.scrollTo(id, anchor: .center) }
            }
        }
    }

    /// Deleted pages wait at the end of the overview for 30 days (PAG-08).
    @ViewBuilder
    private var deletedRow: some View {
        if !model.deletedPages.isEmpty {
            DeletedPagesRow(count: model.deletedPages.count) { showsDeleted = true }
                .padding(.horizontal, Tokens.Spacing.s3 + 2)
                .padding(.bottom, Tokens.Spacing.s3)
        }
    }

    @ViewBuilder
    private var bookmarksList: some View {
        if model.bookmarkedPages.isEmpty {
            ContentUnavailableView {
                Label("No bookmarks yet", systemImage: "bookmark")
            } description: {
                Text("Tap the ribbon at the top right of a page.")
            }
            .frame(maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    // "3 bookmarks" over the list (e2-panel-bookmarks).
                    Text(verbatim: L10n.tr("\(model.bookmarkedPages.count) bookmarks"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .textCase(.uppercase)
                        .padding(.horizontal, Tokens.Spacing.s3)
                        .padding(.bottom, Tokens.Spacing.s1)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("pages.bookmarks.count")
                    ForEach(model.bookmarkedPages) { page in
                        InkTapArea {
                            model.go(toPage: page.id)
                        } label: {
                            HStack(spacing: Tokens.Spacing.s3) {
                                Image(systemName: "bookmark.fill")
                                    .foregroundStyle(Tokens.Ink.inkRed)
                                // Under its heading when the outline has one (flow 2, Pages A4).
                                VStack(alignment: .leading, spacing: 0) {
                                    if let heading = PageGrouping.heading(for: page.id, in: groups) {
                                        Text(verbatim: heading)
                                            .font(.reading(.footnote, weight: .semibold))
                                            .foregroundStyle(colors.onSurface)
                                            .lineLimit(1)
                                    }
                                    Text("Page \(pageNumber(page))")
                                        .font(.subheadline)
                                        .foregroundStyle(colors.onSurface)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, Tokens.Spacing.s3)
                            .frame(minHeight: Tokens.Size.hitTarget)
                            .background(
                                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                                    .fill(model.currentPage?.id == page.id ? colors.surfaceRaised : Color.clear)
                            )
                        }
                    }
                    Text("Tap the ribbon at the top right of a page to bookmark it. Hold the ribbon to name it or change its color.")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Tokens.Spacing.s3)
                        .padding(.top, Tokens.Spacing.s3)
                }
                .padding(.horizontal, Tokens.Spacing.s3 + 2)
            }
        }
    }
}

extension PagePanel {
    fileprivate func pageNumber(_ page: InkPageInfo) -> Int {
        (model.pages.firstIndex { $0.id == page.id } ?? page.index) + 1
    }
}

/// The page strip (flow 2, Writing A3): the pages in a narrow column on the
/// leading side while the document panel is closed, the open page ringed in
/// the accent, and a dashed Add page at the end.
struct PageStrip: View {
    @Bindable var model: NotebookEditorModel
    let onAddPage: () -> Void
    var onChangePaper: (String) -> Void = { _ in }

    @Environment(\.inkColors) private var colors

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: Tokens.Spacing.s3) {
                    ForEach(Array(model.pages.enumerated()), id: \.element.id) { index, page in
                        StripCell(model: model, page: page, number: index + 1, onChangePaper: onChangePaper)
                            .id(page.id)
                    }
                    InkTapArea(action: onAddPage) {
                        InkIconView(icon: .plus, size: 18)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .frame(width: 84, height: 40)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(colors.outlineStrong, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) // the tile's only edge: outline-strong (DS-3)
                            )
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Add page")
                    .accessibilityIdentifier("strip.add")
                }
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: model.currentPage?.id, initial: true) { _, id in
                if let id { proxy.scrollTo(id, anchor: .center) }
            }
        }
        .frame(width: 128)
        .background(colors.surface)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pages")
        .accessibilityIdentifier("pageStrip")
    }
}

private struct StripCell: View {
    let model: NotebookEditorModel
    let page: InkPageInfo
    let number: Int
    let onChangePaper: (String) -> Void

    @Environment(\.inkColors) private var colors

    private var isCurrent: Bool { model.currentPage?.id == page.id }

    var body: some View {
        // The plain style keeps the cell one button for VoiceOver and the audit: under a style of its own the
        // page number showed through as its own text (the "4" contrast fault on the iPad).
        InkTapArea(inList: true) {
            model.go(toPage: page.id)
        } label: {
            VStack(spacing: Tokens.Spacing.s2) {
                PageThumbnail(model: model, page: page)
                    .frame(width: 84)
                    .padding(isCurrent ? 2.5 : 1)
                    .background(
                        RoundedRectangle(cornerRadius: isCurrent ? 6 : 5)
                            .fill(isCurrent ? colors.accent : colors.outlineStrong)
                    )
                    .padding(isCurrent ? 0 : 1.5)
                    .shadow(color: .black.opacity(0.06), radius: 3, y: 2)
                    .overlay(alignment: .topTrailing) {
                        FindCountBadge(count: matches).offset(x: 8, y: -8)
                    }
                Text(verbatim: "\(number)")
                    .font(.caption.weight(isCurrent ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isCurrent ? colors.accent : colors.onSurfaceMuted)
                    // The cell says "Page N"; the bare digit is for the eye.
                    .accessibilityHidden(true)
            }
        }
        .accessibilityLabel("Page \(number)")
        .accessibilityValue(matches > 0 ? Text(verbatim: SearchL10n.format("%lld matches", matches)) : Text(verbatim: ""))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityIdentifier("strip.page.\(number)")
        .contextMenu {
            PageMenuItems(model: model, page: page, number: number, onChangePaper: onChangePaper)
        }
    }

    /// Find in notebook's matches on this page (flow 5).
    private var matches: Int { model.findCounts[page.id] ?? 0 }
}

/// The number of matches on a page while searching the notebook (flow 5,
/// Search A3): dark ink on the highlighter's yellow, in every theme.
struct FindCountBadge: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Text(verbatim: "\(count)")
                .font(.caption2.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(Tokens.Ink.inkBlack)
                .padding(.horizontal, 5)
                .frame(minWidth: 20, minHeight: 20)
                .background(Capsule().fill(Tokens.Ink.hlYellow))
                .overlay(Capsule().strokeBorder(Color.black.opacity(0.08))) // ink-content: the highlighter yellow's faint edge, the same in every theme
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .accessibilityHidden(true)
                .transition(.inkPop())
        }
    }
}

private struct PageCell: View {
    let model: NotebookEditorModel
    let page: InkPageInfo
    let onChangePaper: (String) -> Void

    @State private var isTargeted = false

    @Environment(\.inkColors) private var colors

    private var isCurrent: Bool { model.currentPage?.id == page.id }
    private var number: Int { (model.pages.firstIndex { $0.id == page.id } ?? page.index) + 1 }

    var body: some View {
        // The plain style keeps the cell one button for VoiceOver and the audit: under a style of its own the
        // page number showed through as its own text (the "4" contrast fault on the iPad).
        InkTapArea(inList: true) {
            model.go(toPage: page.id)
        } label: {
            VStack(spacing: Tokens.Spacing.s1) {
                PageThumbnail(model: model, page: page)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .strokeBorder(isCurrent || isTargeted ? colors.accent : colors.outlineStrong, lineWidth: isCurrent || isTargeted ? 2.5 : 1)
                    )
                    .overlay(alignment: .topLeading) {
                        FindCountBadge(count: model.findCounts[page.id] ?? 0).offset(x: -6, y: -6)
                    }
                    .overlay(alignment: .topTrailing) {
                        if page.bookmarked {
                            Image(systemName: "bookmark.fill")
                                .font(.footnote)
                                .foregroundStyle(Tokens.Ink.inkRed)
                                .padding(.trailing, Tokens.Spacing.s2)
                                .offset(y: -2)
                                .accessibilityLabel("Bookmarked")
                        }
                    }
                Text("\(number)")
                    .font(.caption.weight(isCurrent ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isCurrent ? colors.accent : colors.onSurfaceMuted)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityLabel("Page \(number)")
        .accessibilityValue((model.findCounts[page.id] ?? 0) > 0
            ? Text(verbatim: SearchL10n.format("%lld matches", model.findCounts[page.id] ?? 0)) : Text(verbatim: ""))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityIdentifier("pages.page.\(number)")
        .contextMenu {
            PageMenuItems(model: model, page: page, number: number, onChangePaper: onChangePaper)
        }
        .draggable(page.id) {
            PageThumbnail(model: model, page: page).frame(width: 80)
        }
        .dropDestination(for: String.self) { items, _ in
            guard let dragged = items.first, dragged != page.id else { return false }
            model.movePage(dragged, onto: page.id)
            return true
        } isTargeted: {
            isTargeted = $0
        }
    }
}

/// A page thumbnail from the page's saved SVG preview, on the page color with
/// its template.
struct PageThumbnail: View {
    let model: NotebookEditorModel
    let page: InkPageInfo

    @State private var image: UIImage?

    @Environment(\.inkColors) private var colors

    private var size: CGSize {
        CGSize(width: 108, height: 108 * page.shownSize.height / max(page.shownSize.width, 1))
    }

    var body: some View {
        ZStack {
            colors.page
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
            }
        }
        .aspectRatio(page.shownSize.width / max(page.shownSize.height, 1), contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .task(id: "\(page.id)-\(page.modifiedMs)-\(page.rotation)-\(page.template)-\(model.pagePapers[page.id]?.color ?? "")-\(model.notebookDirection)") {
            load()
        }
    }

    private func load() {
        if let cached = model.thumbnails.cached(page) {
            image = cached
            return
        }
        let id = page.id
        model.thumbnails.load(
            page, size: size, background: UIColor(colors.page), line: UIColor(colors.templateLine), rtl: model.isRightToLeft,
            svg: { [model] in model.pageSVG(id) },
            pictures: { [model] in model.thumbnailPicture($0) },
            done: { image = $0 }
        )
    }
}

/// The page menu's canvas items for any page: lock, Linked from, read mode
/// and live math (`e2-page-menu`, `f12-toggle`). They act on the open page,
/// so the held page opens first.
private struct PageMenuCanvasItems: View {
    @Bindable var model: NotebookEditorModel
    let page: InkPageInfo
    let number: Int
    var done: () -> Void = {}

    var body: some View {
        InkMenuItemButton(page.locked ? CanvasL10n.tr("Unlock page") : CanvasL10n.tr("Lock page"), systemImage: page.locked ? "lock.open" : "lock") {
            done()
            open()
            model.togglePageLock()
        }
        .accessibilityIdentifier("editor.lockPage")
        // The count only when it is known: the open page's (e2-page-menu shows it as a badge).
        InkMenuItemButton(isOpen && !model.linkedFrom.isEmpty ? CanvasL10n.format("Linked from (%lld)", model.linkedFrom.count)
                                                               : CanvasL10n.tr("Linked from"), systemImage: "link") {
            done()
            open()
            model.canvasSheet = .linkedFrom
        }
        InkMenuItemButton(model.readMode ? CanvasL10n.tr("Leave read mode") : CanvasL10n.tr("Read mode"), systemImage: "book") {
            done()
            open()
            model.setReadMode(!model.readMode)
        }
        .accessibilityIdentifier("editor.pageReadMode")
        InkToggle(isOn: Binding(get: { model.opensInRead }, set: { model.setOpensInRead($0) }), kind: .menuItem) {
            Label { Text(canvas: "Open in read mode") } icon: { Image(systemName: "book.closed") }
        }
        if model.hasInkTools {
            // f12_toggle: math for this page, typed or graphed, beside the live math switch.
            InkMenuItemButton(MathL10n.tr("Insert math…"), systemImage: "function") {
                done()
                open()
                model.canvasSheet = .math(.typed)
            }
            .accessibilityIdentifier("pageMenu.insertMath")
            InkMenuItemButton(MathL10n.tr("Graph…"), systemImage: "chart.xyaxis.line") {
                done()
                open()
                if let graph = model.insertGraph([]) { model.canvasSheet = .graph(graph.id, isNew: true) }
            }
            .accessibilityIdentifier("pageMenu.graph")
            // Live math (AUD-21, flow 12 switch A2): Off, This page, Notebook.
            InkMenuButton {
                Text(math: "Answers after =, using values on this page")
                InkPicker(selection: Binding(get: { model.liveMathMode }, set: { mode in open(); model.setLiveMathMode(mode) }), kind: .inline) {
                    Text(math: "Off").tag(LiveMathMode.off)
                    Text(math: "This page").tag(LiveMathMode.page)
                    Text(math: "Notebook").tag(LiveMathMode.notebook)
                } label: {
                    Text(math: "Live math")
                }
                Text(math: "Each page keeps its own variables, also when it is on for the notebook.")
            } label: {
                Label {
                    Text(verbatim: "\(MathL10n.tr("Live math")) · \(model.liveMathMode.title)")
                } icon: {
                    Image(systemName: "function")
                }
            }
            .accessibilityIdentifier("editor.liveMath")
        }
        if page.isWhiteboard {
            InkMenuItemButton(CanvasL10n.tr("Fit content"), systemImage: "arrow.up.left.and.arrow.down.right") {
                open()
                model.fitContent()
            }
        }
    }

    private var isOpen: Bool { model.currentPage?.id == page.id }

    private func open() {
        if !isOpen { model.go(to: number - 1) }
    }
}

/// The page menu's rules, as functions the tests can reach.
enum PageMenuRules {
    /// Delete page is dimmed on the only page (note menu T5).
    static func canDelete(pages: Int) -> Bool { pages > 1 }

    /// Add page while reading, and Change paper or Delete page on a page that can't be changed (read mode or a
    /// locked page), are dimmed, not hidden (note menu T5; the owner's beta: the menu offered what then did nothing).
    static func canAddPage(readMode: Bool) -> Bool { !readMode }
    static func canChangePage(readOnly: Bool) -> Bool { !readOnly }
}

/// The page menu (flow 2 `e2-page-menu`, flow 12 `f12-toggle`), for a page
/// held in the Pages panel or the strip; Delete page last. In the iPhone's
/// sheet each item closes the sheet first (`done`).
struct PageMenuItems: View {
    let model: NotebookEditorModel
    let page: InkPageInfo
    let number: Int
    let onChangePaper: (String) -> Void
    var done: () -> Void = {}

    var body: some View {
        // Three groups (e2-page-menu): the page itself, then what it is, then Delete. Sections, not dividers: a menu
        // draws a separator between them, and in the phone's list a divider was a row of its own with nothing to say
        // to VoiceOver (b14b iPhone audit, "Element has no description").
        Section {
            InkMenuItemButton("Duplicate", systemImage: "plus.square.on.square") { done(); model.duplicatePage(page.id) }
                .accessibilityIdentifier("pageMenu.duplicate")
            if model.hasCanvas {
                InkMenuItemButton(CanvasL10n.tr("Add whiteboard page"), systemImage: "square.dashed") { done(); model.addWhiteboardPage() }
            }
            InkMenuItemButton("Change paper…", systemImage: "doc.richtext") { done(); onChangePaper(page.id) }
            if number > 1 {
                InkMenuItemButton("Move up", systemImage: "arrow.up") { done(); model.movePage(from: number - 1, to: number - 2) }
            }
            if number < model.pages.count {
                InkMenuItemButton("Move down", systemImage: "arrow.down") { done(); model.movePage(from: number - 1, to: number) }
            }
        }
        Section {
            InkMenuItemButton(page.bookmarked ? "Remove bookmark" : "Bookmark", systemImage: page.bookmarked ? "bookmark.slash" : "bookmark") {
                done()
                model.toggleBookmark(page.id)
            }
            .accessibilityIdentifier("pageMenu.bookmark")
            if model.hasCanvas {
                // Lock, Linked from, read mode and live math act on the open
                // page, so a held page opens first.
                PageMenuCanvasItems(model: model, page: page, number: number, done: done)
            }
        }
        Section {
            InkMenuItemButton("Delete page", systemImage: "trash", role: .destructive) { done(); model.deletePage(page.id) }
                .disabled(!PageMenuRules.canDelete(pages: model.pages.count))
                .accessibilityIdentifier("pageMenu.delete")
        }
    }
}

/// How a held page shows its menu: the system menu at the page on an iPad,
/// a sheet on an iPhone (`e2-phone-page-menu`), closed by a swipe down.
struct PageMenuPresentation: ViewModifier {
    let model: NotebookEditorModel
    let page: InkPageInfo
    let number: Int
    let onChangePaper: (String) -> Void
    var isOn = true

    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var showsSheet = false

    func body(content: Content) -> some View {
        if sizeClass == .compact {
            // A high-priority hold: on a page that is a button (the overview), a plain
            // onLongPressGesture lost to the button's tap, which opened the page and closed the
            // overview with the sheet. VoiceOver gets the menu as an action (HIG: Accessibility).
            content
                .highPriorityGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in if isOn { showsSheet = true } })
                .accessibilityAction(named: Text("Page menu")) { if isOn { showsSheet = true } }
                .sheet(isPresented: $showsSheet) {
                    PageMenuSheet(model: model, page: page, number: number, onChangePaper: onChangePaper)
                        .inkThemed()
                }
        } else {
            content.contextMenu {
                if isOn {
                    PageMenuItems(model: model, page: page, number: number, onChangePaper: onChangePaper)
                }
            }
        }
    }
}

/// The page menu as a sheet on an iPhone: the page's title on top, the
/// items as a list, at full height only, so 44 pt rows stay 44 pt (#284).
private struct PageMenuSheet: View {
    let model: NotebookEditorModel
    let page: InkPageInfo
    let number: Int
    let onChangePaper: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            List {
                PageMenuItems(model: model, page: page, number: number, onChangePaper: onChangePaper, done: { dismiss() })
            }
            .labelStyle(PageMenuLabelStyle(large: typeSize.isAccessibilitySize))
            .navigationTitle(Text("Page \(number)"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("pageMenu.sheet")
    }
}

/// The page menu's rows in the phone's list: the system's label, and at the accessibility text sizes the icon above
/// the title, which takes the row's whole width and wraps, whole (b14b iPhone audit: Duplicate and Change paper… were
/// cut off at the largest size; HIG: Typography, larger text).
private struct PageMenuLabelStyle: LabelStyle {
    let large: Bool

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if large {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                configuration.icon
                configuration.title
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            Label(configuration)
        }
    }
}

extension View {
    /// Page order follows the notebook, not the app's language (spec 02, UI-08.6): page 1 on the right in a
    /// right-to-left notebook, on the left otherwise. Put it on a grid of pages, and `appDirection()` on each tile so
    /// its badges and words keep the app's direction.
    func notebookPageOrder(rightToLeft: Bool) -> some View {
        environment(\.layoutDirection, rightToLeft ? .rightToLeft : .leftToRight)
    }

    /// Back to the app's own direction, inside a grid laid out in the notebook's.
    func appDirection() -> some View {
        environment(\.layoutDirection, AppSettings.shared.isRightToLeft ? .rightToLeft : .leftToRight)
    }
}
