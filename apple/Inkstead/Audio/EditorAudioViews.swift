// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// The long-press menu on stamped ink, the spoken matches of Find and what
/// was said while lassoed ink was written, over the notebook's page.
struct EditorAudioOverlay: View {
    @Bindable var model: NotebookEditorModel
    let isCompact: Bool
    @Environment(\.layoutDirection) private var audioDirection

    private var player: AudioPlayer { .shared }
    private var recorder: RecordingController { .shared }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                if let menu = model.audio.menu {
                    Color.black.opacity(0.001) // ink-content: an invisible layer that only catches the tap that closes the menu
                        .ignoresSafeArea()
                        .onTapGesture { model.audio.menu = nil }
                    let height = StrokeAudioMenu.height(
                        transcript: model.speechLibrary != nil, select: model.hasCanvas, card: model.canMakeCardFromMenu
                    )
                    StrokeAudioMenu(
                        menu: menu, onPlay: model.playFromMenu, onCopyLink: model.copyTimeLink,
                        onShowTranscript: model.speechLibrary == nil ? nil : model.showMenuInTranscript,
                        onSelect: model.hasCanvas ? model.selectStrokesFromMenu : nil,
                        onMakeCard: model.canMakeCardFromMenu ? model.makeCardFromMenu : nil
                    )
                    .position(
                        // The tapped ink's point is the screen's; `position` mirrors in Arabic, so it is mirrored
                        // back and the menu opens at the ink.
                        x: { let x = min(max(menu.point.x, 150), max(150, geo.size.width - 150))
                             return audioDirection == .rightToLeft ? geo.size.width - x : x }(),
                        y: StrokeAudioMenu.centerY(at: menu.point.y, height: height, in: geo.size.height)
                    )
                    .transition(.inkPop(anchor: .top))
                }
                VStack(spacing: Tokens.Spacing.s2) {
                    // The player sits at the bottom of the page (flow 5 `player`, R3); see EditorAudioBottom.
                    if let spoken = model.findSpoken, !spoken.hits.isEmpty {
                        // Find in notebook with Ink and audio: where the words were said (flow 5).
                        SpokenMatchesStrip(model: model, recording: spoken.recording, hits: spoken.hits)
                            .transition(.inkSlide(.top))
                    }
                    // Lassoed ink written while recording: when, and what was said then (flow 5).
                    if let moment = model.selectionMoment {
                        SelectionAudioBar(model: model, moment: moment)
                            .transition(.inkPop(anchor: .top))
                    }
                }
                .padding(.top, 10)
                .padding(.horizontal, Tokens.Spacing.s4)
                // The open Duo: in the trailing half, off the hinge.
                .inFoldHalf()
                .frame(maxWidth: .infinity)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .inkAnimation(Tokens.Motion.popover, value: model.audio.menu)
        .inkAnimation(Tokens.Motion.popover, value: model.selectionMoment)
    }
}


/// The toast for a notice of the recording (flow 5 `rec-storage`): storage running out offers "Free up space",
/// which opens Inkstead's Trash (A5-2).
enum RecordingNotice {
    static func toast(_ message: String, offersTrash: Bool, freeUpSpace: @escaping () -> Void) -> EditorToast {
        guard offersTrash else { return EditorToast(message: message) }
        return EditorToast(message: message, actionTitle: AudioL10n.tr("Free up space"), perform: freeUpSpace)
    }
}

/// At the bottom of the page, above the tool tray: the recording bar on a
/// phone (flow 5 `rec-phone`, R1) and the player (flow 5 `player`, R3).
struct EditorAudioBottom: View {
    @Bindable var model: NotebookEditorModel
    let isCompact: Bool

    private var recorder: RecordingController { .shared }

