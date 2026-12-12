// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Group 5 Canvas tools, batch B: Tool tray, Pen box, Color picker, Tool options panel and Lasso selection
// (design/elements/*.json). None has a usable system control (PKToolPicker, UIColorPickerViewController and
// PKLassoTool draw their own looks and can't take our pens, palettes or tokens), so these are our own views; the
// popovers and sheets around them stay the system's. The tray's pens are flat: a barrel in the page color with its
// edge and the ink on the tip (the owner's choice, 2026-11-24).

// MARK: Tool tray

/// The tip a flat pen is drawn with.
public enum InkPenTip: Sendable {
    case cone, nib, chisel, brush, block

    public static func of(_ pen: InkPen) -> InkPenTip {
        switch pen {
        case .ballpoint, .pencil: .cone
        case .fountain, .calligraphy: .nib
        case .highlighter, .tape: .chisel
        case .softPaint, .brush, .watercolor: .brush
        case .eraser: .block
        }
    }
}

/// A flat pen standing in the tray: the barrel, the band in the ink, and the tip in the ink.
struct InkFlatPen: Shape {
    let tip: InkPenTip
    var part: Part = .whole
    /// Drawn this far inside its frame, so its edge isn't cut at the frame.
    var inset: CGFloat = 0

    enum Part { case whole, band, tip }

    /// The share of the height taken by the tip and the band.
    static let tipShare: CGFloat = 0.28
    static let bandShare: CGFloat = 0.08

    func path(in frame: CGRect) -> Path {
        let rect = frame.insetBy(dx: inset, dy: inset)
        let w = rect.width, top = rect.minY
        let tipBottom = top + rect.height * Self.tipShare
        let bandBottom = tipBottom + rect.height * Self.bandShare
        var tipPath = Path()
        switch tip {
        case .cone:
            tipPath.move(to: CGPoint(x: rect.midX, y: top))
            tipPath.addLine(to: CGPoint(x: rect.maxX, y: tipBottom))
            tipPath.addLine(to: CGPoint(x: rect.minX, y: tipBottom))
        case .nib:
            tipPath.move(to: CGPoint(x: rect.midX, y: top))
            tipPath.addQuadCurve(to: CGPoint(x: rect.maxX, y: tipBottom), control: CGPoint(x: rect.maxX, y: top + rect.height * 0.12))
            tipPath.addLine(to: CGPoint(x: rect.minX, y: tipBottom))
            tipPath.addQuadCurve(to: CGPoint(x: rect.midX, y: top), control: CGPoint(x: rect.minX, y: top + rect.height * 0.12))
        case .chisel:
            tipPath.move(to: CGPoint(x: rect.minX + w * 0.15, y: top + rect.height * 0.04))
            tipPath.addLine(to: CGPoint(x: rect.maxX - w * 0.15, y: top))
            tipPath.addLine(to: CGPoint(x: rect.maxX, y: tipBottom))
            tipPath.addLine(to: CGPoint(x: rect.minX, y: tipBottom))
        case .brush:
            tipPath.move(to: CGPoint(x: rect.midX, y: top))
            tipPath.addQuadCurve(to: CGPoint(x: rect.maxX, y: tipBottom), control: CGPoint(x: rect.maxX + w * 0.1, y: top + rect.height * 0.16))
            tipPath.addLine(to: CGPoint(x: rect.minX, y: tipBottom))
            tipPath.addQuadCurve(to: CGPoint(x: rect.midX, y: top), control: CGPoint(x: rect.minX - w * 0.1, y: top + rect.height * 0.16))
        case .block:
            tipPath.addRoundedRect(in: CGRect(x: rect.minX, y: top, width: w, height: tipBottom - top), cornerSize: CGSize(width: 3, height: 3))
        }
        tipPath.closeSubpath()
        switch part {
        case .tip:
            return tipPath
        case .band:
            return Path(CGRect(x: rect.minX, y: tipBottom, width: w, height: bandBottom - tipBottom))
        case .whole:
            var path = tipPath
            path.addRoundedRect(in: CGRect(x: rect.minX, y: tipBottom, width: w, height: rect.maxY - tipBottom),
                                cornerSize: CGSize(width: 3, height: 3))
            return path
        }
    }
}

/// One pen in the floating tray, drawn flat; the chosen one stands 16 pt higher. Tap the chosen pen again for its
/// pen box. VoiceOver: "Ballpoint pen, black, selected".
public struct InkTrayPen: View {
    private let pen: InkPen
    private let ink: Color
    private let label: Text
    private let isSelected: Bool
    private let action: () -> Void

