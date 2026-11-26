// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// "Move to…": a folder picker with a search field (ORG-03). A folder can't
/// go into itself or one of its own folders; those rows are grayed out.
struct MoveSheet: View {
    let entry: LibraryEntry

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    @State private var folders: [FolderChoice] = []
    @State private var query = ""

    private var visible: [FolderChoice] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return folders }
        return folders.filter { !$0.path.isEmpty && LibraryPath.lastComponent($0.path).localizedCaseInsensitiveContains(q) }
    }

    private func isAllowed(_ folder: String) -> Bool {
        if folder == entry.parent { return false }
        if entry.kind == .folder, LibraryPath.isInside(folder, folder: entry.path), !entry.path.isEmpty {
            return false
        }
        return true
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(visible) { folder in
                    let allowed = isAllowed(folder.path)
                    InkTapArea(inList: true) {
                        store.move(entry, to: folder.path)
                        dismiss()
                    } label: {
                        HStack(spacing: Tokens.Spacing.s3) {
                            if let entry = folder.entry {
                                FolderGlyph(entry: entry, fallback: colors.accent)
                                    .opacity(allowed ? 1 : 0.4)
                            } else {
                                Image(systemName: "book.closed")
                                    .foregroundStyle(allowed ? colors.accent : colors.onSurfaceMuted)
                            }
                            if folder.path.isEmpty {
                                Text("All notes")
                            } else {
                                Text(verbatim: LibraryPath.lastComponent(folder.path))
                            }
                            Spacer(minLength: 0)
                            if folder.path == entry.parent {
                                Text("Current folder")
                                    .font(.footnote)
                                    .foregroundStyle(colors.onSurfaceMuted)
                            }
                        }
                        .padding(.leading, query.isEmpty ? CGFloat(folder.depth) * Tokens.Spacing.s4 : 0)
                        .foregroundStyle(allowed ? colors.onSurface : colors.onSurfaceMuted)
                    }
                    .disabled(!allowed)
                    .accessibilityIdentifier("move.folder")
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search folders"))
            .navigationTitle(Text("Move \(entry.shownName)"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Cancel") { dismiss() }
                }
            }
            .task { await loadFolders() }
        }
    }

    /// Every folder in the library, depth first, with the root on top.
    private func loadFolders() async {
        guard let backend = store.backend else { return }
        folders = await Task.detached(priority: .userInitiated) { () -> [FolderChoice] in
            var result = [FolderChoice(path: "", depth: 0, entry: nil)]
            func walk(_ path: String, depth: Int) {
                let children = ((try? backend.listFolder(path, sort: SortSpec())) ?? []).filter { $0.kind == .folder }
                for child in children {
                    result.append(FolderChoice(path: child.path, depth: depth, entry: child))
                    if depth < 30 { walk(child.path, depth: depth + 1) }
                }
            }
            walk("", depth: 1)
            return result
        }.value
    }
}

/// A folder in the picker, with its depth in the tree.
private struct FolderChoice: Identifiable {
    let path: String
    let depth: Int
    /// For its color and symbol (M9); nil for the root.
    let entry: LibraryEntry?
    var id: String { path }
}
