// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The library grid. In M0 it lists what the core reports and otherwise shows
/// empty placeholder tiles.
struct AllNotesView: View {
    @State private var notebooks: [NotebookItem] = []

    @Environment(\.inkColors) private var colors

    private let columns = [
        GridItem(.adaptive(minimum: 132, maximum: 180), spacing: Tokens.Spacing.s6, alignment: .top)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                if notebooks.isEmpty {
                    Text(LibrarySection.allNotes.placeholderMessage)
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                LazyVGrid(columns: columns, alignment: .leading, spacing: Tokens.Spacing.s6) {
                    if notebooks.isEmpty {
                        ForEach(0..<12, id: \.self) { _ in
                            PlaceholderTile()
                        }
                    } else {
                        ForEach(notebooks) { notebook in
                            NotebookTile(notebook: notebook)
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
                Button("New", systemImage: "plus") {}
                    .disabled(true)
            }
        }
        .task {
            notebooks = CoreBridge.listNotebooks(libraryPath: Self.libraryURL.path(percentEncoded: false))
        }
    }

    /// The library is a plain folder; for now the app's Documents folder.
    static var libraryURL: URL {
        URL.documentsDirectory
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
