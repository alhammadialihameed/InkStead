// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct LumenRecording: Identifiable {
    let id: String
    let title: String
    let notebook: String
    let duration: UInt64
    let started: String
    let url: URL

    static func read(_ backend: LibraryBackend, privacy: LumenLibraryPrivacy) -> [Self] {
        guard let library = backend as? AudioLibraryBackend else { return [] }
        var rows: [Self] = []
        for usage in library.audioUsage() where usage.recordings > 0 && !privacy.hides(usage.path) {
            guard let entry = try? backend.item(usage.path), privacy.allows(entry),
                  let book = try? backend.openNotebook(id: usage.notebookID) as? AudioNotebookBackend else { continue }
            for recording in book.recordings() {
                guard let path = try? book.audioPath(rec: recording.id), FileManager.default.fileExists(atPath: path) else { continue }
                rows.append(Self(id: usage.notebookID + "/" + recording.id, title: recording.title,
                                 notebook: entry.shownName, duration: recording.durationMs,
                                 started: recording.started, url: URL(fileURLWithPath: path)))
            }
        }
        return rows.sorted { $0.started > $1.started }
    }
}

struct LumenVoiceBrowser: View {
    var controlContrast = LumenControlContrast()
    @Bindable var model: VoiceNotesModel
    let split: Bool
    let create: () -> Void
    let open: (String) -> Void
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    private var player: VoicePlayer { .shared }
    private var recording: Bool { VoiceNoteRecorder.shared.isRecording }
    private let tr = LumenVoiceStrings.tr

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: split ? L10n.tr("Voice notes") : tr("Voice"))
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            InkSearchField(Text(speech: "Search voice notes"), text: $model.searchQuery,
                           cancelLabel: Text("Cancel"), fieldIdentifier: "voice.search", softFill: !controlContrast.needsEdge)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    HStack {
                        heading(tr("Conversations"))
                        Spacer()
                        InkTapArea(action: create) {
                            Label(tr("New"), systemImage: "plus")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(colors.accent)
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .disabled(recording || !model.canCreate)
                        .accessibilityLabel(Text(speech: "New conversation"))
                        .accessibilityIdentifier("voice.newConversation")
                    }
                    .padding(.horizontal, 12)
                    let matches = model.browserRows
                    ForEach(matches) { row in
                        conversation(row)
                    }
                    let recordings = model.matchingRecordings
                    if !recordings.isEmpty {
                        heading(tr("Recordings")).padding(.horizontal, 12).padding(.top, 28).padding(.bottom, 8)
                        ForEach(recordings) { clip in recordingRow(clip) }
                    }
                    if matches.isEmpty && recordings.isEmpty && model.isLoaded {
                        Text(verbatim: model.canCreate ? tr("No results") : EL.tr("Locked"))
                            .foregroundStyle(colors.onSurfaceMuted).padding(12)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .padding(.horizontal, split ? 8 : 16)
        .foregroundStyle(colors.onSurface)
        .background(colors.surfaceSunken)
    }

    private func heading(_ text: String) -> some View {
        Text(verbatim: text).font(.footnote.weight(.semibold))
            .foregroundStyle(colors.onSurfaceMuted).accessibilityAddTraits(.isHeader)
    }

    private func conversation(_ row: VoiceNotesModel.BrowserRow) -> some View {
        let selected = split && row.id == model.current
        let palette = [Tokens.Ink.inkBlue, Tokens.Ink.inkOrange, Tokens.Ink.inkPurple, Tokens.Ink.inkGreen]
        return InkTapArea { open(row.id) } label: {
            HStack(spacing: 12) {
                symbol("waveform", fill: palette[row.index % palette.count])
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(verbatim: row.title).font(.subheadline.weight(.semibold)).lineLimit(wrappingAtLargeSizes: 1)
                        Spacer(minLength: 0)
                        if let date = row.message?.date, !typeSize.isAccessibilitySize {
                            Text(verbatim: time(date)).font(.caption.monospacedDigit()).foregroundStyle(colors.onSurfaceMuted)
                        }
                    }
                    if let message = row.message {
                        let fallback = message.kind == .photo ? tr("Photo") : tr("Voice message")
                        Text(verbatim: message.text.isEmpty ? fallback : message.text)
                            .font(.footnote).foregroundStyle(colors.onSurfaceMuted).lineLimit(wrappingAtLargeSizes: 1)
                    }
                }
            }
            .padding(.vertical, 10).padding(.horizontal, 12)
            .background(selected ? colors.accentContainer : Color.clear, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
        }
        // After a native back swipe, the active thread must still offer a way to stop recording.
        .disabled(recording && row.id != VoiceNoteRecorder.shared.conversation)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("voice.conversation")
    }

    private func time(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return VoiceNotesModel.time(date) }
        if Calendar.current.isDateInYesterday(date) { return SpeechL10n.tr("Yesterday") }
        return date.formatted(.dateTime.month(.abbreviated).day().locale(AppSettings.shared.locale))
    }

    private func symbol(_ name: String, fill: Color) -> some View {
        Image(systemName: name).font(.body.weight(.medium))
            .foregroundStyle(Tokens.Ink.inkWhite)
            .frame(width: 40, height: 40)
            .background(fill, in: RoundedRectangle(cornerRadius: 12))
            .accessibilityHidden(true)
    }

    private func recordingRow(_ clip: LumenRecording) -> some View {
        let playing = player.messageID == clip.id && player.isPlaying
        return InkTapArea {
            player.toggle(clip.id, url: clip.url)
            if player.messageID != clip.id { model.notice = tr("Recording unavailable") }
        } label: {
            HStack(spacing: 12) {
                symbol(playing ? "pause.fill" : "play.fill", fill: playing ? colors.accent : Tokens.Ink.inkGray)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: clip.title.isEmpty ? clip.notebook : clip.title)
                        .font(.subheadline.weight(.semibold)).lineLimit(wrappingAtLargeSizes: 1)
                    Text(verbatim: AudioTime.clock(clip.duration) + " · " + clip.notebook)
                        .font(.footnote).foregroundStyle(colors.onSurfaceMuted).lineLimit(wrappingAtLargeSizes: 1)
                    if player.messageID == clip.id {
                        ProgressView(value: Double(player.positionMs), total: Double(max(clip.duration, 1)))
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 10).padding(.horizontal, 12).contentShape(Rectangle())
        }
        .disabled(recording)
        .accessibilityHint(Text(speech: playing ? "Pause" : "Play"))
        .accessibilityIdentifier("voice.recording")
    }
}

struct LumenEmptyMicrophone: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        ZStack {
            LumenInkStroke(points: [CGPoint(x: 60, y: 24), CGPoint(x: 60, y: 64)], scale: 0.9)
                .stroke(style: StrokeStyle(lineWidth: 11, lineCap: .round))
            LumenInkStroke(points: [CGPoint(x: 38, y: 56), CGPoint(x: 44, y: 80), CGPoint(x: 60, y: 86),
                                    CGPoint(x: 76, y: 80), CGPoint(x: 82, y: 56)], scale: 0.9)
                .stroke(style: StrokeStyle(lineWidth: 3, lineCap: .round))
            LumenInkStroke(points: [CGPoint(x: 60, y: 88), CGPoint(x: 60, y: 100)], scale: 0.9)
                .stroke(style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
        .frame(width: 108, height: 108)
        .foregroundStyle(colors.accent)
        .accessibilityHidden(true)
    }
}