    static let size = CGSize(width: 22, height: 64)
    static let raise: CGFloat = 16

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    /// - Parameter label: the pen and its ink, "Ballpoint pen, black".
    public init(_ pen: InkPen, ink: Color, label: Text, isSelected: Bool, action: @escaping () -> Void) {
        self.pen = pen
        self.ink = ink
        self.label = label
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        Button(action: action) {
            InkFlatPenFace(tip: .of(pen), ink: pen == .eraser ? nil : ink, enabled: isEnabled)
                .frame(width: Self.size.width, height: Self.size.height)
                .offset(y: isSelected ? 0 : Self.raise)
                .frame(width: Tokens.Size.hitTarget, height: Self.size.height, alignment: .top)
                .clipped()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(motion.moves ? Tokens.Motion.select.animation : motion.change(Tokens.Motion.select), value: isSelected)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { label }
    }
}

/// The flat pen's parts: the barrel in the page color with its edge, the band and tip in the ink.
struct InkFlatPenFace: View {
    let tip: InkPenTip
    let ink: Color?
    let enabled: Bool

    @Environment(\.inkColors) private var colors

    var body: some View {
        ZStack {
            InkFlatPen(tip: tip).fill(enabled ? ToolTrayTokens.barrel(colors) : ToolTrayTokens.disabled(colors).opacity(0.15))
            if let ink, enabled {
                InkFlatPen(tip: tip, part: .tip).fill(ink)
                InkFlatPen(tip: tip, part: .band).fill(ink)
            }
            InkFlatPen(tip: tip, inset: 0.5).stroke(enabled ? ToolTrayTokens.penEdge(colors) : ToolTrayTokens.disabled(colors), lineWidth: 1)
        }
    }
}

/// A tool in the tray that isn't a pen (lasso, ruler): its icon on a plate, raised when chosen like the pens.
public struct InkTrayPlate: View {
    private let systemImage: String
    private let label: Text
    private let isSelected: Bool
    private let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(_ label: Text, systemImage: String, isSelected: Bool, action: @escaping () -> Void) {
        self.label = label
        self.systemImage = systemImage
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.body)
                .foregroundStyle(!isEnabled ? ToolTrayTokens.disabled(colors) : isSelected ? ToolTrayTokens.selectedIcon(colors) : ToolTrayTokens.lasso(colors))
                .frame(width: 26, height: 40)
                .background(shape.fill(isSelected ? ToolTrayTokens.selectedFill(colors) : ToolTrayTokens.plate(colors)))
                .overlay(shape.strokeBorder(isSelected ? ToolTrayTokens.selectedEdge(colors) : ToolTrayTokens.penEdge(colors), lineWidth: isSelected ? 1.5 : 1))
                .offset(y: isSelected ? 0 : InkTrayPen.raise)
                .frame(width: Tokens.Size.hitTarget, height: InkTrayPen.size.height, alignment: .top)
                .clipped()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// An icon button at the tray's end: the color wheel, More tools.
public struct InkTrayIcon: View {
    private let systemImage: String
    private let label: Text
    private let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(_ label: Text, systemImage: String, action: @escaping () -> Void) {
        self.label = label
        self.systemImage = systemImage
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: systemImage).font(.title3)
                .foregroundStyle(isEnabled ? ToolTrayTokens.icon(colors) : ToolTrayTokens.disabled(colors))
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityShowsLargeContentViewer { label }
    }
}

/// The floating tray under the page: its fill (Liquid Glass on iOS 26, solid with its edge otherwise and under
/// Reduce Transparency), holding the pens, the colors and the icons. VoiceOver: "Tools, toolbar".
public struct InkToolTray<Content: View>: View {
    private let label: Text
    private let content: Content

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency
    @Environment(\.inkReduceTransparency) private var appReduceTransparency
    @Environment(\.inkReduceTransparencyOff) private var appTransparencyOff
    /// The system's Reduce Transparency, or Inkstead's own On / Off (flow 8): the solid token instead of glass.
    private var reduceTransparency: Bool {
        InkAccessibilityChoice.resolve(system: systemReduceTransparency, on: appReduceTransparency, off: appTransparencyOff)
    }
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    public init(_ label: Text, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    static func solid(reduceTransparency: Bool, increasedContrast: Bool, eink: Bool) -> Bool {
        if reduceTransparency || increasedContrast || eink { return true }
        if #available(iOS 26, macOS 26, *) { return false }
        return true
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        let increased = contrast == .increased
        let row = HStack(alignment: .bottom, spacing: 0) { content }
            .padding(.horizontal, Tokens.Spacing.s3)
            .padding(.top, Tokens.Spacing.s1)
            .clipShape(shape)
        Group {
            if Self.solid(reduceTransparency: reduceTransparency, increasedContrast: increased, eink: eink) {
                row
                    .background(shape.fill(ToolTrayTokens.fill(colors)).shadow(color: .black.opacity(eink ? 0 : 0.1), radius: 18, y: 10))
                    .overlay(shape.strokeBorder(ToolTrayTokens.edge(colors), lineWidth: increased || eink ? 2 : 1))
            } else {
                glass(row, shape)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private func glass(_ row: some View, _ shape: some Shape) -> some View {
        if #available(iOS 26, macOS 26, *) {
            row.glassEffect(LumenGlass.glass(dark: scheme == .dark, fill: ToolTrayTokens.fill(colors)), in: shape)
        } else {
            row.background(shape.fill(ToolTrayTokens.fill(colors)))
        }
    }
}

/// A thin divider between the tray's groups.
public struct InkTrayDivider: View {
    @Environment(\.inkColors) private var colors

    public init() {}

    public var body: some View {
        Rectangle().fill(ToolTrayTokens.muted(colors)).frame(width: 1, height: 28)
            .padding(.horizontal, Tokens.Spacing.s2).padding(.bottom, 8)
            .accessibilityHidden(true)
    }
}

// MARK: Pen box

/// One saved pen: its name, type and width, and how it draws.
public struct InkPenPreset: Identifiable, Sendable {
    public let id: String
    let name: String
    let kind: String
    let pen: InkPen
    let ink: Color
    let width: Double

    /// - Parameter kind: "Fountain · 0.7".
    public init(_ id: String, name: String, kind: String, pen: InkPen, ink: Color, width: Double) {
        self.id = id
        self.name = name
        self.kind = kind
        self.pen = pen
        self.ink = ink
        self.width = width
    }
}

/// A named group of saved pens (Ink, Sketch, Brushes).
public struct InkPenGroup: Identifiable, Sendable {
    public let id: String
    let name: String
    let presets: [InkPenPreset]

    public init(_ id: String, name: String, presets: [InkPenPreset]) {
        self.id = id
        self.name = name
        self.presets = presets
    }
}

/// The saved pens in their groups: a tile per pen with a stroke in it, its name and kind; the pen in hand has the
/// selected fill and edge. + saves the pen in hand; Move left and Move right are VoiceOver actions (and dragging).
/// VoiceOver: "Blue, fountain pen, 0.7 millimeters, selected, Ink group".
public struct InkPenBox: View {
    private let groups: [InkPenGroup]
    private let selection: String?
    private let addLabel: Text
    private let canAdd: Bool
    private let moveLabels: (left: Text, right: Text)
    private let onChoose: (String) -> Void
    private let onAdd: (String) -> Void
    private let onMove: (String, Int) -> Void

    @Environment(\.inkColors) private var colors

    /// - Parameter onMove: a preset and the step (-1 left, +1 right).
    public init(
        groups: [InkPenGroup], selection: String?, addLabel: Text, canAdd: Bool, moveLeft: Text, moveRight: Text,
        onChoose: @escaping (String) -> Void, onAdd: @escaping (String) -> Void, onMove: @escaping (String, Int) -> Void
    ) {
        self.groups = groups
        self.selection = selection
        self.addLabel = addLabel
        self.canAdd = canAdd
        moveLabels = (moveLeft, moveRight)
        self.onChoose = onChoose
        self.onAdd = onAdd
        self.onMove = onMove
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            ForEach(groups) { group in
                Text(verbatim: group.name).font(.footnote.weight(.semibold)).foregroundStyle(PenBoxTokens.label(colors))
                    .accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: Tokens.Spacing.s2)], spacing: Tokens.Spacing.s2) {
                    ForEach(group.presets) { preset in
                        InkPenTile(preset: preset, isSelected: selection == preset.id) { onChoose(preset.id) }
                            .accessibilityHint(Text(verbatim: group.name))
                            .accessibilityAction(named: moveLabels.left) { onMove(preset.id, -1) }
                            .accessibilityAction(named: moveLabels.right) { onMove(preset.id, 1) }
                    }
                    InkPenAddTile(label: addLabel) { onAdd(group.id) }.disabled(!canAdd)
                }
            }
        }
    }
}

