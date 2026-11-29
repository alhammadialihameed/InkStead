// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
#if os(iOS)
import UIKit
#endif

// Group 5 Canvas tools, the first five: Swatch, Width picker, Width slider, Tool button and Quick palette
// (design/elements/*.json). Width picker and Width slider are UIKit (UISegmentedControl, UISlider) with images made
// from the tokens; the rest are our own Buttons. The numbers (dot sizes, the two-part width scale, the ring's
// place) are plain functions, so they are checked on the Mac too.

// MARK: Swatch

/// One pen or highlighter color: round for pens, square for highlighters, always with its ring and a spoken name.
/// The chosen one has a 2 pt ring with a 2 pt gap. VoiceOver: "Blue, selected, button, 2 of 5. Pen color".
public struct InkSwatch: View {
    public enum Shape: Sendable { case pen, highlighter }

    private let color: Color
    private let name: Text
    private let shape: Shape
    private let isSelected: Bool
    private let position: Text?
    private let hint: Text?
    private let action: () -> Void

    public init(_ color: Color, name: Text, shape: Shape = .pen, isSelected: Bool, position: Text? = nil, hint: Text? = nil,
                action: @escaping () -> Void) {
        self.color = color
        self.name = name
        self.shape = shape
        self.isSelected = isSelected
        self.position = position
        self.hint = hint
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            InkSwatchFace(color: color, shape: shape, isSelected: isSelected)
        }
        .buttonStyle(InkSwatchButtonStyle(shape: shape))
        .accessibilityLabel(name)
        .accessibilityValue(position ?? Text(verbatim: ""))
        .accessibilityHint(hint ?? Text(verbatim: ""))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { name }
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}

/// The swatch itself: 28 pt, its 1 pt ring, the selection ring, and the empty slashed look when disabled.
struct InkSwatchFace: View {
    let color: Color
    let shape: InkSwatch.Shape
    let isSelected: Bool

    static let side: CGFloat = 28
    static let gap: CGFloat = 2
    static let selectedWidth: CGFloat = 2

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let side = Self.side
        let outer = side + 2 * (Self.gap + Self.selectedWidth)
        ZStack {
            if isSelected && isEnabled {
                InkSwatchShape(shape: shape, inset: 0).strokeBorder(SwatchTokens.selected(colors), lineWidth: Self.selectedWidth)
                    .frame(width: outer, height: outer)
            }
            Group {
                if isEnabled {
                    InkSwatchShape(shape: shape, inset: 0).fill(color)
                    InkSwatchShape(shape: shape, inset: 0).strokeBorder(SwatchTokens.ring(colors), lineWidth: 1)
                } else {
                    InkSwatchShape(shape: shape, inset: 0).fill(SwatchTokens.empty(colors))
                    InkSwatchShape(shape: shape, inset: 0).strokeBorder(SwatchTokens.disabled(colors), lineWidth: 1)
                    Path { path in
                        path.move(to: CGPoint(x: side * 0.2, y: side * 0.8))
                        path.addLine(to: CGPoint(x: side * 0.8, y: side * 0.2))
                    }
                    .stroke(SwatchTokens.disabled(colors), lineWidth: 1.5)
                }
            }
            .frame(width: side, height: side)
        }
        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
    }
}

/// A circle for pens, a square with 6 pt corners for highlighters (scaled with the swatch).
struct InkSwatchShape: InsettableShape {
    let shape: InkSwatch.Shape
    var inset: CGFloat

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        switch shape {
        case .pen: return Path(ellipseIn: r)
        case .highlighter: return Path(roundedRect: r, cornerRadius: 6 * r.width / InkSwatchFace.side, style: .continuous)
        }
    }

    func inset(by amount: CGFloat) -> InkSwatchShape {
        InkSwatchShape(shape: shape, inset: inset + amount)
    }
}

private struct InkSwatchButtonStyle: ButtonStyle {
    let shape: InkSwatch.Shape

    func makeBody(configuration: Configuration) -> some View {
        InkSwatchButtonBody(configuration: configuration, shape: shape)
    }
}

