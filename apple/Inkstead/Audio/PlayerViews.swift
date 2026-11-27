// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UniformTypeIdentifiers

// Playback in the notebook (AUD-02, AUD-03, AUD-05, AUD-06; flow 5): a
// capsule under the title bar with back and forward, play, the title and
// time, the timeline with marks, speed, playback options and hide. Hidden,
// it leaves a small pill. The title opens the notebook's recordings.

/// The player capsule.
struct AudioPlayerBar: View {
    @Bindable var model: NotebookEditorModel
    let player: AudioPlayer
    var compact = false

    @State private var showsOptions = false
    @State private var showsList = false

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            // The timeline gets a row of its own on a phone and at the
            // accessibility text sizes.
            if compact || typeSize.isAccessibilitySize {
                VStack(spacing: Tokens.Spacing.s1) {
                    HStack(spacing: 6) {
                        controls
                        titleColumn
                        Spacer(minLength: 0)
                        trailing
                    }
                    timeline.padding(.horizontal, Tokens.Spacing.s2)
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 6)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(colors.surfaceRaised))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(colors.outline))
            } else {
                HStack(spacing: 6) {
                    controls
                    titleColumn
                    timeline
                    trailing
                }
                .padding(.leading, 6)
                .padding(.trailing, 8)
                .frame(height: 52)
                .background(Capsule().fill(colors.surfaceRaised))
                .overlay(Capsule().strokeBorder(colors.outline))
            }
        }
        .shadow(color: .black.opacity(0.10), radius: 12, y: 8)
        .frame(maxWidth: 680)
        // A bar of round controls: the icons stop growing at the largest
        // standard size, the title and time grow up to the second step.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(audio: "Audio player"))
        .accessibilityIdentifier("audio.player")
    }

    private var recording: InkRecording? { model.playerRecording }

    private var controls: some View {
        HStack(spacing: 6) {
            round(icon: "gobackward.\(AudioSettings.shared.skipSeconds)", label: AudioL10n.format("Back %lld seconds", AudioSettings.shared.skipSeconds), id: "audio.back") {
                player.skip(by: -AudioSettings.shared.skipSeconds)
            }
            InkTapArea {
                if let recording { player.isPlaying ? player.pause() : model.play(recording, from: nil) }
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(colors.onAccent)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(colors.accent))
            }
            .accessibilityLabel(Text(audio: player.isPlaying ? "Pause" : "Play"))
            .accessibilityIdentifier("audio.play")
            round(icon: "goforward.\(AudioSettings.shared.skipSeconds)", label: AudioL10n.format("Forward %lld seconds", AudioSettings.shared.skipSeconds), id: "audio.forward") {
                player.skip(by: AudioSettings.shared.skipSeconds)
            }
        }
        // Back, play, forward keep their order in Arabic, as media controls do (UI-08.4; HIG: Right to left).
        .environment(\.layoutDirection, .leftToRight)
        .disabled(recording == nil)
    }

    private var titleColumn: some View {
        InkTapArea { showsList = true } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 2) {
                    Text(verbatim: recording?.title ?? AudioL10n.tr("No recordings yet"))
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                        .frame(maxWidth: typeSize.isAccessibilitySize ? 300 : (compact ? 150 : 140), alignment: .leading)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                // Elapsed / length keeps its order in Arabic: the value is isolated left to right (UI-08).
                Text(verbatim: "\u{2066}\(AudioTime.clock(player.positionMs)) / \(AudioTime.clock(player.durationMs))\u{2069}")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(1)
                    .accessibilityIdentifier("audio.time")
            }
            .foregroundStyle(colors.onSurface)
            .padding(.leading, 4)
            .padding(.trailing, 6)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(audio: "Recordings"))
        .accessibilityValue(Text(verbatim: recording?.title ?? ""))
        .accessibilityIdentifier("audio.recordings")
        .popover(isPresented: $showsList) {
            RecordingsList(model: model, player: player) { showsList = false }
                .presentationCompactAdaptation(.popover)
                .inkThemed()
        }
    }

    private var timeline: some View {
        AudioTimeline(
            recording: recording, player: player, path: recording.flatMap { try? model.audioNotebook?.audioPath(rec: $0.id) },
            hits: recording.map { model.findMarks(on: $0) } ?? []
        )
            .frame(height: 26)
            .frame(minWidth: 60)
    }

    private var trailing: some View {
        HStack(spacing: 6) {
            InkTapArea { player.cycleRate() } label: {
                Text(verbatim: AudioSettings.speedLabel(player.rate))
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(colors.onSurface)
                    .frame(minWidth: 48, minHeight: 32)
                    .padding(.horizontal, 2)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(colors.surfaceSunken))
            }
            .contextMenu {
                ForEach(AudioSettings.speeds, id: \.self) { speed in
                    InkMenuItemButton(AudioSettings.speedLabel(speed)) { player.setRate(speed) }
                }
            }
            .accessibilityLabel(Text(audio: "Playback speed"))
            .accessibilityValue(Text(verbatim: AudioSettings.speedLabel(player.rate)))
            .accessibilityIdentifier("audio.speed")
            InkTapArea { showsOptions.toggle() } label: {
                Image(systemName: "gearshape")
                    .foregroundStyle(showsOptions ? colors.onAccentContainer : colors.onSurface)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(showsOptions ? colors.accentContainer : .clear))
            }
            .accessibilityLabel(Text(audio: "Playback options"))
            .accessibilityIdentifier("audio.options")
            .popover(isPresented: $showsOptions) {
                PlaybackOptions(model: model)
                    .presentationCompactAdaptation(.popover)
                    .inkThemed()
            }
            InkTapArea { model.closeAudioPanel() } label: {
                Image(systemName: "chevron.up")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(audio: "Hide player"))
            .accessibilityIdentifier("audio.hide")
        }
    }

    private func round(icon: String, label: String, id: String, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(colors.onSurface)
                .frame(width: 36, height: 36)
                .contentShape(Circle())
        }
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityIdentifier(id)
    }
}