struct InkPenTile: View {
    let preset: InkPenPreset
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                InkStrokeSample(ink: preset.ink, width: preset.width, pen: preset.pen).frame(height: 22)
                Text(verbatim: preset.name).font(.footnote.weight(.semibold)).lineLimit(1)
                    .foregroundStyle(isSelected ? PenBoxTokens.selectedText(colors) : PenBoxTokens.name(colors))
                Text(verbatim: preset.kind).font(.caption2).lineLimit(1)
                    .foregroundStyle(isSelected ? PenBoxTokens.selectedText(colors) : PenBoxTokens.kind(colors))
            }
            .padding(Tokens.Spacing.s2)
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            .background(shape.fill(isSelected ? PenBoxTokens.selectedFill(colors) : PenBoxTokens.tile(colors)))
            .overlay(shape.strokeBorder(isSelected ? PenBoxTokens.selectedEdge(colors) : PenBoxTokens.tileEdge(colors), lineWidth: isSelected ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(InkTileButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(preset.name), \(preset.kind)"))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

struct InkPenAddTile: View {
    let label: Text
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        Button(action: action) {
            Image(systemName: "plus").font(.title3.weight(.semibold))
                .foregroundStyle(isEnabled ? PenBoxTokens.add(colors) : PenBoxTokens.disabled(colors))
                .frame(maxWidth: .infinity, minHeight: 76)
                .overlay(shape.strokeBorder(isEnabled ? PenBoxTokens.tileEdge(colors) : PenBoxTokens.disabled(colors),
                                            style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// A short stroke in a pen's ink and width (millimeters on screen, kept to its band).
public struct InkStrokeSample: View {
    private let ink: Color
    private let width: Double
    private let pen: InkPen

    public init(ink: Color, width: Double, pen: InkPen) {
        self.ink = ink
        self.width = width
        self.pen = pen
    }

    public var body: some View {
        let line = min(max(CGFloat(width) * 72 / 25.4, 1), 14)
        InkSampleCurve()
            .stroke(ink.opacity(pen == .highlighter ? 0.5 : 1),
                    style: StrokeStyle(lineWidth: line, lineCap: pen == .highlighter ? .butt : .round, lineJoin: .round))
            .padding(.horizontal, line / 2 + 2)
            .accessibilityHidden(true)
    }
}

/// A gentle wave across its box.
struct InkSampleCurve: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY + rect.height * 0.2))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.midY - rect.height * 0.2),
                      control1: CGPoint(x: rect.minX + rect.width * 0.35, y: rect.minY - rect.height * 0.3),
                      control2: CGPoint(x: rect.minX + rect.width * 0.65, y: rect.maxY + rect.height * 0.3))
        return path
    }
}

// MARK: Color picker

/// A color with its opacity, in sRGB, 0…1.
public struct InkRGBA: Equatable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha) }

    /// From hue, saturation and brightness, 0…1.
    public static func hsb(_ h: Double, _ s: Double, _ b: Double, alpha: Double = 1) -> InkRGBA {
        let h6 = (h.truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1) * 6
        let c = b * s, x = c * (1 - abs(h6.truncatingRemainder(dividingBy: 2) - 1)), m = b - c
        let (r, g, bl): (Double, Double, Double) = switch Int(h6) {
        case 0: (c, x, 0)
        case 1: (x, c, 0)
        case 2: (0, c, x)
        case 3: (0, x, c)
        case 4: (x, 0, c)
        default: (c, 0, x)
        }
        return InkRGBA(red: r + m, green: g + m, blue: bl + m, alpha: alpha)
    }

    /// Hue, saturation and brightness, 0…1.
    public var hsb: (h: Double, s: Double, b: Double) {
        let mx = max(red, green, blue), mn = min(red, green, blue), d = mx - mn
        var h = 0.0
        if d > 0 {
            if mx == red { h = ((green - blue) / d).truncatingRemainder(dividingBy: 6) }
            else if mx == green { h = (blue - red) / d + 2 }
            else { h = (red - green) / d + 4 }
            h /= 6
            if h < 0 { h += 1 }
        }
        return (h, mx == 0 ? 0 : d / mx, mx)
    }

    /// "#RRGGBBAA".
    public var hex: String {
        let v = [red, green, blue, alpha].map { Int(($0 * 255).rounded()) }
        return String(format: "#%02X%02X%02X%02X", v[0], v[1], v[2], v[3])
    }
}