private struct InkSwatchButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let shape: InkSwatch.Shape

    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    var body: some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        configuration.label
            .scaleEffect(configuration.isPressed && motion.moves ? 0.92 : 1)
            .animation(motion.movement(Tokens.Motion.select), value: configuration.isPressed)
            .contentShape(InkSwatchShape(shape: shape, inset: 0))
            #if os(iOS)
            .hoverEffect(.highlight)
            #endif
            .modifier(InkFocusRing(shape: Circle(), color: SwatchTokens.focus(colors), isFocused: isFocused))
    }
}

// MARK: Width picker

/// The pens, for their width steps and slider range (docs/spec/tools/width-steps.md).
public enum InkPen: String, CaseIterable, Sendable {
    case ballpoint, fountain, pencil, highlighter, calligraphy, softPaint, brush, tape, watercolor, eraser
}

/// The three width steps of each pen, thin to thick, its default in the middle (the owner's choice, 2026-11-24), and
/// the range of the Width slider. The same numbers on every platform.
public enum InkWidthSteps {
    public static func steps(_ pen: InkPen) -> [Double] {
        switch pen {
        case .ballpoint: [0.3, 0.5, 1.0]
        case .fountain: [0.5, 0.7, 1.4]
        case .pencil: [0.3, 0.6, 1.2]
        case .highlighter: [3, 5, 8]
        case .calligraphy: [1, 2, 4]
        case .softPaint: [2, 4, 8]
        case .brush: [0.8, 1.5, 3]
        case .tape: [5, 8, 12]
        case .watercolor: [8, 14, 20]
        case .eraser: [2, 5, 12]
        }
    }

    /// The pen's default width: the middle step.
    public static func defaultWidth(_ pen: InkPen) -> Double { steps(pen)[1] }

    /// The Width slider's range: 0.1 to 20 mm for pens, 1 to 30 mm for the highlighter, 3 to 30 mm for tape.
    public static func range(_ pen: InkPen) -> ClosedRange<Double> {
        switch pen {
        case .highlighter: 1...30
        case .tape: 3...30
        case .eraser: 1...20
        default: 0.1...20
        }
    }
}

/// The numbers of the width picker and slider.
public struct InkWidthScale: Sendable {
    public let range: ClosedRange<Double>
    /// Where the second half of the track starts: 2 mm for pens, so the first half covers 0.1 to 2 mm, where most
    /// writing happens. Ranges that start at 1 mm or more are one even scale.
    let knee: Double?

    public init(range: ClosedRange<Double>) {
        self.range = range
        knee = range.lowerBound < 1 && range.upperBound > 2 ? 2 : nil
    }

    public static func of(_ pen: InkPen) -> InkWidthScale { InkWidthScale(range: InkWidthSteps.range(pen)) }

    /// The width at a place on the track, 0…1.
    public func width(at position: Double) -> Double {
        let p = min(max(position, 0), 1)
        guard let knee else { return range.lowerBound + (range.upperBound - range.lowerBound) * p }
        return p <= 0.5 ? range.lowerBound + (knee - range.lowerBound) * p / 0.5 : knee + (range.upperBound - knee) * (p - 0.5) / 0.5
    }

    /// The place on the track of a width.
    public func position(of width: Double) -> Double {
        let w = min(max(width, range.lowerBound), range.upperBound)
        guard let knee else { return (w - range.lowerBound) / (range.upperBound - range.lowerBound) }
        return w <= knee ? 0.5 * (w - range.lowerBound) / (knee - range.lowerBound) : 0.5 + 0.5 * (w - knee) / (range.upperBound - knee)
    }

    /// The ticks the slider snaps to: every 0.1 mm up to 2 mm, every 0.5 mm after.
    public func snapped(_ width: Double) -> Double {
        let w = min(max(width, range.lowerBound), range.upperBound)
        let step = w <= 2 ? 0.1 : 0.5
        return min(max((w / step).rounded() * step, range.lowerBound), range.upperBound)
    }

