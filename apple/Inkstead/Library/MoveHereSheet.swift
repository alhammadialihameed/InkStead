// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// "Move here" on an empty folder (flow 1, 1:folder-empty): pick notes, notebooks and files from the rest of the
/// library, and Move brings them into this folder. The picked ones carry a check; Move says how many.
struct MoveHereSheet: View {
    /// The folder they move into.
    let folder: String

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    @State private var items: [LibraryEntry] = []
    @State private var chosen: Set<String> = []
    @State private var query = ""
    @State private var isLoaded = false

    private var visible: [LibraryEntry] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return items }
        return items.filter { $0.shownName.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                if isLoaded, items.isEmpty {
                    Text(lbk: "Nothing else in your library to move here yet.")
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                ForEach(visible) { entry in
                    let isOn = chosen.contains(entry.path)
                    InkTapArea(inList: true) {
                        if isOn { chosen.remove(entry.path) } else { chosen.insert(entry.path) }
                    } label: {
                        HStack(spacing: Tokens.Spacing.s3) {
                            EntryRow(entry: entry)
                            Spacer(minLength: 0)
                            Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isOn ? colors.accent : colors.outlineStrong)
                                .accessibilityHidden(true)
                        }
                    }
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                    .accessibilityIdentifier("moveHere.item")
                }
            }
            .listStyle(.plain)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(lbk: "Search your library"))
            .navigationTitle(Text(lbk: "Move here"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(chosen.isEmpty ? Text(lbk: "Move") : Text(lbk: "Move \(chosen.count)")) { move() }
                        .disabled(chosen.isEmpty)
                        .accessibilityIdentifier("moveHere.move")
                }
            }
            .task { await load() }
        }
    }

    private func move() {
        for entry in items where chosen.contains(entry.path) {
            _ = store.move(entry, to: folder)
        }
        dismiss()
    }

    /// Every note, notebook and file outside this folder, newest first.
    private func load() async {
        guard let backend = store.backend else { return }
        let box = UncheckedSendable(backend)
        let folder = folder
        let found = await Task.detached(priority: .userInitiated) { () -> [LibraryEntry] in
            var result: [LibraryEntry] = []
            func walk(_ path: String, depth: Int) {
                for child in (try? box.value.listFolder(path, sort: SortSpec())) ?? [] {
                    if child.kind == .folder {
                        if child.path != folder, depth < 30 { walk(child.path, depth: depth + 1) }
                    } else if child.parent != folder {
                        result.append(child)
                    }
                }
            }
            walk("", depth: 0)
            return result.sorted { $0.modified > $1.modified }
        }.value
        items = found
        isLoaded = true
    }
}

/// "Bringing your notebooks over · 18 of 43 notebooks · you can keep writing", with Stop import and Show progress
/// (flow 1, 1:import-running-phone), while the sheet is closed.
struct ImportRunningBanner: View {
    let run: ImportRun
    let onShow: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkProgress(
                run.app.importer == .notebooks ? Text(lbk: "Bringing your notebooks over") : Text(lbk: "Bringing your notes over"),
                value: Double(run.percent) / 100,
                detail: Text(lbk: "\(run.progressText) · you can keep writing")
            )
            HStack(spacing: Tokens.Spacing.s3) {
                if run.canStop {
                    InkButton(variant: .quiet) { run.stop() } label: { Text(lbk: "Stop import") }
                        .disabled(run.isStopping)
                        .accessibilityIdentifier("importBanner.stop")
                }
                Spacer(minLength: 0)
                InkButton(variant: .secondary, action: onShow) { Text(lbk: "Show progress") }
                    .accessibilityIdentifier("importBanner.show")
            }
        }
        .padding(Tokens.Spacing.s4)
        .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: Tokens.Radius.m))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m).strokeBorder(colors.outline))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("importBanner")
    }
}