    var body: some View {
        VStack(spacing: Tokens.Spacing.s2) {
            if isCompact, recorder.isRecording(in: model.notebookID) {
                PhoneRecordingBar(
                    recorder: recorder,
                    onMark: model.recordingMarked,
                    onStop: { Task { await model.stopRecording() } },
                    onOpen: { model.audio.showsRecordingCard = true }
                )
                .transition(.inkSlide(.bottom, Tokens.Motion.bar))
            }
            if model.audio.panelOpen {
                AudioPlayerBar(model: model, player: .shared, compact: isCompact)
                    .transition(.inkSlide(.bottom, Tokens.Motion.bar))
            }
        }
        .padding(.horizontal, isCompact ? Tokens.Spacing.s3 : Tokens.Spacing.s4)
        .inkAnimation(Tokens.Motion.bar, value: model.audio.panelOpen)
    }
}

/// The capsule in the title bar that brings the hidden player back: the
/// play symbol and where it is (flow 5 `rec-saved`, R3: one capsule for
/// recording and playback).
struct ShowPlayerCapsule: View {
    let player: AudioPlayer
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        InkTapArea(action: action) {
            HStack(spacing: Tokens.Spacing.s1) {
                Image(systemName: player.isPlaying ? "waveform" : "play.fill")
                    .font(.caption.weight(.bold))
                    .accessibilityHidden(true)
                Text(verbatim: AudioTime.clock(player.positionMs))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
            .foregroundStyle(colors.onAccentContainer)
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(minHeight: 32)
            .background(Capsule().fill(colors.accentContainer))
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .layoutPriority(1)
        .accessibilityLabel(Text(audio: "Show player"))
        .accessibilityValue(Text(verbatim: AudioTime.clock(player.positionMs)))
        .accessibilityIdentifier("audio.showPlayer")
        // Its name large on a long press: the capsule stops growing at xxxLarge (Large Content Viewer).
        .largeToolbarLabel(Text(audio: "Show player"))
    }
}

/// Alerts and sheets of recording and playback in the editor.
struct EditorAudioModifiers: ViewModifier {
    @Bindable var model: NotebookEditorModel
    /// "Free up space" after storage stopped a recording: Inkstead's own Trash (A5-2); iOS has no public link to
    /// its storage settings, so none is tried.
    var onFreeUpSpace: () -> Void = {}

    @Environment(\.openURL) private var openURL
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var markName = ""

    private var recorder: RecordingController { .shared }
    private var player: AudioPlayer { .shared }