    /// The dot of a width in the picker: its real size relative to the others, from 4 pt to 18 pt.
    static func dot(_ width: Double, among widths: [Double]) -> CGFloat {
        guard let top = widths.max(), top > 0 else { return 4 }
        return 4 + 14 * CGFloat(width / top)
    }

    /// "0.5 mm" with the locale's digits.
    public static func text(_ width: Double) -> Text {
        Text("\(width, format: .number.precision(.fractionLength(1))) mm")
    }
}

/// Three quick widths for the pen in hand (its steps from `InkWidthSteps`), each a dot at its real relative size; the
/// one that is the pen's width is marked, none when the pen has another width. A long press (or VoiceOver's "More
/// widths" action) opens the Width slider. VoiceOver: "Width, 0.5 millimeters, selected, 2 of 3".
public struct InkWidthPicker: View {
    @Binding private var width: Double
    private let widths: [Double]
    private let spoken: (Double) -> String
    private let moreLabel: Text
    private let onMore: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    /// - Parameters:
    ///   - width: the pen's width in millimeters.
    ///   - widths: the pen's three steps, thin to thick (`InkWidthSteps.steps(_:)`).
    ///   - spoken: "0.5 millimeters" for VoiceOver.
    public init(width: Binding<Double>, widths: [Double], spoken: @escaping (Double) -> String, moreLabel: Text, onMore: @escaping () -> Void) {
        _width = width
        self.widths = widths
        self.spoken = spoken
        self.moreLabel = moreLabel
        self.onMore = onMore
    }

    /// The marked step, nil when the width is none of them.
    static func selected(_ width: Double, in widths: [Double]) -> Int? {
        widths.firstIndex { abs($0 - width) < 0.001 }
    }

    public var body: some View {
        let selection = Binding<Int?>(get: { Self.selected(width, in: widths) }, set: { if let i = $0 { width = widths[i] } })
        #if os(iOS)
        InkWidthSegments(selection: selection, widths: widths, spoken: spoken, onMore: onMore)
            .frame(height: Tokens.Size.hitTarget)
            .accessibilityAction(named: moreLabel, onMore)
            .sensoryFeedback(.selection, trigger: width)
        #else
        HStack(spacing: 0) {
            ForEach(Array(widths.enumerated()), id: \.offset) { index, step in
                Button { width = step } label: {
                    Circle().fill(WidthPickerTokens.dot(colors)).frame(width: InkWidthScale.dot(step, among: widths))
                        .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                        .background(index == selection.wrappedValue ? WidthPickerTokens.thumb(colors) : .clear)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: spoken(step)))
            }
        }
        .background(WidthPickerTokens.track(colors))
        #endif
    }
}

