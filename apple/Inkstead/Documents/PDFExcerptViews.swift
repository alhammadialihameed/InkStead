// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The excerpt pen's menu by its loop (flow 4, Margin A3) and the
// collection the excerpts land in (Margin A4).

// MARK: - Excerpt menu (Margin A3)

/// Under the loop: Drag to note, Copy, Send to…, Add to collection and
/// Cancel, over the link the excerpt keeps.
struct ExcerptMenu: View {
    @Bindable var model: PDFReaderModel
    let area: ExcerptArea
    let onToNote: () -> Void
    let onSend: () -> Void
    let onCollection: () -> Void
    let onCancel: () -> Void

    @Environment(\.inkColors) private var colors
    @State private var label = ""

    var body: some View {
        VStack(spacing: 0) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 0)], spacing: 0) {
                action("Drag to note", symbol: "folder.badge.plus", id: "excerpt.note", run: onToNote)
                action("Copy", symbol: "doc.on.doc", id: "excerpt.copy") {
                    model.copyExcerpt(area)
                    onCancel()
                }
                action("Send to…", symbol: "paperplane", id: "excerpt.send", run: onSend)
                action("Add to collection", symbol: "square.grid.2x2", id: "excerpt.collection", run: onCollection)
                action("Cancel", symbol: "xmark", id: "excerpt.cancel", run: onCancel)
            }
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
                Image(systemName: "link")
                    .font(.caption)
                    .foregroundStyle(colors.accent)
                    .accessibilityHidden(true)
                Text("\(label) · keeps a link back to \(model.title), p. \(area.page + 1)")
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
        .task(id: area.id) { label = model.excerptLabel(area) }
    }

    private func action(_ title: LocalizedStringKey, symbol: String, id: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.body)
                    .frame(height: 22)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.caption.weight(.medium))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(colors.onSurface)
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget + 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
                    Text("Clip formulas and quotes from the book with the excerpt pen or the selection menu. They land here with a link back to the page.")
                        .font(.body)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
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

    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack(spacing: Tokens.Spacing.s2) {
                Label { Text("Collection") } icon: { Image(systemName: "square.grid.2x2") }
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                Spacer(minLength: Tokens.Spacing.s2)
                DocBarButton(label: "Open as note", id: "pdf.collection.note", action: onOpenNote) {
                    Image(systemName: "doc.text")
                }
                DocBarButton(label: "Swap sides", id: "pdf.split.swap", action: onSwap) {
                    Image(systemName: "rectangle.split.2x1")
                }
                DocBarButton(label: "Close collection", id: "pdf.split.close", action: onClose) {
                    Image(systemName: "xmark")
                }
            }
            Text(verbatim: LibraryPath.stem(path))
                .font(.system(.largeTitle, design: .serif).weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Tokens.Spacing.s2) { chips; Spacer(minLength: Tokens.Spacing.s3); layoutPicker }
                VStack(alignment: .leading, spacing: Tokens.Spacing.s3) { HStack(spacing: Tokens.Spacing.s2) { chips }; layoutPicker }
            }
        }
    }

    @ViewBuilder private var chips: some View {
        chip(Text("\(collection.entries.count) excerpts"))
        chip(Text("\(collection.sourceCount) sources"))
    }

    private func chip(_ text: Text) -> some View {
        text
            .font(.subheadline)
            .foregroundStyle(colors.onSurface)
            .padding(.horizontal, Tokens.Spacing.s3)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceSunken))
    }

    private var layoutPicker: some View {
        Picker(selection: $layout) {
            Text("Grid").tag("grid")
            Text("List").tag("list")
        } label: {
            Text("Layout")
        }
        .pickerStyle(.segmented)
        .fixedSize()
        .accessibilityIdentifier("pdf.collection.layout")
    }

    private func card(_ entry: ExcerptCollection.Entry) -> some View {
        Button { go(to: entry) } label: {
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
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Goes to the page"))
        .accessibilityIdentifier("pdf.collection.entry")
    }

    private func row(_ entry: ExcerptCollection.Entry) -> some View {
        Button { go(to: entry) } label: {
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
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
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
                    .foregroundStyle(Color.black.opacity(0.85))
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
