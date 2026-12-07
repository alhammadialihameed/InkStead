// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The local models in Settings › Speech and AI › Language model (AUD-15):
/// answer models and the embedding model for search by meaning, from the
/// signed model list. They are downloaded into the app's data, never part
/// of the app, and loaded into llama.cpp in the core.
struct LocalModelsSection: View {
    let service: AIService
    /// The answer model "Local model" uses; empty for the default.
    @Binding var chosen: String
    /// Called after a download, a deletion or a new choice: whether a
    /// local model is loaded now.
    var onChange: (AILocalStatus) -> Void = { _ in }

    @Environment(LibraryStore.self) private var store: LibraryStore?
    @Environment(\.inkColors) private var colors
    @State private var models: [AILocalModel] = []
    @State private var downloads: [String: InkModelDownload] = [:]
    @State private var status = AILocalStatus()
    @State private var deleting: AILocalModel?
    @State private var message: String?
    @State private var messageIsStorageError = false
    @State private var showsStorageSheet = false

    var body: some View {
        Section {
            if models.isEmpty {
                Text(ai: "The model list is not available yet. Models are downloaded from it and checked against its signature; they never come with the app.")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                InkButton(variant: .quiet) { Task { await load(refresh: true) } } label: { Text(ai: "Check the model list") }
                    .accessibilityIdentifier("ai.local.refresh")
            }
            ForEach(models) { model in
                row(model)
            }
        } header: {
            Text(ai: "Local models")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if !status.runtime {
                    Text(ai: "This build runs no local models yet. You can download them already; they are used once the app can run them.")
                }
                if let error = status.error {
                    Text(verbatim: error)
                }
                Text(verbatim: AIL10n.format(
                    "This device has %@ of memory.",
                    ByteCountFormatter.string(fromByteCount: Int64(AIWork.ramBytes), countStyle: .memory)
                ))
            }
        }
        .task {
            await load(refresh: true)
            // Models installed earlier load here, so "Local model" turns on too.
            onChange(status)
        }
        .task(id: downloads.isEmpty) {
            while !downloads.isEmpty, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                for id in downloads.keys {
                    if let state = service.localModelDownload(id) { downloads[id] = state }
                }
            }
        }
        // The dialog clears `deleting` (its isPresented) before Delete runs, so Delete keeps the model it was opened for.
        .inkAlert(
            Text(ai: "Delete this model?"),
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            actions: [
                InkAlertAction(Text(ai: "Cancel"), role: .cancel),
                InkAlertAction(Text(ai: "Delete"), role: .destructive) { [deleting] in
                    if let model = deleting { delete(model) }
                },
            ]
        )
        .inkAlert(
            Text(ai: "Something went wrong"),
            isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil; messageIsStorageError = false } }),
            message: Text(verbatim: message ?? ""),
            actions: messageIsStorageError && store != nil
                ? [
                    InkAlertAction(Text("Free up space")) {
                        message = nil
                        messageIsStorageError = false
                        showsStorageSheet = true
                    },
                    InkAlertAction(Text(ai: "OK"), role: .cancel),
                ]
                : [InkAlertAction(Text(ai: "OK"), role: .cancel)]
        )
        .sheet(isPresented: $showsStorageSheet) {
            if let store {
                StorageSheet()
                    .environment(store)
                    .inkThemed()
            }
        }
    }

    private func inUse(_ model: AILocalModel) -> Bool {
        model.isEmbedding ? status.embed == model.id : status.chat == model.id
    }

    private func row(_ model: AILocalModel) -> some View {
        HStack(spacing: Tokens.Spacing.s3) {
            InkTapArea {
                if !model.isEmbedding, model.installed, status.runtime { use(model) }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: Tokens.Spacing.s1) {
                        Text(verbatim: model.id).foregroundStyle(colors.onSurface)
                        if model.recommended {
                            badge(AIL10n.tr("Recommended"))
                        }
                        if inUse(model) {
                            badge(AIL10n.tr("In use"))
                        }
                    }
                    Text(verbatim: detail(model))
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                    if let download = downloads[model.id] {
                        ProgressView(value: Double(download.bytes), total: Double(max(download.total, 1)))
                    }
                }
                .contentShape(Rectangle())
            }
            .accessibilityAddTraits(inUse(model) ? .isSelected : [])
            Spacer(minLength: 0)
            if downloads[model.id] != nil {
                InkButton(AIL10n.tr("Stop"), variant: .quiet) { service.stopLocalModelDownload(model.id) }
            } else if model.installed {
                InkIconButton(Text(ai: "Delete"), systemImage: "trash", role: .destructive) { deleting = model }
            } else if model.downloadable {
                InkButton(AIL10n.tr("Download"), variant: .quiet) { download(model) }
                    .disabled(!model.fits)
                    .accessibilityIdentifier("ai.local.download.\(model.id)")
            }
        }
    }

    private func badge(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(colors.onAccentContainer)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(colors.accentContainer))
    }

    private func detail(_ model: AILocalModel) -> String {
        var parts = [model.isEmbedding ? AIL10n.tr("Search by meaning") : AIL10n.tr("Answers")]
        if model.size > 0 {
            parts.append(ByteCountFormatter.string(fromByteCount: Int64(model.size), countStyle: .file))
        }
        if !model.license.isEmpty { parts.append(model.license) }
        if model.installed, model.newerVersion != nil {
            parts.append(AIL10n.tr("Update available"))
        } else if !model.installed, !model.fits {
            parts.append(AIL10n.tr("Needs more memory than this device has"))
        }
        return parts.joined(separator: " · ")
    }

    private func load(refresh: Bool) async {
        let service = service
        let ram = AIWork.ramBytes
        if refresh {
            _ = await Task.detached(priority: .utility) { try? service.refreshModelList() }.value
        }
        models = service.localModels(ramBytes: ram)
        status = await Task.detached(priority: .utility) { service.loadLocalModels(ramBytes: ram) }.value
    }

    private func reload() {
        Task {
            await load(refresh: false)
            onChange(status)
            AIWork.prepareLocal(service)
        }
    }

    private func use(_ model: AILocalModel) {
        chosen = model.id
        reload()
    }

    private func download(_ model: AILocalModel) {
        guard downloads[model.id] == nil else { return }
        let service = service
        Task {
            if SpeechSettings.shared.wifiOnly, await SpeechSettingsView.isExpensiveNetwork() {
                message = AIL10n.tr("Connect to Wi-Fi to download a model, or turn off “Download models on Wi-Fi only” under Speech.")
                return
            }
            downloads[model.id] = InkModelDownload(id: model.id, bytes: 0, total: model.size, state: .downloading, message: "")
            let ram = AIWork.ramBytes
            let result = await Task.detached(priority: .utility) {
                Result(catching: { try service.downloadLocalModel(model.id, ramBytes: ram) })
            }.value
            downloads[model.id] = nil
            if case .failure(let error) = result {
                messageIsStorageError = ModelStorageError.isStorageFailure(error)
                message = AIWork.message(error)
            }
            reload()
        }
    }

    private func delete(_ model: AILocalModel) {
        do {
            try service.deleteLocalModel(model.id)
            if chosen == model.id { chosen = "" }
        } catch {
            message = AIWork.message(error)
        }
        reload()
    }
}
