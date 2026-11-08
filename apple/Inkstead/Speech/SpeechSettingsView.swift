// SPDX-License-Identifier: GPL-3.0-or-later

import Network
import SwiftUI

/// Settings › Speech and AI › Speech: voice notes, transcription and the
/// speech models (AUD-07 to AUD-09). The first row of Speech and AI.
struct SpeechSettingsView: View {
    @Bindable private var settings = SpeechSettings.shared
    @Environment(LibraryStore.self) private var store: LibraryStore?
    @Environment(\.inkColors) private var colors
    @State private var models: [InkSpeechModel] = []
    @State private var speakerModels: [InkSpeakerModel] = []
    @State private var mathModels: [InkSpeakerModel] = []
    @State private var downloads: [String: InkModelDownload] = [:]
    @State private var deleting: InkSpeechModel?
    @State private var message: String?

    private var library: SpeechLibraryBackend? { store?.backend as? SpeechLibraryBackend }
    private var ramMb: UInt64 { SpeechSettings.deviceRamMb }

    var body: some View {
        List {
            Section {
                Picker(selection: $settings.recordMode) {
                    ForEach(VoiceRecordMode.allCases) { Text(verbatim: $0.title).tag($0) }
                } label: {
                    Text(speech: "Record by")
                }
                Toggle(isOn: $settings.liveTranscript) { Text(speech: "Live transcript while recording") }
                    .accessibilityIdentifier("speech.live")
            } header: {
                Text(speech: "Voice notes")
            } footer: {
                Text(speech: "Voice notes are kept as Markdown files in Voice notes/, with the audio next to them. The live transcript uses the fastest downloaded model and more battery; it pauses when the battery is low.")
            }

            Section {
                Picker(selection: $settings.when) {
                    ForEach(TranscribeWhen.allCases) { Text(verbatim: $0.title).tag($0) }
                } label: {
                    Text(speech: "Transcribe")
                }
                Picker(selection: $settings.language) {
                    ForEach(SpeechSettings.languages, id: \.self) { Text(verbatim: SpeechSettings.languageName($0)).tag($0) }
                } label: {
                    Text(speech: "Language")
                }
                Toggle(isOn: $settings.translate) { Text(speech: "Translate to English") }
                Toggle(isOn: $settings.vocabulary) { Text(speech: "Use words from the note") }
            } header: {
                Text(speech: "Transcription")
            } footer: {
                Text(speech: "Everything runs on this device. Detecting the language works per passage, so Dutch and Arabic in one recording both come out right.")
            }

            Section {
                Toggle(isOn: $settings.showsTimes) { Text(speech: "Show the time of every cue") }
                Picker(selection: $settings.pauseSeconds) {
                    ForEach(SpeechSettings.pauses, id: \.self) { Text(verbatim: SpeechL10n.format("%lld s", $0)).tag($0) }
                } label: {
                    Text(speech: "New paragraph after a pause of")
                }
            } header: {
                Text(speech: "Transcript")
            }

            modelSection

            speakerSection
            mathSection

            Section {
                Toggle(isOn: $settings.wifiOnly) { Text(speech: "Download models on Wi-Fi only") }
            } footer: {
                Text(verbatim: SpeechL10n.format("This device has %@ of memory.", ByteCountFormatter.string(fromByteCount: Int64(ramMb) * 1_048_576, countStyle: .memory)))
            }
        }
        .navigationTitle(Text(speech: "Speech"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load(refresh: true) }
        .task(id: downloads.isEmpty) {
            while !downloads.isEmpty, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                poll()
            }
        }
        .confirmationDialog(
            Text(speech: "Delete this model?"),
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible
        ) {
            Button(SpeechL10n.tr("Delete"), role: .destructive) {
                if let deleting { delete(deleting) }
                deleting = nil
            }
        } message: {
            Text(speech: "Recordings stay; you can download the model again.")
        }
        .alert(Text(speech: "Speech models"), isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button(L10n.tr("OK"), role: .cancel) {}
        } message: {
            Text(verbatim: message ?? "")
        }
    }

    // MARK: Models

