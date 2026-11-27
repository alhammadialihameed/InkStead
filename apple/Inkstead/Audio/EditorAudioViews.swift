// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// The player under the title bar, the pill when it is hidden, and the
/// long-press menu on stamped ink, over the notebook's page.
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
                    if model.audio.panelOpen {
                        AudioPlayerBar(model: model, player: player, compact: isCompact)
                            .transition(.inkSlide(.top))
                    } else if let spoken = model.findSpoken, !spoken.hits.isEmpty {
                        // Find in notebook with Ink and audio: where the words were said (flow 5).
                        SpokenMatchesStrip(model: model, recording: spoken.recording, hits: spoken.hits)
                            .transition(.inkSlide(.top))
                    } else if model.playerRecording != nil, !model.isRecordingHere {
                        AudioMiniPill(player: player) { model.openAudioPanel() }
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
        .inkAnimation(Tokens.Motion.bar, value: model.audio.panelOpen)
        .inkAnimation(Tokens.Motion.popover, value: model.audio.menu)
        .inkAnimation(Tokens.Motion.popover, value: model.selectionMoment)
    }
}

/// Alerts and sheets of recording and playback in the editor.
struct EditorAudioModifiers: ViewModifier {
    @Bindable var model: NotebookEditorModel

    @Environment(\.openURL) private var openURL

    private var recorder: RecordingController { .shared }
    private var player: AudioPlayer { .shared }

    /// The two actions of the editor's audio alerts (the Dialog element): Cancel, Stop or Not now first, then the action.
    private func alertActions(_ first: String, _ firstAction: @escaping () -> Void,
                              _ second: String, role: InkAlertAction.Role, _ secondAction: @escaping () -> Void) -> [InkAlertAction] {
        [InkAlertAction(Text(verbatim: second), role: role, action: secondAction),
         InkAlertAction(Text(verbatim: first), action: firstAction)]
    }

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
            .inkAlert(
                Text(audio: "Keep recording?"),
                isPresented: Binding(get: { recorder.asksToContinue && recorder.isRecording(in: model.notebookID) }, set: { recorder.asksToContinue = $0 }),
                message: Text(verbatim: AudioL10n.format("This recording has been running for %lld hours.", AudioSettings.shared.askAfterHours)),
                actions: alertActions(AudioL10n.tr("Keep recording"), { recorder.asksToContinue = false },
                                      AudioL10n.tr("Stop"), role: .destructive, { Task { await model.stopRecording() } })
            )
            // Resume after a call: Ask (AUD-04).
            .inkAlert(
                Text(audio: "Resume recording?"),
                isPresented: Binding(get: { recorder.asksToResume && recorder.isRecording(in: model.notebookID) }, set: { recorder.asksToResume = $0 }),
                message: Text(audio: "A call paused the recording. Everything up to now is saved."),
                actions: alertActions(AudioL10n.tr("Resume"), { recorder.resume() },
                                      AudioL10n.tr("Not now"), role: .cancel, { recorder.asksToResume = false })
            )
            .sheet(isPresented: Binding(get: { model.audio.exportURL != nil }, set: { if !$0 { model.audio.exportURL = nil } })) {
                if let url = model.audio.exportURL {
                    ShareSheet(items: [url])
                        .presentationDetents([.medium, .large])
                }
            }
            .onChange(of: recorder.notice) { _, notice in
                guard let notice else { return }
                recorder.notice = nil
                model.toast = EditorToast(message: notice)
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

/// The player at the bottom of the library while a recording plays on after
/// its notebook closed (AUD-05 point 6).
struct LibraryMiniPlayer: View {
    let store: LibraryStore

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var player: AudioPlayer { .shared }

    var body: some View {
        if let recording = player.recording, !player.notebookPath.isEmpty {
            HStack(spacing: Tokens.Spacing.s2) {
                InkTapArea {
                    store.open(path: player.notebookPath)
                } label: {
                    HStack(spacing: Tokens.Spacing.s2) {
                        Image(systemName: "waveform")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(colors.accent)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(colors.accentContainer))
                        VStack(alignment: .leading, spacing: 0) {
                            Text(verbatim: recording.title)
                                .font(.footnote.weight(.semibold))
                                .lineLimit(1)
                            Text(verbatim: "\(player.notebookTitle) · \(AudioTime.clock(player.positionMs)) / \(AudioTime.clock(player.durationMs))")
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(colors.onSurfaceMuted)
                                .lineLimit(1)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(audio: "Open the notebook"))
                Spacer(minLength: Tokens.Spacing.s2)
                InkTapArea(action: player.toggle) {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .foregroundStyle(colors.onAccent)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(colors.accent))
                }
                .accessibilityLabel(Text(audio: player.isPlaying ? "Pause" : "Play"))
                InkTapArea { player.stop(save: true) } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(audio: "Close player"))
            }
            .foregroundStyle(colors.onSurface)
            .padding(.leading, 8)
            .padding(.trailing, 6)
            .frame(height: 52)
            .frame(maxWidth: 420)
            .background(Capsule().fill(colors.surfaceRaised))
            .overlay(Capsule().strokeBorder(colors.outline))
            .shadow(color: .black.opacity(0.10), radius: 12, y: 8)
            .padding(.horizontal, Tokens.Spacing.s4)
            .padding(.bottom, sizeClass == .compact ? 64 : Tokens.Spacing.s6)
            .transition(.inkSlide(.bottom))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("audio.libraryPlayer")
        }
    }
}
