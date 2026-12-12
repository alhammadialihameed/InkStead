// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct LumenDatabaseList {
    struct Source: Identifiable {
        let id: String
        let views: [String]

        /// Only a final numeric block index belongs to the query, not to the file name.
        var path: String {
            guard let hash = id.lastIndex(of: "#"), Int(id[id.index(after: hash)...]) != nil else { return id }
            return String(id[..<hash])
        }
    }

    let sources: [Source]
    let locked, unreadable: Int
    var hasSkipped: Bool { locked > 0 || unreadable > 0 }

    static func read(_ backend: LibraryBackend) throws -> Self {
        #if canImport(InksteadCore)
        if let core = backend as? CoreLibraryBackend {
            let list = try core.library.baseSources()
            return Self(sources: list.sources.map { Source(id: $0.source, views: $0.views.map(\.name)) },
                        locked: Int(list.skippedLocked), unreadable: Int(list.skippedUnreadable))
        }
        #endif
        throw LumenReadError.unavailable
    }
}

struct LumenBaseList: View {
    private struct Selection: Identifiable {
        let source: LumenDatabaseList.Source
        let view: String?
        let access: LumenAccess
        let id = UUID()
    }

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var selection: Selection?
    private let tr = LumenKnowledgeStrings.tr

    var body: some View {
        LumenLibraryRead(load: LumenDatabaseList.read) { list in
            if list.hasSkipped {
                Text(verbatim: tr("Skipped: \(L10n.number(list.locked)) locked, \(L10n.number(list.unreadable)) unreadable"))
                    .font(.footnote).foregroundStyle(colors.onSurfaceMuted)
            }
            if list.sources.isEmpty {
                Text(verbatim: tr("No databases yet")).foregroundStyle(colors.onSurfaceMuted)
            }
            ForEach(list.sources) { source in
                Text(verbatim: source.id)
                    .font(.headline).accessibilityAddTraits(.isHeader)
                if source.views.isEmpty {
                    row(source, view: nil)
                } else {
                    ForEach(Array(source.views.enumerated()), id: \.offset) { _, name in row(source, view: name) }
                }
                if source.id != list.sources.last?.id { Divider() }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("knowledge.bases")
        .sheet(item: $selection) { item in
            NavigationStack {
                if let backend = store.backend, item.access == LumenAccess(store), !item.access.locked {
                    if let view = item.view {
                        BaseScreen(library: backend, source: item.source.id, initialView: view, onClose: { selection = nil }) { path in
                            selection = nil
                            store.open(path: path)
                        }
                    } else {
                        ScrollView {
                            LumenLibraryRead(load: { try $0.openNote(item.source.path).text() }) { text in
                                Text(verbatim: text).font(.body.monospaced()).textSelection(.enabled)
                            }
                            .padding(Tokens.Spacing.s4)
                        }
                        .navigationTitle(Text(verbatim: LibraryPath.lastComponent(item.source.path)))
                        .toolbar {
                            InkBarButton { selection = nil } label: { Text(verbatim: LumenTodayStrings.tr("Done")) }
                        }
                    }
                }
            }
            .inkThemed()
        }
        .onChange(of: LumenAccess(store)) { selection = nil }
    }

    private func row(_ source: LumenDatabaseList.Source, view: String?) -> some View {
        InkTapArea { selection = Selection(source: source, view: view, access: LumenAccess(store)) } label: {
            Label(view ?? tr("Open as text"), systemImage: view == nil ? "doc.text" : "tablecells")
                .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                .contentShape(Rectangle())
        }
        .accessibilityHint(Text(verbatim: source.id))
        .accessibilityIdentifier(view == nil ? "knowledge.base.text" : "knowledge.base")
    }
}