#if os(iOS)
/// UISegmentedControl with the dots as segment images and backgrounds made from the tokens (SwiftUI's segmented
/// Picker can't draw the chosen segment's edge).
struct InkWidthSegments: UIViewRepresentable {
    @Binding var selection: Int?
    let widths: [Double]
    let spoken: (Double) -> String
    let onMore: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UISegmentedControl {
        let control = UISegmentedControl()
        control.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        control.addGestureRecognizer(UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.held(_:))))
        return control
    }

    func updateUIView(_ control: UISegmentedControl, context: Context) {
        context.coordinator.set = { selection = $0 }
        context.coordinator.onMore = onMore
        let dot = UIColor(isEnabled ? WidthPickerTokens.dot(colors) : WidthPickerTokens.disabled(colors))
        if control.numberOfSegments != widths.count {
            control.removeAllSegments()
            for index in widths.indices { control.insertSegment(with: UIImage(), at: index, animated: false) }
        }
        for (index, width) in widths.enumerated() {
            let image = Self.dot(InkWidthScale.dot(width, among: widths), color: dot)
            image.accessibilityLabel = spoken(width)
            control.setImage(image, forSegmentAt: index)
        }
        control.selectedSegmentIndex = selection ?? UISegmentedControl.noSegment
        control.isEnabled = isEnabled
        let track = Self.plate(UIColor(WidthPickerTokens.track(colors)), edge: nil)
        let thumb = Self.plate(UIColor(WidthPickerTokens.thumb(colors)), edge: UIColor(WidthPickerTokens.selectedEdge(colors)))
        control.setBackgroundImage(track, for: .normal, barMetrics: .default)
        control.setBackgroundImage(thumb, for: .selected, barMetrics: .default)
        control.setBackgroundImage(thumb, for: [.selected, .highlighted], barMetrics: .default)
        control.setDividerImage(Self.plate(UIColor(WidthPickerTokens.track(colors)), edge: nil, width: 1),
                                forLeftSegmentState: .normal, rightSegmentState: .normal, barMetrics: .default)
    }

    /// A dot image, always drawn (not a template), so its color is the token's.
    static func dot(_ diameter: CGFloat, color: UIColor) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: diameter, height: diameter)).image { _ in
            color.setFill()
            UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: diameter, height: diameter)).fill()
        }.withRenderingMode(.alwaysOriginal)
    }

    /// A stretchable rounded plate with an optional 1.5 pt edge.
    static func plate(_ fill: UIColor, edge: UIColor?, width: CGFloat = 24) -> UIImage {
        let size = CGSize(width: width, height: 32)
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 0.75, dy: 0.75)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: min(9, width / 2))
            fill.setFill(); path.fill()
            if let edge { edge.setStroke(); path.lineWidth = 1.5; path.stroke() }
        }
        let cap = min(10, (width - 1) / 2)
        return image.resizableImage(withCapInsets: UIEdgeInsets(top: 10, left: cap, bottom: 10, right: cap))
    }

    @MainActor
    final class Coordinator: NSObject {
        var set: (Int?) -> Void = { _ in }
        var onMore: () -> Void = {}

        @objc func changed(_ control: UISegmentedControl) { set(control.selectedSegmentIndex) }

        @objc func held(_ press: UILongPressGestureRecognizer) {
            if press.state == .began { onMore() }
        }
    }
}
#endif

// MARK: Width slider

/// Any width from 0.1 to 20 mm: a ruler-like track (the first half 0.1 to 2 mm) with a live preview stroke, snapping
/// to the ticks with a light tick. VoiceOver: "Width, 0.7 millimeters, adjustable".
public struct InkWidthSlider: View {
    @Binding private var width: Double
    private let label: Text
    private let scale: InkWidthScale
    private let ink: Color
    private let spoken: (Double) -> String

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    /// - Parameter pen: the pen in hand, for its range (`InkWidthSteps.range(_:)`).
    public init(_ label: Text, width: Binding<Double>, pen: InkPen, ink: Color, spoken: @escaping (Double) -> String) {
        _width = width
        self.label = label
        scale = .of(pen)
        self.ink = ink
        self.spoken = spoken
    }

    /// Millimeters to points on screen (1 mm ≈ 2.83 pt), the preview kept within its 24 pt band.
    static func previewWidth(_ mm: Double) -> CGFloat {
        min(max(CGFloat(mm) * 72 / 25.4, 0.5), 24)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(alignment: .firstTextBaseline) {
                label.foregroundStyle(isEnabled ? WidthSliderTokens.label(colors) : WidthSliderTokens.disabled(colors))
                Spacer(minLength: Tokens.Spacing.s2)
                InkWidthScale.text(width).monospacedDigit()
                    .foregroundStyle(isEnabled ? WidthSliderTokens.value(colors) : WidthSliderTokens.disabled(colors))
            }
            .accessibilityHidden(true)
            Capsule().fill(isEnabled ? ink : WidthSliderTokens.disabled(colors))
                .frame(height: Self.previewWidth(width))
                .overlay(Capsule().strokeBorder(WidthSliderTokens.previewEdge(colors), lineWidth: 0.5))
                .frame(height: 24)
                .padding(.horizontal, Tokens.Spacing.s4)
                .accessibilityHidden(true)
            InkWidthTrack(width: $width, scale: scale)
                .frame(height: Tokens.Size.hitTarget)
                .accessibilityElement()
                .accessibilityLabel(label)
                .accessibilityValue(Text(verbatim: spoken(width)))
                .accessibilityAdjustableAction { direction in
                    let p = scale.position(of: width)
                    let next = scale.snapped(scale.width(at: p + (direction == .increment ? 0.025 : -0.025)))
                    width = next == width ? scale.snapped(width + (direction == .increment ? 0.1 : -0.1)) : next
                }
        }
    }
}

