// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Recording in the notebook's title bar (AUD-01, flow 5 variant A3): a red
// capsule with the time and the level that opens a card with Mark, Pause and
// Stop and the timeline so far. In right-to-left layouts SwiftUI mirrors the
// row, so Stop sits on the left and the time on the right.

/// The capsule in the title bar while recording.
struct RecordingCapsule: View {
    let recorder: RecordingController
    var compact = false
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// White on the red in light themes; the dark themes' red is light, so
    /// the text there is dark.
    private var ink: Color { recorder.isPaused ? colors.surface : colors.onDanger }

    var body: some View {
        InkTapArea(action: action) {
            HStack(spacing: Tokens.Spacing.s2) {
                PulsingDot(color: ink, size: 8, pulses: !recorder.isPaused && !reduceMotion && !AppSettings.shared.reduceMotion)
                Text(verbatim: AudioTime.clock(recorder.elapsedMs))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                if !compact {
                    LevelBars(levels: Array(recorder.levels.suffix(8)), color: ink.opacity(0.9), width: 2, maxHeight: 16, minHeight: 4)
                        .environment(\.layoutDirection, .leftToRight)
                        .frame(height: 16)
                }
            }
            .foregroundStyle(ink)
            .padding(.leading, 10)
            .padding(.trailing, 12)
            // In the title bar: it stops growing at the largest standard size, as the bar does (UI-21 item 3).
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(minHeight: 36)
            .background(Capsule().fill(recorder.isPaused ? colors.outlineStrong : colors.danger))
            .contentShape(Capsule())
            .fixedSize()
        }
        // It lives in the title bar, which keeps its height.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .layoutPriority(1)
        .accessibilityLabel(Text(audio: recorder.isPaused ? "Recording paused. Show controls" : "Recording. Show controls"))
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

    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                RoundedRectangle(cornerRadius: width)
                    .fill(color)
                    .frame(width: width, height: minHeight + (maxHeight - minHeight) * CGFloat(level))
            }
        }
        .animation(.linear(duration: 0.08), value: levels)
        .accessibilityHidden(true)
    }
}

/// The card under the capsule: time, level, Mark, Pause, Stop and the
/// timeline so far.
struct RecordingCard: View {
    let recorder: RecordingController
    let onStop: () -> Void
    let onClose: () -> Void