/// Bars, marks and the playhead; tap or drag to move. Left to right in every
/// language, as media timelines are (UI-08).
struct AudioTimeline: View {
    let recording: InkRecording?
    let player: AudioPlayer
    let path: String?
    /// Find in notebook with Ink and audio (flow 5): where the words were said, 0 to 1.
    var hits: [Double] = []

    @Environment(\.inkColors) private var colors

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let fraction = progress
            let bars = recording.flatMap { r in path.flatMap { Waveform.shared.bars(for: r.id, path: $0) } }
                ?? Array(repeating: 0.25, count: Waveform.barCount)
            ZStack(alignment: .leading) {
                HStack(alignment: .center, spacing: 2) {
                    ForEach(Array(bars.enumerated()), id: \.offset) { index, value in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Double(index) / Double(max(1, bars.count)) < fraction ? colors.accent : colors.outline)
                            .frame(height: max(4, 22 * CGFloat(value)))
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: geo.size.height)
                ForEach(Array(hits.enumerated()), id: \.offset) { _, hit in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Tokens.Ink.hlYellow)
                        .frame(width: 6, height: geo.size.height + 6)
                        .offset(x: width * CGFloat(hit) - 3)
                        .accessibilityHidden(true)
                }
                ForEach(marks, id: \.self) { event in
                    Image(systemName: event.isMarker ? "flag.fill" : "doc")
                        .font(.system(size: event.isMarker ? 9 : 7, weight: .semibold))
                        .foregroundStyle(event.isMarker ? colors.danger : colors.onSurfaceMuted)
                        .offset(x: width * position(event.atMs) - 3, y: -geo.size.height / 2 - 2)
                        .accessibilityHidden(true)
                }
                RoundedRectangle(cornerRadius: 1)
                    .fill(colors.onSurface)
                    .frame(width: 2, height: geo.size.height + 6)
                    .offset(x: width * fraction - 1)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                guard let recording, width > 0 else { return }
                // Time runs left to right in every language (UI-08; Ali, A2, 27 Nov).
                let f = min(1, max(0, drag.location.x / width))
                player.seek(to: UInt64(Double(recording.durationMs) * f))
            })
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement()
        .accessibilityLabel(Text(audio: "Position"))
        .accessibilityValue(Text(verbatim: AudioTime.clock(player.positionMs)))
        .accessibilityAdjustableAction { step in
            switch step {
            case .increment: player.skip(by: AudioSettings.shared.skipSeconds)
            case .decrement: player.skip(by: -AudioSettings.shared.skipSeconds)
            @unknown default: break
            }
        }
        // The marked moments, numbered in order (flow 5), and the spoken
        // matches: each one moves the player there.
        .accessibilityActions {
            ForEach(Array((recording?.markers ?? []).enumerated()), id: \.offset) { index, marker in
                Button(AudioL10n.format("%@, %@", MarkLabel.text(index: index, label: marker.detail), AudioTime.clock(marker.atMs))) { // ink-native: an accessibility action, which SwiftUI takes only as a Button
                    player.seek(to: marker.atMs)
                }
            }
            ForEach(Array(hits.enumerated()), id: \.offset) { index, hit in
                Button(SearchL10n.format("Said here, %lld of %lld", index + 1, hits.count)) { // ink-native: an accessibility action, which SwiftUI takes only as a Button
                    if let recording { player.seek(to: UInt64(hit * Double(recording.durationMs))) }
                }
            }
        }
        .accessibilityIdentifier("audio.timeline")
    }

    private var progress: Double {
        guard let recording, recording.durationMs > 0 else { return 0 }
        return min(1, Double(player.positionMs) / Double(recording.durationMs))
    }

    /// Marks, and the page turns after the first page.
    private var marks: [InkRecordingEvent] {
        guard let recording else { return [] }
        let pages = recording.events.filter(\.isPage).dropFirst()
        return recording.markers + pages
    }

    private func position(_ ms: UInt64) -> CGFloat {
        guard let recording, recording.durationMs > 0 else { return 0 }
        return CGFloat(min(1, Double(ms) / Double(recording.durationMs)))
    }
}