    /// The two actions of the editor's audio alerts (the Dialog element): Cancel, Stop or Not now first, then the action.
    private func alertActions(_ first: String, _ firstAction: @escaping () -> Void,
                              _ second: String, role: InkAlertAction.Role, _ secondAction: @escaping () -> Void) -> [InkAlertAction] {
        [InkAlertAction(Text(verbatim: second), role: role, action: secondAction),
         InkAlertAction(Text(verbatim: first), action: firstAction)]
    }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    func body(content: Content) -> some View {
        content
            .inkAlert(
                Text(audio: "Microphone access is off"),
                isPresented: $model.audio.showsPermissionAlert,
                message: Text(audio: "Inkstead needs the microphone to record while you write. You can turn it on in Settings."),
                actions: alertActions(AudioL10n.tr("Open Settings"), {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }, L10n.tr("Cancel"), role: .cancel, {})
            )
            // Before the first recording on this device (flow 5 `rec-first-notice`, AUD-01).
            .inkAlert(
                Text(audio: "Let others know you are recording"),
                isPresented: $model.audio.showsRecordingNotice,
                message: Text(audio: isPad
                    ? "In many places it is the law to tell people before you record them. The audio stays on this iPad and syncs only to your own devices."
                    : "In many places it is the law to tell people before you record them. The audio stays on this iPhone and syncs only to your own devices."),
                actions: alertActions(AudioL10n.tr("Start recording"), {
                    AudioSettings.shared.noticeShown = true
                    Task { await model.startRecording() }
                }, L10n.tr("Cancel"), role: .cancel, {})
            )
            // Name this moment (flow 5 `rec-name-mark`): from the toast's Rename, a long press on Mark moment, or VoiceOver.
            .inkAlert(
                Text(audio: "Name this moment"),
                isPresented: Binding(get: { model.audio.namingMark != nil }, set: { if !$0 { model.audio.namingMark = nil } }),
                message: model.audio.namingMark.map {
                    Text(verbatim: AudioL10n.format("Marked moment %1$lld at %2$@", $0.number, AudioTime.clock($0.mark.atMs)))
                },
                actions: [
                    InkAlertAction(Text(verbatim: L10n.tr("Cancel")), role: .cancel),
                    // The alert clears `namingMark` as it closes, before the action runs: the mark is taken here.
                    InkAlertAction(
                        Text(verbatim: AudioL10n.tr("Rename")),
                        isEnabled: !markName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ) { [naming = model.audio.namingMark] in
                        if let naming { recorder.rename(naming.mark, to: markName.trimmingCharacters(in: .whitespacesAndNewlines)) }
                    },
                ],
                field: AnyView(InkTextField(Text(audio: "Name"), text: $markName, prompt: Text(audio: "Moment name"))
                    .accessibilityIdentifier("audio.markName"))
            )
            .onChange(of: model.audio.namingMark) { _, naming in
                if let naming { markName = naming.mark.label }
            }
            .inkAlert(
                Text(audio: "Keep recording?"),
                isPresented: Binding(get: { recorder.asksToContinue && recorder.isRecording(in: model.notebookID) }, set: { recorder.asksToContinue = $0 }),
                message: Text(verbatim: AudioL10n.format("This recording has been running for %lld hours. It stops by itself at 8 hours.", AudioSettings.shared.askAfterHours)),
                actions: alertActions(AudioL10n.tr("Keep recording"), { recorder.asksToContinue = false },
                                      AudioL10n.tr("Stop recording"), role: .destructive, { Task { await model.stopRecording() } })
            )
            // Resume after a call: Ask (AUD-04).
            .inkAlert(
                Text(audio: "Resume recording?"),
                isPresented: Binding(get: { recorder.asksToResume && recorder.isRecording(in: model.notebookID) }, set: { recorder.asksToResume = $0 }),
                message: Text(audio: "A call paused the recording. Everything up to now is saved."),
                actions: alertActions(AudioL10n.tr("Resume"), { recorder.resume() },
                                      AudioL10n.tr("Not now"), role: .cancel, { recorder.asksToResume = false })
            )
            .sheet(isPresented: AppLockController.shared.protectedPresentation(
                Binding(get: { model.audio.exportURLs != nil }, set: { if !$0 { model.audio.exportURLs = nil } }),
                blocked: false
            )) {
                if let urls = model.audio.exportURLs {
                    ShareSheet(items: urls)
                        .presentationDetents([.medium, .large])
                }
            }
            // On a phone the recordings are a sheet with Close (flow 5 `recordings-phone`); on an iPad a popover from
            // Audio in the title bar.
            // In read mode the iPad's title bar has no Audio button, so the sheet stands in there too.
            .sheet(isPresented: Binding(get: { model.audio.showsRecordings && (sizeClass == .compact || model.readMode) },
                                        set: { if !$0 { model.audio.showsRecordings = false } })) {
                NavigationStack {
                    RecordingsList(model: model, player: player, inSheet: true) { model.audio.showsRecordings = false }
                        .navigationTitle(Text(audio: "Recordings in this notebook"))
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                InkBarButton(SpeechL10n.tr("Close")) { model.audio.showsRecordings = false }
                                    .accessibilityIdentifier("audio.recordings.close")
                            }
                        }
                }
                .presentationDetents([.medium, .large])
                .inkThemed()
            }
            .onChange(of: recorder.notice) { _, notice in
                guard let notice else { return }
                let offersTrash = recorder.noticeOffersTrash
                recorder.notice = nil
                recorder.noticeOffersTrash = false
                model.toast = RecordingNotice.toast(notice, offersTrash: offersTrash, freeUpSpace: onFreeUpSpace)
            }
            .onChange(of: recorder.isRecording) { _, recording in
                // A recording that stopped on its own (8 hours, storage) shows up in the list.
                if !recording { model.reloadRecordings() }
            }
            .onChange(of: player.pendingLink) { _, link in
                if link != nil { model.playPendingLink() }
            }
            // M5: the transcript as an inspector column, a sheet on phones (AUD-11).
            .inspector(isPresented: $model.audio.showsTranscript) {
                TranscriptPanel(model: model)
                    .inspectorColumnWidth(min: 320, ideal: 420, max: 480)
                    .presentationDetents([.medium, .large])
                    .inkThemed()
            }
    }
}