/// A named color of a palette.
public struct InkNamedColor: Identifiable, Sendable {
    public var id: String { name }
    let name: String
    let rgba: InkRGBA
    let isHighlighter: Bool

    public init(_ name: String, _ rgba: InkRGBA, isHighlighter: Bool = false) {
        self.name = name
        self.rgba = rgba
        self.isHighlighter = isHighlighter
    }
}

/// The full choice of color for the pen in hand: the eyedropper, Palette, Spectrum and Sliders tabs, opacity and the
/// recent colors. The chosen color goes to the pen at once. Put it in the system popover (iPad) or sheet (iPhone).
public struct InkColorPicker: View {
    public enum Tab: Int, CaseIterable, Sendable { case palette, spectrum, sliders }

    @Binding private var color: InkRGBA
    private let eyedropper: Binding<Bool>?
    private let title: Text
    private let palette: [InkNamedColor]
    private let recent: [InkNamedColor]
    private let labels: Labels
    private let showsOpacity: Bool
    @State private var tab: Tab = .palette

    @Environment(\.inkColors) private var colors

    /// The picker's words.
    public struct Labels {
        let tabs: [Text]
        let eyedropper: Text
        let opacity: Text
        let recent: Text
        let red: Text, green: Text, blue: Text
        let spectrum: Text

        public init(tabs: [Text], eyedropper: Text, opacity: Text, recent: Text, red: Text, green: Text, blue: Text, spectrum: Text) {
            self.tabs = tabs
            self.eyedropper = eyedropper
            self.opacity = opacity
            self.recent = recent
            self.red = red
            self.green = green
            self.blue = blue
            self.spectrum = spectrum
        }
    }

