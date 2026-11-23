// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Tray options for the M4 tools: lasso mode and filters, tape, calligraphy nib.

extension NotebookEditorModel {
    /// Whether the tray's slot holds the active tool (an M4 pen or tool).
    var slotIsActive: Bool {
        switch tool {
        case .pen(let pen): !InkTool.allCases.contains(pen)
        case .eraser, .lasso: false
        default: true
        }
    }

    var slotIcon: InkIcon {
        switch tool {
        case .pen(let pen) where !InkTool.allCases.contains(pen): InkIcon.forTool(pen)
        case .shape: .shapes
        case .text: .text
        case .laser: .laser
        case .space: .space
        case .connector: .connector
        default: .tools
        }
    }

    var toolHint: String {
        switch tool {
        case .text: CanvasL10n.tr("Tap to type, or drag to set the width")
        case .laser: CanvasL10n.tr("Point with the pen; nothing is saved")
        case .space: CanvasL10n.tr("Drag down to add space, up to take it away")
        case .connector: CanvasL10n.tr("Drag from one shape to another")
        default: ""
        }
    }

    /// The shape tool draws with the last pen's color.
    func setShapeColor(_ hex: String) {
        styles[lastPen]?.color = InkColor.normalized(hex)
        activePresetID = nil
    }
}

/// Freeform or rectangle, and what the lasso picks up (PEN-13).
struct LassoOptions: View {
    @Bindable var model: NotebookEditorModel
    @Bindable private var settings = CanvasSettings.shared
    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            Picker(selection: $settings.lassoRectangle) {
                Image(systemName: "lasso").tag(false).accessibilityLabel(CanvasL10n.tr("Freeform"))
                Image(systemName: "rectangle.dashed").tag(true).accessibilityLabel(CanvasL10n.tr("Rectangle"))
            } label: {
                Text(canvas: "Lasso shape")
            }
            .pickerStyle(.segmented)
            .frame(width: 96)
            .accessibilityIdentifier("lasso.mode")
            Menu {
                Toggle(isOn: $settings.lassoKinds.ink) { Text(canvas: "Ink") }
                Toggle(isOn: $settings.lassoKinds.highlights) { Text(canvas: "Highlights") }
                Toggle(isOn: $settings.lassoKinds.shapes) { Text(canvas: "Shapes") }
                Toggle(isOn: $settings.lassoKinds.tape) { Text(canvas: "Tape") }
                Toggle(isOn: $settings.lassoKinds.images) { Text(canvas: "Images") }
                Toggle(isOn: $settings.lassoKinds.text) { Text(canvas: "Text") }
                Toggle(isOn: $settings.lassoKinds.stickers) { Text(canvas: "Stickers") }
            } label: {
                Image(systemName: settings.lassoKinds == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                    .font(.title3)
                    .foregroundStyle(settings.lassoKinds == .all ? colors.onSurface : colors.accent)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            }
            .accessibilityLabel(CanvasL10n.tr("What the lasso picks up"))
            .accessibilityIdentifier("lasso.filter")
        }
    }
}

/// Tape color, pattern and width (PEN-22).
struct TapeOptions: View {
    @Bindable var model: NotebookEditorModel
    @Bindable private var settings = CanvasSettings.shared
    @Environment(\.inkColors) private var colors

    struct Choice: Identifiable {
        var id: String
        var name: String
    }

    static let swatches: [Choice] = [
        Choice(id: "#FFE7A8FF", name: "Yellow"), Choice(id: "#BFE3FFFF", name: "Blue"), Choice(id: "#FFC9D6FF", name: "Pink"),
        Choice(id: "#CDEFC4FF", name: "Green"), Choice(id: "#D9D9D9FF", name: "Gray"),
    ]

    static let patterns: [Choice] = [
        Choice(id: "solid", name: "Plain"), Choice(id: "stripes", name: "Stripes"), Choice(id: "dots", name: "Dots"),
        Choice(id: "checks", name: "Checks"), Choice(id: "washi", name: "Washi"),
    ]

