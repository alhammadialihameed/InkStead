// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// The Slider (design/elements/slider.json, group 1 Controls). Apple step: UIKit, a UISlider in a UIViewRepresentable
// (SwiftUI's Slider colors only the filled track and has no SliderStyle). Track colors and the thumb image per state come
// from the element tokens; UISlider keeps the drag, VoiceOver's adjustable action, keyboard arrows and the pointer.
// HIG: Sliders. The API matches Android and HarmonyOS: `onValue` while the value changes, `onValueEnd` once when the
// finger lifts or the track is tapped, always with the final value. In e-ink mode `onValue` too comes only then.

/// The design system's Slider, with its label and value above and a hint in words below.
public struct InkSlider: View {
    @Binding private var value: Double
    private let label: Text
    private let range: ClosedRange<Double>
    private let step: Double?
    private let valueText: Text?
    private let hint: Text?
    private let onValue: ((Double) -> Void)?
    private let onValueEnd: ((Double) -> Void)?
    private let labelHidden: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(
        _ label: Text,
        value: Binding<Double>,
        in range: ClosedRange<Double>,
        step: Double? = nil,
        valueText: Text? = nil,
        hint: Text? = nil,
        onValue: ((Double) -> Void)? = nil,
        onValueEnd: ((Double) -> Void)? = nil,
        labelHidden: Bool = false
    ) {
        self.labelHidden = labelHidden
        _value = value
        self.label = label
        self.range = range
        self.step = step
        self.valueText = valueText
        self.hint = hint
        self.onValue = onValue
        self.onValueEnd = onValueEnd
    }

    private var shownValue: Text {
        valueText ?? Text(value, format: .number.precision(.fractionLength(0...1)))
    }

