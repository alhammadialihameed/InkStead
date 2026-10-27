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

    @Environment(\.inkColors) private var colors

    enum PanelTab: String, CaseIterable, Identifiable {
        case pages, bookmarks, outline, layers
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
            Picker("Show", selection: $tab) {
                ForEach(PanelTab.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, Tokens.Spacing.s3 + 2)
            .padding(.vertical, Tokens.Spacing.s3)

            switch tab {
            case .pages: pagesGrid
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

    private var pagesGrid: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: Tokens.Spacing.s3), GridItem(.flexible(), spacing: Tokens.Spacing.s3)],
                    spacing: Tokens.Spacing.s4
                ) {
                    ForEach(model.pages) { page in
                        PageCell(model: model, page: page, onChangePaper: onChangePaper)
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
                                Text("Page \(page.index + 1)")
                                    .font(.subheadline)
                                    .foregroundStyle(colors.onSurface)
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
                            .strokeBorder(isCurrent || isTargeted ? colors.accent : colors.outline, lineWidth: isCurrent || isTargeted ? 2 : 1)
                    )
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
            done: { image = $0 }
        )
    }
}

/// Picks the paper for a new page, or changes the paper of a page (PAG-03, PAG-04, PAG-07).
struct TemplatePickerSheet: View {
    let model: NotebookEditorModel
    let sheet: PaperSheet

    @State private var template: String = "lined"
    @State private var position: PagePosition = .afterCurrent

    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    private var isAdding: Bool { sheet == .add }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 104, maximum: 140), spacing: Tokens.Spacing.s3)],
                              spacing: Tokens.Spacing.s6) {
                        ForEach(model.templates, id: \.self) { name in
                            Button {
                                template = name
                            } label: {
                                VStack(spacing: Tokens.Spacing.s2) {
                                    TemplatePreview(name: name)
                                        .frame(width: 104)
                                        .padding(3)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: Tokens.Radius.s + 2, style: .continuous)
                                                .strokeBorder(template == name ? colors.accent : Color.clear, lineWidth: 2)
                                        )
                                    Text(PaperTemplate.title(name))
                                        .font(.footnote.weight(.medium))
                                        .foregroundStyle(template == name ? colors.accent : colors.onSurface)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(PaperTemplate.title(name))
                            .accessibilityAddTraits(template == name ? .isSelected : [])
                            .accessibilityIdentifier("template.\(name)")
                        }
                    }
                    if isAdding {
                        Picker("Where", selection: $position) {
                            ForEach(PagePosition.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                }
                .padding(Tokens.Spacing.s6)
            }
            .background(colors.surfaceRaised)
            .navigationTitle(isAdding ? "Add page" : "Change paper")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isAdding ? "Add page" : "Apply") {
                        switch sheet {
                        case .add: model.addPage(template: template, position: position)
                        case .change(let id): model.setTemplate(template, for: id)
                        }
                        dismiss()
                    }
                    .accessibilityIdentifier("template.confirm")
                }
            }
        }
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
}
