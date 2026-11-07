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

    @State private var tab: PanelTab = .pages
    /// Pages as a list instead of the grid (flow 2, Pages A1); kept on this device.
    @AppStorage("editor.pages.list") private var asList = false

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
                pagesLine
                if asList { pagesList } else { pagesGrid }
            case .bookmarks: bookmarksList
            case .outline: CanvasOutlinePanel(model: model)
            case .layers: LayersPanel(model: model)
            }

            if tab == .pages || tab == .bookmarks {
            Button(action: onAddPage) {
                Label("Add page", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                    .background(
                        RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                            .fill(colors.surfaceRaised)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                            .strokeBorder(colors.outline, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("pages.add")
            .padding(Tokens.Spacing.s3 + 2)
            .overlay(alignment: .top) { Rectangle().fill(colors.surfaceSunken).frame(height: 1) }
            }
        }
        .background(colors.surface)
        .onAppear { model.saveNow() }
    }

    /// The tabs on a sunken track, the open one raised in the accent.
    private var tabs: some View {
        HStack(spacing: 2) {
            ForEach(PanelTab.allCases) { item in
                let selected = tab == item
                Button {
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
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
                .accessibilityIdentifier("pages.tab.\(item.rawValue)")
            }
        }
        .padding(3)
        .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    /// The pages under the outline's headings; empty without headings.
    private var groups: [PageGroup] { PageGrouping.groups(pages: model.pages, outline: model.outline) }

    /// "48 pages, grouped by your headings" (or "48 pages"), and the grid or
    /// list switch at its end.
    private var pagesLine: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Text(verbatim: groups.isEmpty
                 ? L10n.tr("\(model.pages.count) pages")
                 : L10n.tr("\(model.pages.count) pages, grouped by your headings"))
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("pages.line")
            Button {
                withInkAnimation(Tokens.Motion.select) { asList.toggle() }
            } label: {
                Image(systemName: asList ? "square.grid.2x2" : "list.bullet")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: 36, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(asList ? Text("Show as grid") : Text("Show as list"))
            .accessibilityIdentifier("pages.layout")
        }
        .padding(.horizontal, Tokens.Spacing.s3 + 2)
        .padding(.bottom, Tokens.Spacing.s2)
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
                                .id(page.id)
                        }
                    }
                    .padding(.horizontal, Tokens.Spacing.s3 + 2)
                    .padding(.bottom, Tokens.Spacing.s3)
                } else {
                    LazyVStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                        ForEach(groups) { group in
                            if group.heading != nil { groupHeader(group) }
                            LazyVGrid(columns: pageColumns, spacing: Tokens.Spacing.s4) {
                                ForEach(group.pages) { page in
                                    PageCell(model: model, page: page, onChangePaper: onChangePaper)
                                        .id(page.id)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, Tokens.Spacing.s3 + 2)
                    .padding(.bottom, Tokens.Spacing.s3)
                }
            }
            .onAppear {
                if let id = model.currentPage?.id { proxy.scrollTo(id, anchor: .center) }
            }
        }
    }

    /// The pages as rows: a small thumbnail, the page and its heading or paper.
    private var pagesList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(model.pages.enumerated()), id: \.element.id) { index, page in
                        let current = model.currentPage?.id == page.id
                        Button {
                            model.go(toPage: page.id)
                        } label: {
                            HStack(spacing: Tokens.Spacing.s3) {
                                PageThumbnail(model: model, page: page)
                                    .frame(width: 36)
                                    .overlay(RoundedRectangle(cornerRadius: 4)
                                        .strokeBorder(current ? colors.accent : colors.outline, lineWidth: current ? 2 : 1))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Page \(index + 1)")
                                        .font(.subheadline.weight(current ? .semibold : .regular))
                                        .foregroundStyle(current ? colors.accent : colors.onSurface)
                                    Text(verbatim: PageGrouping.heading(for: page.id, in: groups) ?? PaperTemplate.title(page.template))
                                        .font(.caption)
                                        .foregroundStyle(colors.onSurfaceMuted)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 0)
                                if page.bookmarked {
                                    Image(systemName: "bookmark.fill")
                                        .foregroundStyle(Tokens.Ink.inkRed)
                                        .accessibilityLabel("Bookmarked")
                                }
                            }
                            .padding(.horizontal, Tokens.Spacing.s2)
                            .padding(.vertical, Tokens.Spacing.s1)
                            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                                .fill(current ? colors.surfaceRaised : Color.clear))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(current ? .isSelected : [])
                        .accessibilityIdentifier("pages.row.\(index + 1)")
                        .id(page.id)
                    }
                }
                .padding(.horizontal, Tokens.Spacing.s3 + 2)
                .padding(.bottom, Tokens.Spacing.s3)
            }
            .onAppear {
                if let id = model.currentPage?.id { proxy.scrollTo(id, anchor: .center) }
            }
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
                VStack(spacing: 2) {
                    ForEach(model.bookmarkedPages) { page in
                        Button {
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
                                Text(PaperTemplate.title(page.template))
                                    .font(.caption)
                                    .foregroundStyle(colors.onSurfaceMuted)
                            }
                            .padding(.horizontal, Tokens.Spacing.s3)
                            .frame(minHeight: Tokens.Size.hitTarget)
                            .background(
                                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                                    .fill(model.currentPage?.id == page.id ? colors.surfaceRaised : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                    }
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

    @Environment(\.inkColors) private var colors

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: Tokens.Spacing.s3) {
                    ForEach(Array(model.pages.enumerated()), id: \.element.id) { index, page in
                        StripCell(model: model, page: page, number: index + 1)
                            .id(page.id)
                    }
                    Button(action: onAddPage) {
                        InkIconView(icon: .plus, size: 18)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .frame(width: 84, height: 40)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(colors.outline, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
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

    @Environment(\.inkColors) private var colors

    private var isCurrent: Bool { model.currentPage?.id == page.id }

    var body: some View {
        Button {
            model.go(toPage: page.id)
        } label: {
            VStack(spacing: Tokens.Spacing.s2) {
                PageThumbnail(model: model, page: page)
                    .frame(width: 84)
                    .padding(isCurrent ? 2.5 : 1)
                    .background(
                        RoundedRectangle(cornerRadius: isCurrent ? 6 : 5)
                            .fill(isCurrent ? colors.accent : colors.outline)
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
        .buttonStyle(.plain)
        .accessibilityLabel("Page \(number)")
        .accessibilityValue(matches > 0 ? Text(verbatim: SearchL10n.format("%lld matches", matches)) : Text(verbatim: ""))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityIdentifier("strip.page.\(number)")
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
                .overlay(Capsule().strokeBorder(Color.black.opacity(0.08)))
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
        Button {
            model.go(toPage: page.id)
        } label: {
            VStack(spacing: Tokens.Spacing.s1) {
                PageThumbnail(model: model, page: page)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .strokeBorder(isCurrent || isTargeted ? colors.accent : colors.outline, lineWidth: isCurrent || isTargeted ? 2.5 : 1)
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
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Page \(number)")
        .accessibilityValue((model.findCounts[page.id] ?? 0) > 0
            ? Text(verbatim: SearchL10n.format("%lld matches", model.findCounts[page.id] ?? 0)) : Text(verbatim: ""))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityIdentifier("pages.page.\(number)")
        .contextMenu {
            Button("Duplicate", systemImage: "plus.square.on.square") { model.duplicatePage(page.id) }
            Button(page.bookmarked ? "Remove bookmark" : "Bookmark", systemImage: page.bookmarked ? "bookmark.slash" : "bookmark") {
                model.toggleBookmark(page.id)
            }
            Button("Change paper", systemImage: "doc.richtext") { onChangePaper(page.id) }
            if number > 1 {
                Button("Move up", systemImage: "arrow.up") { model.movePage(from: number - 1, to: number - 2) }
            }
            if number < model.pages.count {
                Button("Move down", systemImage: "arrow.down") { model.movePage(from: number - 1, to: number) }
            }
            Divider()
            Button("Delete page", systemImage: "trash", role: .destructive) { model.deletePage(page.id) }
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
        CGSize(width: 108, height: 108 * page.height / max(page.width, 1))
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
        .aspectRatio(page.width / max(page.height, 1), contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .task(id: "\(page.id)-\(page.modifiedMs)-\(page.template)") {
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
            page, size: size, background: UIColor(colors.page), line: UIColor(colors.templateLine),
            svg: { [model] in model.pageSVG(id) },
            pictures: { [model] in model.thumbnailPicture($0) },
            done: { image = $0 }
        )
    }
}

/// Picks the paper for a new page, or changes the paper of a page (PAG-03,
/// PAG-04, PAG-07), laid out as flow 2's Templates A1: the papers in a grid, the
/// options beside them, and the summary with the buttons at the foot.
struct TemplatePickerSheet: View {
    let model: NotebookEditorModel
    let sheet: PaperSheet
    /// Flow 10, Capture A3: scan paper into new pages instead.
    var onScan: (() -> Void)?

    @State private var template: String = "lined"
    @State private var position: PagePosition = .afterCurrent

    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    private var isAdding: Bool { sheet == .add }
    /// At the accessibility sizes the options go under the papers.
    private var stacked: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(colors.surfaceSunken).frame(height: 1)
            categories
            if stacked {
                ScrollView {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                        grid
                        options
                    }
                    .padding(.horizontal, Tokens.Spacing.s6)
                    .padding(.vertical, Tokens.Spacing.s4)
                }
            } else {
                HStack(spacing: 0) {
                    ScrollView {
                        grid
                            .padding(.horizontal, Tokens.Spacing.s6)
                            .padding(.vertical, Tokens.Spacing.s4)
                    }
                    Rectangle().fill(colors.surfaceSunken).frame(width: 1)
                    ScrollView {
                        options
                            .padding(.horizontal, 20)
                            .padding(.vertical, Tokens.Spacing.s4)
                    }
                    .frame(width: 240)
                }
            }
            Rectangle().fill(colors.surfaceSunken).frame(height: 1)
            footer
        }
        .background(colors.surfaceRaised)
        .presentationSizing(.page)
        .onAppear {
            // New pages get the current page's paper by default (PAG-04).
            switch sheet {
            case .add:
                template = model.currentPage?.template ?? model.templates.first ?? "blank"
            case .change(let id):
                template = model.pages.first { $0.id == id }?.template ?? "blank"
            }
        }
    }

    private var header: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(colors.surface))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("template.close")
            Text(isAdding ? "Add page" : "Change paper")
                .font(.headline)
                .foregroundStyle(colors.onSurface)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            if isAdding, let onScan {
                Button(action: onScan) {
                    Label { Text(scan: "Scan") } icon: { Image(systemName: "doc.viewfinder") }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .padding(.horizontal, 12)
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(colors.surface))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text(scan: "Scan paper into new pages after this one"))
                .accessibilityIdentifier("template.scan")
            } else {
                Color.clear.frame(width: Tokens.Size.hitTarget, height: 1)
            }
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .frame(minHeight: 64)
    }

    /// The template categories (flow 2, Templates A1). Only Paper has
    /// templates in the core today, so it is the one chip.
    private var categories: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Text("Paper")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.surface)
                .padding(.horizontal, 14)
                .frame(minHeight: 32)
                .background(Capsule().fill(colors.onSurface))
                .accessibilityAddTraits([.isHeader, .isSelected])
                .accessibilityIdentifier("template.category.paper")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.top, Tokens.Spacing.s3)
    }

    /// The core's papers in the prototype's order: Blank, Lined, Grid, Dotted.
    private var papers: [String] {
        let order = ["blank", "lined", "grid", "dotted"]
        return model.templates.sorted { (order.firstIndex(of: $0) ?? order.count) < (order.firstIndex(of: $1) ?? order.count) }
    }

    /// "Lined, A4 portrait": the paper and the size the page will have.
    private var summary: String {
        switch sheet {
        case .add:
            return model.paperSummary(template: template, position: position)
        case .change(let id):
            let name = PaperTemplate.title(template)
            guard let page = model.pages.first(where: { $0.id == id }), let size = PaperSizeName.describe(page.size) else { return name }
            return "\(name), \(size)"
        }
    }

    private var grid: some View {
        // Five papers to a row as in the prototype; at the accessibility sizes as many as fit.
        LazyVGrid(columns: stacked
                  ? [GridItem(.adaptive(minimum: 110), spacing: Tokens.Spacing.s3)]
                  : Array(repeating: GridItem(.flexible(minimum: 110), spacing: Tokens.Spacing.s3), count: 5),
                  spacing: 20) {
            ForEach(papers, id: \.self) { name in
                let selected = template == name
                Button {
                    template = name
                } label: {
                    VStack(spacing: Tokens.Spacing.s2) {
                        TemplatePreview(name: name)
                            .frame(width: 104, height: 138)
                            .padding(3)
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(selected ? colors.accent : Color.clear, lineWidth: 3)
                            )
                        Text(PaperTemplate.title(name))
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(selected ? colors.accent : colors.onSurface)
                            .multilineTextAlignment(.center)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(PaperTemplate.title(name))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("template.\(name)")
            }
        }
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            if isAdding {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    Text("Where")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(PagePosition.allCases) { place in
                        radio(place)
                    }
                }
            }
            Text("Every page can have its own paper. You can change it later from the page menu.")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func radio(_ place: PagePosition) -> some View {
        let selected = position == place
        return Button {
            position = place
        } label: {
            HStack(spacing: Tokens.Spacing.s2) {
                ZStack {
                    Circle().strokeBorder(selected ? colors.accent : colors.outlineStrong, lineWidth: 1.5)
                    if selected { Circle().fill(colors.accent).padding(5) }
                }
                .frame(width: 20, height: 20)
                Text(verbatim: place.title)
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurface)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("template.where.\(place.rawValue)")
    }

    private var footer: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Text(verbatim: summary)
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                dismiss()
            } label: {
                Text("Cancel")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .padding(.horizontal, 22)
                    .frame(minHeight: 52)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(colors.outline, lineWidth: 1)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button {
                switch sheet {
                case .add: model.addPage(template: template, position: position)
                case .change(let id): model.setTemplate(template, for: id)
                }
                dismiss()
            } label: {
                Text(isAdding ? "Add page" : "Apply")
                    .font(.headline)
                    .foregroundStyle(colors.onAccent)
                    .padding(.horizontal, 26)
                    .frame(minHeight: 52)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(colors.accent))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("template.confirm")
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.vertical, 14)
    }
}
