// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The voice note sheets of flow 5: Transcribe again (`voice-retranscribe-ipad`,
// `voice-retranscribe`) and Edit transcript (`voice-edit-ipad`), which on a
// phone also lists the message's actions (`voice-edit`, R15).

/// The line under a voice note and in its edit sheet: "16:05 · English · On device".
enum VoiceMeta {
    static func line(_ message: InkVoiceMessage) -> String {
        var parts = [VoiceNotesModel.time(message.date)]
        if !message.lang.isEmpty { parts.append(SpeechSettings.languageName(message.lang)) }
        if message.transcript == .done { parts.append(SpeechL10n.tr("On device")) }
        return parts.joined(separator: " · ")
    }
}

/// What "Transcribe again" runs with: the settings it was made with, another model or another language.
enum RetranscribeChoice: String, CaseIterable, Identifiable {
    case same, model, language

    var id: String { rawValue }

    /// The language and model handed to `VoiceNotesModel.transcribeAgain`; nil keeps the setting.
    static func overrides(_ choice: RetranscribeChoice, model: String?, language: String?) -> (language: String?, model: String?) {
        switch choice {
        case .same: (nil, nil)
        case .model: (nil, model)
        case .language: (language, nil)
        }
    }

    /// The subline of "Another model": "Accurate · 1.5 GB to download", or just the name when it is here.
    static func modelLine(_ model: InkSpeechModel) -> String {
        guard !model.installed else { return model.tierTitle }
        let size = ByteCountFormatter.string(fromByteCount: Int64(model.sizeMb) * 1_000_000, countStyle: .file)
        return SpeechL10n.format("%1$@ · %2$@ to download", model.tierTitle, size)
    }
}

/// "Transcribe again": the audio stays and the new transcript replaces the old one. Same settings, Another model or
/// Another language, then Cancel and Transcribe. A sheet with Close (a form sheet on iPad).
struct TranscribeAgainSheet: View {
    let model: VoiceNotesModel
    let message: InkVoiceMessage

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var choice = RetranscribeChoice.same
    @State private var models: [InkSpeechModel] = []
    @State private var otherModel = ""
    @State private var otherLanguage = ""

    private var settings: SpeechSettings { .shared }

    /// "English, standard · Detect per passage".
    private var sameLine: String {
        let name = models.first { $0.id == settings.model }?.tierTitle
            ?? (settings.model == "system" ? SpeechL10n.tr("Apple on-device recognizer") : nil)
        return [name, SpeechSettings.languageName(settings.language)].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    Text(speech: "The audio stays. The new transcript replaces the old one.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 0) {
                        row(.same, title: Text(speech: "Same settings"), line: sameLine)
                        row(.model, title: Text(speech: "Another model"),
                            line: models.first { $0.id == otherModel }.map(RetranscribeChoice.modelLine) ?? "")
                        row(.language, title: Text(speech: "Another language"), line: SpeechSettings.languageName(otherLanguage))
                    }
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
                    if choice == .model, !models.isEmpty {
                        InkPicker(selection: $otherModel) {
                            ForEach(models) { Text(verbatim: RetranscribeChoice.modelLine($0)).tag($0.id) }
                        } label: {
                            Text(speech: "Speech model")
                        }
                        .pickerStyle(.menu)
                        .accessibilityIdentifier("voice.again.model")
                    }
                    if choice == .language {
                        InkPicker(selection: $otherLanguage) {
                            ForEach(SpeechSettings.languages.filter { $0 != "auto" }, id: \.self) {
                                Text(verbatim: SpeechSettings.languageName($0)).tag($0)
                            }
                        } label: {
                            Text(speech: "Language")
                        }
                        .pickerStyle(.menu)
                        .accessibilityIdentifier("voice.again.language")
                    }
                }
                .padding(Tokens.Spacing.s4)
            }
            .background(colors.surface)
            .navigationTitle(Text(speech: "Transcribe again"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(SpeechL10n.tr("Close")) { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: Tokens.Spacing.s2) {
                    InkButton(SpeechL10n.tr("Cancel"), variant: .secondary) { dismiss() }
                    InkButton(SpeechL10n.tr("Transcribe"), variant: .primary, action: transcribe)
                        .accessibilityIdentifier("voice.again.transcribe")
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(Tokens.Spacing.s4)
                .background(colors.surface)
            }
        }
        .presentationDetents([.medium, .large])
        .task { load() }
    }

    private func row(_ value: RetranscribeChoice, title: Text, line: String) -> some View {
        InkChoiceRow(isSelected: choice == value, action: { choice = value }) {
            VStack(alignment: .leading, spacing: 2) {
                title.foregroundStyle(colors.onSurface)
                if !line.isEmpty {
                    Text(verbatim: line).font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                }
            }
        }
        .accessibilityIdentifier("voice.again.\(value.rawValue)")
    }

    private func load() {
        models = model.library.speechModels(ramMb: SpeechSettings.deviceRamMb).filter { $0.fits && ($0.installed || $0.available) }
        // Another model: the next more accurate one than the one in use, else the first that is not it.
        otherModel = models.first { $0.id != settings.model && $0.sizeMb > (models.first { $0.id == settings.model }?.sizeMb ?? 0) }?.id
            ?? models.first { $0.id != settings.model }?.id ?? ""
        // Another language: one that is not the message's.
        otherLanguage = SpeechSettings.languages.first { $0 != "auto" && $0 != message.lang } ?? "en"
    }

    private func transcribe() {
        let picked = RetranscribeChoice.overrides(choice, model: otherModel.isEmpty ? nil : otherModel, language: otherLanguage)
        model.transcribeAgain(message, language: picked.language, model: picked.model)
        dismiss()
    }
}