#if os(iOS)
/// UISlider over the track position (0…1), its value mapped to the two-part scale and snapped to the ticks; the track
/// image (with the ticks) and the bar thumb in its halo are made from the tokens.
struct InkWidthTrack: UIViewRepresentable {
    @Binding var width: Double
    let scale: InkWidthScale

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.layoutDirection) private var layoutDirection

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UISlider {
        let slider = UISlider()
        slider.minimumValue = 0
        slider.maximumValue = 1
        slider.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        slider.isAccessibilityElement = false
        return slider
    }

    func updateUIView(_ slider: UISlider, context: Context) {
        context.coordinator.set = { width = $0 }
        context.coordinator.get = { width }
        context.coordinator.scale = scale
        if !slider.isTracking { slider.value = Float(scale.position(of: width)) }
        slider.isEnabled = isEnabled
        slider.semanticContentAttribute = layoutDirection == .rightToLeft ? .forceRightToLeft : .forceLeftToRight
        let track = Self.track(UIColor(isEnabled ? WidthSliderTokens.track(colors) : WidthSliderTokens.disabled(colors)),
                               tick: UIColor(WidthSliderTokens.tick(colors)), minor: UIColor(WidthSliderTokens.tickMinor(colors)))
        slider.setMinimumTrackImage(track, for: .normal)
        slider.setMaximumTrackImage(track, for: .normal)
        let thumb = Self.thumb(UIColor(isEnabled ? WidthSliderTokens.thumb(colors) : WidthSliderTokens.disabled(colors)),
                               halo: UIColor(WidthSliderTokens.halo(colors)))
        slider.setThumbImage(thumb, for: .normal)
        slider.setThumbImage(thumb, for: .highlighted)
    }

    /// A 4 pt track with a major tick at each end and minor ticks between; the same image on both sides of the thumb.
    static func track(_ fill: UIColor, tick: UIColor, minor: UIColor) -> UIImage {
        let size = CGSize(width: 21, height: 12)
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            fill.setFill()
            UIBezierPath(roundedRect: CGRect(x: 0, y: 4, width: size.width, height: 4), cornerRadius: 2).fill()
            minor.setFill(); UIRectFill(CGRect(x: 10, y: 2, width: 1, height: 8))
            tick.setFill(); UIRectFill(CGRect(x: 0, y: 0, width: 1, height: 12))
        }
        return image.resizableImage(withCapInsets: UIEdgeInsets(top: 0, left: 3, bottom: 0, right: 3), resizingMode: .tile)
    }

    /// The 4 by 36 pt bar thumb in its halo ring.
    static func thumb(_ bar: UIColor, halo: UIColor) -> UIImage {
        let size = CGSize(width: 20, height: 40)
        return UIGraphicsImageRenderer(size: size).image { _ in
            halo.setStroke()
            let ring = UIBezierPath(roundedRect: CGRect(x: 1, y: 1, width: 18, height: 38), cornerRadius: 9)
            ring.lineWidth = 2; ring.stroke()
            bar.setFill()
            UIBezierPath(roundedRect: CGRect(x: 8, y: 2, width: 4, height: 36), cornerRadius: 2).fill()
        }.withRenderingMode(.alwaysOriginal)
    }

    @MainActor
    final class Coordinator: NSObject {
        var set: (Double) -> Void = { _ in }
        var get: () -> Double = { 0 }
        var scale = InkWidthScale.of(.ballpoint)
        private let haptic = UISelectionFeedbackGenerator()

        @objc func changed(_ slider: UISlider) {
            let value = scale.snapped(scale.width(at: Double(slider.value)))
            guard value != get() else { return }
            set(value)
            haptic.selectionChanged()
        }
    }
}
#else
struct InkWidthTrack: View {
    @Binding var width: Double
    let scale: InkWidthScale