    /// - Parameters:
    ///   - eyedropper: on while the eyedropper picks from the page; nil leaves it out (no page to pick from).
    ///   - showsOpacity: false where the screen has its own opacity control (the pen box).
    public init(color: Binding<InkRGBA>, eyedropper: Binding<Bool>?, title: Text, palette: [InkNamedColor], recent: [InkNamedColor],
                showsOpacity: Bool = true, labels: Labels) {
        _color = color
        self.showsOpacity = showsOpacity
        self.eyedropper = eyedropper
        self.title = title
        self.palette = palette
        self.recent = recent
        self.labels = labels
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack {
                title.font(.headline).foregroundStyle(ColorPickerTokens.title(colors)).accessibilityAddTraits(.isHeader)
                Spacer()
                if let eyedropper {
                    Toggle(isOn: eyedropper) { Label { labels.eyedropper } icon: { Image(systemName: "eyedropper") } }
                        .toggleStyle(InkColorPickerToggleStyle())
                }
            }
            InkPickerTabs(selection: $tab, labels: labels.tabs)
            Group {
                switch tab {
                case .palette: InkPaletteGrid(color: $color, colors: palette)
                case .spectrum: InkSpectrum(color: $color, label: labels.spectrum).frame(height: 160)
                case .sliders: InkRGBSliders(color: $color, labels: (labels.red, labels.green, labels.blue))
                }
            }
            .transition(.opacity)
            if showsOpacity {
                InkSlider(labels.opacity, value: $color.alpha, in: 0.1...1,
                          valueText: Text(color.alpha, format: .percent.precision(.fractionLength(0))))
            }
            if !recent.isEmpty {
                labels.recent.font(.footnote.weight(.semibold)).foregroundStyle(ColorPickerTokens.label(colors))
                InkPaletteGrid(color: $color, colors: recent)
            }
        }
        .padding(Tokens.Spacing.s4)
    }
}

/// The color wheel at the end of a row of swatches: a ringed wheel that opens the Color picker in the system popover
/// (a sheet on iPhone). The chosen color goes to the binding at once. VoiceOver: "Color wheel, button".
public struct InkColorWell: View {
    @Binding private var color: InkRGBA
    private let label: Text
    private let title: Text
    private let palette: [InkNamedColor]
    private let recent: [InkNamedColor]
    private let labels: InkColorPicker.Labels
    private let showsOpacity: Bool
    @State private var isOpen = false

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(_ label: Text, color: Binding<InkRGBA>, title: Text, palette: [InkNamedColor], recent: [InkNamedColor] = [],
                showsOpacity: Bool = true, labels: InkColorPicker.Labels) {
        _color = color
        self.showsOpacity = showsOpacity
        self.label = label
        self.title = title
        self.palette = palette
        self.recent = recent
        self.labels = labels
    }

    public var body: some View {
        Button {
            isOpen = true
        } label: {
            ZStack {
                Circle().fill(AngularGradient(
                    colors: [Tokens.Ink.inkRed, Tokens.Ink.inkOrange, Tokens.Ink.hlYellow, Tokens.Ink.inkGreen,
                             Tokens.Ink.inkLightBlue, Tokens.Ink.inkPurple, Tokens.Ink.inkRed],
                    center: .center))
                Circle().fill(ToolTrayTokens.fill(colors)).padding(9)
                Circle().strokeBorder(isEnabled ? ToolTrayTokens.swatchRing(colors) : ToolTrayTokens.disabled(colors), lineWidth: 1)
            }
            .frame(width: 30, height: 30)
            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(InkPressButtonStyle())
        .accessibilityLabel(label)
        .accessibilityShowsLargeContentViewer { label }
        .popover(isPresented: $isOpen) {
            InkColorPicker(color: $color, eyedropper: nil, title: title, palette: palette, recent: recent,
                           showsOpacity: showsOpacity, labels: labels)
                .frame(minWidth: 320)
                // The popover is as tall as the picker (no empty band above the title); as a sheet, it sits at the top.
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxHeight: .infinity, alignment: .top)
                .presentationDetents([.medium, .large])
        }
    }
}

/// The eyedropper: on, it has the chosen fill and edge.
private struct InkColorPickerToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        InkColorPickerToggleBody(configuration: configuration)
    }
}

private struct InkColorPickerToggleBody: View {
    let configuration: ToggleStyleConfiguration

    @Environment(\.inkColors) private var colors

    var body: some View {
        let on = configuration.isOn
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        Button { configuration.isOn.toggle() } label: {
            configuration.label.labelStyle(.iconOnly)
                .foregroundStyle(on ? ColorPickerTokens.onIcon(colors) : ColorPickerTokens.icon(colors))
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .background { if on { shape.fill(ColorPickerTokens.onFill(colors)) } }
                .overlay { if on { shape.strokeBorder(ColorPickerTokens.onEdge(colors), lineWidth: 1.5) } }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
    }
}

/// Palette, Spectrum, Sliders: the sunken track with the raised thumb and its edge.
struct InkPickerTabs<T: RawRepresentable & CaseIterable & Hashable>: View where T.RawValue == Int, T.AllCases: RandomAccessCollection {
    @Binding var selection: T
    let labels: [Text]