/// The pill that brings the player back.
struct AudioMiniPill: View {
    let player: AudioPlayer
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        InkTapArea(action: action) {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: player.isPlaying ? "waveform" : "play.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(colors.accentContainer))
                Text(verbatim: "\(player.recording?.title ?? "") · \u{2066}\(AudioTime.clock(player.positionMs)) / \(AudioTime.clock(player.durationMs))\u{2069}")
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .foregroundStyle(colors.onSurface)
            .padding(.leading, 6)
            .padding(.trailing, 14)
            .frame(height: 36)
            .background(Capsule().fill(colors.surfaceRaised))
            .overlay(Capsule().strokeBorder(colors.outline))
            .shadow(color: .black.opacity(0.08), radius: 9, y: 6)
        }
        .accessibilityLabel(Text(audio: "Show player"))
        .accessibilityIdentifier("audio.showPlayer")
    }
}

/// ⚙: how ink shows while playing, follow page, lead-in.
struct PlaybackOptions: View {
    @Bindable var model: NotebookEditorModel
    @Bindable private var settings = AudioSettings.shared

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(audio: "Show ink while playing")
                .font(.caption.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .padding(.bottom, 8)
            HStack(spacing: 2) {
                ForEach(InkReplayMode.allCases) { mode in
                    let on = model.audio.replay.mode == mode
                    InkTapArea { model.setReplayMode(mode) } label: {
                        Text(verbatim: mode.title)
                            .font(.footnote.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(on ? colors.accent : colors.onSurface)
                            .frame(maxWidth: .infinity, minHeight: 30)
                            .padding(.horizontal, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(on ? colors.surfaceRaised : .clear)
                                    .shadow(color: .black.opacity(on ? 0.12 : 0), radius: 1.5, y: 1)
                            )
                    }
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("audio.mode.\(mode.rawValue)")
                }
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(colors.surfaceSunken))
            Text(verbatim: model.audio.replay.mode.hint)
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 2)
                .padding(.top, 8)
                .padding(.bottom, 12)
            // Flow 5: jumps over the quiet stretches the recording's level shows.
            InkToggle(isOn: Binding(get: { settings.skipSilence }, set: { on in
                settings.skipSilence = on
                AudioPlayer.shared.prepareSkipSilence()
            })) {
                Text(audio: "Skip silence")
                    .font(.subheadline)
            }
            .tint(colors.accent)
            .padding(.vertical, 4)
            .accessibilityIdentifier("audio.skipSilence")
            InkToggle(isOn: Binding(get: { model.audio.replay.followPage }, set: { model.setFollowPage($0) })) {
                Text(audio: "Follow page")
                    .font(.subheadline)
            }
            .tint(colors.accent)
            .padding(.vertical, 4)
            .accessibilityIdentifier("audio.followPage")
            HStack {
                Text(audio: "Lead-in when you tap a stroke")
                    .font(.subheadline)
                Spacer(minLength: Tokens.Spacing.s2)
                InkPicker(selection: $settings.leadInSeconds) {
                    ForEach(AudioSettings.leadIns, id: \.self) { seconds in
                        Text(verbatim: AudioL10n.format("%lld s", seconds)).tag(seconds)
                    }
                } label: {
                    Text(audio: "Lead-in when you tap a stroke")
                }
                .pickerStyle(.menu)
                .tint(colors.onSurface)
                .accessibilityIdentifier("audio.leadIn")
            }
            .padding(.vertical, 4)
        }
        .padding(16)
        .frame(width: 360)
    }
}

