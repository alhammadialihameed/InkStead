// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// The Stepper (design/elements/stepper.json, group 1 Controls). Apple step: UIKit, a UIStepper in a
// UIViewRepresentable with the value as a label before it (SwiftUI's Stepper takes no colors and has no StepperStyle).
// The background, divider and − and + images per state come from the element tokens. UIStepper keeps tap, hold to
// repeat, keyboard and pointer; the row is one adjustable element for VoiceOver: "New cards a day, 20, adjustable".
// HIG: Steppers.

/// The design system's Stepper in a settings row: the label and hint at the leading end, the value and − + at the
/// trailing end; when they no longer fit, the stepper moves under the label.
public struct InkStepper: View {
    @Binding private var value: Int
    private let label: Text
    private let range: ClosedRange<Int>
    private let step: Int
    private let hint: Text?
    private let valueText: Text?

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    /// - Parameter valueText: the value in words, in place of the number ("15 minutes before"), for plural forms.
    public init(_ label: Text, value: Binding<Int>, in range: ClosedRange<Int>, step: Int = 1, hint: Text? = nil, valueText: Text? = nil) {
        _value = value
        self.valueText = valueText
        self.label = label
        self.range = range
        self.step = step
        self.hint = hint
    }

    public var body: some View {
        let labelColor = isEnabled ? StepperTokens.label(colors) : StepperTokens.labelDisabled(colors)
        let words = VStack(alignment: .leading, spacing: 2) {
            label.foregroundStyle(labelColor)
            if let hint {
                hint.font(.footnote).foregroundStyle(isEnabled ? StepperTokens.hint(colors) : StepperTokens.labelDisabled(colors))
            }
        }
        // Wrapped, never cut off: in a list row the height was capped and the label and hint ended in "…" at large
        // text (iPad audit: 'New cards a day').
        .fixedSize(horizontal: false, vertical: true)
        let control = HStack(spacing: Tokens.Spacing.s3) {
            (valueText ?? Text(value, format: .number))
                .monospacedDigit()
                .foregroundStyle(isEnabled ? StepperTokens.value(colors) : StepperTokens.labelDisabled(colors))
            InkStepperButtons(value: $value, range: range, step: step)
                .fixedSize()
        }
        // The control moves under the words at the accessibility sizes. One AnyLayout, not a ViewThatFits: the words
        // stay the same views as they grow (the audit read the texts a ViewThatFits rebuilt as text that can't grow).
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s2))
            : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
        layout {
            words.frame(maxWidth: stacked ? nil : .infinity, alignment: .leading)
            control
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(valueText ?? Text(value, format: .number))
        .accessibilityHint(hint ?? Text(verbatim: ""))
        .accessibilityAdjustableAction { direction in
            guard isEnabled else { return }
            switch direction {
            case .increment: value = min(value + step, range.upperBound)
            case .decrement: value = max(value - step, range.lowerBound)
            @unknown default: break
            }
        }
    }
}

/// The colors of the stepper in a state, each from its element token (`stepper-…`).
struct InkStepperLook: Equatable {
    let fill: Color
    let divider: Color
    let symbol: Color
    let symbolDisabled: Color

    static func of(_ c: Tokens.Color) -> InkStepperLook {
        InkStepperLook(fill: StepperTokens.fill(c), divider: StepperTokens.divider(c), symbol: StepperTokens.symbol(c), symbolDisabled: StepperTokens.symbolDisabled(c))
    }
}

enum InkStepperMetrics {
    /// Each half is a 44 pt target (56 in e-ink).
    static func size(eink: Bool) -> CGSize {
        let side = eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget
        return CGSize(width: side * 2 + 1, height: side)
    }
}

