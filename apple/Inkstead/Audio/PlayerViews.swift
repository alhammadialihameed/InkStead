// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UniformTypeIdentifiers

// Playback in the notebook (AUD-02, AUD-03, AUD-05, AUD-06; flow 5): a
// capsule at the bottom of the page with back and forward, play, the title
// and time, the timeline with marks, speed, playback options and hide.
// Hidden, it leaves a capsule in the title bar (R3). The title opens the
// notebook's recordings.

/// The player's surface (the Audio player element on iOS 26): Liquid Glass, or with Reduce Transparency and before
/// iOS 26 the solid raised surface with its edge.
struct AudioGlassSurface<S: InsettableShape>: ViewModifier {
    let shape: S

    @Environment(\.inkColors) private var colors
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var overPaper = false

    private var solid: Bool {
        reduceTransparency || DisplaySettings.shared.eink || (overPaper && LumenFlags.shared.notebook)
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            if solid {
                filled(content)
            } else {
                content.glassEffect(.regular, in: shape)
            }
        } else {
            filled(content)
        }
    }

    private func filled(_ content: Content) -> some View {
        content
            .background(shape.fill(colors.surfaceRaised))
            .overlay(shape.strokeBorder(colors.outlineStrong))
    }
}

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
            // On a phone the timeline gets a row of its own, the buttons a row under it (flow 5 `player-phone`):
            // speed, back, play, forward, options, hide. Also at the accessibility text sizes.
            if compact || typeSize.isAccessibilitySize {
                VStack(spacing: Tokens.Spacing.s1) {
                    HStack(spacing: 6) {
                        titleColumn
                        Spacer(minLength: 0)
                    }
                    timeline.padding(.horizontal, Tokens.Spacing.s2)
                    HStack(spacing: 4) {
                        speedButton
                        Spacer(minLength: 0)
                        controls
                        Spacer(minLength: 0)
                        optionsButton
                        hideButton
                    }
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 6)
                .modifier(AudioGlassSurface(shape: RoundedRectangle(cornerRadius: 22, style: .continuous), overPaper: true))
            } else {
                HStack(spacing: 4) {
                    controls
                    titleColumn
                    timeline
                    speedButton
                    optionsButton
                    hideButton
                }
                .padding(.leading, 6)
                .padding(.trailing, 6)
                .frame(minHeight: 56)
                .modifier(AudioGlassSurface(shape: Capsule(), overPaper: true))
            }
        }
        .shadow(color: .black.opacity(0.10), radius: 12, y: 8)
        .frame(maxWidth: 780)
        // A bar of round controls: the icons stop growing at the largest
        // standard size, the title and time grow up to the second step.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(audio: "Audio player"))
        .accessibilityIdentifier("audio.player")
        .popover(isPresented: $showsOptions) {
            PlaybackOptions(model: model, inSheet: compact) { showsOptions = false }
                .presentationCompactAdaptation(.sheet)
                .presentationDetents([.medium, .large])
                .inkThemed()
        }
    }

    private var recording: InkRecording? { model.playerRecording }

    private var controls: some View {
        HStack(spacing: 2) {
            round(icon: "gobackward.\(AudioSettings.shared.skipSeconds)", label: AudioL10n.format("Back %lld seconds", AudioSettings.shared.skipSeconds), id: "audio.back") {
                player.skip(by: -AudioSettings.shared.skipSeconds)
            }
            InkPlayButton(isPlaying: player.isPlaying, playLabel: Text(audio: "Play"), pauseLabel: Text(audio: "Pause")) {
                if let recording { player.isPlaying ? player.pause() : model.play(recording, from: nil) }
            }
            .accessibilityIdentifier("audio.play")
            // The bar's controls stop growing at AX2: a long press shows their names large (Large Content Viewer).
            .largeToolbarLabel(Text(audio: player.isPlaying ? "Pause" : "Play"))
            round(icon: "goforward.\(AudioSettings.shared.skipSeconds)", label: AudioL10n.format("Forward %lld seconds", AudioSettings.shared.skipSeconds), id: "audio.forward") {
                player.skip(by: AudioSettings.shared.skipSeconds)
            }
        }
        // Media controls stay left to right, as iOS does (flow 5, Arabic).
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
                        .frame(maxWidth: typeSize.isAccessibilitySize ? 300 : (compact ? 220 : 140), alignment: .leading)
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
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(audio: "Recordings"))
        .largeToolbarLabel(Text(audio: "Recordings"))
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

    /// The speed opens the playback options, which start with the speed (flow 5 `player-options`); a long press
    /// keeps the quick list of every speed.
    private var speedButton: some View {
        InkTapArea { showsOptions = true } label: {
            Text(verbatim: AudioSettings.speedLabel(player.rate))
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(colors.onSurface)
                .padding(.horizontal, Tokens.Spacing.s2)
                .frame(minWidth: 48, minHeight: 32)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(colors.surfaceSunken))
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .contextMenu {
            ForEach(AudioSettings.speeds, id: \.self) { speed in
                InkMenuItemButton(AudioSettings.speedLabel(speed)) { player.setRate(speed) }
            }
        }
        .accessibilityLabel(Text(audio: "Playback speed"))
        .largeToolbarLabel(Text(audio: "Playback speed"))
        .accessibilityValue(Text(verbatim: AudioSettings.spokenSpeed(player.rate)))
        .accessibilityIdentifier("audio.speed")
    }

    private var optionsButton: some View {
        InkTapArea { showsOptions.toggle() } label: {
            Image(systemName: "ellipsis.circle")
                .foregroundStyle(showsOptions ? colors.onAccentContainer : colors.onSurface)
                .frame(width: 36, height: 36)
                .inkSelected(showsOptions, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(audio: "Playback options"))
        .largeToolbarLabel(Text(audio: "Playback options"))
        .accessibilityIdentifier("audio.options")
    }

    private var hideButton: some View {
        InkTapArea { model.closeAudioPanel() } label: {
            Image(systemName: "chevron.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(audio: "Hide player"))
        .largeToolbarLabel(Text(audio: "Hide player"))
        .accessibilityIdentifier("audio.hide")
    }

    private func round(icon: String, label: String, id: String, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Circle())
        }
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityIdentifier(id)
        .largeToolbarLabel(Text(verbatim: label))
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

/// Playback options (flow 5 `player-options`): the speed, Skip silence, how
/// ink shows while playing, Follow page, the lead-in for a tapped stroke and
/// whether playback goes on after leaving the notebook. A popover from the
/// player; on a phone a sheet with Close (`player-options-phone`).
struct PlaybackOptions: View {
    @Bindable var model: NotebookEditorModel
    var inSheet = false
    var onClose: () -> Void = {}
    @Bindable private var settings = AudioSettings.shared

    @Environment(\.inkColors) private var colors

    /// The speeds the options offer as segments; Default speed in Settings has them all.
    static let speedChoices: [Float] = [0.75, 1, 1.25, 1.5, 2]
    /// Follow first, the spec's default (AUD-03, R4), then the design's three.
    static let modeChoices: [InkReplayMode] = [.follow, .buildUp, .dimFuture, .off]

    var body: some View {
        if inSheet {
            NavigationStack {
                ScrollView { options }
                    .navigationTitle(Text(audio: "Playback options"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            InkBarButton(SpeechL10n.tr("Close"), action: onClose)
                                .accessibilityIdentifier("audio.options.close")
                        }
                    }
            }
        } else if LumenFlags.shared.notebook {
            // A translucent popover can put muted labels over white paper in dark mode.
            ViewThatFits(in: .vertical) {
                options.fixedSize(horizontal: false, vertical: true)
                ScrollView { options }
            }
            .frame(width: 460)
            .presentationBackground(colors.surfaceRaised)
        } else {
            options.frame(width: 380)
        }
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            label("Playback speed")
            InkSegmentedControl(
                Text(audio: "Playback speed"),
                selection: Binding(get: { AudioPlayer.shared.rate }, set: { AudioPlayer.shared.setRate($0) }),
                segments: Self.speedChoices.map {
                    InkSegment($0, Text(verbatim: AudioSettings.speedLabel($0)), spokenTitle: Text(verbatim: AudioSettings.spokenSpeed($0)))
                }
            )
            .accessibilityIdentifier("audio.speeds")
            // Flow 5: jumps over the quiet stretches the recording's level shows.
            InkToggle(isOn: Binding(get: { settings.skipSilence }, set: { on in
                settings.skipSilence = on
                AudioPlayer.shared.prepareSkipSilence()
            })) {
                Text(audio: "Skip silence").font(.subheadline)
            }
            .tint(colors.accent)
            .accessibilityIdentifier("audio.skipSilence")
            label("Show ink while playing")
            InkSegmentedControl(
                Text(audio: "Show ink while playing"),
                selection: Binding(get: { model.audio.replay.mode }, set: { model.setReplayMode($0) }),
                segments: Self.modeChoices.map { InkSegment($0, Text(verbatim: $0.title)) }
            )
            .accessibilityIdentifier("audio.mode")
            Text(verbatim: model.audio.replay.mode.hint)
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
            InkToggle(isOn: Binding(get: { model.audio.replay.followPage }, set: { model.setFollowPage($0) })) {
                Text(audio: "Follow page").font(.subheadline)
            }
            .tint(colors.accent)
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
            // R11: on by default; the library's mini player keeps it going.
            InkToggle(isOn: $settings.keepPlaying) {
                Text(audio: "Keep playing after leaving the notebook").font(.subheadline)
            }
            .tint(colors.accent)
            .accessibilityIdentifier("audio.keepPlaying")
        }
        .padding(Tokens.Spacing.s4)
    }

    private func label(_ key: String) -> some View {
        Text(audio: key)
            .font(.caption.weight(.semibold))
            .foregroundStyle(colors.onSurfaceMuted)
            .accessibilityAddTraits(.isHeader)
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

/// An empty or waiting state in flow 5's panels (`recordings-empty`, `transcript-empty`, `transcript-no-model`,
/// `transcript-nospeech`): the app's empty-state look (UI-16) with up to two InkDesign buttons, whose words come from
/// the Audio and Speech tables.
struct AudioPanelState<Actions: View>: View {
    let systemImage: String
    let title: Text
    let message: Text
    @ViewBuilder let actions: Actions

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(spacing: Tokens.Spacing.s3) {
            if !DisplaySettings.shared.eink {
                Image(systemName: systemImage)
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHidden(true)
            }
            title
                .font(.headline)
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            message
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Tokens.Spacing.s2) { actions }
                VStack(spacing: Tokens.Spacing.s2) { actions }
            }
            .padding(.top, Tokens.Spacing.s1)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 420)
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.vertical, Tokens.Spacing.s6)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("audio.state")
    }
}

