// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The results as one card of rows (search.js `pl-res`), one row per note, notebook or file: its kind, its title with
/// the query's words marked, where the first hit sits, and that hit's snippet or ink; up to two more hits below it.
/// The first six rows arrive one after another (`LumenSearchMotion`).
struct LumenSearchResults: View {
    let groups: [ScopedSearchGroup]
    let query: String
    let showsAllLibraries: Bool
    /// The search these results answer; a new one brings the rows in again.
    let resultKey: String
    /// Rows created now arrive one after another (a new set); false shows them at once.
    let animates: Bool
    let onOpen: (ScopedSearchHit) -> Void

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                VStack(spacing: 0) {
                    if index > 0 {
                        LumenSearchSeparator()
                    }
                    LumenSearchResultRow(group: group, query: query,
                                         showsLibrary: showsAllLibraries || !group.isCurrentLibrary, onOpen: onOpen)
                }
                .modifier(LumenSearchArrival(index: index, animates: animates))
                .id(resultKey + "|" + group.id)
            }
        }
        .padding(.vertical, Tokens.Spacing.s1)
        .lumenCard(radius: Tokens.Radius.card, padding: 0)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("search.results")
    }
}

/// The hairline between two rows, from the text's leading edge (after the kind's square) to the card's edge.
private struct LumenSearchSeparator: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        Rectangle()
            .fill(colors.outline)
            .frame(height: 0.5)
            .padding(.leading, LumenSearchResultRow.textInset)
            .accessibilityHidden(true)
    }
}

/// One result row.
struct LumenSearchResultRow: View {
    let group: ScopedSearchGroup
    let query: String
    let showsLibrary: Bool
    let onOpen: (ScopedSearchHit) -> Void

    @Environment(\.inkColors) private var colors
    @Environment(LibraryStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Where the text starts: the row's padding, the kind's square and the gap after it.
    static let textInset: CGFloat = Tokens.Spacing.s4 + iconSize + Tokens.Spacing.s3
    static let iconSize: CGFloat = 30

    /// The hits with something to show; a title-only hit has none.
    private var shownHits: [ScopedSearchHit] {
        group.hits.filter { !SnippetText.plain($0.hit.snippet).trimmingCharacters(in: .whitespaces).isEmpty }
    }

    /// The hit the row opens and shows first.
    private var primary: ScopedSearchHit? { shownHits.first ?? group.hits.first }

    private var moreHits: [ScopedSearchHit] { Array(shownHits.dropFirst()) }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkTapArea {
                if let primary { onOpen(primary) }
            } label: {
                HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                    kindIcon
                    VStack(alignment: .leading, spacing: 3) {
                        titleLine
                        detailLine
                        if let primary { hitBody(primary) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("search.result")

            ForEach(moreHits.prefix(2)) { scoped in
                InkTapArea {
                    onOpen(scoped)
                } label: {
                    LumenSearchHitLine(hit: scoped.hit)
                        .contentShape(Rectangle())
                }
                .padding(.leading, Self.textInset - Tokens.Spacing.s4)
                .accessibilityIdentifier("search.hit.\(scoped.hit.source.rawValue)")
            }
            if moreHits.count > 2 {
                Text(verbatim: SearchL10n.format("%lld more", moreHits.count - 2))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    .padding(.leading, Self.textInset - Tokens.Spacing.s4)
            }
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
    }

    /// The kind of item in its square, as the library shows it.
    private var kindIcon: some View {
        Image(systemName: group.kind.systemImage)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(colors.accent)
            .frame(width: Self.iconSize, height: Self.iconSize)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).fill(colors.tintSoft))
            .padding(.top, 2)
            .accessibilityHidden(true)
    }

    /// The title with the query's words marked, and where the first hit sits beside it (under it at large text).
    private var titleLine: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2))
        return layout {
            Text(LumenSearchHighlight.attributed(LumenSearchHighlight.parts(group.title, query: query), bold: true))
                .font(.body.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .lineLimit(wrappingAtLargeSizes: 1)
                .layoutPriority(1)
            if let primary {
                Text(verbatim: SearchHitLabel.text(primary.hit))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(1)
            }
        }
    }

    /// The folder it sits in, and its library in All libraries.
    @ViewBuilder
    private var detailLine: some View {
        let folder = LibraryPath.parent(group.path)
        if showsLibrary || !folder.isEmpty {
            HStack(spacing: Tokens.Spacing.s2) {
                if showsLibrary {
                    Label {
                        Text(verbatim: group.libraryName)
                    } icon: {
                        Image(systemName: group.sharedFolder == nil ? "books.vertical" : "person.2")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    .lineLimit(1)
                    .accessibilityIdentifier("search.result.library")
                }
                if !folder.isEmpty {
                    Text(verbatim: folder.split(separator: "/").joined(separator: " › "))
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(wrappingAtLargeSizes: 1)
                }
            }
        }
    }

    /// The hit itself: handwriting in a notebook of this library as a strip of its ink with the word ringed, any
    /// other hit as its snippet.
    @ViewBuilder
    private func hitBody(_ scoped: ScopedSearchHit) -> some View {
        let hit = scoped.hit
        let showsInk = scoped.isCurrentLibrary && hit.source == .handwriting && hit.kind == .notebook
        if showsInk, let library = store.backend {
            InkHitCrop(hit: hit, library: library)
                .frame(maxWidth: 330, alignment: .leading)
                .padding(.top, Tokens.Spacing.s1)
        } else if !SnippetText.plain(hit.snippet).isEmpty {
            LumenSearchSnippet(snippet: hit.snippet, italic: hit.source == .handwriting)
        }
        if hit.likely {
            Label {
                Text(search: "Matched a likely reading")
            } icon: {
                Image(systemName: "scribble")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(colors.accent)
            .padding(.top, Tokens.Spacing.s1)
        }
    }
}

/// One more hit in the same item: its place and its snippet on one line.
private struct LumenSearchHitLine: View {
    let hit: InkSourceHit

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
            Image(systemName: SearchHitLabel.systemImage(hit.source))
                .font(.caption)
                .foregroundStyle(colors.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: SearchHitLabel.text(hit))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                LumenSearchSnippet(snippet: hit.snippet, italic: hit.source == .handwriting)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
