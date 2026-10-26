// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The pen box (PEN-08, PEN-09): presets, pen type, width and color.
struct PenBoxView: View {
    @Bindable var model: NotebookEditorModel

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dismiss) private var dismiss

    private var pen: InkTool { model.tool.pen ?? model.lastPen }
    private var style: InkStyle { model.styles[pen] ?? model.activeStyleValue }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                header
                presetsRow
                Rectangle().fill(colors.outline).frame(height: 1)
                typeRow
                widthRow
                colorRow
            }
            .padding(.horizontal, Tokens.Spacing.s4 + 2)
            .padding(.vertical, Tokens.Spacing.s4)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(minWidth: sizeClass == .regular ? 600 : nil, idealHeight: 420)
        .background(colors.surfaceRaised)
        .accessibilityIdentifier("penBox")
    }

    private var header: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Text("Pen box")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurface)
            Text("Tap a pen to use it")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
            Spacer()
            Button {
                model.showsPenBox = false
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(colors.surface))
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
                    .contextMenu {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            model.deletePreset(preset)
                        }
                    }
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

    private var typeRow: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Text(pen.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .frame(width: 110, alignment: .leading)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Spacing.s2) {
                    ForEach(InkTool.allCases) { tool in
                        let selected = tool == pen
                        Button {
                            model.selectTool(.pen(tool))
                        } label: {
                            Text(tool.name)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(selected ? colors.onAccent : colors.onSurface)
                                .padding(.horizontal, Tokens.Spacing.s3)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(selected ? colors.onSurface : Color.clear))
                                .overlay(Capsule().strokeBorder(selected ? Color.clear : colors.outline, lineWidth: 1))
                                .frame(minHeight: Tokens.Size.hitTarget)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
        }
    }

    private var widthRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(spacing: Tokens.Spacing.s2) {
                ForEach(pen.quickWidthsMM, id: \.self) { mm in
                    let points = Units.mm(mm)
                    let selected = abs(Double(style.width) - points) < 0.05
                    Button {
                        model.setWidth(points)
                    } label: {
                        Capsule()
                            .fill(colors.onSurface)
                            .frame(width: 28, height: max(1.5, min(points * 1.3, 18)))
                            .frame(width: 56, height: 48)
                            .background(
                                RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous)
                                    .fill(selected ? colors.accentContainer : colors.surface)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(format: "Width %.1f mm", mm))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
                Text(String(format: "%.2f mm", Units.toMM(Double(style.width))))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.leading, Tokens.Spacing.s2)
            }
            Slider(
                value: Binding(
                    get: { Units.toMM(Double(style.width)) },
                    set: { model.setWidth(Units.mm(($0 / 0.05).rounded() * 0.05)) }
                ),
                in: Units.toMM(pen.widthRange.lowerBound)...Units.toMM(pen.widthRange.upperBound)
            ) {
                Text("Width")
            } minimumValueLabel: {
                Image(systemName: "minus").font(.caption)
            } maximumValueLabel: {
                Image(systemName: "plus").font(.caption)
            }
            .accessibilityIdentifier("penBox.width")
        }
    }

    private var colorRow: some View {
        let palette = InkPalette.colors(for: pen)
        let current = InkColor.normalized(style.color)
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: Tokens.Size.hitTarget), spacing: Tokens.Spacing.s1)],
                         alignment: .leading, spacing: Tokens.Spacing.s1) {
            ForEach(palette) { entry in
                ColorSwatch(entry: entry, isSelected: entry.hex == current) {
                    model.setColor(entry.hex)
                }
            }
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
        return scheme == .dark && ink.isDarkNeutral ? colors.inkDisplayCap : ink.color
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                InkIconView(icon: InkIcon.forTool(preset.style.tool), size: 20)
                    .foregroundStyle(swatch)
                Capsule()
                    .fill(swatch)
                    .opacity(preset.style.tool == .highlighter ? 0.6 : 1)
                    .frame(width: 30, height: max(1.5, min(CGFloat(preset.style.width) * 1.2, 10)))
                    .frame(height: 10)
                Text(preset.name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)
            }
            .frame(width: 68)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous)
                    .fill(isSelected ? colors.accentContainer : colors.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous)
                    .strokeBorder(isSelected ? colors.accent : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(preset.name), \(preset.style.tool.name)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
