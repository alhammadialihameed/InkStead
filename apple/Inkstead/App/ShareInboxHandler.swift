// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Main-app handler for Flow 13 Share Extension handoff (`Save to` folder & `Add to a note…`),
/// strictly respecting `AppLockController`.
enum ShareInboxHandler {
    enum Outcome: Equatable {
        case openWebPage(address: String, folder: String)
        case savedNote(LibraryEntry)
        case appendedToNote(LibraryEntry)
        case importFile(url: URL, folder: String, relativePath: String)
        case needsNotePicker(SharedInboxItem)
        case skipped
    }

    /// Publishes a folder and note snapshot to the App Group for the Share Extension.
    /// When App Lock is active (`locked == true`), note titles are omitted so locked library contents stay private.
    @discardableResult
    static func publishCatalog(
        from backend: LibraryBackend,
        locked: Bool,
        to defaults: UserDefaults? = SharedWebPages.defaults
    ) -> SharedLibraryCatalog {
        var folders: [SharedFolderChoice] = [
            SharedFolderChoice(path: "", title: L10n.tr("Library")),
        ]
        var notes: [SharedNoteChoice] = []

        if !locked {
            collect(from: backend, folder: "", folders: &folders, notes: &notes)
            if !folders.contains(where: { $0.path == DocumentImporter.webFolderName }) {
                folders.append(SharedFolderChoice(path: DocumentImporter.webFolderName, title: DocumentImporter.webFolderName))
            }
        } else {
            folders.append(SharedFolderChoice(path: DocumentImporter.webFolderName, title: DocumentImporter.webFolderName))
        }

        let catalog = SharedLibraryCatalog(
            folders: folders,
            notes: Array(notes.prefix(50)),
            isLocked: locked,
            updatedAt: Date()
        )
        SharedLibraryCatalog.save(catalog, to: defaults)
        return catalog
    }

    /// Executes one queued `SharedInboxItem` against `backend`.
    static func process(
        _ item: SharedInboxItem,
        backend: LibraryBackend,
        containerURL: URL? = SharedInbox.defaultContainerURL
    ) -> Outcome {
        switch item.destination {
        case .saveToFolder(let folder):
            return saveToFolder(item.content, folder: folder, backend: backend, containerURL: containerURL)
        case .addToNote(let notePath):
            guard let notePath, !notePath.isEmpty, let existing = try? backend.item(notePath), existing.kind == .note else {
                return .needsNotePicker(item)
            }
            if append(item.content, to: existing, backend: backend, containerURL: containerURL) {
                return .appendedToNote(existing)
            }
            return .skipped
        }
    }

    /// Appends shared content to an existing Markdown note via the core.
    @discardableResult
    static func append(
        _ content: SharedInboxItem.Content,
        to noteEntry: LibraryEntry,
        backend: LibraryBackend,
        containerURL: URL? = SharedInbox.defaultContainerURL
    ) -> Bool {
        let insertion: String
        switch content {
        case .webURL(let url):
            insertion = url
        case .text(let text):
            insertion = text
        case .file(let relativePath, let fileName):
            let folder = LibraryPath.parent(noteEntry.path)
            if let fileURL = SharedInbox.stagedFileURL(for: relativePath, containerURL: containerURL),
               let imported = try? backend.importFile(at: fileURL.path(percentEncoded: false), into: folder) {
                SharedInbox.removeStagedFile(relativePath: relativePath, containerURL: containerURL)
                insertion = "[[\(imported.name)]]"
            } else {
                insertion = fileName
            }
        }
        do {
            let open = try backend.openNote(noteEntry.path)
            let updated = ConvertToTextHelper.appendedText(existing: open.text(), insertion: insertion)
            try open.setText(updated)
            try open.save()
            return true
        } catch {
            return false
        }
    }

    private static func saveToFolder(
        _ content: SharedInboxItem.Content,
        folder: String,
        backend: LibraryBackend,
        containerURL: URL?
    ) -> Outcome {
        let targetFolder = ensureFolder(folder, in: backend)
        switch content {
        case .webURL(let address):
            return .openWebPage(address: address, folder: targetFolder)
        case .text(let text):
            let title = titleFromSharedText(text)
            do {
                let entry = try backend.createNote(in: targetFolder, title: title)
                let open = try backend.openNote(entry.path)
                try open.setText(text.hasSuffix("\n") ? text : text + "\n")
                try open.save()
                return .savedNote(entry)
            } catch {
                return .skipped
            }
        case .file(let relativePath, _):
            guard let url = SharedInbox.stagedFileURL(for: relativePath, containerURL: containerURL) else {
                return .skipped
            }
            return .importFile(url: url, folder: targetFolder, relativePath: relativePath)
        }
    }

    private static func ensureFolder(_ path: String, in backend: LibraryBackend) -> String {
        guard !path.isEmpty else { return "" }
        if let entry = try? backend.item(path), entry.kind == .folder {
            return entry.path
        }
        if let created = try? backend.createFolder(in: "", name: path) {
            return created.path
        }
        return ""
    }

    private static func titleFromSharedText(_ text: String) -> String {
        let firstLine = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .newlines)
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if firstLine.isEmpty { return L10n.tr("Shared note") }
        let clipped = firstLine.count > 48 ? String(firstLine.prefix(48)) : firstLine
        return WebPageTitle.fileName(for: clipped)
    }

    private static func collect(
        from backend: LibraryBackend,
        folder: String,
        folders: inout [SharedFolderChoice],
        notes: inout [SharedNoteChoice]
    ) {
        guard let entries = try? backend.listFolder(folder, sort: SortSpec()) else { return }
        for entry in entries {
            if entry.kind == .folder {
                folders.append(SharedFolderChoice(path: entry.path, title: entry.name))
                collect(from: backend, folder: entry.path, folders: &folders, notes: &notes)
            } else if entry.kind == .note {
                notes.append(SharedNoteChoice(path: entry.path, title: entry.name, folder: LibraryPath.parent(entry.path)))
            }
        }
    }
}

/// Flow 13: sheet shown in the main app when "Add to a note…" still needs the user to pick a note.
struct ShareAddToNoteSheet: View {
    let item: SharedInboxItem
    let onPicked: (LibraryEntry) -> Void
    let onCancel: () -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var notes: [LibraryEntry] = []

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(verbatim: item.content.summary)
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                } header: {
                    Text("Shared item")
                }
                .listRowBackground(colors.surfaceRaised)

                Section {
                    if notes.isEmpty {
                        Text("No notes yet.")
                            .foregroundStyle(colors.onSurfaceMuted)
                    } else {
                        ForEach(notes) { note in
                            InkTapArea(inList: true) {
                                onPicked(note)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: note.name)
                                        .foregroundStyle(colors.onSurface)
                                    let parent = LibraryPath.parent(note.path)
                                    if !parent.isEmpty {
                                        Text(verbatim: parent)
                                            .font(.caption)
                                            .foregroundStyle(colors.onSurfaceMuted)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .accessibilityIdentifier("share.note.\(note.id)")
                        }
                    }
                } header: {
                    Text("Add to a note…")
                }
                .listRowBackground(colors.surfaceRaised)
            }
            .scrollContentBackground(.hidden)
            .background(colors.surface)
            .navigationTitle(Text("Add to a note…"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Cancel", action: onCancel)
                        .accessibilityIdentifier("share.addToNote.cancel")
                }
            }
            .task {
                if let backend = store.backend {
                    notes = ConvertToTextHelper.candidateNotes(in: backend, near: "")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
