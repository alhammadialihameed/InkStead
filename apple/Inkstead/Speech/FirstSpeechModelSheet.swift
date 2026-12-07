// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// "Choose a speech model" (flow 5 `speech-first-model`, AUD-09): the first
/// download, offered where a transcript waits for a model. Three models
/// that fit this device, the recommended one chosen, Download on Wi-Fi only
/// on a phone, More models (Settings › Speech), then Not now and
/// "Download 466 MB". The download goes on after the sheet closes; the
/// transcript says when it starts.
struct FirstSpeechModelSheet: View {
    let onMoreModels: () -> Void

    @Environment(LibraryStore.self) private var store: LibraryStore?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @Bindable private var settings = SpeechSettings.shared
    @Bindable private var downloadManager = SpeechModelDownloadManager.shared

    @State private var models: [InkSpeechModel] = []
    @State private var chosen: String?
    @State private var message: String?
    @State private var isStorageError = false
    @State private var showsStorageSheet = false

    private var library: SpeechLibraryBackend? { store?.backend as? SpeechLibraryBackend }
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    Text(speech: isPad
                        ? "Transcripts are made on this iPad. Download one model once; it works offline after that. You can change it later in Settings › Audio and AI › Speech."
                        : "Transcripts are made on this iPhone. Download one model once; it works offline after that.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 0) {
                        ForEach(models) { model in
                            InkChoiceRow(isSelected: chosen == model.id, action: { chosen = model.id }) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: Tokens.Spacing.s2) {
                                        Text(verbatim: model.tierTitle).foregroundStyle(colors.onSurface)
                                        if model.recommended {
                                            InkBadge(Text(speech: "Recommended"))
                                        }
                                    }
                                    Text(verbatim: FirstSpeechModels.detail(model))
                                        .font(.footnote)
                                        .foregroundStyle(colors.onSurfaceMuted)
                                }
                            }
                            .accessibilityIdentifier("speech.first.\(model.id)")
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
                    if !isPad {
                        InkToggle(isOn: $settings.wifiOnly) { Text(speech: "Download on Wi-Fi only") }
                    }
                    InkButton(SpeechL10n.tr("More models"), variant: .quiet) {
                        dismiss()
                        onMoreModels()
                    }
                    if let chosen, let record = downloadManager.record(for: chosen), record.isActive || record.isPaused {
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                            ProgressView(value: Double(record.bytes), total: Double(max(record.total, 1)))
                            HStack(spacing: Tokens.Spacing.s2) {
                                if record.isPaused {
                                    Text(speech: "Paused")
                                        .font(.caption)
                                        .foregroundStyle(colors.onSurfaceMuted)
                                    Spacer(minLength: 0)
                                    InkButton(SpeechL10n.tr("Resume"), variant: .quiet) {
                                        resumeDownload(record.id)
                                    }
                                    .accessibilityIdentifier("speech.first.resume")
                                } else {
                                    Spacer(minLength: 0)
                                    InkButton(SpeechL10n.tr("Pause download"), variant: .quiet) {
                                        downloadManager.pause(id: record.id, library: library)
                                    }
                                    .accessibilityIdentifier("speech.first.pause")
                                }
                            }
                        }
                        .padding(Tokens.Spacing.s3)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))
                    }
                    if let message {
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                            Text(verbatim: message)
                                .font(.footnote)
                                .foregroundStyle(colors.danger)
                                .fixedSize(horizontal: false, vertical: true)
                            if isStorageError {
                                InkButton(L10n.tr("Free up space"), variant: .secondary) {
                                    showsStorageSheet = true
                                }
                                .accessibilityIdentifier("speech.first.freeUpSpace")
                            }
                        }
                    }
                }
                .padding(Tokens.Spacing.s4)
            }
            .background(colors.surface)
            .navigationTitle(Text(speech: "Choose a speech model"))
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: Tokens.Spacing.s2) {
                    InkButton(AudioL10n.tr("Not now"), variant: .secondary) { dismiss() }
                    InkButton(downloadTitle, variant: .primary, action: download)
                        .disabled(chosenModel == nil)
                        .accessibilityIdentifier("speech.first.download")
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(Tokens.Spacing.s4)
                .background(colors.surface)
            }
        }
        .presentationDetents([.medium, .large])
        .task { load() }
        .sheet(isPresented: $showsStorageSheet) {
            if let store {
                StorageSheet()
                    .environment(store)
                    .inkThemed()
            }
        }
    }

    private var chosenModel: InkSpeechModel? { models.first { $0.id == chosen } }

    private var downloadTitle: String {
        guard let model = chosenModel else { return SpeechL10n.tr("Download") }
        return SpeechL10n.format("Download %@", FirstSpeechModels.size(model))
    }

    private func load() {
        guard let library else { return }
        models = FirstSpeechModels.choices(library.speechModels(ramMb: SpeechSettings.deviceRamMb))
        chosen = models.first(where: \.recommended)?.id ?? models.first?.id
    }

    private func download() {
        guard let library, let model = chosenModel else { return }
        Task {
            if settings.wifiOnly, await SpeechSettingsView.isExpensiveNetwork() {
                isStorageError = false
                message = SpeechL10n.tr("Connect to Wi-Fi to download a model, or turn off “Download models on Wi-Fi only”.")
                return
            }
            let ram = SpeechSettings.deviceRamMb
            downloadManager.startCoreDownload(
                id: model.id,
                kind: .speech,
                totalBytes: UInt64(model.sizeMb) * 1_000_000,
                library: library,
                ramMb: ram
            ) { result in
                switch result {
                case .success:
                    if SpeechSettings.shared.model.isEmpty { SpeechSettings.shared.model = model.id }
                    SpeechQueue.shared.modelsChanged()
                    dismiss()
                case .failure(let error):
                    isStorageError = ModelStorageError.isStorageFailure(error)
                    message = error.userMessage
                }
            }
        }
    }

    private func resumeDownload(_ id: String) {
        guard let library else { return }
        let ram = SpeechSettings.deviceRamMb
        downloadManager.resume(id: id, library: library, ramMb: ram) { result in
            switch result {
            case .success:
                if SpeechSettings.shared.model.isEmpty { SpeechSettings.shared.model = id }
                SpeechQueue.shared.modelsChanged()
                dismiss()
            case .failure(let error):
                isStorageError = ModelStorageError.isStorageFailure(error)
                message = error.userMessage
            }
        }
    }
}