/// A recording's line in the list (flow 5 `recordings`): "Today, 09:12 · 41:12",
/// "Imported, 3 Nov · 52:05", "2 Nov · not on this iPad yet · 15:20".
enum RecordingRowMeta {
    static func text(
        date: Date?, durationMs: UInt64, imported: Bool, local: Bool, isPad: Bool,
        now: Date = Date(), calendar: Calendar = .current, locale: Locale = AppSettings.shared.locale
    ) -> String {
        var parts: [String] = []
        if let date {
            let day = date.formatted(Date.FormatStyle(locale: locale, calendar: calendar).day().month(.abbreviated))
            let time = date.formatted(Date.FormatStyle(locale: locale, calendar: calendar).hour().minute())
            let today = calendar.isDate(date, inSameDayAs: now)
            if imported {
                parts.append(AudioL10n.format("Imported, %@", today ? AudioL10n.tr("Today") : day))
            } else if !local {
                parts.append(today ? AudioL10n.tr("Today") : day)
            } else {
                parts.append(AudioL10n.format("%1$@, %2$@", today ? AudioL10n.tr("Today") : day, time))
            }
        }
        if !local {
            parts.append(AudioL10n.tr(isPad ? "not on this iPad yet" : "not on this iPhone yet"))
        }
        parts.append(AudioTime.clock(durationMs))
        return parts.joined(separator: " · ")
    }
}

