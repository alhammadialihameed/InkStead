// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct LumenMentions {
    let linked: [Mention]
    let unlinked: [Mention]

    static func read(_ backend: LibraryBackend, path: String) throws -> Self {
        // Check before counting, including sources returned by an older index.
        var visible: [String: Bool] = [:]
        func canShow(_ path: String) -> Bool {
            if let cached = visible[path] { return cached }
            guard let item = try? backend.item(path) else { return false }
            let allowed = !item.encrypted && !item.locked && !item.titleHidden
            visible[path] = allowed
            return allowed
        }
        guard canShow(path) else { throw LumenReadError.unavailable }
        return try Self(linked: backend.backlinks(path).filter { canShow($0.sourcePath) },
                        unlinked: backend.unlinkedMentions(path).filter { canShow($0.sourcePath) })
    }
}

/// Both the wide graph's trailing column and the phone destination follow the current focus.
struct LumenMentionColumn: View {
    let path: String
    var showsFocusCard = true
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    private let tr = LumenKnowledgeStrings.tr

    var body: some View {
        ScrollView {
            LumenLibraryRead(load: { try LumenMentions.read($0, path: path) }) { mentions in
                if showsFocusCard {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: tr("Centre of the graph"))
                            .font(.caption.weight(.semibold)).textCase(.uppercase)
                            .foregroundStyle(colors.onSurfaceMuted)
                        Text(verbatim: LibraryPath.stem(path)).font(.headline)
                        if !LibraryPath.parent(path).isEmpty {
                            Text(verbatim: LibraryPath.parent(path)).font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                        }
                        InkButton(variant: .quiet) { store.openKnowledgeItem(path: path) } label: {
                            Label(tr("Open"), systemImage: "doc.text")
                        }
                        .accessibilityIdentifier("knowledge.centre.open")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18).padding(.vertical, 16)
                    .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 22))
                } else {
                    Text(verbatim: LibraryPath.stem(path))
                        .font(.footnote.weight(.medium)).foregroundStyle(colors.onSurfaceMuted)
                        .frame(maxWidth: .infinity)
                }
                section(tr("Linked mentions"), mentions.linked)
                section(tr("Unlinked mentions"), mentions.unlinked)
            }
            .id(path)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("knowledge.mentions")
    }

    private func excerpt(_ context: String) -> AttributedString {
        var text = AttributedString(context)
        if let range = text.range(of: LibraryPath.stem(path), options: .caseInsensitive) {
            text[range].foregroundColor = colors.accent
        }
        return text
    }

    private func section(_ title: String, _ rows: [Mention]) -> some View {
        LazyVStack(alignment: .leading, spacing: 6) {
            Text(verbatim: title + " · " + L10n.number(rows.count))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 8)
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                InkTapArea { store.openKnowledgeItem(path: row.sourcePath, line: row.line) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Circle().fill(colors.accent).frame(width: 10, height: 10).accessibilityHidden(true)
                            Text(verbatim: row.sourceTitle).font(.subheadline.weight(.semibold)).lineLimit(2)
                        }
                        let folder = LibraryPath.parent(row.sourcePath)
                        Text(verbatim: [folder, tr("Note")].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(colors.onSurfaceMuted).lineLimit(1)
                        Text(excerpt(row.context)).font(.system(.subheadline, design: .serif)).lineLimit(3)
                    }
                    .foregroundStyle(colors.onSurface)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                    .padding(12)
                    .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 16))
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("knowledge.mention")
            }
        }
    }
}

extension NoteGraph {
    /// Edges address the original node array. Reindex them before drawing a graph with protected nodes removed.
    var lumenVisibleGraph: Self {
        guard nodes.contains(where: { $0.locked || $0.titleHidden || $0.encrypted }) else { return self }
        var result = NoteGraph(tags: tags, folders: folders)
        var indices: [Int: Int] = [:]
        for (index, node) in nodes.enumerated() where !node.locked && !node.titleHidden && !node.encrypted {
            indices[index] = result.nodes.count
            var visible = node
            visible.links = 0
            result.nodes.append(visible)
        }
        for edge in edges {
            guard let from = indices[edge.from], let to = indices[edge.to] else { continue }
            result.edges.append(NoteGraphEdge(from: from, to: to, both: edge.both))
            result.nodes[from].links += 1
            result.nodes[to].links += 1
        }
        return result
    }
}
