// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The shape panel (PEN-19, PEN-33): the shapes in three groups, fill, arrowheads and line style.
/// The shape tool then draws the chosen shape by dragging, or tap by tap for the polylines and curve.
struct ShapePanel: View {
    @Bindable var model: NotebookEditorModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Tiles of 64 or more; at the accessibility text sizes wider tiles, so a shape's name wraps between words.
    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 150 : 64), spacing: Tokens.Spacing.s2)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    // Three groups in the core's order (PEN-33, shapes T9).
                    // All of the core's shapes (Ali, 2026-11-26, decision 8).
                    ForEach(model.shapePanelGroups) { group in
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                            Text(verbatim: group.title)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(colors.onSurfaceMuted)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityAddTraits(.isHeader)
                            grid(group.kinds)
                        }
                    }
                    // Shapes T9 (f12-m12-shapes-the-new-shapes): the new shapes are ringed.
                    Text(canvas: "Ringed shapes are new. Hold the pen still at the end of a stroke to draw one by hand.")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)

                    ShapeOptions(model: model)
                }
                .padding(Tokens.Spacing.s4)
            }
            .background(colors.surfaceRaised)
            .navigationTitle(CanvasL10n.tr("Shapes"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(CanvasL10n.tr("Done")) { dismiss() }
                }
            }
        }
    }

    private func grid(_ kinds: [InkShapeKind]) -> some View {
        let new = model.newShapeKinds
        return LazyVGrid(columns: columns, spacing: Tokens.Spacing.s2) {
            ForEach(kinds) { kind in
                InkTapArea {
                    model.shapeKind = kind
                    model.selectTool(.shape)
                    dismiss()
                } label: {
                    VStack(spacing: Tokens.Spacing.s1) {
                        ShapePreview(fit: model.libraryCanvas?.panelShape(kind: kind.coreName, rect: CGRect(x: 4, y: 4, width: 32, height: 32)))
                            .stroke(colors.onSurface, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                            .frame(width: 40, height: 40)
                        Text(verbatim: kind.title)
                            .font(.caption2)
                            .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: typeSize.isAccessibilitySize)
                    }
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .background(
                        RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                            .fill(model.shapeKind == kind ? colors.accentContainer : colors.surface)
                    )
                    .overlay {
                        if new.contains(kind) {
                            RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                                .strokeBorder(colors.accent, lineWidth: 1.5)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(kind.title)
                .accessibilityValue(new.contains(kind) ? Text(canvas: "New") : Text(verbatim: ""))
                .accessibilityIdentifier("shape.\(kind.rawValue)")
                .accessibilityAddTraits(model.shapeKind == kind ? .isSelected : [])
            }
        }
    }
}

/// Fill, arrowheads and line style of new shapes.
struct ShapeOptions: View {
    @Bindable var model: NotebookEditorModel
    @Environment(\.inkColors) private var colors

    /// White, Yellow, Green, Pink, Blue and Orange (e2-shapes), as fills: white opaque, the rest see-through.
    static let fills: [(entry: InkPalette.Entry, hex: String)] = {
        let named = ["White", "Orange"].compactMap { name in InkPalette.pens.first { $0.name == name } }
        let list = [named[0]] + InkPalette.highlighters + [named[1]]
        return list.map { entry in (entry, InkColor.normalized(String(entry.hex.prefix(7)) + (entry.name == "White" ? "FF" : "55"))) }
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text(canvas: "Fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
            // No fill and six fills (e2-shapes): white covers what is under it, the others tint. Seven 46 pt hit
            // areas, 4 apart, fit a phone's 370.
            HStack(spacing: Tokens.Spacing.s1) {
                InkTapArea {
                    model.shapeFill = nil
                } label: {
                    Image(systemName: "circle.slash")
                        .frame(width: 36, height: 36)
                        .background(Circle().strokeBorder(model.shapeFill == nil ? colors.accent : colors.outlineStrong, lineWidth: 2))
                        // The whole hit area is the button, not only the drawn 36 pt ring (it measured 34.6 on screen).
                        .frame(width: PenBoxView.sheetHitTarget, height: PenBoxView.sheetHitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(CanvasL10n.tr("No fill"))
                .accessibilityAddTraits(model.shapeFill == nil ? .isSelected : [])
                ForEach(Self.fills, id: \.hex) { fill in
                    InkTapArea {
                        model.shapeFill = fill.hex
                    } label: {
                        Circle()
                            .fill(fill.entry.color.opacity(fill.entry.name == "White" ? 1 : 0.35))
                            .overlay(Circle().strokeBorder(colors.outlineStrong, lineWidth: 1))
                            .frame(width: 30, height: 30)
                            .padding(3)
                            .overlay(Circle().strokeBorder(model.shapeFill == fill.hex ? colors.accent : Color.clear, lineWidth: 2))
                            .frame(width: PenBoxView.sheetHitTarget, height: PenBoxView.sheetHitTarget)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(fill.entry.title)
                    .accessibilityAddTraits(model.shapeFill == fill.hex ? .isSelected : [])
                    .accessibilityIdentifier("shape.fill.\(fill.entry.name.lowercased())")
                }
            }
            // Arrows as a segment (e2-shapes: None, End, Both); Start stays, so no arrow is lost.
            InkSegmentedControl(Text(canvas: "Arrows"), selection: $model.shapeHeads, segments: [
                InkSegment("none", Text(canvas: "None")), InkSegment("start", Text(canvas: "Start")),
                InkSegment("end", Text(canvas: "End")), InkSegment("both", Text(canvas: "Both")),
            ])
            .accessibilityIdentifier("shape.arrows")
            Text(canvas: "Or draw a shape and hold still")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
            InkSegmentedControl(Text(canvas: "Line"), selection: $model.shapeLineStyle,
                segments: InkLineStyle.allCases.map { InkSegment($0, Text(verbatim: $0.title)) })
            InkSegmentedControl(Text(canvas: "Connectors"), selection: $model.connectorRoute, segments: [
                InkSegment("straight", Text(canvas: "Straight")), InkSegment("elbow", Text(canvas: "Elbow")),
                InkSegment("curved", Text(canvas: "Curved")),
            ])
        }
    }
}

/// A shape's outline as a SwiftUI shape, scaled into its frame.
struct ShapePreview: Shape {
    var fit: InkShapeFit?

    func path(in rect: CGRect) -> Path {
        guard let fit, fit.outline.count >= 4 else { return Path() }
        let points = InkGeometry.points(fit.outline)
        let box = InkGeometry.union(points.map { CGRect(origin: $0, size: .zero) })
        let scale = min(rect.width / max(box.width, 1), rect.height / max(box.height, 1))
        var path = Path()
        path.addLines(points.map { CGPoint(x: rect.midX + ($0.x - box.midX) * scale, y: rect.midY + ($0.y - box.midY) * scale) })
        return path
    }
}
