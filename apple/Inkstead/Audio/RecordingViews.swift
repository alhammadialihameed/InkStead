// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Recording in the notebook (AUD-01, flow 5 `rec-ipad`): the Recording bar
// element. The capsule in the title bar (InkRecordingCapsule) opens the card
// (InkRecordingCard) with the time, the timeline so far with its numbered
// marks, Mark moment, Pause and Stop. On a phone the same controls sit in a
// bar above the tool bar (flow 5 `rec-phone`, R1). In right-to-left layouts
// SwiftUI mirrors the rows; the timeline stays left to right, as iOS media
// controls do.

/// The capsule in the title bar while recording.
struct RecordingCapsule: View {
    let recorder: RecordingController
    var isOpen = false
    let action: () -> Void

    var body: some View {
        InkRecordingCapsule(
            time: Text(verbatim: AudioTime.clock(recorder.elapsedMs)),
            isPaused: recorder.isPaused,
            isOpen: isOpen,
            pausedLabel: Text(audio: "Paused"),
            spoken: Text(audio: recorder.isPaused ? "Recording paused. Show controls" : "Recording. Show controls"),
            action: action
        )
        // It lives in the title bar, which keeps its height; a long press shows its name large (Large Content Viewer).
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .largeToolbarLabel(Text(audio: recorder.isPaused ? "Recording paused. Show controls" : "Recording. Show controls"))
        .layoutPriority(1)
        .accessibilityValue(Text(verbatim: AudioTime.clock(recorder.elapsedMs)))
        .accessibilityIdentifier("audio.capsule")
    }
}

/// A marked moment's name: its own, or "Marked moment 2" by its place in
/// the recording (flow 5, as the prototype numbers them).
enum MarkLabel {
    static func text(index: Int, label: String) -> String {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? AudioL10n.format("Marked moment %lld", index + 1) : trimmed
    }
}

/// The copy of the recording controls, shared by the card and the phone bar.
enum RecordingCopy {
    /// "Moment 3 marked at 12:48. Long press it later to rename it." (`rec-marked`).
    static func marked(number: Int, atMs: UInt64) -> String {
        AudioL10n.format("Moment %1$lld marked at %2$@. Long press it later to rename it.", number, AudioTime.clock(atMs))
    }

    /// Under the timeline: what recording does, or why it paused (`rec-interrupted`).
    static func body(_ recorder: RecordingController) -> String {
        if recorder.isPaused, recorder.interrupted {
            return AudioL10n.format("A call took the microphone. Everything up to %@ is saved.", AudioTime.clock(recorder.elapsedMs))
        }
        return AudioL10n.tr("Strokes you write now are linked to this moment. Recording goes on in the background and with the screen off, up to 8 hours.")
    }

    /// The line under "Recording": the microphone, or the paused state.
    static func state(_ recorder: RecordingController) -> String {
        if recorder.isPaused {
            return AudioL10n.tr(recorder.interrupted ? "Paused by another app · tap Resume to go on" : "Paused · tap Resume to go on")
        }
        return recorder.routeTitle
    }

    /// Where the marks sit on the timeline so far, 0 to 1.
    static func marks(_ recorder: RecordingController) -> [Double] {
        let total = max(1, Double(recorder.elapsedMs))
        return recorder.marks.map { min(1, Double($0.atMs) / total) }
    }
}

/// A dot that pulses while recording.
struct PulsingDot: View {
    let color: Color
    let size: CGFloat
    let pulses: Bool

    @State private var dim = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .opacity(pulses && dim ? 0.45 : 1)
            .scaleEffect(pulses && dim ? 0.82 : 1)
            .animation(pulses ? .easeInOut(duration: 0.7).repeatForever(autoreverses: true) : .default, value: dim)
            .onAppear { dim = pulses }
            .onChange(of: pulses) { _, on in dim = on }
    }
}

/// Bars for the microphone level, newest last.
struct LevelBars: View {
    let levels: [Float]
    let color: Color
    let width: CGFloat
    let maxHeight: CGFloat
    let minHeight: CGFloat
    @Environment(\.self) private var environment

    static func animation(for mode: LumenMotionMode) -> Animation? {
        mode == .full ? .linear(duration: 0.08) : nil
    }

    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                RoundedRectangle(cornerRadius: width)
                    .fill(color)
                    .frame(width: width, height: minHeight + (maxHeight - minHeight) * CGFloat(level))
            }
        }
        .animation(Self.animation(for: LumenMotionMode(environment)), value: levels)
        .accessibilityHidden(true)
    }
}