    var body: some View {
        Slider(value: Binding(get: { scale.position(of: width) }, set: { width = scale.snapped(scale.width(at: $0)) }))
    }
}
#endif

// MARK: Tool button

/// The tool button's look: icon, the chosen fill and 1.5 pt edge, and for pens the ink bar under the icon. Use it on a
/// Button (`.buttonStyle(.inkTool(ink:isSelected:))`) or on Draw with finger's Toggle (`.toggleStyle(.inkToolToggle)`).
public struct InkToolButtonStyle: ButtonStyle {
    let ink: Color?
    let isSelected: Bool

    public init(ink: Color? = nil, isSelected: Bool) {
        self.ink = ink
        self.isSelected = isSelected
    }

    public func makeBody(configuration: Configuration) -> some View {
        InkToolButtonBody(label: configuration.label, ink: ink, isSelected: isSelected, pressed: configuration.isPressed)
    }
}

public extension ButtonStyle where Self == InkToolButtonStyle {
    static func inkTool(ink: Color? = nil, isSelected: Bool) -> InkToolButtonStyle { InkToolButtonStyle(ink: ink, isSelected: isSelected) }
}

/// Draw with finger: an on/off tool button before Undo; on, it has the chosen tool's fill and edge.
public struct InkToolToggleStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: { configuration.label }
            .buttonStyle(InkToolButtonStyle(isSelected: configuration.isOn))
            .accessibilityAddTraits(.isToggle)
    }
}

public extension ToggleStyle where Self == InkToolToggleStyle {
    static var inkToolToggle: InkToolToggleStyle { InkToolToggleStyle() }
}

struct InkToolButtonBody<Label: View>: View {
    let label: Label
    let ink: Color?
    let isSelected: Bool
    let pressed: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    static func look(isSelected: Bool, enabled: Bool, _ c: Tokens.Color) -> (icon: Color, fill: Color?, edge: Color?) {
        if !enabled { return (ToolButtonTokens.disabled(c), nil, nil) }
        return isSelected ? (ToolButtonTokens.selectedIcon(c), ToolButtonTokens.selectedFill(c), ToolButtonTokens.selectedEdge(c))
            : (ToolButtonTokens.icon(c), nil, nil)
    }

    var body: some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        let look = Self.look(isSelected: isSelected, enabled: isEnabled, colors)
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        VStack(spacing: 3) {
            label
                .labelStyle(.iconOnly)
                .font(.title3)
                .foregroundStyle(look.icon)
                .offset(y: isSelected && motion.moves ? -2 : 0)
            if let ink {
                Capsule().fill(ink)
                    .overlay(Capsule().strokeBorder(ToolButtonTokens.inkEdge(colors), lineWidth: 1))
                    .frame(width: 20, height: 4)
                    .opacity(isEnabled ? 1 : 0.4)
            }
        }
        .frame(width: motion.hitTarget, height: motion.hitTarget)
        .background { if let fill = look.fill { shape.fill(fill) } }
        .overlay { if let edge = look.edge { shape.strokeBorder(edge, lineWidth: 1.5) } }
        .contentShape(shape)
        .scaleEffect(pressed && motion.moves ? 0.94 : 1)
        .animation(motion.movement(Tokens.Motion.select), value: pressed)
        .animation(motion.change(Tokens.Motion.select), value: isSelected)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .modifier(InkFocusRing(shape: shape, color: ToolButtonTokens.focus(colors), isFocused: isFocused))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: Quick palette

/// One plate of the Quick palette.
public struct InkPaletteItem: Identifiable {
    public let id: String
    let label: Text
    let systemImage: String
    let ink: Color?
    let isCurrent: Bool
    let isEnabled: Bool