    private var modelSection: some View {
        Section {
            modelRow(
                id: "system", title: SpeechL10n.tr("Apple on-device recognizer"),
                detail: SpeechL10n.tr("No download. Fewer languages and no word confidence."), installed: true, model: nil
            )
            ForEach(models) { model in
                modelRow(id: model.id, title: tierTitle(model), detail: detail(model), installed: model.installed, model: model)
            }
        } header: {
            Text(speech: "Speech model")
        } footer: {
            Text(speech: "Whisper models from OpenAI, MIT licensed, checked against a signed list before use. Bigger models are more accurate and slower.")
        }
    }

    // MARK: Speakers

    private var speakerSection: some View {
        Section {
            Toggle(isOn: $settings.speakers) { Text(speech: "Identify speakers") }
                .disabled(!speakerModels.contains { $0.installed })
                .accessibilityIdentifier("speech.speakers")
            ForEach(speakerModels) { model in
                speakerRow(model)
            }
            if speakerModels.isEmpty {
                Text(speech: "No speaker model is in the model list yet.")
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        } header: {
            Text(speech: "Speakers (experimental)")
        } footer: {
            Text(speech: "Labels such as Speaker 1 and Speaker 2, which you can rename in the transcript. Works best with two to four speakers. Runs on this device; voices are not stored.")
        }
    }

    // MARK: Math

    /// AUD-18: the math model that reads handwritten formulas on this device.
    private var mathSection: some View {
        Section {
            ForEach(mathModels) { model in
                mathRow(model)
            }
            if mathModels.isEmpty {
                Text(speech: "No math model is in the model list yet.")
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        } header: {
            Text(speech: "Handwritten math")
        } footer: {
            Text(speech: "Reads a lassoed formula as LaTeX on this device, fractions and roots included. Without it, Math reads the handwriting as text first.")
        }
    }

    private func mathRow(_ model: InkSpeakerModel) -> some View {
        HStack(spacing: Tokens.Spacing.s3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(speech: "Math model").foregroundStyle(colors.onSurface)
                Text(verbatim: speakerDetail(model))
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                if let download = downloads[model.id] {
                    ProgressView(value: Double(download.bytes), total: Double(max(download.total, 1)))
                }
            }
            Spacer(minLength: 0)
            if downloads[model.id] != nil {
                Button(SpeechL10n.tr("Stop")) { library?.stopSpeechModelDownload(id: model.id) }
                    .buttonStyle(.borderless)
            } else if model.installed {
                Button(role: .destructive) { deleteMath(model) } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(Text(speech: "Delete model"))
            } else {
                Button(SpeechL10n.tr("Download")) { downloadMath(model) }
                    .buttonStyle(.borderless)
                    .disabled(!model.available)
                    .accessibilityIdentifier("speech.mathDownload")
            }
        }
    }

    private func downloadMath(_ model: InkSpeakerModel) {
        guard let library, downloads[model.id] == nil else { return }
        Task {
            if settings.wifiOnly, await Self.isExpensiveNetwork() {
                message = SpeechL10n.tr("Connect to Wi-Fi to download a model, or turn off “Download models on Wi-Fi only”.")
                return
            }
            downloads[model.id] = InkModelDownload(id: model.id, bytes: 0, total: model.downloadBytes, state: .downloading, message: "")
            let result = await Task.detached(priority: .utility) {
                Result(catching: { try library.downloadMathModel(id: model.id, baseURL: nil) })
            }.value
            downloads[model.id] = nil
            if case .failure(let error) = result { message = await Self.downloadFailure(error, library: library) }
            mathModels = library.mathModels()
        }
    }

    private func deleteMath(_ model: InkSpeakerModel) {
        guard let library else { return }
        do {
            try library.deleteMathModel(id: model.id)
        } catch {
            message = error.userMessage
        }
        mathModels = library.mathModels()
    }

    private func speakerRow(_ model: InkSpeakerModel) -> some View {
        HStack(spacing: Tokens.Spacing.s3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(speech: "Speaker model").foregroundStyle(colors.onSurface)
                Text(verbatim: speakerDetail(model))
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                if let download = downloads[model.id] {
                    ProgressView(value: Double(download.bytes), total: Double(max(download.total, 1)))
                }
            }
            Spacer(minLength: 0)
            if downloads[model.id] != nil {
                Button(SpeechL10n.tr("Stop")) { library?.stopSpeechModelDownload(id: model.id) }
                    .buttonStyle(.borderless)
            } else if model.installed {
                Button(role: .destructive) { deleteSpeaker(model) } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(Text(speech: "Delete model"))
            } else {
                Button(SpeechL10n.tr("Download")) { downloadSpeaker(model) }
                    .buttonStyle(.borderless)
                    .disabled(!model.available)
                    .accessibilityIdentifier("speech.speakerDownload")
            }
        }
    }