/// The player over the library while a recording plays on after its
/// notebook closed (AUD-05 point 6, flow 5 `mini-player`): Play or Pause,
/// the notebook and the recording, how far it is, Open the notebook and
/// Close player.
struct LibraryMiniPlayer: View {
    let store: LibraryStore

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    private var player: AudioPlayer { .shared }

    private var progress: Double {
        guard player.durationMs > 0 else { return 0 }
        return min(1, Double(player.positionMs) / Double(player.durationMs))
    }

    var body: some View {
        if let recording = player.recording, !player.notebookPath.isEmpty {
            HStack(spacing: Tokens.Spacing.s2) {
                InkPlayButton(
                    isPlaying: player.isPlaying, playLabel: Text(audio: "Play"), pauseLabel: Text(audio: "Pause"),
                    action: player.toggle
                )
                .accessibilityIdentifier("audio.libraryPlayer.play")
                InkTapArea {
                    store.open(path: player.notebookPath)
                } label: {
                    // At the accessibility sizes the notebook's name and the bar only: with the recording's title
                    // and the time wrapped in full the player stood 270 pt tall over the screen (M12g iPhone, AX5:
                    // Study's Make cards under it). The screen reader still hears all of it.
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: typeSize.isAccessibilitySize ? player.notebookTitle : "\(player.notebookTitle) · \(recording.title)")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(wrappingAtLargeSizes: 1)
                        ProgressView(value: progress)
                            .tint(colors.accent)
                            .environment(\.layoutDirection, .leftToRight)
                            .accessibilityHidden(true)
                        if !typeSize.isAccessibilitySize {
                            Text(verbatim: AudioL10n.format("%1$@ of %2$@", AudioTime.clock(player.positionMs), AudioTime.clock(player.durationMs)))
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(colors.onSurfaceMuted)
                                .lineLimit(wrappingAtLargeSizes: 1)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(audio: "Open the notebook"))
                .accessibilityValue(Text(verbatim: "\(player.notebookTitle) · \(recording.title), "
                    + AudioL10n.format("%1$@ of %2$@", AudioTime.clock(player.positionMs), AudioTime.clock(player.durationMs))))
                InkIconButton(Text(audio: "Close player"), systemImage: "xmark") { player.stop(save: true) }
                    .accessibilityIdentifier("audio.libraryPlayer.close")
            }
            .padding(.leading, Tokens.Spacing.s2)
            .padding(.trailing, Tokens.Spacing.s1)
            .padding(.vertical, Tokens.Spacing.s1)
            .frame(maxWidth: 480)
            .modifier(AudioGlassSurface(shape: Capsule()))
            .shadow(color: .black.opacity(0.10), radius: 12, y: 8)
            .padding(.horizontal, Tokens.Spacing.s4)
            .padding(.bottom, sizeClass == .compact ? 64 : Tokens.Spacing.s6)
            .transition(.inkSlide(.bottom))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("audio.libraryPlayer")
        }
    }
}