#if os(iOS)
struct InkStepperButtons: UIViewRepresentable {
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.inkEInk) private var eink
    @Environment(\.layoutDirection) private var layoutDirection

    func makeCoordinator() -> InkStepperCoordinator {
        InkStepperCoordinator()
    }

    func makeUIView(context: Context) -> UIStepper {
        let stepper = UIStepper()
        stepper.addTarget(context.coordinator, action: #selector(InkStepperCoordinator.changed(_:)), for: .valueChanged)
        return stepper
    }

    func updateUIView(_ stepper: UIStepper, context: Context) {
        let coordinator = context.coordinator
        coordinator.set = { value = $0 }
        coordinator.range = range
        stepper.minimumValue = Double(range.lowerBound)
        stepper.maximumValue = Double(range.upperBound)
        stepper.stepValue = Double(step)
        if Int(stepper.value) != value { stepper.value = Double(value) }
        // E-ink: no repeats while held; each tap is one step.
        stepper.autorepeat = !eink
        stepper.isEnabled = isEnabled
        stepper.semanticContentAttribute = layoutDirection == .rightToLeft ? .forceRightToLeft : .forceLeftToRight
        // The keyboard focus halo follows the tint: `stepper-focus`.
        stepper.tintColor = UIColor(StepperTokens.focus(colors))
        let look = InkStepperLook.of(colors)
        if coordinator.look != look || coordinator.eink != eink {
            coordinator.look = look
            coordinator.eink = eink
            InkStepperCoordinator.style(stepper, look: look, eink: eink)
        }
        // The row is the adjustable element; the two halves are not read on their own.
        stepper.accessibilityElementsHidden = true
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIStepper, context: Context) -> CGSize? {
        InkStepperMetrics.size(eink: eink)
    }
}

@MainActor
final class InkStepperCoordinator: NSObject {
    var set: (Int) -> Void = { _ in }
    var range: ClosedRange<Int> = 0...1
    var look: InkStepperLook?
    var eink = false
    private let tick = UISelectionFeedbackGenerator()
    private let limit = UIImpactFeedbackGenerator(style: .medium)

    @objc func changed(_ stepper: UIStepper) {
        let value = Int(stepper.value.rounded())
        set(value)
        // A tick on each step, a stronger one at the limit.
        if value == range.lowerBound || value == range.upperBound { limit.impactOccurred() } else { tick.selectionChanged() }
    }

    static func style(_ stepper: UIStepper, look: InkStepperLook, eink: Bool) {
        let size = InkStepperMetrics.size(eink: eink)
        let background = image(size: size) { rect, context in
            UIColor(look.fill).setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: rect.height / 2).fill()
            _ = context
        }
        for state: UIControl.State in [.normal, .highlighted, .disabled] {
            stepper.setBackgroundImage(background, for: state)
        }
        let divider = image(size: CGSize(width: 1, height: size.height)) { rect, _ in
            UIColor(look.divider).setFill()
            UIRectFill(rect.insetBy(dx: 0, dy: rect.height * 0.25))
        }
        stepper.setDividerImage(divider, forLeftSegmentState: .normal, rightSegmentState: .normal)
        for (state, color) in [(UIControl.State.normal, look.symbol), (.highlighted, look.symbol), (.disabled, look.symbolDisabled)] {
            stepper.setDecrementImage(symbol("minus", color), for: state)
            stepper.setIncrementImage(symbol("plus", color), for: state)
        }
    }

    private static func symbol(_ name: String, _ color: Color) -> UIImage? {
        UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(textStyle: .body, scale: .medium))?
            .withTintColor(UIColor(color), renderingMode: .alwaysOriginal)
    }

    private static func image(size: CGSize, draw: (CGRect, UIGraphicsImageRendererContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat.preferred()
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { draw(CGRect(origin: .zero, size: size), $0) }
    }
}
#else
/// On the Mac (the package's own tests) the SwiftUI stepper stands in.
struct InkStepperButtons: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int

    var body: some View {
        Stepper("", value: $value, in: range, step: step).labelsHidden()
    }
}
#endif