    private func speakerDetail(_ model: InkSpeakerModel) -> String {
        var parts = [model.id]
        if model.downloadBytes > 0 {
            parts.append(ByteCountFormatter.string(fromByteCount: Int64(model.downloadBytes), countStyle: .file))
        }
        if model.installed {
            parts.append(SpeechL10n.tr("Downloaded"))
            if model.newerVersion != nil { parts.append(SpeechL10n.tr("Update available")) }
        }
        if !model.license.isEmpty { parts.append(model.license) }
        return parts.joined(separator: " · ")
    }

    private func downloadSpeaker(_ model: InkSpeakerModel) {
        guard let library, downloads[model.id] == nil else { return }
        Task {
            if settings.wifiOnly, await Self.isExpensiveNetwork() {
                message = SpeechL10n.tr("Connect to Wi-Fi to download a model, or turn off “Download models on Wi-Fi only”.")
                return
            }
            downloads[model.id] = InkModelDownload(id: model.id, bytes: 0, total: model.downloadBytes, state: .downloading, message: "")
            let result = await Task.detached(priority: .utility) {
                Result(catching: { try library.downloadSpeakerModel(id: model.id, baseURL: nil) })
            }.value
            downloads[model.id] = nil
            if case .failure(let error) = result { message = await Self.downloadFailure(error, library: library) }
            speakerModels = library.speakerModels()
        }
    }

    private func deleteSpeaker(_ model: InkSpeakerModel) {
        guard let library else { return }
        do {
            try library.deleteSpeakerModel(id: model.id)
        } catch {
            message = error.userMessage
        }
        speakerModels = library.speakerModels()
        if !speakerModels.contains(where: { $0.installed }) { settings.speakers = false }
    }