extension InkReplayMode {
    var title: String {
        switch self {
        case .follow: AudioL10n.tr("Follow")
        case .dimFuture: AudioL10n.tr("Dim future")
        case .buildUp: AudioL10n.tr("Build up")
        case .off: AudioL10n.tr("Off")
        }
    }

    var hint: String {
        switch self {
        case .follow: AudioL10n.tr("Strokes from the last 3 seconds light up.")
        case .dimFuture: AudioL10n.tr("Ink you had not written yet is faint.")
        case .buildUp: AudioL10n.tr("Only ink written so far is shown, the page fills in.")
        case .off: AudioL10n.tr("Sound only, the page stays as it is.")
        }
    }
}

/// The notebook's recordings: pick one, rename, export, delete, import.
struct RecordingsList: View {
    @Bindable var model: NotebookEditorModel
    let player: AudioPlayer
    let onDone: () -> Void

    @State private var renaming: InkRecording?
    @State private var deleting: InkRecording?
    @State private var name = ""
    @State private var importing = false

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(audio: "Recordings in this notebook")
                .font(.caption.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            if model.audio.recordings.isEmpty {
                Text(audio: "No recordings yet. Tap the microphone to record while you write, or import audio.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
            }
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(model.audio.recordings) { recording in
                        row(recording)
                    }
                }
            }
            .frame(maxHeight: 320)
            .fixedSize(horizontal: false, vertical: true)
            Divider().padding(.vertical, 6)
            InkTapArea {
                importing = true
            } label: {
                Label(AudioL10n.tr("Import audio"), systemImage: "square.and.arrow.down")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurface)
                    .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
                    .padding(.horizontal, 10)
                    .contentShape(Rectangle())
            }
            .disabled(model.audio.isImporting)
            .accessibilityIdentifier("audio.import")
            if model.audio.isImporting {
                HStack(spacing: Tokens.Spacing.s2) {
                    ProgressView()
                    Text(audio: "Importing…").font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 6)
            }
        }
        .padding(6)
        .frame(width: 340)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { result in
            if case .success(let url) = result {
                Task { await model.importAudio(from: url) }
            }
        }
        // The alerts clear `renaming` and `deleting` as they close, before the action runs: the recording is taken
        // when the actions are made.
        .inkAlert(
            Text(audio: "Rename recording"),
            isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }),
            actions: [
                InkAlertAction(Text(verbatim: L10n.tr("Cancel")), role: .cancel),
                InkAlertAction(Text(verbatim: AudioL10n.tr("Save"))) { [recording = renaming] in
                    if let recording { model.rename(recording, to: name) }
                },
            ],
            field: AnyView(InkTextField(Text(verbatim: AudioL10n.tr("Name")), text: $name))
        )
        .inkAlert(
            Text(audio: "Delete this recording?"),
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            message: Text(audio: "It goes to the trash for 30 days. Without timestamps, tapping the ink no longer plays anything."),
            actions: [
                InkAlertAction(Text(verbatim: L10n.tr("Cancel")), role: .cancel),
                InkAlertAction(Text(verbatim: AudioL10n.tr("Delete recording, keep timestamps")), role: .destructive) { [recording = deleting] in
                    if let recording { model.delete(recording, removeTimestamps: false) }
                },
                InkAlertAction(Text(verbatim: AudioL10n.tr("Delete recording and timestamps")), role: .destructive) { [recording = deleting] in
                    if let recording { model.delete(recording, removeTimestamps: true) }
                },
            ]
        )
    }

    private func row(_ recording: InkRecording) -> some View {
        let current = model.playerRecording?.id == recording.id
        return HStack(spacing: 10) {
            InkTapArea {
                model.select(recording)
                onDone()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: recording.isImport ? "square.and.arrow.down" : "waveform")
                        .font(.footnote)
                        .foregroundStyle(current ? colors.accent : colors.onSurfaceMuted)
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: recording.title)
                            .font(.subheadline.weight(current ? .semibold : .regular))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(1)
                        Text(verbatim: detail(recording))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    Spacer(minLength: 0)
                    if current {
                        Image(systemName: "checkmark").font(.footnote.weight(.semibold)).foregroundStyle(colors.accent)
                    }
                }
                .contentShape(Rectangle())
            }
            InkMenuButton {
                InkMenuItemButton(AudioL10n.tr("Rename"), systemImage: "pencil") {
                    name = recording.title
                    renaming = recording
                }
                InkMenuItemButton(AudioL10n.tr("Export audio"), systemImage: "square.and.arrow.up") {
                    onDone()
                    model.export(recording)
                }
                if recording.isImport {
                    InkMenuItemButton(
                        AudioL10n.tr(player.isWritingAlong && current ? "Stop writing along" : "Write along"),
                        systemImage: "pencil.and.scribble"
                    ) {
                        if !current { model.select(recording) }
                        onDone()
                        model.toggleWriteAlong()
                    }
                }
                Divider()
                InkMenuItemButton(AudioL10n.tr("Delete"), systemImage: "trash", role: .destructive) { deleting = recording }
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(width: 32, height: 40)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(audio: "More"))
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 48)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(current ? colors.accentContainer : .clear))
        .accessibilityIdentifier("audio.recording")
    }

    private func detail(_ recording: InkRecording) -> String {
        var parts: [String] = []
        if let date = recording.startDate {
            parts.append(date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(AppSettings.shared.locale)))
        }
        parts.append(AudioTime.clock(recording.durationMs))
        return parts.joined(separator: " · ")
    }
}

