// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The excerpt pen's menu by its loop (flow 4, Margin A3) and the
// collection the excerpts land in (Margin A4).

// MARK: - Excerpt menu (Margin A3)

/// Under the loop: Drag to a note, Copy, Send to… and Add to collection,
/// over the link the excerpt keeps. Escape (and the VoiceOver escape) closes it.
struct ExcerptMenu: View {
    @Bindable var model: PDFReaderModel
    let area: ExcerptArea
    let onToNote: () -> Void
    let onSend: () -> Void
    let onCollection: () -> Void
    let onCancel: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(spacing: 0) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 0)], spacing: 0) {
                action("Drag to a note", symbol: "note.text.badge.plus", id: "excerpt.note", run: onToNote)
                action("Copy", symbol: "doc.on.doc", id: "excerpt.copy") {
                    model.copyExcerpt(area)
                    onCancel()
                }
                action("Send to…", symbol: "paperplane", id: "excerpt.send", run: onSend)
                action("Add to collection", symbol: "square.grid.2x2", id: "excerpt.collection", run: onCollection)
            }
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
                Image(systemName: "link")
                    .font(.caption)
                    .foregroundStyle(colors.accent)
                    .accessibilityHidden(true)
                Text("Keeps a link back to \(model.title), p. \(model.pageLabel(area.page))")
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Tokens.Spacing.s2)
            .padding(.top, Tokens.Spacing.s2)
            .padding(.bottom, 2)
            .overlay(alignment: .top) { Rectangle().fill(colors.outline).frame(height: 1) }
            .padding(.top, Tokens.Spacing.s1)
        }
        .padding(Tokens.Spacing.s2)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                .fill(colors.surfaceRaised)
                .shadow(color: .black.opacity(0.16), radius: 22, y: 12)
        )
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Excerpt"))
        .accessibilityIdentifier("pdf.excerptMenu")
        // Escape on a keyboard, and the escape gesture with VoiceOver, close it (no Cancel button).
        .accessibilityAction(.escape, onCancel)
        .background {
            InkTapArea(action: onCancel) { Color.clear }
                .keyboardShortcut(.cancelAction)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
    }

    private func action(_ title: LocalizedStringKey, symbol: String, id: String, run: @escaping () -> Void) -> some View {
        InkTapArea(action: run) {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.body)
                    .frame(minHeight: 22)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.caption.weight(.medium))
                    .lineLimit(3)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(colors.onSurface)
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget + 8)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier(id)
    }
}

// MARK: - Collection (Margin A4)

/// The excerpts of a collection note beside the pages: each with its
/// picture, its source and page; a tap goes back to that page.
struct ExcerptCollectionPane: View {
    @Bindable var model: PDFReaderModel
    let path: String
    let onSwap: () -> Void
    let onOpenNote: () -> Void
    let onClose: () -> Void