    private func modelRow(id: String, title: String, detail: String, installed: Bool, model: InkSpeechModel?) -> some View {
        let chosen = effectiveModel == id
        return HStack(spacing: Tokens.Spacing.s3) {
            Button {
                choose(id, model: model)
            } label: {
                HStack(spacing: Tokens.Spacing.s3) {
                    Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(chosen ? colors.accent : colors.outlineStrong)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: Tokens.Spacing.s1) {
                            Text(verbatim: title).foregroundStyle(colors.onSurface)
                            if model?.recommended == true {
                                Text(speech: "Recommended")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(colors.onAccentContainer)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(colors.accentContainer))
                            }
                        }
                        Text(verbatim: detail)
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                        if let download = downloads[id] {
                            ProgressView(value: Double(download.bytes), total: Double(max(download.total, 1)))
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(chosen ? .isSelected : [])
            Spacer(minLength: 0)
            if let model {
                if downloads[id] != nil {
                    Button(SpeechL10n.tr("Stop")) { library?.stopSpeechModelDownload(id: id) }
                        .buttonStyle(.borderless)
                } else if model.installed {
                    Button(role: .destructive) { deleting = model } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(Text(speech: "Delete model"))
                } else {
                    Button(SpeechL10n.tr("Download")) { download(model) }
                        .buttonStyle(.borderless)
                        .disabled(!model.fits)
                        .accessibilityIdentifier("speech.download")
                }
            }
        }
    }

    /// The model new jobs use: the setting, or the recommended one.
    private var effectiveModel: String {
        if !settings.model.isEmpty { return settings.model }
        return models.first { $0.recommended && $0.installed }?.id ?? models.first { $0.recommended }?.id ?? ""
    }

    private func tierTitle(_ model: InkSpeechModel) -> String {
        switch model.tier {
        case .veryFast: SpeechL10n.tr("Very fast")
        case .fast: SpeechL10n.tr("Fast")
        case .standard: SpeechL10n.tr("Standard")
        case .accurate: SpeechL10n.tr("Accurate")
        case .veryAccurate: SpeechL10n.tr("Very accurate")
        case .english: model.id.hasPrefix("base") ? SpeechL10n.tr("English, fast") : SpeechL10n.tr("English, standard")
        }
    }

    private func detail(_ model: InkSpeechModel) -> String {
        var parts = [
            model.id,
            ByteCountFormatter.string(fromByteCount: Int64(model.sizeMb) * 1_000_000, countStyle: .file),
        ]
        if model.installed {
            parts.append(SpeechL10n.tr("Downloaded"))
            if model.newerVersion != nil { parts.append(SpeechL10n.tr("Update available")) }
            if model.unused { parts.append(SpeechL10n.tr("Not used for 90 days")) }
        } else if !model.fits {
            parts.append(SpeechL10n.tr("Needs more memory than this device has"))
        }
        return parts.joined(separator: " · ")
    }

    private func load(refresh: Bool) async {
        guard let library else { return }
        let ram = ramMb
        if refresh {
            _ = await Task.detached(priority: .utility) { try? library.refreshSpeechManifest(baseURL: nil) }.value
        }
        models = library.speechModels(ramMb: ram)
        speakerModels = library.speakerModels()
        mathModels = library.mathModels()
    }

    private func choose(_ id: String, model: InkSpeechModel?) {
        if let model, !model.installed {
            download(model)
        }
        if id == "system" {
            Task {
                if await SystemSpeechEngine.authorize() {
                    settings.model = id
                } else {
                    message = SystemSpeechEngine.EngineError.notAllowed.errorDescription
                }
            }
            return
        }
        settings.model = id
    }

    private func download(_ model: InkSpeechModel) {
        guard let library, downloads[model.id] == nil else { return }
        Task {
            if settings.wifiOnly, await Self.isExpensiveNetwork() {
                message = SpeechL10n.tr("Connect to Wi-Fi to download a model, or turn off “Download models on Wi-Fi only”.")
                return
            }
            downloads[model.id] = InkModelDownload(id: model.id, bytes: 0, total: UInt64(model.sizeMb) * 1_000_000, state: .downloading, message: "")
            let ram = ramMb
            let result = await Task.detached(priority: .utility) {
                Result(catching: { try library.downloadSpeechModel(id: model.id, ramMb: ram, baseURL: nil) })
            }.value
            downloads[model.id] = nil
            if case .failure(let error) = result {
                message = await Self.downloadFailure(error, library: library)
            }
            models = library.speechModels(ramMb: ram)
            if models.contains(where: { $0.id == model.id && $0.installed }) {
                if settings.model.isEmpty { settings.model = model.id }
                SpeechQueue.shared.modelsChanged()
            }
        }
    }

    /// The text for a failed download. Without the model list the core can
    /// only say it is missing, so the list is asked for again to tell a list
    /// that is not online yet from a device that is offline.
    private static func downloadFailure(_ error: Error, library: SpeechLibraryBackend) async -> String {
        let text = error.userMessage
        guard text.hasPrefix("the model list is not available") else { return text }
        let reason = await Task.detached(priority: .utility) { () -> String? in
            do {
                _ = try library.refreshSpeechManifest(baseURL: nil)
                return nil
            } catch {
                return error.userMessage
            }
        }.value
        if reason?.contains("HTTP 4") == true {
            return SpeechL10n.tr("The model list isn’t online yet, so models can’t be downloaded. Try again later.")
        }
        return SpeechL10n.tr("Can’t reach the model list. Check your connection and try again.")
    }

    private func poll() {
        guard let library else { return }
        for id in downloads.keys {
            if let state = library.speechModelDownload(id: id) { downloads[id] = state }
        }
    }

    private func delete(_ model: InkSpeechModel) {
        guard let library else { return }
        do {
            try library.deleteSpeechModel(id: model.id)
            if settings.model == model.id { settings.model = "" }
        } catch {
            message = error.userMessage
        }
        models = library.speechModels(ramMb: ramMb)
    }

    /// The current network is cellular or a hotspot.
    static func isExpensiveNetwork() async -> Bool {
        await withCheckedContinuation { continuation in
            let monitor = NWPathMonitor()
            let once = Atomic(false)
            monitor.pathUpdateHandler = { path in
                guard !once.value else { return }
                once.value = true
                monitor.cancel()
                continuation.resume(returning: path.isExpensive)
            }
            monitor.start(queue: DispatchQueue(label: "org.inkstead.speech.network"))
        }
    }
}
