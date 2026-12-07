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
            InkSegmentedControl(Text(canvas: "Lasso shape"), selection: $settings.lassoRectangle, segments: [
                InkSegment(false, Text(verbatim: CanvasL10n.tr("Freeform")), systemImage: "lasso"),
                InkSegment(true, Text(verbatim: CanvasL10n.tr("Rectangle")), systemImage: "rectangle.dashed"),
            ])
            .frame(width: 96)
            .accessibilityIdentifier("lasso.mode")
            InkMenuButton {
                InkToggle(isOn: $settings.lassoKinds.ink, kind: .menuItem) { Text(canvas: "Ink") }
                InkToggle(isOn: $settings.lassoKinds.highlights, kind: .menuItem) { Text(canvas: "Highlights") }
                InkToggle(isOn: $settings.lassoKinds.shapes, kind: .menuItem) { Text(canvas: "Shapes") }
                InkToggle(isOn: $settings.lassoKinds.tape, kind: .menuItem) { Text(canvas: "Tape") }
                InkToggle(isOn: $settings.lassoKinds.images, kind: .menuItem) { Text(canvas: "Images") }
                InkToggle(isOn: $settings.lassoKinds.text, kind: .menuItem) { Text(canvas: "Text") }
                InkToggle(isOn: $settings.lassoKinds.stickers, kind: .menuItem) { Text(canvas: "Stickers") }
            } label: {
                Image(systemName: settings.lassoKinds == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                    .font(.title3)
                    // The tray doesn't grow; held, the symbol shows large (HIG Large content viewer).
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(settings.lassoKinds == .all ? colors.onSurface : colors.accent)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(CanvasL10n.tr("What the lasso picks up"))
            .largeToolbarLabel(CanvasL10n.tr("What the lasso picks up"))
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
                InkTapArea {
                    model.setTapeColor(hex)
                } label: {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(InkColor(hex: hex)?.color ?? .yellow)
                        .frame(width: 30, height: 16)
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(
                            InkColor.normalized(model.styles[.tape]?.color ?? "") == hex ? colors.accent : colors.outlineStrong,
                            lineWidth: InkColor.normalized(model.styles[.tape]?.color ?? "") == hex ? 2 : 1
                        ))
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        // Tapped in 44 pt, not on the 30 × 16 swatch alone.
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(CanvasL10n.tr(item.name))
            }
            InkMenuButton {
                InkPicker(selection: $settings.tapePattern, kind: .inline) {
                    ForEach(Self.patterns) { item in
                        Text(verbatim: CanvasL10n.tr(item.name)).tag(item.id)
                    }
                } label: {
                    Text(canvas: "Pattern")
                }
                InkToggle(isOn: $settings.tapeFreehand, kind: .menuItem) { Text(canvas: "Draw freehand") }
                InkMenuButton {
                    ForEach([3.0, 5.0, 8.0, 12.0, 20.0], id: \.self) { mm in
                        InkMenuItemButton(String(format: "%.0f mm", mm)) {
                            settings.tapeWidthMM = mm
                            model.setWidth(Units.mm(mm))
                        }
                    }
                } label: {
                    Text(canvas: "Width")
                }
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.title3)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(CanvasL10n.tr("Tape options"))
            .largeToolbarLabel(CanvasL10n.tr("Tape options"))
            .accessibilityIdentifier("tape.options")
        }
    }
}

/// The calligraphy nib angle and contrast (PEN-28).
struct NibOptions: View {
    @Bindable var model: NotebookEditorModel
    @Environment(\.inkColors) private var colors

    private var pen: InkPenStyle { model.activePenStyleValue }

    var body: some View {
        InkMenuButton {
            InkPicker(selection: Binding(get: { Int(pen.nibAngle) }, set: { value in model.updatePenExtras { $0.nibAngle = Float(value) } }), kind: .inline) {
                ForEach([0, 15, 30, 45, 60, 75, 90], id: \.self) { angle in
                    Text(verbatim: "\(angle)°").tag(angle)
                }
            } label: {
                Text(canvas: "Nib angle")
            }
            InkPicker(selection: Binding(get: { Int(pen.ratio) }, set: { value in model.updatePenExtras { $0.ratio = Float(value) } }), kind: .inline) {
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
                .background(Circle().strokeBorder(colors.outlineStrong, lineWidth: 1))
                .contentShape(Circle())
        }
        .accessibilityLabel(CanvasL10n.tr("Nib angle"))
        .accessibilityIdentifier("pen.nib")
    }
}

/// The tape card can change the drawing style while any canvas tool is selected.
struct TapeStyleMenu: View {
    let model: NotebookEditorModel
    @Bindable private var settings = CanvasSettings.shared

    var body: some View {
        InkMenuButton {
            InkPicker(selection: Binding(get: { settings.tapeColor }, set: model.setTapeColor), kind: .inline) {
                ForEach(TapeOptions.swatches) { item in
                    Text(verbatim: CanvasL10n.tr(item.name)).tag(item.id)
                }
            } label: {
                Text(canvas: "Color")
            }
            InkPicker(selection: $settings.tapePattern, kind: .inline) {
                ForEach(TapeOptions.patterns) { item in
                    Text(verbatim: CanvasL10n.tr(item.name)).tag(item.id)
                }
            } label: {
                Text(canvas: "Pattern")
            }
        } label: {
            Text(s: "Color and pattern…")
        }
        .accessibilityIdentifier("tape.colorPattern")
    }
}

extension NotebookEditorModel {
    func setTapeColor(_ hex: String) {
        CanvasSettings.shared.tapeColor = hex
        styles[.tape]?.color = hex
        if tool.pen == .tape { activePresetID = nil }
    }
}