/// The card that grows from the capsule (`rec-ipad`, `rec-paused`,
/// `rec-interrupted`): "Recording" and the microphone, the time, the
/// timeline so far with its numbered marks, what recording does, and Mark
/// moment, Pause and Stop. Paused, Resume and Stop.
struct RecordingCard: View {
    let recorder: RecordingController
    /// A new mark, with its number; `name` when a long press asked to name it.
    let onMark: (_ mark: RecordingController.Mark, _ number: Int, _ name: Bool) -> Void
    /// Rename a mark that is there (an accessibility action; the toast's Rename).
    let onRename: (_ mark: RecordingController.Mark, _ number: Int) -> Void
    let onStop: () -> Void
    let onClose: () -> Void
    /// AUD-25: Ask about what was said so far; nil while AI or its "Ask during a recording" switch is off.
    var onAsk: (() -> Void)? = nil

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    /// At the accessibility text sizes the card grows and its buttons stack.
    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        // At the accessibility text sizes the card can be taller than the
        // popover may grow; then it scrolls.
        ViewThatFits(in: .vertical) {
            card
            ScrollView { card }
        }
        .frame(width: large ? 520 : 400)
        .accessibilityIdentifier("audio.card")
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack(spacing: Tokens.Spacing.s2) {
                PulsingDot(color: colors.danger, size: 10, pulses: !recorder.isPaused)
                VStack(alignment: .leading, spacing: 0) {
                    Text(audio: "Recording")
                        // Lumen: the card's head, bold 17 (board voice `rec`).
                        .font(LumenVoice.isOn ? .headline.weight(.bold) : .subheadline.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .accessibilityAddTraits(.isHeader)
                    Text(verbatim: RecordingCopy.state(recorder))
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("audio.state")
                }
                Spacer(minLength: 0)
                InkIconButton(Text(audio: "Hide"), systemImage: "chevron.up", action: onClose)
            }
            // Lumen: the live level in the tint over the time and the timeline (board `livewave`).
            if LumenVoice.isOn {
                LumenLiveWave(levels: recorder.levels, paused: recorder.isPaused)
            }
            InkRecordingCard(
                time: Text(verbatim: AudioTime.clock(recorder.elapsedMs)),
                timelineLabel: Text(verbatim: "\(AudioTime.clock(0)) · \(AudioL10n.tr("Timeline so far")) · \(AudioTime.clock(recorder.elapsedMs))"),
                recorded: 1,
                marks: RecordingCopy.marks(recorder),
                live: Text(verbatim: RecordingCopy.body(recorder)),
                timeIdentifier: "audio.elapsed"
            ) {
                buttons
            }
            .accessibilityElement(children: .contain)
            // The marks by their numbers: VoiceOver renames them here, as a long press does on the flags.
            .accessibilityActions {
                ForEach(Array(recorder.marks.enumerated()), id: \.element.id) { index, mark in
                    Button(AudioL10n.format("Rename %@", MarkLabel.text(index: index, label: mark.label))) { // ink-native: an accessibility action, which SwiftUI takes only as a Button
                        onRename(mark, index + 1)
                    }
                }
            }
        }
        .padding(Tokens.Spacing.s3)
        .modifier(RecordingCardSurface())
    }

    /// In a row while their words fit on one line, else one under the other: with Ask the four buttons wrapped letter by
    /// letter in Arabic (M12g iPad: إيقاف مؤقت, علامة, اسأل, إيقاف in narrow capsules).
    @ViewBuilder
    private var buttons: some View {
        if large {
            VStack(spacing: Tokens.Spacing.s2) { controls }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Tokens.Spacing.s2) { controls }
                VStack(spacing: Tokens.Spacing.s2) { controls }
            }
        }
    }

    @ViewBuilder
    private var controls: some View {
        Group {
            // f5-m12 "Recording: Ask": Ask before Mark moment.
            if let onAsk {
                InkRecordingButton(systemImage: "bubble.left.and.text.bubble.right", label: Text(ai: "Ask"), action: onAsk)
                    .accessibilityIdentifier("audio.ask")
            }
            if recorder.isPaused {
                InkRecordingButton(systemImage: "record.circle", label: Text(audio: "Resume")) { recorder.resume() }
                    .accessibilityIdentifier("audio.pause")
            } else {
                InkRecordingButton(systemImage: "flag.fill", label: Text(audio: "Mark moment")) { mark(name: false) }
                    .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in mark(name: true) })
                    .accessibilityIdentifier("audio.mark")
                InkRecordingButton(systemImage: "pause.fill", label: Text(audio: "Pause")) { recorder.pause() }
                    .accessibilityIdentifier("audio.pause")
            }
            InkRecordingButton(systemImage: "stop.fill", label: Text(audio: "Stop"), isStop: true, action: onStop)
                .disabled(recorder.isStopping)
                .accessibilityIdentifier("audio.stop")
        }
    }

    private func mark(name: Bool) {
        guard let mark = recorder.mark() else { return }
        onMark(mark, recorder.marks.count, name)
    }
}