    @Environment(\.inkColors) private var colors

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        HStack(spacing: 0) {
            ForEach(Array(T.allCases.enumerated()), id: \.offset) { index, item in
                let chosen = item == selection
                Button { selection = item } label: {
                    (index < labels.count ? labels[index] : Text(verbatim: "\(index)"))
                        .font(.footnote.weight(chosen ? .semibold : .regular))
                        .foregroundStyle(chosen ? ColorPickerTokens.title(colors) : ColorPickerTokens.label(colors))
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background { if chosen { shape.fill(ColorPickerTokens.thumb(colors)) } }
                        .overlay { if chosen { shape.strokeBorder(ColorPickerTokens.tabEdge(colors), lineWidth: 1) } }
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? [.isSelected] : [])
                .accessibilityValue(Text("\(index + 1) of \(T.allCases.count)"))
            }
        }
        .padding(2)
        .background(shape.fill(ColorPickerTokens.track(colors)))
    }
}

/// The palette's swatches in an even grid; highlighter colors are square.
struct InkPaletteGrid: View {
    @Binding var color: InkRGBA
    let colors: [InkNamedColor]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 0)], spacing: 0) {
            ForEach(Array(colors.enumerated()), id: \.offset) { index, item in
                let chosen = item.rgba.red == color.red && item.rgba.green == color.green && item.rgba.blue == color.blue
                InkSwatch(item.rgba.color, name: Text(verbatim: item.name), shape: item.isHighlighter ? .highlighter : .pen,
                          isSelected: chosen, position: Text("\(index + 1) of \(colors.count)")) {
                    color = InkRGBA(red: item.rgba.red, green: item.rgba.green, blue: item.rgba.blue, alpha: color.alpha)
                }
            }
        }
    }
}

/// The spectrum field: hue across, brightness down at full saturation, with its marker. Dragging picks as it moves.
struct InkSpectrum: View {
    @Binding var color: InkRGBA
    let label: Text

    @Environment(\.inkColors) private var colors

    /// The color at a place in the field, 0…1 each way: hue across, then white to the hue to black down.
    static func color(at point: CGPoint, alpha: Double) -> InkRGBA {
        let x = min(max(Double(point.x), 0), 1), y = min(max(Double(point.y), 0), 1)
        return y < 0.5 ? .hsb(x, y * 2, 1, alpha: alpha) : .hsb(x, 1, 1 - (y - 0.5) * 2, alpha: alpha)
    }

    /// Where a color sits in the field.
    static func place(of color: InkRGBA) -> CGPoint {
        let (h, s, b) = color.hsb
        return CGPoint(x: h, y: b >= 0.999 ? s / 2 : 0.5 + (1 - b) / 2)
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let place = Self.place(of: color)
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: (0...6).map { Color(hue: Double($0) / 6, saturation: 1, brightness: 1) }, startPoint: .leading, endPoint: .trailing)
                LinearGradient(stops: [.init(color: .white, location: 0), .init(color: .white.opacity(0), location: 0.5),
                                       .init(color: .black.opacity(0), location: 0.5), .init(color: .black, location: 1)],
                               startPoint: .top, endPoint: .bottom)
                Circle().fill(color.color.opacity(1)).frame(width: 22, height: 22)
                    .overlay(Circle().strokeBorder(ColorPickerTokens.ring(colors), lineWidth: 3))
                    .overlay(Circle().strokeBorder(ColorPickerTokens.chosen(colors), lineWidth: 1))
                    .position(x: place.x * size.width, y: place.y * size.height)
                    .accessibilityHidden(true)
            }
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                color = Self.color(at: CGPoint(x: value.location.x / max(size.width, 1), y: value.location.y / max(size.height, 1)), alpha: color.alpha)
            })
        }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(Text(verbatim: color.hex.dropLast(2).description))
        .accessibilityAdjustableAction { direction in
            var (h, s, b) = color.hsb
            h = (h + (direction == .increment ? 1.0 / 24 : -1.0 / 24) + 1).truncatingRemainder(dividingBy: 1)
            if s == 0 { s = 1; b = 1 }
            color = .hsb(h, s, b, alpha: color.alpha)
        }
    }
}

/// Red, green and blue as Sliders, 0…255.
struct InkRGBSliders: View {
    @Binding var color: InkRGBA
    let labels: (Text, Text, Text)

    var body: some View {
        VStack(spacing: Tokens.Spacing.s2) {
            slider(labels.0, \.red)
            slider(labels.1, \.green)
            slider(labels.2, \.blue)
        }
    }

    private func slider(_ label: Text, _ key: WritableKeyPath<InkRGBA, Double>) -> some View {
        let binding = Binding<Double>(get: { (color[keyPath: key] * 255).rounded() }, set: { color[keyPath: key] = $0 / 255 })
        return InkSlider(label, value: binding, in: 0...255, step: 1)
    }
}

// MARK: Tool options panel

/// The options of the chosen tool in one card: its title, then the rows. Put it in the system popover (iPad) or sheet
/// (iPhone); `.inkToolOptionsPresentation()` gives the presentation its fill.
public struct InkToolOptionsPanel<Content: View>: View {
    private let title: Text
    private let content: Content

    @Environment(\.inkColors) private var colors