/// The first-model choices and their lines, kept apart for the tests.
enum FirstSpeechModels {
    /// Up to three models that fit and can be downloaded, smallest first: the English ones, then Accurate.
    static func choices(_ all: [InkSpeechModel]) -> [InkSpeechModel] {
        let usable = all.filter { $0.fits && ($0.available || $0.installed) }
        let english = usable.filter { $0.tier == .english }.sorted { $0.sizeMb < $1.sizeMb }
        let accurate = usable.filter { $0.tier == .accurate }.sorted { $0.sizeMb < $1.sizeMb }
        var out = Array(english.prefix(2)) + Array(accurate.prefix(1))
        if out.isEmpty { out = Array(usable.sorted { $0.sizeMb < $1.sizeMb }.prefix(3)) }
        return out
    }

    static func size(_ model: InkSpeechModel) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(model.sizeMb) * 1_000_000, countStyle: .file)
    }

    /// "466 MB · good for lectures".
    static func detail(_ model: InkSpeechModel) -> String {
        let what: String
        switch model.tier {
        case .english: what = SpeechL10n.tr(model.id.hasPrefix("base") ? "quick, fewer details" : "good for lectures")
        case .accurate, .veryAccurate: what = SpeechL10n.tr("accents and Arabic dialects, slower")
        case .veryFast, .fast: what = SpeechL10n.tr("quick, fewer details")
        case .standard: what = SpeechL10n.tr("good for lectures")
        }
        return "\(size(model)) · \(what)"
    }
}