/// The recording bar on a phone (flow 5 `rec-phone`, R1): the dot and the
/// time, then Mark moment, Pause and Stop, above the tool bar. A call that
/// took the microphone says so above it, with Resume (`rec-interrupted-phone`).
struct PhoneRecordingBar: View {
    let recorder: RecordingController
    let onMark: (_ mark: RecordingController.Mark, _ number: Int, _ name: Bool) -> Void
    let onStop: () -> Void
    let onOpen: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(spacing: Tokens.Spacing.s2) {
            if recorder.isPaused, recorder.interrupted {
                HStack(spacing: Tokens.Spacing.s2) {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(colors.warning)
                        .accessibilityHidden(true)
                    Text(verbatim: AudioL10n.format("Paused by another app. Everything up to %@ is saved.", AudioTime.clock(recorder.elapsedMs)))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurface)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    InkButton(AudioL10n.tr("Resume"), variant: .secondary) { recorder.resume() }
                        .accessibilityIdentifier("audio.bar.resume")
                }
                .padding(Tokens.Spacing.s3)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.warningContainer))
                .accessibilityElement(children: .contain)
            }
            HStack(spacing: Tokens.Spacing.s2) {
                InkTapArea(action: onOpen) {
                    HStack(spacing: Tokens.Spacing.s2) {
                        PulsingDot(color: colors.danger, size: 8, pulses: !recorder.isPaused)
                        Text(verbatim: AudioTime.clock(recorder.elapsedMs))
                            .font(LumenVoice.isOn ? .headline.weight(.semibold) : .subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(colors.onSurface)
                        // Lumen: the last moments of the level beside the time.
                        if LumenVoice.isOn {
                            LumenLiveWave(levels: Array(recorder.levels.suffix(12)), paused: recorder.isPaused, height: 22)
                                .frame(width: 12 * 5)
                        }
                    }
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(audio: recorder.isPaused ? "Recording paused. Show controls" : "Recording. Show controls"))
                .accessibilityValue(Text(verbatim: AudioTime.clock(recorder.elapsedMs)))
                // The bar stops growing at AX2: a long press on a control shows its name large (Large Content Viewer).
                .largeToolbarLabel(Text(audio: recorder.isPaused ? "Recording paused. Show controls" : "Recording. Show controls"))
                Spacer(minLength: 0)
                InkRecordingButton(systemImage: "flag.fill", label: Text(audio: "Mark moment")) {
                    if let mark = recorder.mark() { onMark(mark, recorder.marks.count, false) }
                }
                .labelStyle(.iconOnly)
                .disabled(recorder.isPaused)
                .accessibilityIdentifier("audio.bar.mark")
                .largeToolbarLabel(Text(audio: "Mark moment"))
                InkRecordingButton(systemImage: recorder.isPaused ? "record.circle" : "pause.fill",
                                   label: Text(audio: recorder.isPaused ? "Resume" : "Pause")) {
                    recorder.isPaused ? recorder.resume() : recorder.pause()
                }
                .labelStyle(.iconOnly)
                .accessibilityIdentifier("audio.bar.pause")
                .largeToolbarLabel(Text(audio: recorder.isPaused ? "Resume" : "Pause"))
                InkRecordingButton(systemImage: "stop.fill", label: Text(audio: "Stop"), isStop: true, action: onStop)
                    .labelStyle(.iconOnly)
                    .disabled(recorder.isStopping)
                    .accessibilityIdentifier("audio.bar.stop")
                    .largeToolbarLabel(Text(audio: "Stop"))
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .padding(.vertical, Tokens.Spacing.s1)
            .modifier(RecordingBarSurface())
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(audio: "Recording controls"))
        .accessibilityIdentifier("audio.bar")
    }
}

/// The phone's recording bar surface: Lumen glass on a capsule (solid where glass gives way), else the raised capsule
/// with its edge.
private struct RecordingBarSurface: ViewModifier {
    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        if LumenVoice.isOn {
            content
                .frame(minHeight: 56)
                .lumenGlass(in: Capsule())
        } else {
            content
                .background(Capsule().fill(colors.surfaceRaised))
                .overlay(Capsule().strokeBorder(colors.outlineStrong))
        }
    }
}

/// The recording card's popover: Lumen sets it on the raised surface, so the page does not show through the time and
/// the wave (glass only on the controls); else the system popover as it was.
private struct RecordingCardSurface: ViewModifier {
    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        if LumenVoice.isOn {
            content.presentationBackground(colors.surfaceRaised)
        } else {
            content
        }
    }
}