    public init(_ id: String, label: Text, systemImage: String, ink: Color? = nil, isCurrent: Bool = false, isEnabled: Bool = true) {
        self.id = id
        self.label = label
        self.systemImage = systemImage
        self.ink = ink
        self.isCurrent = isCurrent
        self.isEnabled = isEnabled
    }
}

/// The ring of tools around the pen tip (the last six pens, eraser, lasso, color picker, undo), opened by the Apple
/// Pencil Pro squeeze. Fill the canvas with it: a tap on a plate picks it, a tap elsewhere or Escape closes it. Near
/// an edge the ring moves inward so every plate shows. VoiceOver reads the plates in ring order.
public struct InkQuickPalette: View {
    private let items: [InkPaletteItem]
    private let tip: CGPoint
    private let label: Text
    private let onPick: (String) -> Void
    private let onClose: () -> Void

    static let radius: CGFloat = 78
    static let plate: CGFloat = 44

    @Environment(\.inkColors) private var colors
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink
    @State private var open = false

    public init(_ items: [InkPaletteItem], tip: CGPoint, label: Text, onPick: @escaping (String) -> Void, onClose: @escaping () -> Void) {
        self.items = items
        self.tip = tip
        self.label = label
        self.onPick = onPick
        self.onClose = onClose
    }

    /// The ring's middle: the tip, moved inward so the whole ring is inside `bounds`.
    static func center(tip: CGPoint, in bounds: CGSize, radius: CGFloat = radius, plate: CGFloat = plate) -> CGPoint {
        let reach = radius + plate / 2 + 4
        func clamp(_ v: CGFloat, _ size: CGFloat) -> CGFloat { size < 2 * reach ? size / 2 : min(max(v, reach), size - reach) }
        return CGPoint(x: clamp(tip.x, bounds.width), y: clamp(tip.y, bounds.height))
    }

    /// The plates' places, from the top, clockwise.
    static func places(count: Int, around center: CGPoint, radius: CGFloat = radius) -> [CGPoint] {
        (0..<count).map { i in
            let angle = -Double.pi / 2 + 2 * Double.pi * Double(i) / Double(max(count, 1))
            return CGPoint(x: center.x + radius * CGFloat(cos(angle)), y: center.y + radius * CGFloat(sin(angle)))
        }
    }

    public var body: some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        GeometryReader { proxy in
            let center = Self.center(tip: tip, in: proxy.size)
            let places = Self.places(count: items.count, around: center)
            ZStack {
                Color.clear.contentShape(Rectangle()).onTapGesture(perform: onClose).accessibilityHidden(true)
                Circle().fill(QuickPaletteTokens.tip(colors)).frame(width: 8, height: 8).position(center).accessibilityHidden(true)
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    InkPalettePlate(item: item) { onPick(item.id) }
                        .position(open || !motion.moves ? places[index] : center)
                        .opacity(open ? 1 : 0)
                        .animation(motion.change(Tokens.Motion.select)?.delay(motion.moves ? Tokens.Motion.stagger * Double(index) : 0),
                                   value: open)
                        .accessibilityValue(Text("\(index + 1) of \(items.count)"))
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
        .accessibilityAction(.escape, onClose)
        .onAppear { open = true }
    }
}

private struct InkPalettePlate: View {
    let item: InkPaletteItem
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(item.isCurrent ? QuickPaletteTokens.current(colors) : QuickPaletteTokens.item(colors))
                    .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
                Circle().strokeBorder(item.isCurrent ? QuickPaletteTokens.currentRing(colors) : QuickPaletteTokens.edge(colors),
                                      lineWidth: item.isCurrent ? 2 : 1)
                VStack(spacing: 2) {
                    Image(systemName: item.systemImage).font(.body)
                        .foregroundStyle(!item.isEnabled ? QuickPaletteTokens.disabled(colors)
                                         : item.isCurrent ? QuickPaletteTokens.currentIcon(colors) : QuickPaletteTokens.icon(colors))
                    if let ink = item.ink {
                        Capsule().fill(ink).overlay(Capsule().strokeBorder(QuickPaletteTokens.inkEdge(colors), lineWidth: 0.5))
                            .frame(width: 16, height: 3)
                    }
                }
            }
            .frame(width: InkQuickPalette.plate, height: InkQuickPalette.plate)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!item.isEnabled)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityLabel(item.label)
        .accessibilityAddTraits(item.isCurrent ? .isSelected : [])
    }
}