    @AppStorage("excerpts.layout") private var layout = "grid"
    @State private var collection = ExcerptCollection(entries: [])
    @State private var loaded = false
    @Environment(\.inkColors) private var colors
    /// Absent in previews.
    @Environment(LibraryStore.self) private var store: LibraryStore?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                header
                if loaded, collection.entries.isEmpty {
                    emptyState
                } else if layout == "list" {
                    VStack(spacing: Tokens.Spacing.s2) {
                        ForEach(collection.entries) { entry in row(entry) }
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: Tokens.Spacing.s3)], spacing: Tokens.Spacing.s3) {
                        ForEach(collection.entries) { entry in card(entry) }
                    }
                }
            }
            .padding(Tokens.Spacing.s6)
        }
        .frame(maxWidth: .infinity)
        .background(colors.surface)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pdf.collection")
        .task(id: "\(path)#\(model.excerptRevision)") {
            collection = model.collection(at: path)
            loaded = true
        }
    }

    /// "COLLECTION" over the name, the count, and the actions: one collection per PDF this phase (P9), so no New.
    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack(alignment: .top, spacing: Tokens.Spacing.s2) {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                    Text("Collection")
                        .textCase(.uppercase)
                        .font(.footnote.weight(.semibold))
                        .tracking(0.6)
                        .foregroundStyle(colors.onSurfaceMuted)
                    Text(verbatim: LibraryPath.stem(path))
                        .font(.system(.largeTitle, design: .serif).weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Group {
                        if loaded, collection.entries.isEmpty {
                            Text("No excerpts yet")
                        } else {
                            Text("\(collection.entries.count) excerpts · \(collection.sourceCount) sources")
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityIdentifier("pdf.collection.count")
                }
                Spacer(minLength: Tokens.Spacing.s2)
                DocBarButton(label: "Swap sides", id: "pdf.split.swap", action: onSwap) {
                    Image(systemName: "rectangle.split.2x1")
                }
                DocBarButton(label: "Close collection", id: "pdf.split.close", action: onClose) {
                    Image(systemName: "xmark")
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Tokens.Spacing.s3) { makeNote; Spacer(minLength: Tokens.Spacing.s3); layoutPicker }
                VStack(alignment: .leading, spacing: Tokens.Spacing.s3) { makeNote; layoutPicker }
            }
        }
    }

    /// "Make a note": the collection as a Markdown note beside the pages.
    private var makeNote: some View {
        InkButton("Make a note", systemImage: "doc.text", variant: .secondary, action: onOpenNote)
            .accessibilityIdentifier("pdf.collection.note")
    }

    /// No excerpts yet: what to do, and the excerpt pen in one tap.
    private var emptyState: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text("Collect excerpts here")
                .font(.title3.weight(.semibold))
                .foregroundStyle(colors.onSurface)
            Text("Loop anything with the excerpt pen, then choose Add to collection.")
                .font(.body)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
            InkButton("Pick the excerpt pen", systemImage: "scissors") { model.tool = .excerpt }
                .accessibilityIdentifier("pdf.collection.pickPen")
        }
        .padding(Tokens.Spacing.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                .strokeBorder(colors.outlineStrong, style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pdf.collection.empty")
    }

    private var layoutPicker: some View {
        InkSegmentedControl(Text("Layout"), selection: $layout, segments: [
            InkSegment("grid", Text("Grid")), InkSegment("list", Text("List")),
        ])
        .fixedSize()
        .accessibilityIdentifier("pdf.collection.layout")
    }

    private func card(_ entry: ExcerptCollection.Entry) -> some View {
        InkTapArea { go(to: entry) } label: {
            VStack(alignment: .leading, spacing: 0) {
                ExcerptPicture(model: model, entry: entry, notePath: path)
                    .frame(height: 150)
                    .frame(maxWidth: .infinity)
                    .background(colors.page)
                Rectangle().fill(colors.outline).frame(height: 1)
                caption(entry)
                    .padding(Tokens.Spacing.s3)
            }
            .background(colors.surfaceRaised)
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Goes to the page"))
        .accessibilityIdentifier("pdf.collection.entry")
    }

    private func row(_ entry: ExcerptCollection.Entry) -> some View {
        InkTapArea { go(to: entry) } label: {
            HStack(spacing: Tokens.Spacing.s3) {
                ExcerptPicture(model: model, entry: entry, notePath: path)
                    .frame(width: 96, height: 64)
                    .background(colors.page)
                    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
                caption(entry)
                Spacer(minLength: 0)
            }
            .padding(Tokens.Spacing.s2)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(colors.outlineStrong, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Goes to the page"))
        .accessibilityIdentifier("pdf.collection.entry")
    }

    private func caption(_ entry: ExcerptCollection.Entry) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            Group {
                if let first = entry.quote.split(separator: "\n").first {
                    Text(verbatim: String(first))
                } else {
                    Text("Excerpt")
                }
            }
            .font(.headline)
            .foregroundStyle(colors.onSurface)
            .lineLimit(2)
            Label {
                Text(verbatim: entry.label)
            } icon: {
                Image(systemName: "link")
            }
            .font(.subheadline)
            .foregroundStyle(colors.onSurfaceMuted)
            .lineLimit(1)
        }
    }

    /// Back to the page: in this PDF, or the PDF it came from.
    private func go(to entry: ExcerptCollection.Entry) {
        if entry.source == LibraryPath.lastComponent(model.path) {
            model.jump(toPage: entry.page)
            return
        }
        let candidates = [LibraryPath.join(LibraryPath.parent(path), entry.source), entry.source]
        guard let store, let target = candidates.first(where: { (try? model.library.item($0)) != nil }) else {
            model.toast = L10n.tr("This item is no longer in the library")
            return
        }
        store.open(path: target, from: model.title, pageID: String(entry.page))
    }
}

/// An excerpt's picture, read from the library.
private struct ExcerptPicture: View {
    let model: PDFReaderModel
    let entry: ExcerptCollection.Entry
    let notePath: String

    @State private var image: UIImage?
    @Environment(\.inkColors) private var colors

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(Tokens.Spacing.s3)
            } else if !entry.quote.isEmpty {
                Text(verbatim: "“\(entry.quote)”")
                    .font(.system(.body, design: .serif).italic())
                    .foregroundStyle(Tokens.Ink.inkBlack)
                    .lineLimit(4)
                    .padding(Tokens.Spacing.s3)
            } else {
                Image(systemName: "photo")
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityHidden(true)
        .task(id: entry.image) {
            guard let name = entry.image else { return }
            let path = ExcerptCollection.imagePath(name, notePath: notePath)
            guard let url = model.library.fileURL(for: path) else { return }
            image = await Task.detached(priority: .utility) { UIImage(contentsOfFile: url.path(percentEncoded: false)) }.value
        }
    }
}
