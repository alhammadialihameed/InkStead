// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Flow 13: "Inkstead" in the system share sheet.
/// Lets the user choose "Save to" (a folder in their library) or "Add to a note…",
/// then hands the payload off through the App Group queue without touching the library directly.
final class ShareViewController: UIViewController {
    private var didMount = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !didMount else { return }
        didMount = true
        Task { @MainActor in
            let payload = await loadSharedPayload()
            guard let payload else {
                extensionContext?.cancelRequest(withError: NSError(domain: "org.inkstead.share", code: 1))
                return
            }
            let catalog = SharedLibraryCatalog.read()
            let root = ShareExtensionView(
                payload: payload,
                catalog: catalog,
                onSave: { [weak self] destination in
                    self?.complete(payload: payload, destination: destination)
                },
                onCancel: { [weak self] in
                    self?.cancel(payload: payload)
                }
            )
            let host = UIHostingController(rootView: root)
            addChild(host)
            host.view.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(host.view)
            NSLayoutConstraint.activate([
                host.view.topAnchor.constraint(equalTo: view.topAnchor),
                host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ])
            host.didMove(toParent: self)
        }
    }

    private func complete(payload: SharedInboxItem.Content, destination: SharedInboxItem.Destination) {
        let item = SharedInboxItem(content: payload, destination: destination)
        if SharedInbox.enqueue(item) {
            extensionContext?.completeRequest(returningItems: nil)
        } else {
            cancel(payload: payload)
        }
    }

    private func cancel(payload: SharedInboxItem.Content) {
        if case .file(let relativePath, _) = payload {
            SharedInbox.removeStagedFile(relativePath: relativePath)
        }
        extensionContext?.cancelRequest(withError: NSError(domain: "org.inkstead.share", code: 2))
    }

    /// Loads the first web URL, file, or plain text from the share sheet attachments.
    private func loadSharedPayload() async -> SharedInboxItem.Content? {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }

        // 1. Web URLs first.
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            if let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL {
                if url.isFileURL, let staged = SharedInbox.stageFile(from: url) {
                    return .file(relativePath: staged.relativePath, fileName: staged.fileName)
                }
                if let address = SharedWebPages.address(in: url.absoluteString) {
                    return .webURL(address)
                }
            }
        }

        // 2. Files (PDF, documents, images).
        let fileTypes: [UTType] = [.pdf, .image, .data, .item]
        for provider in providers {
            for type in fileTypes where provider.hasItemConformingToTypeIdentifier(type.identifier) {
                if let url = try? await provider.loadItem(forTypeIdentifier: type.identifier) as? URL,
                   url.isFileURL,
                   let staged = SharedInbox.stageFile(from: url) {
                    return .file(relativePath: staged.relativePath, fileName: staged.fileName)
                }
            }
        }

        // 3. Plain text (extracting a web link if it's purely a URL, otherwise keeping the text).
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            if let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                if let address = SharedWebPages.address(in: trimmed), address == trimmed {
                    return .webURL(address)
                }
                return .text(trimmed)
            }
        }

        return nil
    }
}

private enum ShareDestinationMode: String, CaseIterable, Identifiable {
    case saveTo
    case addToNote

    var id: String { rawValue }
}

private struct ShareExtensionView: View {
    let payload: SharedInboxItem.Content
    let catalog: SharedLibraryCatalog
    let onSave: (SharedInboxItem.Destination) -> Void
    let onCancel: () -> Void

    @State private var mode: ShareDestinationMode = .saveTo
    @State private var selectedFolder: String
    @State private var selectedNote: String

    init(
        payload: SharedInboxItem.Content,
        catalog: SharedLibraryCatalog,
        onSave: @escaping (SharedInboxItem.Destination) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.payload = payload
        self.catalog = catalog
        self.onSave = onSave
        self.onCancel = onCancel
        let defaultFolder: String
        if case .webURL = payload, catalog.folders.contains(where: { $0.path == "Web" }) {
            defaultFolder = "Web"
        } else {
            defaultFolder = catalog.folders.first?.path ?? ""
        }
        _selectedFolder = State(initialValue: defaultFolder)
        _selectedNote = State(initialValue: catalog.isLocked ? "" : (catalog.notes.first?.path ?? ""))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(verbatim: payload.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                } header: {
                    Text("Shared item")
                }

                Section {
                    Picker("Destination", selection: $mode) {
                        Text("Save to").tag(ShareDestinationMode.saveTo)
                        Text("Add to a note…").tag(ShareDestinationMode.addToNote)
                    }
                    .pickerStyle(.segmented)

                    if mode == .saveTo {
                        Picker("Save to", selection: $selectedFolder) {
                            ForEach(catalog.folders) { folder in
                                Text(verbatim: folder.title).tag(folder.path)
                            }
                        }
                    } else if catalog.isLocked || catalog.notes.isEmpty {
                        Text("You'll pick the note when Inkstead opens.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Note", selection: $selectedNote) {
                            ForEach(catalog.notes) { note in
                                Text(verbatim: note.title).tag(note.path)
                            }
                            Text("Choose in Inkstead…").tag("")
                        }
                    }
                }
            }
            .navigationTitle("Inkstead")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        switch mode {
                        case .saveTo:
                            onSave(.saveToFolder(selectedFolder))
                        case .addToNote:
                            let path = (catalog.isLocked || selectedNote.isEmpty) ? nil : selectedNote
                            onSave(.addToNote(path))
                        }
                    }
                }
            }
        }
    }
}