    public init(_ title: Text, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            title.font(.headline).foregroundStyle(ToolOptionsPanelTokens.title(colors)).accessibilityAddTraits(.isHeader)
            content
        }
        .padding(Tokens.Spacing.s4)
        .foregroundStyle(ToolOptionsPanelTokens.text(colors))
    }
}

public extension View {
    /// The Tool options panel's presentation fill.
    func inkToolOptionsPresentation() -> some View {
        modifier(InkToolOptionsPresentation())
    }
}

private struct InkToolOptionsPresentation: ViewModifier {
    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        content.presentationBackground(ToolOptionsPanelTokens.fill(colors))
    }
}

/// Two or three choices in the panel (Whole stroke, Part): the track with the thumb and its edge.
public struct InkOptionsChoice<ID: Hashable>: View {
    @Binding private var selection: ID
    private let choices: [(ID, Text)]

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(selection: Binding<ID>, choices: [(ID, Text)]) {
        _selection = selection
        self.choices = choices
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        HStack(spacing: 0) {
            ForEach(Array(choices.enumerated()), id: \.offset) { index, choice in
                let chosen = choice.0 == selection
                Button { selection = choice.0 } label: {
                    choice.1.font(.footnote.weight(chosen ? .semibold : .regular))
                        .foregroundStyle(!isEnabled ? ToolOptionsPanelTokens.disabled(colors)
                                         : chosen ? ToolOptionsPanelTokens.title(colors) : ToolOptionsPanelTokens.label(colors))
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background { if chosen { shape.fill(ToolOptionsPanelTokens.thumb(colors)) } }
                        .overlay { if chosen { shape.strokeBorder(ToolOptionsPanelTokens.choiceEdge(colors), lineWidth: 1) } }
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .accessibilityValue(Text("\(index + 1) of \(choices.count)"))
            }
        }
        .padding(2)
        .background(shape.fill(ToolOptionsPanelTokens.track(colors)))
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// A row that toggles as a whole, with a check at its end (what the eraser erases). Unlike a task's Checkbox, where
/// only the box toggles, the whole row is the target. VoiceOver: "Pen ink, toggle button, on".
public struct InkOptionsCheckRow: View {
    private let title: Text
    private let systemImage: String?
    @Binding private var isOn: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(_ title: Text, systemImage: String? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.systemImage = systemImage
        _isOn = isOn
    }

    public var body: some View {
        Button { isOn.toggle() } label: {
            HStack(spacing: Tokens.Spacing.s3) {
                if let systemImage {
                    Image(systemName: systemImage).frame(width: 24).accessibilityHidden(true)
                }
                title
                Spacer(minLength: Tokens.Spacing.s2)
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isEnabled ? ToolOptionsPanelTokens.check(colors) : ToolOptionsPanelTokens.disabled(colors))
                    .opacity(isOn ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(isEnabled ? ToolOptionsPanelTokens.text(colors) : ToolOptionsPanelTokens.disabled(colors))
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityAddTraits(isOn ? [.isToggle, .isSelected] : .isToggle)
    }
}

/// Clear page: the panel's danger action at the end; it asks first (the caller shows the Dialog).
public struct InkOptionsDangerButton: View {
    private let title: Text
    private let action: () -> Void

    @Environment(\.inkColors) private var colors

    public init(_ title: Text, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    public var body: some View {
        Button(action: action) { title }
            .buttonStyle(InkTokenButtonStyle(fill: nil, label: ToolOptionsPanelTokens.danger(colors), disabledFill: nil,
                                             disabledLabel: ToolOptionsPanelTokens.disabled(colors), focus: ToolOptionsPanelTokens.focus(colors)))
    }
}

// MARK: Lasso selection

/// The handles of a selection box: the four corners, then the four sides.
public enum InkLassoHandle: Int, CaseIterable, Sendable {
    case topLeading, topTrailing, bottomTrailing, bottomLeading, top, trailing, bottom, leading

    /// Where the handle sits on `rect`.
    public func point(in rect: CGRect) -> CGPoint {
        switch self {
        case .topLeading: CGPoint(x: rect.minX, y: rect.minY)
        case .topTrailing: CGPoint(x: rect.maxX, y: rect.minY)
        case .bottomTrailing: CGPoint(x: rect.maxX, y: rect.maxY)
        case .bottomLeading: CGPoint(x: rect.minX, y: rect.maxY)
        case .top: CGPoint(x: rect.midX, y: rect.minY)
        case .trailing: CGPoint(x: rect.maxX, y: rect.midY)
        case .bottom: CGPoint(x: rect.midX, y: rect.maxY)
        case .leading: CGPoint(x: rect.minX, y: rect.midY)
        }
    }

    /// Corners keep proportions; sides stretch.
    public var keepsProportions: Bool { rawValue < 4 }
}

/// The rotation snapped to 15° steps (with a light haptic on each step in the canvas).
public func inkSnapRotation(_ degrees: Double) -> Double {
    (degrees / 15).rounded() * 15
}

/// What the lasso caught, drawn over the page in its overlay: the dashed outline (solid while transforming) with its
/// halo, eight handles, the rotate knob and the count chip. The canvas does the dragging; VoiceOver gets the count and
/// the Resize and Rotate adjustable actions.
public struct InkLassoSelection: View {
    private let rect: CGRect
    private let count: Text
    private let isTransforming: Bool
    private let activeHandle: InkLassoHandle?
    private let rotation: Double
    private let resizeLabel: Text
    private let rotateLabel: Text
    private let onResize: (Bool) -> Void
    private let onRotate: (Double) -> Void

    static let handle: CGFloat = 12
    static let stem: CGFloat = 24

    @Environment(\.inkColors) private var colors

    /// - Parameters:
    ///   - rect: the selection box in this view's coordinates.
    ///   - count: "14 strokes", or the size or angle while transforming.
    ///   - onResize: grow (true) or shrink (false) by a step, for VoiceOver.
    ///   - onRotate: the new angle, snapped to 15°, for VoiceOver.
    public init(rect: CGRect, count: Text, isTransforming: Bool = false, activeHandle: InkLassoHandle? = nil, rotation: Double = 0,
                resizeLabel: Text, rotateLabel: Text, onResize: @escaping (Bool) -> Void, onRotate: @escaping (Double) -> Void) {
        self.rect = rect
        self.count = count
        self.isTransforming = isTransforming
        self.activeHandle = activeHandle
        self.rotation = rotation
        self.resizeLabel = resizeLabel
        self.rotateLabel = rotateLabel
        self.onResize = onResize
        self.onRotate = onRotate
    }

    public var body: some View {
        let dash: [CGFloat] = isTransforming ? [] : [6, 4]
        ZStack(alignment: .topLeading) {
            Path(rect).stroke(LassoSelectionTokens.halo(colors), lineWidth: 3)
            Path(rect).stroke(LassoSelectionTokens.line(colors), style: StrokeStyle(lineWidth: 1.5, dash: dash))
            // The rotate knob on its stem above the top edge.
            Path { p in
                p.move(to: CGPoint(x: rect.midX, y: rect.minY))
                p.addLine(to: CGPoint(x: rect.midX, y: rect.minY - Self.stem))
            }
            .stroke(LassoSelectionTokens.line(colors), lineWidth: 1.5)
            knob.position(x: rect.midX, y: rect.minY - Self.stem)
            ForEach(InkLassoHandle.allCases, id: \.rawValue) { handle in
                let at = handle.point(in: rect)
                RoundedRectangle(cornerRadius: 3)
                    .fill(handle == activeHandle ? LassoSelectionTokens.handleActive(colors) : LassoSelectionTokens.handle(colors))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(LassoSelectionTokens.handleEdge(colors), lineWidth: 1.5))
                    .frame(width: Self.handle, height: Self.handle)
                    .position(at)
                    .accessibilityHidden(true)
            }
            count.font(.caption.weight(.semibold)).monospacedDigit()
                .foregroundStyle(LassoSelectionTokens.chipLabel(colors))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill(LassoSelectionTokens.chip(colors)))
                .fixedSize()
                .position(x: rect.midX, y: rect.maxY + 22)
                .accessibilityAddTraits(.updatesFrequently)
            // VoiceOver: Resize and Rotate as adjustable elements over the box.
            Color.clear.frame(width: rect.width, height: rect.height).position(x: rect.midX, y: rect.midY)
                .accessibilityElement()
                .accessibilityLabel(resizeLabel)
                .accessibilityAdjustableAction { onResize($0 == .increment) }
            Color.clear.frame(width: 44, height: 44).position(x: rect.midX, y: rect.minY - Self.stem)
                .accessibilityElement()
                .accessibilityLabel(rotateLabel)
                .accessibilityValue(Text("\(Int(rotation)) degrees"))
                .accessibilityAdjustableAction { onRotate(inkSnapRotation(rotation + ($0 == .increment ? 15 : -15))) }
        }
        .accessibilityElement(children: .contain)
    }

    private var knob: some View {
        Circle().fill(LassoSelectionTokens.handle(colors))
            .overlay(Circle().strokeBorder(LassoSelectionTokens.handleEdge(colors), lineWidth: 1.5))
            .overlay(Image(systemName: "arrow.clockwise").font(.system(size: 9, weight: .bold)).foregroundStyle(LassoSelectionTokens.handleEdge(colors)))
            .frame(width: 18, height: 18)
            .accessibilityHidden(true)
    }
}

/// The lasso while the pen draws the loop: the dashed outline along the path with its halo.
public struct InkLassoPath: View {
    private let points: [CGPoint]

    @Environment(\.inkColors) private var colors

    public init(_ points: [CGPoint]) {
        self.points = points
    }

    public var body: some View {
        let path = Path { p in
            guard let first = points.first else { return }
            p.move(to: first)
            for point in points.dropFirst() { p.addLine(to: point) }
        }
        ZStack {
            path.stroke(LassoSelectionTokens.halo(colors), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            path.stroke(LassoSelectionTokens.line(colors), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round, dash: [6, 4]))
        }
        .accessibilityHidden(true)
    }
}