    @State private var naming: RecordingController.Mark?
    @State private var newMark = false
    @State private var name = ""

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
        .frame(width: large ? 520 : 380)
        .inkAlert(
            Text(audio: "Name this moment"),
            isPresented: Binding(get: { naming != nil || newMark }, set: { if !$0 { naming = nil; newMark = false } }),
            actions: [
                InkAlertAction(Text(verbatim: L10n.tr("Cancel")), role: .cancel),
                // The alert clears `naming` as it closes, before the action runs: the mark is taken here.
                InkAlertAction(Text(verbatim: AudioL10n.tr("Save"))) { [mark = naming] in
                    let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let mark {
                        recorder.rename(mark, to: label)
                    } else {
                        _ = recorder.mark(label: label)
                    }
                },
            ],
            field: AnyView(InkTextField(Text(verbatim: AudioL10n.tr("Name")), text: $name))
        )
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                PulsingDot(color: colors.danger, size: 10, pulses: !recorder.isPaused)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: recorder.status?.title ?? "")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(wrappingAtLargeSizes: 1)
                        .fixedSize(horizontal: false, vertical: large)
                    Text(verbatim: stateLine)
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                InkTapArea(action: onClose) {
                    Image(systemName: "chevron.up")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(audio: "Hide"))
            }
            .padding([.horizontal, .top], 4)
            .padding(.bottom, 12)

            HStack(spacing: 12) {
                Text(verbatim: AudioTime.clock(recorder.elapsedMs))
                    // Title 2 (it was a fixed 26 pt), growing with the text up to the second accessibility size (UI-21).
                    .font(.system(.title2, weight: .semibold))
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .monospacedDigit()
                    .frame(minWidth: 76, alignment: .leading)
                    .accessibilityIdentifier("audio.elapsed")
                // The level bars in the recording red at 45 %.
                LevelBars(levels: recorder.levels, color: colors.danger, width: 3, maxHeight: 34, minHeight: 6)
                    // The newest level at the right in every language, as media timelines run (UI-08).
                    .environment(\.layoutDirection, .leftToRight)
                    .opacity(0.45)
                    .frame(height: 34)
                    .opacity(recorder.isPaused ? 0.3 : 1)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(colors.surface))

            (large ? AnyLayout(VStackLayout(spacing: Tokens.Spacing.s2)) : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s2))) {
                cardButton(AudioL10n.tr("Mark"), icon: "flag.fill", fill: colors.dangerContainer, ink: colors.danger, id: "audio.mark") {
                    if let mark = recorder.mark() {
                        recorder.notice = AudioL10n.format("Moment marked at %@. Long press it later to rename it.", AudioTime.clock(mark.atMs))
                    }
                }
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                    name = ""
                    newMark = true
                })
                cardButton(
                    AudioL10n.tr(recorder.isPaused ? "Resume" : "Pause"), icon: nil,
                    fill: colors.surfaceSunken, ink: colors.onSurface, id: "audio.pause"
                ) {
                    recorder.isPaused ? recorder.resume() : recorder.pause()
                }
                cardButton(AudioL10n.tr("Stop"), icon: "stop.fill", fill: colors.danger, ink: colors.onDanger, id: "audio.stop", action: onStop)
                    .disabled(recorder.isStopping)
            }
            .padding(.top, 12)
            .padding(.bottom, 10)

            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(audio: "Timeline so far")
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .tracking(0.6)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.vertical, 4)
                timelineRow(time: 0, label: AudioL10n.tr("Recording started"), weight: .regular, color: colors.onSurface)
                ForEach(Array(recorder.marks.enumerated()), id: \.element.id) { index, mark in
                    InkTapArea {
                        name = mark.label
                        naming = mark
                    } label: {
                        timelineRow(
                            time: mark.atMs, label: MarkLabel.text(index: index, label: mark.label),
                            weight: .semibold, color: colors.danger
                        )
                    }
                    .accessibilityHint(Text(audio: "Rename"))
                }
                timelineRow(
                    time: recorder.elapsedMs, label: AudioL10n.tr(recorder.isPaused ? "Paused" : "Now"), weight: .semibold,
                    color: colors.danger
                )
            }
            .padding(.horizontal, 4)
            .padding(.top, 8)
        }
        .padding(14)
    }

    private var stateLine: String {
        if recorder.isPaused {
            return AudioL10n.tr(recorder.interrupted ? "Paused by another app · tap Resume to go on" : "Paused · tap Resume to go on")
        }
        return "\(recorder.routeTitle) · \(recorder.quality.shortTitle)"
    }

    private func cardButton(
        _ title: String, icon: String?, fill: Color, ink: Color, id: String, action: @escaping () -> Void
    ) -> some View {
        InkTapArea(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).accessibilityHidden(true) }
                Text(verbatim: title).lineLimit(wrappingAtLargeSizes: 1)
            }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.vertical, large ? 6 : 0)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(fill))
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier(id)
    }

    private func timelineRow(time: UInt64, label: String, weight: Font.Weight, color: Color) -> some View {
        HStack(spacing: 10) {
            Text(verbatim: AudioTime.clock(time))
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(colors.onSurfaceMuted)
                .frame(width: large ? 96 : 44, alignment: .leading)
            Text(verbatim: label)
                .font(.subheadline.weight(weight))
                .foregroundStyle(color)
                .lineLimit(wrappingAtLargeSizes: 1)
                .fixedSize(horizontal: false, vertical: large)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 32)
        .contentShape(Rectangle())
    }
}
