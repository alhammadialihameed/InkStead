// SPDX-License-Identifier: GPL-3.0-or-later

import Observation
import SwiftUI

/// The library's notebooks for the views. Opens the library folder once and
/// keeps the list current.
@Observable
final class LibraryStore {
    private(set) var notebooks: [NotebookItem] = []
    private(set) var isLoaded = false
    var errorMessage: String?

    private(set) var backend: LibraryBackend?

    /// The library is a plain folder; for now the app's Documents folder.
    static var libraryURL: URL {
        URL.documentsDirectory
    }

    func load() {
        do {
            if backend == nil {
                backend = try CoreBridge.openLibrary(path: Self.libraryURL.path(percentEncoded: false))
            }
            notebooks = try backend?.listNotebooks() ?? []
            // A new library starts with one notebook, so there is something to write in.
            if notebooks.isEmpty, !isLoaded, let backend {
                _ = try backend.createNotebook(title: "First notebook")
                notebooks = try backend.listNotebooks()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoaded = true
    }

    @discardableResult
    func createNotebook() -> NotebookItem? {
        guard let backend else { return nil }
        let base = "Untitled notebook"
        let titles = Set(notebooks.map(\.title))
        var title = base
        var n = 2
        while titles.contains(title) {
            title = "\(base) \(n)"
            n += 1
        }
        do {
            let item = try backend.createNotebook(title: title)
            notebooks = try backend.listNotebooks()
            return item
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }
}

/// The library grid. Tapping a notebook opens the editor full screen.
struct AllNotesView: View {
    @State private var store = LibraryStore()
    @State private var openNotebook: NotebookItem?

    @Environment(\.inkColors) private var colors

    private let columns = [
        GridItem(.adaptive(minimum: 132, maximum: 180), spacing: Tokens.Spacing.s6, alignment: .top)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                if store.notebooks.isEmpty {
                    Text(LibrarySection.allNotes.placeholderMessage)
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                LazyVGrid(columns: columns, alignment: .leading, spacing: Tokens.Spacing.s6) {
                    if store.notebooks.isEmpty {
                        ForEach(0..<12, id: \.self) { _ in
                            PlaceholderTile()
                        }
                    } else {
                        ForEach(store.notebooks) { notebook in
                            Button {
                                openNotebook = notebook
                            } label: {
                                NotebookTile(notebook: notebook)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("library.notebook")
                        }
                    }
                }
            }
            .padding(Tokens.Spacing.s6)
        }
        .background(colors.surface)
        .navigationTitle(LibrarySection.allNotes.title)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Import", systemImage: "square.and.arrow.down") {}
                    .disabled(true)
                Button("New notebook", systemImage: "plus") {
                    if let item = store.createNotebook() { openNotebook = item }
                }
                .disabled(store.backend == nil)
                .accessibilityIdentifier("library.new")
            }
        }
        .task {
            store.load()
        }
        .fullScreenCover(item: $openNotebook, onDismiss: { store.load() }) { notebook in
            if let backend = store.backend {
                NotebookEditorScreen(notebook: notebook, library: backend) { openNotebook = nil }
                    .inkThemed()
            }
        }
        .alert(
            "The library can't be opened",
            isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.errorMessage ?? "")
        }
    }

    /// The library is a plain folder; for now the app's Documents folder.
    static var libraryURL: URL {
        LibraryStore.libraryURL
    }
}

/// The notebook cover shape: a small radius at the spine, a larger one at the edge.
private let coverShape = UnevenRoundedRectangle(
    topLeadingRadius: Tokens.Radius.s,
    bottomLeadingRadius: Tokens.Radius.s,
    bottomTrailingRadius: Tokens.Radius.m,
    topTrailingRadius: Tokens.Radius.m,
    style: .continuous
)

/// An empty tile in the shape of a notebook, with bars where the title and
/// date will go.
private struct PlaceholderTile: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            coverShape
                .fill(colors.surfaceSunken)
                .overlay(coverShape.stroke(colors.outline, lineWidth: 1))
                .aspectRatio(0.75, contentMode: .fit)
            Capsule()
                .fill(colors.surfaceSunken)
                .frame(width: 88, height: 10)
            Capsule()
                .fill(colors.surfaceSunken)
                .frame(width: 56, height: 8)
        }
        .accessibilityHidden(true)
    }
}

private struct NotebookTile: View {
    let notebook: NotebookItem

    @Environment(\.inkColors) private var colors

    /// Cover colors from the pen palette, picked by the notebook's id so a
    /// notebook keeps its color between launches.
    private static let covers: [Color] = [
        Tokens.Ink.inkBlue, Tokens.Ink.inkRed, Tokens.Ink.inkGreen, Tokens.Ink.inkPurple,
        Tokens.Ink.inkOrange, Tokens.Ink.inkBrown, Tokens.Ink.inkPink, Tokens.Ink.inkOlive,
        Tokens.Ink.inkLightBlue,
    ]

    private var cover: Color {
        let sum = notebook.id.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return Self.covers[sum % Self.covers.count]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            coverShape
                .fill(cover)
                .aspectRatio(0.75, contentMode: .fit)
                .padding(.bottom, Tokens.Spacing.s1)
            Text(notebook.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .lineLimit(2)
            Text(notebook.modified, format: .relative(presentation: .named))
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        AllNotesView()
    }
    .inkThemed()
}
