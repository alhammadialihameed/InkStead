// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The pen box (PEN-08, PEN-09): presets, pen type, width and color.
struct PenBoxView: View {
    @Bindable var model: NotebookEditorModel
    /// Shown as the panel above the floating tray rather than in a popover.
    var asPanel = false

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dismiss) private var dismiss

    private var pen: InkTool { model.tool.pen ?? model.lastPen }
    @Environment(\.colorScheme) private var scheme
    /// The current pen's color as shown on screen.
    private var penColor: Color {
        InkColor(hex: style.color)?.uiColor(scheme: scheme, colors: colors) ?? colors.onSurface
    }
    private var style: InkStyle { model.styles[pen] ?? model.activeStyleValue }
    /// The saved pen's name while it is edited.
    @State private var name = ""
    /// The system color well's own size: 36 pt on iOS 18, 28 on iOS 26.
    @State private var wellSize: CGFloat = 36
    @FocusState private var nameFocused: Bool

    var body: some View {
        if asPanel {
            // The panel above the floating tray (flow 2, Pen settings A2): 620
            // wide with 22 corners, raised and outlined like the tray.
            content
                .frame(width: 620)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(colors.surfaceRaised)
                        .shadow(color: .black.opacity(DisplaySettings.shared.eink ? 0 : 0.14), radius: 20, y: 16)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(colors.outline, lineWidth: 1)
                )
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("penBox")
        } else {
            ScrollView {
                content
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(minWidth: sizeClass == .regular ? 600 : nil, idealHeight: 420)
            .background(colors.surfaceRaised)
            .accessibilityIdentifier("penBox")
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            presetsRow
            Rectangle().fill(colors.surfaceSunken).frame(height: 1)
            typeRow
            if pen == .highlighter, model.hasInkTools {
                fillRow
            }
            widthRow
            colorRow
        }
        .padding(.horizontal, 18)
        .padding(.vertical, Tokens.Spacing.s4)
    }

    private var header: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Text("Pen box")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurface)
            Text("Tap to switch, hold to reorder")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .lineLimit(1)
            Spacer()
            // Deletes the chosen saved pen (flow 2, Pen settings A4).
            if model.activePreset != nil {
                Button {
                    withInkAnimation(Tokens.Motion.select) { model.deleteActivePreset() }
                } label: {
                    Image(systemName: "trash")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .frame(width: 36, height: 36)
                        // Tapped in 44 pt (HIG: Buttons), drawn as before.
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Delete this pen")
                .accessibilityIdentifier("penBox.delete")
            }
            Button {
                model.showsPenBox = false
                // The panel is part of the editor; only the popover is presented.
                if !asPanel { dismiss() }
            } label: {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(colors.surface))
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
    }

    private var presetsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.s2) {
                if model.presets.isEmpty {
                    Text("Save your favorite pen")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .padding(.horizontal, Tokens.Spacing.s2)
                }
                ForEach(model.presets) { preset in
                    PresetButton(preset: preset, isSelected: model.activePresetID == preset.id) {
                        model.applyPreset(preset)
                    }
                    // Hold a pen and drop it on another to move it there.
                    .draggable(preset.id) {
                        PresetButton(preset: preset, isSelected: false) {}
                    }
                    .dropDestination(for: String.self) { items, _ in
                        guard let dragged = items.first, dragged != preset.id else { return false }
                        withInkAnimation(Tokens.Motion.select) { model.movePreset(dragged, onto: preset.id) }
                        return true
                    }
                    .accessibilityAction(named: Text("Move left")) { move(preset, by: -1) }
                    .accessibilityAction(named: Text("Move right")) { move(preset, by: 1) }
                }
                Button(action: model.saveCurrentPreset) {
                    InkIconView(icon: .plus, size: 18)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(width: 52, height: 58)
                        .overlay(
                            RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous)
                                .strokeBorder(colors.outlineStrong.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Save current pen")
                .accessibilityIdentifier("penBox.save")
            }
        }
    }

    private func move(_ preset: InkPreset, by step: Int) {
        guard let index = model.presets.firstIndex(of: preset), model.presets.indices.contains(index + step) else { return }
        model.movePreset(preset.id, onto: model.presets[index + step].id)
    }

    /// The saved pen's name as a field before its kinds; without a saved
    /// pen, the kind's name.
    @ViewBuilder private var nameField: some View {
        if let preset = model.activePreset {
            TextField(text: $name, prompt: Text(verbatim: preset.name)) {
                Text("Pen name")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(colors.onSurface)
            .focused($nameFocused)
            .submitLabel(.done)
            .padding(.horizontal, 10)
            .frame(width: 110, height: 36)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(colors.surface))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(nameFocused ? colors.accent : colors.outline, lineWidth: nameFocused ? 2 : 1)
            )
            .onSubmit { model.renamePreset(preset.id, to: name) }
            .onChange(of: nameFocused) { _, focused in
                if !focused { model.renamePreset(preset.id, to: name) }
            }
            .onChange(of: preset.id, initial: true) { _, _ in name = preset.name }
            .accessibilityIdentifier("penBox.name")
        } else {
            Text(pen.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .foregroundStyle(colors.onSurface)
                .frame(width: 110, alignment: .leading)
        }
    }

    private var typeRow: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            nameField
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Spacing.s2) {
                    ForEach(InkTool.allCases) { tool in
                        let selected = tool == pen
                        Button {
                            model.selectTool(.pen(tool))
                        } label: {
                            Text(tool.name)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(selected ? colors.onAccentContainer : colors.onSurface)
                                .padding(.horizontal, Tokens.Spacing.s3)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(selected ? colors.accentContainer : colors.surfaceRaised))
                                .overlay(Capsule().strokeBorder(selected ? colors.accentContainer : colors.outline, lineWidth: 1))
                                .frame(minHeight: Tokens.Size.hitTarget)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
        }
    }

    /// The highlighter paints strokes or fills within lines, with the gap
    /// closing (flow 12, fill A1; PEN-32).
    private var fillRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Picker(selection: $model.highlighterFills) {
                Text(canvas: "Stroke").tag(false)
                Text(canvas: "Fill within lines").tag(true)
            } label: {
                Text(canvas: "Highlighter")
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("penBox.fillMode")
            if model.highlighterFills {
                HStack {
                    Text(canvas: "Close gaps")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(colors.onSurface)
                    Spacer()
                    Text(verbatim: Self.millimetres(model.fillGapMM))
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                Slider(value: Binding(get: { Double(model.fillGapMM) }, set: { model.setFillGap(Float($0)) }),
                       in: 0...Double(InkTools.maxGapMM), step: 0.5) {
                    Text(canvas: "Close gaps")
                }
                .accessibilityValue(Text(verbatim: Self.millimetres(model.fillGapMM)))
                .accessibilityIdentifier("penBox.fillGap")
                Text(canvas: "Hold one finger on the page while you draw to fill without opening this panel.")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    static func millimetres(_ mm: Float) -> String {
        Measurement(value: Double(mm), unit: UnitLength.millimeters)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided,
                                    numberFormatStyle: .number.precision(.fractionLength(0...1)))
                .locale(AppSettings.shared.locale))
    }

    /// The widths with Opacity beside them; where that does not fit (an iPhone), Opacity goes
    /// under the widths, so its label never wraps a letter at a time.
    private var widthRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Spacing.s2) {
                widthButtons
                opacity
                    .frame(minWidth: 150)
                    .padding(.leading, Tokens.Spacing.s3)
            }
            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                HStack(spacing: Tokens.Spacing.s2) { widthButtons }
                opacity
            }
        }
    }

    @ViewBuilder
    private var widthButtons: some View {
        ForEach(pen.quickWidthsMM, id: \.self) { mm in
            let points = Units.mm(mm)
            let selected = abs(Double(style.width) - points) < 0.05
            Button {
                model.setWidth(points)
            } label: {
                // The width as a stroke of the pen's color; the chosen one
                // inverted on a dark button, as in the prototype.
                PenWave(kind: .width)
                    .stroke(selected ? colors.surface : penColor,
                            style: StrokeStyle(lineWidth: max(1.2, min(points * 1.6, 9)), lineCap: .round))
                    .frame(width: 36, height: 26)
                    .frame(width: 56, height: 48)
                    .background(
                        RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous)
                            .fill(selected ? colors.onSurface : colors.surface)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.tr("Width \(String(format: "%.1f", mm)) mm"))
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }

    /// Opacity beside the widths (flow 2, Pen settings A4), kept in the
    /// color's alpha, which every stroke carries.
    private var opacity: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("Opacity")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(colors.onSurface)
                Spacer()
                Text(Self.percent(model.penOpacity))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            Slider(value: Binding(get: { model.penOpacity }, set: { model.setOpacity($0) }), in: 0.1...1) {
                Text("Opacity")
            }
            .accessibilityValue(Text(verbatim: Self.percent(model.penOpacity)))
            .accessibilityIdentifier("penBox.opacity")
        }
        .frame(maxWidth: .infinity)
    }

    static func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)).locale(AppSettings.shared.locale))
    }

    /// The colors, ending in the color wheel (flow 2, Pen settings A4).
    private var colorRow: some View {
        let palette = InkPalette.colors(for: pen)
        let current = InkColor.opaque(style.color)
        // One row, as on the board: the twelve inks and the wheel fit the
        // 620 panel; at the largest text sizes they wrap.
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { swatches(palette, current: current) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: Tokens.Size.hitTarget), spacing: Tokens.Spacing.s1)],
                      alignment: .leading, spacing: Tokens.Spacing.s1) { swatches(palette, current: current) }
        }
    }

    @ViewBuilder
    private func swatches(_ palette: [InkPalette.Entry], current: String) -> some View {
        Group {
            ForEach(palette) { entry in
                ColorSwatch(entry: entry, isSelected: entry.hex == current) {
                    model.setColor(entry.hex)
                }
            }
            ColorPicker(selection: Binding(
                get: { InkColor(hex: InkColor.opaque(style.color))?.color ?? .black },
                set: { model.setColor(InkColor($0).hex) }
            ), supportsOpacity: false) {
                Text("Color wheel")
            }
            .labelsHidden()
            .fixedSize()
            // The system's well is tapped only on itself (36 pt on iOS 18, 28 on iOS 26): drawn at
            // 44 so it is tapped in 44 (HIG: Buttons).
            .onGeometryChange(for: CGFloat.self) { max($0.size.width, $0.size.height) } action: { wellSize = max($0, 1) }
            .scaleEffect(Tokens.Size.hitTarget / wellSize)
            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            .accessibilityIdentifier("penBox.wheel")
        }
    }
}

