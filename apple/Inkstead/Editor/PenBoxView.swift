// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The pen box (PEN-08, PEN-09): presets, pen type, width and color.
struct PenBoxView: View {
    @Bindable var model: NotebookEditorModel
    /// Shown as the panel above the floating tray rather than in a popover.
    var asPanel = false
    /// The Pen tab of the Lumen notebook inspector: the content alone, without its own close button or scrolling
    /// (the inspector has both).
    var inInspector = false
    var lumen = false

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
    @FocusState private var nameFocused: Bool
    /// Settings › Held finger, opened from the fill row's footnote (flow 12, fill A1).
    @State private var showsHeldFinger = false

    var body: some View {
        if inInspector {
            let _ = EditorBodies.ran(.penPanel)
            content
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("penBox")
        } else if asPanel {
            // The panel above the floating tray (flow 2, Pen settings A2): 620
            // wide with 22 corners, raised and outlined like the tray. At most 620 wide: narrower in a narrower
            // window (Split View, Stage Manager; half the open Duo is about 450), never past it, and scrolling when
            // the text is large.
            ScrollView {
                content
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxWidth: 620, maxHeight: 520)
            .fixedSize(horizontal: false, vertical: true)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(colors.surfaceRaised)
                        .shadow(color: .black.opacity(DisplaySettings.shared.eink ? 0 : 0.14), radius: 20, y: 16)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(colors.outline, lineWidth: 1) // outline-ok: the pen box panel's container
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
            if pen == .watercolor {
                watercolorRows
            }
            widthRow
            colorRow
        }
        .padding(.horizontal, 18)
        .padding(.vertical, Tokens.Spacing.s4)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
            // The title, and its hint on a line of its own under it, so neither is cut in a narrow inspector
            // ("Tap to switch, hold to reo…", review 2, notebook must-fix 5).
            VStack(alignment: .leading, spacing: 2) {
                // One pen box for every pen; the highlighter gets its own heading in it (Ali, 26 Nov).
                Group {
                    if pen == .highlighter { Text(canvas: "Highlighter") } else { Text("Pen box") }
                }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                // f12_fill: the highlighter says what it does.
                Group {
                    if pen == .highlighter {
                        Text(canvas: "Paints under the ink")
                    } else {
                        Text("Tap to switch, hold to reorder")
                    }
                }
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            // Deletes the chosen saved pen (flow 2, Pen settings A4).
            if model.activePreset != nil {
                InkTapArea {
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
                .accessibilityLabel("Delete this pen")
                .accessibilityIdentifier("penBox.delete")
            }
            if inInspector {
                // The inspector closes itself.
                EmptyView()
            } else if !asPanel, sizeClass == .compact {
                // The iPhone's sheet ends with Done, as a sheet does (HIG: Sheets; f12_fill_phone).
                InkButton(CanvasL10n.tr("Done"), variant: .quiet) {
                    model.showsPenBox = false
                    dismiss()
                }
                // At the largest text the row squeezed Done to "Don / e"; the title beside it wraps instead.
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("penBox.done")
            } else {
                InkTapArea {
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
                .accessibilityLabel("Close")
            }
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
                InkTapArea(action: model.saveCurrentPreset) {
                    InkIconView(icon: .plus, size: 18)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(width: 52, height: 58)
                        .overlay(
                            RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous)
                                .strokeBorder(colors.outlineStrong, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        )
                }
                .accessibilityLabel("Save current pen")
                .accessibilityIdentifier("penBox.save")
            }
        }
        .modifier(PenBoxRowEdges(leading: true))
    }

    private func move(_ preset: InkPreset, by step: Int) {
        guard let index = model.presets.firstIndex(of: preset), model.presets.indices.contains(index + step) else { return }
        model.movePreset(preset.id, onto: model.presets[index + step].id)
    }

    /// The saved pen's name as a field before its kinds; without a saved
    /// pen, the kind's name.
    @ViewBuilder private var nameField: some View {
        if let preset = model.activePreset {
            InkTextField(Text("Pen name"), text: $name, prompt: Text(verbatim: preset.shownName), focus: $nameFocused, labelHidden: true)
                .font(.subheadline.weight(.semibold))
                .submitLabel(.done)
                // Room for a default name ("Black ballpoint") beside the clear button's hit area.
                .frame(width: 196)
            // A built-in pen shows its name in the app's language; only a name the person changed is saved, so an
            // untouched one stays the core's and follows the language.
            .onSubmit { if name != preset.shownName { model.renamePreset(preset.id, to: name) } }
            .onChange(of: nameFocused) { _, focused in
                if !focused, name != preset.shownName { model.renamePreset(preset.id, to: name) }
            }
            .onChange(of: preset.id, initial: true) { _, _ in name = preset.shownName }
            // On the field's group, so the clear button inside doesn't carry the same identifier.
            .accessibilityElement(children: .contain)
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
                        InkTapArea {
                            model.selectTool(.pen(tool))
                        } label: {
                            if lumen || inInspector {
                                LumenDockTool(glyph: TrayGlyph(InkIcon.forTool(tool)) ?? .ballpoint,
                                              ink: InkColor(hex: InkColor.opaque(model.styles[tool]?.color ?? ""))?.color ?? .black,
                                              dock: .bottom, compact: true, selected: selected)
                                    .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 12))
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            } else {
                                Text(tool.name)
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(selected ? colors.onAccentContainer : colors.onSurface)
                                    .padding(.horizontal, Tokens.Spacing.s3)
                                    .padding(.vertical, 7)
                                    // Selected: fill and accent edge (its edge was accent-container, as faint as the fill).
                                    // Not selected: the outline-strong edge of a control (outline is decoration only, DS-3).
                                    .inkSelected(selected, in: Capsule(), unselectedFill: colors.surfaceRaised)
                                    .overlay { if !selected { Capsule().strokeBorder(colors.outlineStrong, lineWidth: 1) } }
                                    .frame(minHeight: Tokens.Size.hitTarget)
                            }
                        }
                        .accessibilityLabel(tool.name)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            .modifier(PenBoxRowEdges(leading: false))
        }
    }

    /// The highlighter paints strokes or fills within lines, with the gap
    /// closing (flow 12, fill A1; PEN-32).
    private var fillRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkSegmentedControl(Text(canvas: "Highlighter"), selection: $model.highlighterFills, segments: [
                InkSegment(false, Text(canvas: "Stroke")), InkSegment(true, Text(canvas: "Fill within lines")),
            ])
            .accessibilityIdentifier("penBox.fillMode")
            if model.highlighterFills {
                InkSlider(Text(canvas: "Close gaps up to"),
                          value: Binding(get: { Double(model.fillGapMM) }, set: { model.setFillGap(Float($0)) }),
                          in: 0...Double(InkTools.maxGapMM), step: 0.5,
                          valueText: Text(verbatim: Self.millimetres(model.fillGapMM)))
                    .font(.footnote)
                    .accessibilityIdentifier("penBox.fillGap")
            }
            // In both modes: the held finger fills without this panel, and the row opens its settings.
            if let tools = model.inkToolsLibrary {
                InkTapArea {
                    showsHeldFinger = true
                } label: {
                    HStack(spacing: Tokens.Spacing.s3) {
                        Image(systemName: "hand.point.up.left")
                            .foregroundStyle(colors.onSurfaceMuted)
                        Text(canvas: "Rest one finger on the page while the pen draws to fill without opening this panel.")
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(Text(canvas: "Held finger"))
                .accessibilityIdentifier("penBox.heldFinger")
                .sheet(isPresented: $showsHeldFinger) {
                    NavigationStack {
                        HeldFingerPage(tools: tools)
                            .navigationTitle(Text(canvas: "Held finger"))
                            .toolbar {
                                ToolbarItem(placement: .confirmationAction) {
                                    InkButton(CanvasL10n.tr("Done"), variant: .quiet) { showsHeldFinger = false }
                                }
                            }
                    }
                    .inkThemed()
                }
            }
        }
    }

    /// The watercolor pen (PEN-34, flow 12 watercolor): how wet the paint is, Dry, Medium or Wet (Ali: "Wet"
    /// everywhere, no subtitle), and the paper texture under it.
    private var watercolorRows: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkSegmentedControl(Text(canvas: "Wetness"), selection: Binding(
                get: { Self.wetnessStep(model.watercolorWetness) },
                set: { model.watercolorWetness = Self.wetnessSteps[$0] }
            ), segments: [
                InkSegment(0, Text(canvas: "Dry")), InkSegment(1, Text(canvas: "Medium")), InkSegment(2, Text(canvas: "Wet")),
            ])
            .accessibilityIdentifier("penBox.wetness")
            InkToggle(isOn: $model.watercolorTexture) {
                Text(canvas: "Paper texture")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurface)
            }
            .accessibilityIdentifier("penBox.texture")
        }
    }

    /// Dry, Medium and Wet as the brush stores them (the core's steps, PEN-34).
    static let wetnessSteps: [Float] = [0, 0.5, 1]

    /// The step nearest to `wetness`.
    static func wetnessStep(_ wetness: Float) -> Int {
        wetnessSteps.indices.min(by: { abs(wetnessSteps[$0] - wetness) < abs(wetnessSteps[$1] - wetness) }) ?? 1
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
            InkTapArea {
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
            .accessibilityLabel(L10n.tr("Width \(String(format: "%.1f", mm)) mm"))
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }

    /// Opacity beside the widths (flow 2, Pen settings A4), kept in the
    /// color's alpha, which every stroke carries.
    private var opacity: some View {
        VStack(alignment: .leading, spacing: 2) {
            InkSlider(Text("Opacity"), value: Binding(get: { model.penOpacity }, set: { model.setOpacity($0) }), in: 0.1...1,
                      valueText: Text(verbatim: Self.percent(model.penOpacity)))
                .font(.footnote)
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
            InkColorWell(Text("Color wheel"), color: Binding(
                get: {
                    let ink = InkColor(hex: InkColor.opaque(style.color)) ?? InkColor(red: 0, green: 0, blue: 0)
                    return InkRGBA(red: ink.red, green: ink.green, blue: ink.blue, alpha: model.penOpacity)
                },
                set: { rgba in
                    model.setColor(InkColor(red: rgba.red, green: rgba.green, blue: rgba.blue).hex)
                    if abs(rgba.alpha - model.penOpacity) > 0.005 { model.setOpacity(rgba.alpha) }
                }
            ), title: Text("Color"), palette: palette.compactMap { entry in
                InkColor(hex: entry.hex).map { InkNamedColor(entry.title, InkRGBA(red: $0.red, green: $0.green, blue: $0.blue)) }
            }, showsOpacity: false, labels: .init(tabs: [Text("Palette"), Text("Spectrum"), Text("Sliders")], eyedropper: Text("Eyedropper"),
                             opacity: Text("Opacity"), recent: Text("Recent"), red: Text("Red"), green: Text("Green"),
                             blue: Text("Blue"), spectrum: Text("Spectrum")))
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
        InkTapArea(action: action) {
            VStack(spacing: 2) {
                PenWave(kind: .preset)
                    .stroke(swatch.opacity(preset.style.tool == .highlighter ? 0.6 : 1),
                            style: StrokeStyle(lineWidth: max(1.2, min(CGFloat(preset.style.width), 9)), lineCap: .round))
                    .frame(width: 44, height: 20)
                Text(verbatim: preset.shownName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Two lines of a built-in name ("Black / fountain pen") without "…" (review 2, notebook must-fix 5).
            .frame(width: 84)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous)
                    .fill(isSelected ? colors.accentContainer : colors.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous)
                    .strokeBorder(isSelected ? colors.accent : Color.clear, lineWidth: 2)
            )
        }
        .accessibilityLabel("\(preset.shownName), \(preset.style.tool.name)")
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


/// A row of the pen box that scrolls sideways reaches the box's own edge (the 18 pt padding is its content margin),
/// so the last item is cut by the box's edge, not in the middle of a word at the padding (review 2, notebook must-fix 5).
private struct PenBoxRowEdges: ViewModifier {
    /// Whether the row starts at the box's leading edge too (a row on its own); after the name field it doesn't.
    let leading: Bool

    func body(content: Content) -> some View {
        content
            .contentMargins(leading ? .horizontal : .trailing, 18, for: .scrollContent)
            .padding(leading ? .horizontal : .trailing, -18)
    }
}