    var body: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            ForEach(Self.swatches) { item in
                let hex = item.id
                Button {
                    settings.tapeColor = hex
                    model.setColor(hex)
                } label: {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(InkColor(hex: hex)?.color ?? .yellow)
                        .frame(width: 30, height: 16)
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(
                            InkColor.normalized(model.styles[.tape]?.color ?? "") == hex ? colors.accent : colors.outline,
                            lineWidth: InkColor.normalized(model.styles[.tape]?.color ?? "") == hex ? 2 : 1
                        ))
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(CanvasL10n.tr(item.name))
            }
            Menu {
                Picker(selection: $settings.tapePattern) {
                    ForEach(Self.patterns) { item in
                        Text(verbatim: CanvasL10n.tr(item.name)).tag(item.id)
                    }
                } label: {
                    Text(canvas: "Pattern")
                }
                Toggle(isOn: $settings.tapeFreehand) { Text(canvas: "Draw freehand") }
                Menu(CanvasL10n.tr("Width")) {
                    ForEach([3.0, 5.0, 8.0, 12.0, 20.0], id: \.self) { mm in
                        Button(String(format: "%.0f mm", mm)) {
                            settings.tapeWidthMM = mm
                            model.setWidth(Units.mm(mm))
                        }
                    }
                }
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.title3)
                    .foregroundStyle(colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            }
            .accessibilityLabel(CanvasL10n.tr("Tape options"))
            .accessibilityIdentifier("tape.options")
        }
    }
}

/// The watercolor brush's Wetness (Dry · Medium · Wet) and Paper texture (PEN-34).
struct WatercolorOptions: View {
    @Bindable var model: NotebookEditorModel
    @Environment(\.inkColors) private var colors

    private var pen: InkPenStyle { model.activePenStyleValue }

    static func title(_ wetness: Float) -> String {
        wetness < 0.25 ? CanvasL10n.tr("Dry") : wetness > 0.75 ? CanvasL10n.tr("Wet") : CanvasL10n.tr("Medium")
    }

    var body: some View {
        Menu {
            Picker(selection: Binding(get: { pen.wetness }, set: { value in model.updatePenExtras { $0.wetness = value } })) {
                ForEach(model.libraryCanvas?.watercolorWetnessSteps() ?? [0, 0.5, 1], id: \.self) { step in
                    Text(verbatim: Self.title(step)).tag(step)
                }
            } label: {
                Text(canvas: "Wetness")
            }
            Toggle(isOn: Binding(get: { pen.texture }, set: { value in model.updatePenExtras { $0.texture = value } })) {
                Text(canvas: "Paper texture")
            }
        } label: {
            Text(verbatim: Self.title(pen.wetness))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .lineLimit(1)
                .padding(.horizontal, Tokens.Spacing.s2)
                .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                .background(Capsule().strokeBorder(colors.outline, lineWidth: 1))
        }
        .accessibilityLabel(CanvasL10n.tr("Wetness"))
        .accessibilityValue(Text(verbatim: Self.title(pen.wetness)))
        .accessibilityIdentifier("pen.watercolor")
    }
}

/// The calligraphy nib angle and contrast (PEN-28).
struct NibOptions: View {
    @Bindable var model: NotebookEditorModel
    @Environment(\.inkColors) private var colors

    private var pen: InkPenStyle { model.activePenStyleValue }

    var body: some View {
        Menu {
            Picker(selection: Binding(get: { Int(pen.nibAngle) }, set: { value in model.updatePenExtras { $0.nibAngle = Float(value) } })) {
                ForEach([0, 15, 30, 45, 60, 75, 90], id: \.self) { angle in
                    Text(verbatim: "\(angle)°").tag(angle)
                }
            } label: {
                Text(canvas: "Nib angle")
            }
            Picker(selection: Binding(get: { Int(pen.ratio) }, set: { value in model.updatePenExtras { $0.ratio = Float(value) } })) {
                Text(canvas: "Soft").tag(3)
                Text(canvas: "Medium").tag(6)
                Text(canvas: "Sharp").tag(10)
            } label: {
                Text(canvas: "Contrast")
            }
        } label: {
            Text(verbatim: "\(Int(pen.nibAngle))°")
                .font(.footnote.monospacedDigit().weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .background(Circle().strokeBorder(colors.outline, lineWidth: 1))
        }
        .accessibilityLabel(CanvasL10n.tr("Nib angle"))
        .accessibilityIdentifier("pen.nib")
    }
}