    public var body: some View {
        let labelColor = isEnabled ? SliderTokens.label(colors) : SliderTokens.labelDisabled(colors)
        let valueColor = isEnabled ? SliderTokens.value(colors) : SliderTokens.labelDisabled(colors)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            // When the label and the value no longer fit on one line, the value goes under the label. A bar with no room
            // for them (the replay timeline) hides them: VoiceOver still reads both on the track.
            if !labelHidden {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        label.foregroundStyle(labelColor)
                        Spacer(minLength: Tokens.Spacing.s3)
                        shownValue.foregroundStyle(valueColor).monospacedDigit()
                    }
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                        label.foregroundStyle(labelColor)
                        shownValue.foregroundStyle(valueColor).monospacedDigit()
                    }
                }
                .accessibilityHidden(true)
            }
            InkSliderTrack(value: $value, range: range, step: step, onValue: onValue, onValueEnd: onValueEnd)
                .accessibilityLabel(label)
                .accessibilityValue(shownValue)
            if let hint, !labelHidden {
                hint
                    .font(.footnote)
                    .foregroundStyle(isEnabled ? SliderTokens.hint(colors) : SliderTokens.labelDisabled(colors))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The value a position stands for: inside the range and on a stop when there are stops.
func inkSliderSnap(_ value: Double, in range: ClosedRange<Double>, step: Double?) -> Double {
    let clamped = min(max(value, range.lowerBound), range.upperBound)
    guard let step, step > 0 else { return clamped }
    let snapped = range.lowerBound + ((clamped - range.lowerBound) / step).rounded() * step
    return min(snapped, range.upperBound)
}

/// The thumb: a 28 pt circle in `slider-thumb` with a 1.5 pt edge (`slider-thumb-edge`, or the disabled edge). While held
/// it grows by 12 %.
enum InkSliderMetrics {
    static let thumb: CGFloat = 28
    static let thumbEdge: CGFloat = 1.5
    static let heldGrowth: CGFloat = 1.12
}

#if os(iOS)
struct InkSliderTrack: UIViewRepresentable {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double?
    let onValue: ((Double) -> Void)?
    let onValueEnd: ((Double) -> Void)?

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    func makeCoordinator() -> InkSliderCoordinator {
        InkSliderCoordinator()
    }

    func makeUIView(context: Context) -> UISlider {
        let slider = UISlider()
        let coordinator = context.coordinator
        slider.addTarget(coordinator, action: #selector(InkSliderCoordinator.changed(_:)), for: .valueChanged)
        slider.addTarget(coordinator, action: #selector(InkSliderCoordinator.ended(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        slider.addGestureRecognizer(UITapGestureRecognizer(target: coordinator, action: #selector(InkSliderCoordinator.tapped(_:))))
        slider.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return slider
    }

    func updateUIView(_ slider: UISlider, context: Context) {
        let coordinator = context.coordinator
        coordinator.state = InkSliderCoordinator.State(
            range: range, step: step, eink: eink, animatesTaps: !(eink || InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff)),
            set: { value = $0 }, get: { value }, onValue: onValue, onValueEnd: onValueEnd
        )
        slider.minimumValue = Float(range.lowerBound)
        slider.maximumValue = Float(range.upperBound)
        if !slider.isTracking, Double(slider.value) != value {
            slider.value = Float(value)
        }
        // E-ink: the value updates when the finger lifts.
        slider.isContinuous = !eink
        slider.isEnabled = isEnabled
        slider.semanticContentAttribute = layoutDirection == .rightToLeft ? .forceRightToLeft : .forceLeftToRight
        let look = InkSliderLook.of(enabled: isEnabled, colors)
        slider.minimumTrackTintColor = UIColor(look.fill)
        slider.maximumTrackTintColor = UIColor(look.track)
        // The keyboard focus halo follows the tint: `slider-focus`.
        slider.tintColor = UIColor(SliderTokens.focus(colors))
        let images = coordinator.thumbs(for: look)
        slider.setThumbImage(images.rest, for: .normal)
        slider.setThumbImage(images.held, for: .highlighted)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UISlider, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 200, height: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget)
    }
}

/// Sends the slider's changes on. Every value it hands on is the slider's own value at that moment, snapped to the
/// stops: `onValueEnd` gets the value the thumb was let go at, also when the last change and the lift arrive together.
@MainActor
final class InkSliderCoordinator: NSObject {
    struct State {
        var range: ClosedRange<Double>
        var step: Double?
        var eink: Bool
        var animatesTaps: Bool
        var set: (Double) -> Void
        var get: () -> Double
        var onValue: ((Double) -> Void)?
        var onValueEnd: ((Double) -> Void)?
    }

    var state = State(range: 0...1, step: nil, eink: false, animatesTaps: true, set: { _ in }, get: { 0 }, onValue: nil, onValueEnd: nil)
    private let haptic = UISelectionFeedbackGenerator()
    private var lastValue: Double?
    private var thumbCache: (InkSliderLook, rest: UIImage, held: UIImage)?

    private func snapped(_ slider: UISlider) -> Double {
        inkSliderSnap(Double(slider.value), in: state.range, step: state.step)
    }

    @objc func changed(_ slider: UISlider) {
        let value = snapped(slider)
        if state.step != nil, Float(value) != slider.value {
            slider.value = Float(value)
        }
        tick(at: value)
        guard value != state.get() else { return }
        state.set(value)
        if !state.eink { state.onValue?(value) }
    }

    @objc func ended(_ slider: UISlider) {
        // The lift can come before the last change: take the slider's value as it is now.
        changed(slider)
        let value = snapped(slider)
        if state.eink { state.onValue?(value) }
        state.onValueEnd?(value)
        lastValue = nil
    }

    /// A tap on the track moves the thumb there.
    @objc func tapped(_ recognizer: UITapGestureRecognizer) {
        guard let slider = recognizer.view as? UISlider, slider.isEnabled else { return }
        let track = slider.trackRect(forBounds: slider.bounds)
        guard track.width > 0 else { return }
        var fraction = (recognizer.location(in: slider).x - track.minX) / track.width
        fraction = min(max(fraction, 0), 1)
        if slider.effectiveUserInterfaceLayoutDirection == .rightToLeft { fraction = 1 - fraction }
        let value = inkSliderSnap(
            state.range.lowerBound + Double(fraction) * (state.range.upperBound - state.range.lowerBound),
            in: state.range, step: state.step
        )
        slider.setValue(Float(value), animated: state.animatesTaps)
        ended(slider)
    }

    /// A tick at each stop and at the ends.
    private func tick(at value: Double) {
        let previous = lastValue ?? state.get()
        lastValue = value
        guard value != previous else { return }
        let atEnd = value == state.range.lowerBound || value == state.range.upperBound
        if state.step != nil || atEnd { haptic.selectionChanged() }
    }

    func thumbs(for look: InkSliderLook) -> (rest: UIImage, held: UIImage) {
        if let cache = thumbCache, cache.0 == look { return (cache.rest, cache.held) }
        let rest = Self.thumb(look, size: InkSliderMetrics.thumb)
        let held = Self.thumb(look, size: InkSliderMetrics.thumb * InkSliderMetrics.heldGrowth)
        thumbCache = (look, rest, held)
        return (rest, held)
    }

    static func thumb(_ look: InkSliderLook, size: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat.preferred()
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { context in
            let edge = InkSliderMetrics.thumbEdge
            let circle = CGRect(x: edge / 2, y: edge / 2, width: size - edge, height: size - edge)
            UIColor(look.thumb).setFill()
            context.cgContext.fillEllipse(in: circle)
            UIColor(look.thumbEdge).setStroke()
            context.cgContext.setLineWidth(edge)
            context.cgContext.strokeEllipse(in: circle)
        }
    }
}
#else
/// On the Mac (the package's own tests) the SwiftUI slider stands in.
struct InkSliderTrack: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double?
    let onValue: ((Double) -> Void)?
    let onValueEnd: ((Double) -> Void)?

    var body: some View {
        Slider(value: $value, in: range) { editing in
            if !editing { onValueEnd?(value) }
        }
        .onChange(of: value) { _, new in onValue?(new) }
    }
}
#endif

/// The colors of the slider in a state, each from its element token (`slider-…`).
struct InkSliderLook: Equatable {
    let fill: Color
    let track: Color
    let thumb: Color
    let thumbEdge: Color

    static func of(enabled: Bool, _ c: Tokens.Color) -> InkSliderLook {
        enabled
            ? InkSliderLook(fill: SliderTokens.fill(c), track: SliderTokens.track(c), thumb: SliderTokens.thumb(c), thumbEdge: SliderTokens.thumbEdge(c))
            : InkSliderLook(
                fill: SliderTokens.fillDisabled(c), track: SliderTokens.trackDisabled(c), thumb: SliderTokens.thumb(c),
                thumbEdge: SliderTokens.thumbEdgeDisabled(c)
            )
    }
}