/// One of the message's actions in the phone's sheet (R15).
struct VoiceSheetAction: Identifiable {
    let id: String
    let title: Text
    let systemImage: String
    var destructive = false
    let perform: () -> Void
}

/// "Edit transcript" (`voice-edit-ipad`): the message's audio to play, the text with its line ("16:05 · English ·
/// On device"), Cancel and Save. On a phone the same sheet lists the message's actions under it (`voice-edit`, R15).
struct EditMessageSheet: View {
    let model: VoiceNotesModel
    let message: InkVoiceMessage
    var actions: [VoiceSheetAction] = []
    let onSave: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var text = ""

    private var player: VoicePlayer { .shared }
    private var url: URL? { model.fileURL(message.audioPath) }
    private var isCurrent: Bool { player.messageID == message.id }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    if message.kind == .voice, let url {
                        HStack(spacing: Tokens.Spacing.s2) {
                            InkPlayButton(isPlaying: isCurrent && player.isPlaying, playLabel: Text(speech: "Play"),
                                          pauseLabel: Text(speech: "Pause")) {
                                player.toggle(message.id, url: url)
                            }
                            .accessibilityIdentifier("voice.edit.play")
                            Text(verbatim: isCurrent && player.positionMs > 0
                                ? "\(AudioTime.clock(player.positionMs)) / \(AudioTime.clock(message.durationMs))"
                                : AudioTime.clock(message.durationMs))
                                .font(.footnote.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                        .environment(\.layoutDirection, .leftToRight)
                    }
                    InkTextField(Text(speech: "Text"), text: $text, hint: Text(verbatim: VoiceMeta.line(message)), kind: .multiline)
                        .accessibilityIdentifier("voice.edit.text")
                    if !actions.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(actions) { action in
                                InkTapArea(action: action.perform) {
                                    Label { action.title } icon: { Image(systemName: action.systemImage) }
                                        .foregroundStyle(action.destructive ? colors.danger : colors.onSurface)
                                        .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                                        .padding(.horizontal, Tokens.Spacing.s3)
                                        .contentShape(Rectangle())
                                }
                                .accessibilityIdentifier("voice.edit.\(action.id)")
                                if action.id != actions.last?.id { Divider().padding(.leading, Tokens.Spacing.s3) }
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
                    }
                }
                .padding(Tokens.Spacing.s4)
            }
            .background(colors.surface)
            .navigationTitle(Text(speech: message.kind == .voice ? "Edit transcript" : "Edit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(L10n.tr("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(SpeechL10n.tr("Save")) {
                        onSave(text)
                        dismiss()
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("voice.edit.save")
                }
            }
        }
        .onAppear { text = message.text }
        .presentationDetents(actions.isEmpty ? [.medium, .large] : [.large])
    }
}