/// "Recordings in this notebook" (flow 5 `recordings`, `recordings-empty`,
/// `recordings-phone`): the count, the recordings with their date and
/// length, each with its menu, and Import audio and Record at the foot.
/// A popover from Audio on an iPad, a sheet with Close on a phone.
struct RecordingsList: View {
    @Bindable var model: NotebookEditorModel
    let player: AudioPlayer
    var inSheet = false
    let onDone: () -> Void

    @State private var renaming: InkRecording?
    @State private var deleting: InkRecording?
    @State private var name = ""
    @State private var importing = false

    @Environment(\.inkColors) private var colors

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !inSheet {
                Text(audio: "Recordings in this notebook")
                    .font(.headline)
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 10)
                    .padding(.top, 8)
            }
            if model.audio.recordings.isEmpty, !model.audio.isImporting {
                AudioPanelState(
                    systemImage: "waveform",
                    title: Text(audio: "No recordings yet"),
                    message: Text(audio: "Tap the microphone to record while you write, or import audio.")
                ) {
                    InkButton(AudioL10n.tr("Record"), variant: .primary, action: record)
                        .accessibilityIdentifier("audio.list.record")
                    InkButton(AudioL10n.tr("Import audio"), variant: .secondary) { importing = true }
                        .accessibilityIdentifier("audio.import")
                }
                .frame(minHeight: 260)
            } else {
                Text(verbatim: AudioL10n.format("%lld recordings", model.audio.recordings.count))
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.horizontal, 10)
                    .padding(.top, inSheet ? 8 : 2)
                    .padding(.bottom, 6)
                    .accessibilityIdentifier("audio.list.count")
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(model.audio.recordings) { recording in
                            row(recording)
                        }
                        if model.audio.isImporting {
                            HStack(spacing: Tokens.Spacing.s2) {
                                ProgressView()
                                Text(audio: "Importing…").font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10)
                            .frame(minHeight: Tokens.Size.hitTarget)
                        }
                    }
                }
                .frame(maxHeight: inSheet ? .infinity : 360)
                .fixedSize(horizontal: false, vertical: !inSheet)
                Divider().padding(.vertical, 6)
                // The foot: Import audio, Record (on a phone Record is the primary action).
                HStack(spacing: Tokens.Spacing.s2) {
                    Spacer(minLength: 0)
                    InkButton(AudioL10n.tr("Import audio"), variant: inSheet ? .secondary : .quiet) { importing = true }
                        .disabled(model.audio.isImporting)
                        .accessibilityIdentifier("audio.import")
                    InkButton(AudioL10n.tr("Record"), variant: inSheet ? .primary : .secondary, action: record)
                        .disabled(model.isRecordingHere)
                        .accessibilityIdentifier("audio.list.record")
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 4)
            }
        }
        .padding(6)
        .frame(width: inSheet ? nil : 360)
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
                InkAlertAction(
                    Text(verbatim: AudioL10n.tr("Rename")),
                    isEnabled: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ) { [recording = renaming] in
                    if let recording { model.rename(recording, to: name) }
                },
            ],
            field: AnyView(InkTextField(Text(audio: "Name"), text: $name, prompt: Text(audio: "Recording name"))
                .accessibilityIdentifier("audio.renameField"))
        )
        .inkAlert(
            Text(audio: "Delete this recording?"),
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            message: Text(verbatim: AudioL10n.format(
                "%@ goes to the trash for 30 days. Without timestamps, tapping the ink no longer plays anything.",
                deleting?.title ?? ""
            )),
            actions: [
                InkAlertAction(Text(verbatim: L10n.tr("Cancel")), role: .cancel),
                InkAlertAction(Text(verbatim: AudioL10n.tr("Delete recording and timestamps")), role: .destructive) { [recording = deleting] in
                    if let recording { model.delete(recording, removeTimestamps: true) }
                },
                InkAlertAction(Text(verbatim: AudioL10n.tr("Delete recording, keep timestamps")), role: .destructive) { [recording = deleting] in
                    if let recording { model.delete(recording, removeTimestamps: false) }
                },
            ]
        )
    }

    /// Record from the list: the popover or sheet closes first, then the recording (or its first notice) starts.
    private func record() {
        onDone()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            await model.startRecording()
        }
    }

    private func row(_ recording: InkRecording) -> some View {
        let current = model.playerRecording?.id == recording.id
        let local = model.isLocal(recording)
        return HStack(spacing: 4) {
            InkTapArea {
                model.playFromList(recording)
                onDone()
            } label: {
                HStack(spacing: LumenVoice.isOn ? 12 : 10) {
                    // Lumen: the symbol on a 40 tile with 12 corners (board `vrow .av`).
                    Image(systemName: recording.isImport ? "square.and.arrow.down" : "waveform")
                        .font(LumenVoice.isOn ? .body.weight(.medium) : .footnote)
                        .foregroundStyle(current ? colors.accent : (LumenVoice.isOn ? colors.onSurface : colors.onSurfaceMuted))
                        .frame(width: LumenVoice.isOn ? 40 : 22, height: LumenVoice.isOn ? 40 : nil)
                        .background {
                            if LumenVoice.isOn {
                                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(colors.surfaceSunken)
                            }
                        }
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: recording.title)
                            .font(LumenVoice.isOn ? .callout.weight(.semibold) : .subheadline.weight(current ? .semibold : .regular))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(wrappingAtLargeSizes: 1)
                        Text(verbatim: RecordingRowMeta.text(
                            date: recording.startDate, durationMs: recording.durationMs, imported: recording.isImport,
                            local: local, isPad: isPad
                        ))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(colors.onSurfaceMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
            }
            .accessibilityAddTraits(current ? .isSelected : [])
            InkMenuButton {
                InkMenuItemButton(AudioL10n.tr("Play"), systemImage: "play") {
                    model.playFromList(recording)
                    onDone()
                }
                InkMenuItemButton(AudioL10n.tr("Rename"), systemImage: "pencil") {
                    name = recording.title
                    renaming = recording
                }
                InkMenuItemButton(AudioL10n.tr("Export audio"), systemImage: "square.and.arrow.up") {
                    onDone()
                    model.export(recording)
                }
                if model.speechLibrary != nil {
                    InkMenuItemButton(AudioL10n.tr("Export with transcript"), systemImage: "doc.text") {
                        onDone()
                        model.export(recording, withTranscript: true)
                    }
                }
                InkMenuItemButton(AudioL10n.tr("Copy time link"), systemImage: "link") {
                    model.copyTimeLinkFromList(recording)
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
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(verbatim: AudioL10n.format("More for %@", recording.title)))
            .accessibilityIdentifier("audio.recording.more")
        }
        .padding(.leading, 10)
        .padding(.trailing, 2)
        .padding(.vertical, LumenVoice.isOn ? 4 : 0)
        // Lumen: the playing recording on tint-soft with 16 corners (board `vrow.on`).
        .inkSelected(current, in: RoundedRectangle(cornerRadius: LumenVoice.isOn ? 16 : 10, style: .continuous),
                     selectedFill: LumenVoice.isOn ? colors.tintSoft : nil)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("audio.recording")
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

    /// 44 pt, the HIG's smallest target.
    static let rowHeight: CGFloat = 44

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
                .lineLimit(wrappingAtLargeSizes: 1)
                .padding(.horizontal, 10)
                .padding(.top, 6)
                .padding(.bottom, 8)
            // The design's order (flow 5 `stroke-menu`): Play from here, Show in transcript, Copy time link, Select
            // strokes, Make flashcard.
            item(AudioL10n.tr("Play from here"), icon: "play", trailing: AudioTime.clock(menu.hit.playFromMs), id: "audio.menu.play", action: onPlay)
            if let onShowTranscript {
                item(SpeechL10n.tr("Show in transcript"), icon: "text.quote", trailing: nil, id: "audio.menu.transcript", action: onShowTranscript)
            }
            item(AudioL10n.tr("Copy time link"), icon: "link", trailing: nil, id: "audio.menu.link", action: onCopyLink)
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
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(colors.outlineStrong))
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
