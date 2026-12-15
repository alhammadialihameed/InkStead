// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The active pen's quick adjustments. The full pen box keeps the saved
/// presets, color editor and pen-specific controls.
struct LumenPenCard: View {
    @Bindable var model: NotebookEditorModel
    let tray: LumenTrayState
    let compact: Bool
    private var controlContrast = LumenControlContrast()
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var type
    @State private var pressure = PenPressure.choice
    @State private var previewPath = Path()

    private struct PreviewKey: Equatable {
        let style: InkStyle
        let pressure: PressureCurveChoice?
    }

    private var pen: InkTool { model.tool.pen ?? model.lastPen }
    private var style: InkStyle { model.styles[pen] ?? model.activeStyleValue }
    private var width: Double { Units.toMM(Double(style.width)) }
    private var broad: Bool { pen == .highlighter || pen == .tape }
    private var widths: [Double] { broad ? Array(pen.quickWidthsMM.prefix(4)) : [0.3, 0.5, 0.7, 1] }

    var body: some View {
        let _ = EditorBodies.ran(.penCard)
        Group {
            if tray.fullPenBox {
                PenBoxView(model: model, asPanel: !compact, lumen: true)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if compact {
                            compactHeader
                        }
                        header
                        preview
                        widthControls
                        InkSlider(Text("Opacity"), value: Binding(get: { model.penOpacity }, set: model.setOpacity),
                                  in: 0.1...1, valueText: Text(verbatim: PenBoxView.percent(model.penOpacity)))
                            .accessibilityIdentifier("penBox.opacity")
                        if !broad { pressureControl }
                        Divider()
                        footer
                    }
                    .font(.footnote.weight(.medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                }
                .environment(\.inkSoftControlEdges, !controlContrast.needsEdge)
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: compact ? nil : 560)
                .fixedSize(horizontal: false, vertical: !compact)
                .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 28))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("penBox")
            }
        }
        .onDisappear { tray.fullPenBox = false }
    }

    @ViewBuilder
    private var compactHeader: some View {
        let title = Text(verbatim: LumenNotebookStrings.tr("Pens and tools")).font(.headline)
        let done = InkButton(CanvasL10n.tr("Done"), variant: .quiet) { model.showsPenBox = false }
            .accessibilityIdentifier("penBox.done")
        if type.isAccessibilitySize {
            HStack {
                title
                Spacer(minLength: 0)
                done
            }
        } else {
            ZStack {
                title.frame(maxWidth: .infinity, alignment: .center)
                HStack {
                    Spacer(minLength: 0)
                    done
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(verbatim: pen.name).font(.subheadline.weight(.semibold))
            Text(verbatim: "\(PenBoxView.millimetres(Float(width))) · \(InkPalette.title(for: style.color))")
                .foregroundStyle(colors.onSurfaceMuted).lineLimit(1)
            Spacer(minLength: 0)
            InkTapArea { tray.fullPenBox = true } label: {
                HStack { Text("Pen box"); Image(systemName: "chevron.forward") }
                    .foregroundStyle(colors.accent).frame(minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityIdentifier("penBox.presets")
        }
    }

    private var preview: some View {
        previewPath
            .fill(InkColor(hex: style.color)?.color ?? colors.onSurface)
            .frame(width: 320 * 54 / 68, height: 54)
            .frame(maxWidth: .infinity)
            .background(colors.page, in: RoundedRectangle(cornerRadius: 14))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(colors.outline, lineWidth: 1)) // outline-ok: stroke preview frame
            .accessibilityHidden(true)
            .onChange(of: PreviewKey(style: style, pressure: pressure), initial: true) { _, key in
                previewPath = sample(for: key.style)
            }
    }

    /// Recompute only when the pen changes, never during layout or a canvas update.
    private func sample(for style: InkStyle) -> Path {
        EditorBodies.ran(.penPreview)
        let points = (0...40).map { i -> InkSample in
            let phase = Float(i) / 40
            return InkSample(x: 14 + Float(i) * 7.2, y: 34 + sin(phase * .pi * 2.2) * 15,
                             pressure: PenPressure.map(0.2 + sin(phase * .pi) * 0.8), altitude: .pi / 2,
                             azimuth: 0, tMs: UInt32(i * 22))
        }
        let outline = model.canvasOutline(style: style, points: points)
        return Path(InkGeometry.path(outline: outline))
            .applying(CGAffineTransform(scaleX: 54 / 68, y: 54 / 68))
    }

    private var widthControls: some View {
        VStack(spacing: 4) {
            InkSlider(Text("Width"), value: Binding(get: { width }, set: { model.setWidth(Units.mm($0)) }),
                      in: broad ? 1...30 : 0.1...max(2, width), step: 0.1,
                      valueText: Text(verbatim: PenBoxView.millimetres(Float(width))))
                .accessibilityIdentifier("penBox.width")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: type.isAccessibilitySize ? 2 : 4)) {
                ForEach(Array(widths.enumerated()), id: \.offset) { index, mm in
                    let selected = abs(width - mm) < 0.05
                    InkTapArea { model.setWidth(Units.mm(mm)) } label: {
                        HStack(spacing: 5) {
                            Circle().frame(width: 4 + CGFloat(index) * 2.5, height: 4 + CGFloat(index) * 2.5)
                            Text(verbatim: mm.formatted(.number.precision(.fractionLength(1)).locale(AppSettings.shared.locale)))
                        }
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .fontWeight(selected ? .bold : .medium)
                        .inkSelected(selected, in: RoundedRectangle(cornerRadius: 10), unselectedFill: colors.surfaceSunken,
                                     edgeWidth: controlContrast.edgeWidth)
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel(PenBoxView.millimetres(Float(mm)))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private var pressureControl: some View {
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
        return layout {
            Text(verbatim: L10n.tr("Pressure"))
            PressureCurveGraph(table: PenPressure.makeTable(PenPressure.storedCurve), line: colors.accent, axis: .clear)
                .frame(width: 44, height: 28)
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityHidden(true)
            InkSegmentedControl(Text(verbatim: L10n.tr("Pressure")), selection: Binding(get: { pressure }, set: { choice in
                guard let choice else { return }
                PenPressure.set(choice)
                pressure = choice
            }), segments: PressureCurveChoice.allCases.map { choice in
                let title = switch choice {
                case .light: LumenNotebookStrings.tr("Soft")
                case .standard: LumenNotebookStrings.tr("Natural")
                case .firm: LumenNotebookStrings.tr("Firm")
                }
                return InkSegment(Optional(choice), Text(verbatim: title))
            })
        }
    }

    private var footer: some View {
        let layout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s2))
            : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s2))
        return layout {
            InkTapArea { tray.fullPenBox = true } label: {
                Label(LumenNotebookStrings.tr("All pen settings"), systemImage: "sidebar.leading")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 36)
                    .background(Capsule().fill(colors.surfaceSunken))
                    .overlay {
                        if controlContrast.needsEdge {
                            Capsule().strokeBorder(colors.outlineStrong, lineWidth: controlContrast.edgeWidth)
                        }
                    }
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("penBox.allSettings")
            if !type.isAccessibilitySize { Spacer(minLength: 0) }
            InkTapArea {
                model.saveCurrentPreset()
                tray.fullPenBox = true
            } label: {
                Label(LumenNotebookStrings.tr("Save to Pen box"), systemImage: "plus")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 36)
                    .background(Capsule().fill(colors.tintSoft))
                    .overlay {
                        if controlContrast.needsEdge {
                            Capsule().strokeBorder(colors.accent, lineWidth: controlContrast.edgeWidth)
                        }
                    }
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("penBox.save")
        }
    }
}