private struct PresetButton: View {
    let preset: InkPreset
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.colorScheme) private var scheme

    /// Dark inks are shown at the display cap in the dark theme, as on a tinted page.
    private var swatch: Color {
        guard let ink = InkColor(hex: preset.style.color) else { return colors.onSurface }
        return ink.uiColor(scheme: scheme, colors: colors)
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                PenWave(kind: .preset)
                    .stroke(swatch.opacity(preset.style.tool == .highlighter ? 0.6 : 1),
                            style: StrokeStyle(lineWidth: max(1.2, min(CGFloat(preset.style.width), 9)), lineCap: .round))
                    .frame(width: 44, height: 20)
                Text(preset.name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)
            }
            .frame(width: 68)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous)
                    .fill(isSelected ? colors.accentContainer.opacity(0.3) : colors.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous)
                    .strokeBorder(isSelected ? colors.accent : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(preset.name), \(preset.style.tool.name)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The little wave that stands for a pen in the pen box (flow 2, Pen
/// settings): the prototype's two curves, in a 44 by 22 or 40 by 30 box.
struct PenWave: Shape {
    enum Kind { case preset, width }
    let kind: Kind

    func path(in rect: CGRect) -> Path {
        let box: CGSize = kind == .preset ? CGSize(width: 44, height: 22) : CGSize(width: 40, height: 30)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x / box.width * rect.width, y: rect.minY + y / box.height * rect.height)
        }
        var path = Path()
        switch kind {
        case .preset:
            path.move(to: p(4, 14))
            path.addCurve(to: p(18, 12), control1: p(10, 6), control2: p(14, 6))
            path.addCurve(to: p(30, 10), control1: p(22, 18), control2: p(26, 18))
            path.addCurve(to: p(40, 8), control1: p(34, 2), control2: p(38, 4))
        case .width:
            path.move(to: p(5, 22))
            path.addCurve(to: p(17, 16), control1: p(9, 8), control2: p(15, 6))
            path.addCurve(to: p(27, 18), control1: p(19, 26), control2: p(23, 28))
            path.addCurve(to: p(35, 12), control1: p(31, 8), control2: p(33, 8))
        }
        return path
    }
}
