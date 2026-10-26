// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import SwiftUI

enum DocumentSidebarTab: String, CaseIterable, Identifiable {
    case contents, pages, notes, search

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .contents: "Contents"
        case .pages: "Pages"
        case .notes: "Notes"
        case .search: "Search"
        }
    }
}

/// The PDF sidebar (DOC-04): outline, page thumbnails, highlights and notes, search.
struct DocumentSidebar: View {
    @Bindable var model: PDFReaderModel
    @Binding var tab: DocumentSidebarTab

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(DocumentSidebarTab.allCases) { item in
                    Button { tab = item } label: {
                        Text(item.title)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(tab == item ? colors.accent : colors.onSurfaceMuted)
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .overlay(alignment: .bottom) {
                                Rectangle().fill(tab == item ? colors.accent : .clear).frame(height: 2)
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == item ? .isSelected : [])
                    .accessibilityIdentifier("pdf.sidebar.\(item.rawValue)")
                }
            }
            .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 1) }
            Group {
                switch tab {
                case .contents: OutlineList(model: model)
                case .pages: PageGrid(model: model)
                case .notes: AnnotationList(model: model)
                case .search: DocumentSearchPanel(model: model)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .background(colors.surface)
    }
}

// MARK: - Contents

private struct OutlineList: View {
    @Bindable var model: PDFReaderModel

    @Environment(\.inkColors) private var colors

    var body: some View {
        if model.outline.isEmpty {
            ContentUnavailableView {
                Label("No contents", systemImage: "list.bullet.indent")
            } description: {
                Text("This PDF has no table of contents.")
            }
        } else {
            let current = model.currentSection?.index
            List(model.outline) { item in
                Button {
                    if let page = item.page { model.go(toPage: page) }
                } label: {
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: item.title)
                            .font(.subheadline.weight(item.level == 0 || item.index == current ? .semibold : .regular))
                            .foregroundStyle(item.page == nil ? colors.onSurfaceMuted : (item.index == current ? colors.accent : colors.onSurface))
                            .lineLimit(2)
                        Spacer(minLength: Tokens.Spacing.s2)
                        if let page = item.page {
                            Text(verbatim: model.pdf.page(at: page)?.label ?? String(page + 1))
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                    }
                    .padding(.leading, CGFloat(min(item.level, 4)) * 16)
                    .wholeRowTappable()
                }
                .buttonStyle(.plain)
                // DOC-04: an entry that points nowhere is grayed out.
                .disabled(item.page == nil)
                .listRowBackground(item.index == current ? colors.surfaceRaised : Color.clear)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
    }
}

// MARK: - Pages

private struct PageGrid: View {
    @Bindable var model: PDFReaderModel

    @Environment(\.inkColors) private var colors

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: Tokens.Spacing.s3)], spacing: Tokens.Spacing.s3) {
                    ForEach(0..<model.pageCount, id: \.self) { index in
                        Button { model.go(toPage: index) } label: {
                            VStack(spacing: Tokens.Spacing.s1) {
                                PDFPageThumbnail(pdf: model.pdf, index: index)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 2)
                                            .strokeBorder(index == model.currentPage ? colors.accent : colors.outline,
                                                          lineWidth: index == model.currentPage ? 2.5 : 1)
                                    )
                                    .overlay(alignment: .topTrailing) {
                                        if hasNotes(index) {
                                            Circle().fill(colors.accent).frame(width: 8, height: 8).padding(4)
                                        }
                                    }
                                Text(verbatim: model.pdf.page(at: index)?.label ?? String(index + 1))
                                    .font(.caption.weight(index == model.currentPage ? .semibold : .regular))
                                    .foregroundStyle(index == model.currentPage ? colors.accent : colors.onSurfaceMuted)
                            }
                        }
                        .buttonStyle(.plain)
                        .id(index)
                        .accessibilityLabel(Text("Page \(index + 1)"))
                    }
                }
                .padding(Tokens.Spacing.s3)
            }
            .onAppear { proxy.scrollTo(model.currentPage, anchor: .center) }
        }
    }

    /// Pages with annotations get a dot (DOC-04).
    private func hasNotes(_ index: Int) -> Bool {
        !(model.highlightsByPage[index]?.isEmpty ?? true) || model.inkedPages.contains(index)
    }
}

/// A page thumbnail, made when it scrolls into view (DOC-14).
private struct PDFPageThumbnail: View {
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

// MARK: - Notes

private struct AnnotationList: View {
    @Bindable var model: PDFReaderModel

    @Environment(\.inkColors) private var colors

    var body: some View {
        if model.highlights.isEmpty && model.inkedPages.isEmpty {
            ContentUnavailableView {
                Label("No notes yet", systemImage: "highlighter")
            } description: {
                Text("Highlights and ink you add show up here.")
            }
        } else {
            List {
                ForEach(model.highlights) { highlight in
                    Button {
                        model.show(highlight)
                    } label: {
                        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(HighlightPalette.entry(for: highlight.color)?.color ?? .yellow)
                                .frame(width: 4)
                            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                                Text("Page \((highlight.page ?? 0) + 1)")
                                    .font(.caption)
                                    .foregroundStyle(colors.onSurfaceMuted)
                                if !highlight.quote.isEmpty {
                                    Text(verbatim: highlight.quote)
                                        .font(.subheadline)
                                        .foregroundStyle(colors.onSurface)
                                        .lineLimit(3)
                                }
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
                    .contextMenu {
                        Button { model.activeHighlight = highlight } label: { Label("Edit", systemImage: "pencil") }
                        Button(role: .destructive) { model.delete(highlight) } label: { Label("Delete", systemImage: "trash") }
                    }
                }
                ForEach(model.inkedPages.sorted(), id: \.self) { page in
                    Button { model.go(toPage: page) } label: {
                        Label {
                            Text("Page \(page + 1) · ink")
                        } icon: {
                            InkIconView(icon: .pen, size: 16)
                        }
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurface)
                    }
                    .buttonStyle(.plain)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
    }
}

// MARK: - Search

struct DocumentSearchPanel: View {
    @Bindable var model: PDFReaderModel

    @Environment(\.inkColors) private var colors
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: "magnifyingglass").foregroundStyle(colors.onSurfaceMuted)
                TextField("Search in this document", text: $model.searchQuery)
                    .focused($focused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .onChange(of: model.searchQuery) { _, _ in model.search() }
                    .accessibilityIdentifier("pdf.search.field")
                if !model.searchQuery.isEmpty {
                    Button { model.clearSearch() } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(colors.onSurfaceMuted)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Clear"))
                }
            }
            .padding(Tokens.Spacing.s3)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(colors.surfaceSunken))
            .padding(Tokens.Spacing.s3)

            if model.isSearching {
                ProgressView().padding()
                Spacer()
            } else if !model.searchQuery.isEmpty && model.searchHits.isEmpty {
                ContentUnavailableView.search(text: model.searchQuery)
            } else {
                List(model.searchHits) { hit in
                    Button { model.show(hit) } label: {
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                            if let page = hit.page {
                                Text("Page \(page + 1)")
                                    .font(.caption)
                                    .foregroundStyle(colors.onSurfaceMuted)
                            }
                            DocSnippetText(snippet: hit.snippet, highlight: colors.accent)
                                .font(.subheadline)
                                .foregroundStyle(colors.onSurface)
                                .lineLimit(3)
                        }
                        .wholeRowTappable()
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(model.focusedHit?.id == hit.id ? colors.surfaceRaised : Color.clear)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .onAppear { focused = model.searchQuery.isEmpty }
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