/// The menu a long press on stamped ink opens (AUD-02 point 7, flow 5):
/// when it was written, Play from here, Copy time link, Show in transcript,
/// Select strokes and Make flashcard. The last three are left out where the
/// notebook has no transcripts, canvas or study cards.
struct StrokeAudioMenu: View {
    let menu: AudioStrokeMenu
    let onPlay: () -> Void
    let onCopyLink: () -> Void
    /// "Show in transcript", where transcripts are made.
    var onShowTranscript: (() -> Void)?
    /// "Select strokes": the ink becomes the lasso selection.
    var onSelect: (() -> Void)?
    /// "Make flashcard": a card from the ink.
    var onMakeCard: (() -> Void)?

    @Environment(\.inkColors) private var colors

    static let rowHeight: CGFloat = 42

    /// The menu's height with the rows it shows.
    static func height(transcript: Bool, select: Bool, card: Bool) -> CGFloat {
        let rows = 2 + [transcript, select, card].filter { $0 }.count
        return 12 + 30 + CGFloat(rows) * rowHeight
    }

    /// Under the ink, or above it when the tool tray would cover it.
    static func centerY(at y: CGFloat, height: CGFloat, in total: CGFloat, reserved: CGFloat = 120) -> CGFloat {
        let below = y + 22 + height / 2
        if below + height / 2 <= total - reserved { return below }
        let above = y - 22 - height / 2
        return max(height / 2 + 8, above)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: AudioL10n.format("Written at %@ · %@", AudioTime.clock(menu.hit.atMs), menu.recordingTitle))
                .font(.caption.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.top, 6)
                .padding(.bottom, 8)
            item(AudioL10n.tr("Play from here"), icon: "play", trailing: AudioTime.clock(menu.hit.playFromMs), id: "audio.menu.play", action: onPlay)
            item(AudioL10n.tr("Copy time link"), icon: "link", trailing: nil, id: "audio.menu.link", action: onCopyLink)
            if let onShowTranscript {
                item(SpeechL10n.tr("Show in transcript"), icon: "text.quote", trailing: nil, id: "audio.menu.transcript", action: onShowTranscript)
            }
            if let onSelect {
                item(AudioL10n.tr("Select strokes"), icon: "lasso", trailing: nil, id: "audio.menu.select", action: onSelect)
            }
            if let onMakeCard {
                item(SL.tr("Make flashcard"), icon: "rectangle.on.rectangle", trailing: nil, id: "audio.menu.card", action: onMakeCard)
            }
        }
        .padding(6)
        .frame(width: 280)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(colors.outline))
        .shadow(color: .black.opacity(0.16), radius: 22, y: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("audio.menu")
    }

    private func item(_ title: String, icon: String, trailing: String?, id: String, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(width: 20)
                Text(verbatim: title)
                    .font(.body)
                    .foregroundStyle(colors.onSurface)
                Spacer(minLength: 0)
                if let trailing {
                    Text(verbatim: trailing).font(.caption).monospacedDigit().foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: Self.rowHeight)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier(id)
    }
}
