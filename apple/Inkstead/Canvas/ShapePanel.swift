// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The shape panel (PEN-19, PEN-33): the shapes in three groups, fill, arrowheads and line style.
/// The shape tool then draws the chosen shape by dragging, or tap by tap for the polylines and curve.
struct ShapePanel: View {
    @Bindable var model: NotebookEditorModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    private let columns = [GridItem(.adaptive(minimum: 64), spacing: Tokens.Spacing.s2)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    // Three groups in the core's order (PEN-33, shapes T9).
                    ForEach(model.shapePanelGroups) { group in
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                            Text(verbatim: group.title)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(colors.onSurfaceMuted)
                                .accessibilityAddTraits(.isHeader)
                            grid(group.kinds)
                        }
                    }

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
                    Button(CanvasL10n.tr("Done")) { dismiss() }
                }
            }
        }
    }

    private func grid(_ kinds: [InkShapeKind]) -> some View {
        let new = model.newShapeKinds
        return LazyVGrid(columns: columns, spacing: Tokens.Spacing.s2) {
            ForEach(kinds) { kind in
                Button {
                    model.shapeKind = kind
                    model.selectTool(.shape)
                    dismiss()
                } label: {
                    VStack(spacing: Tokens.Spacing.s1) {
                        ShapePreview(fit: model.libraryCanvas?.panelShape(kind: kind.coreName, rect: CGRect(x: 4, y: 4, width: 32, height: 32)))
                            .stroke(colors.onSurface, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                            .frame(width: 40, height: 40)
                            // New in M12: ringed (PEN-33, shapes T9).
                            .padding(3)
                            .overlay(Circle().strokeBorder(new.contains(kind) ? colors.accent : Color.clear, lineWidth: 1.5))
                        Text(verbatim: kind.title)
                            .font(.caption2)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .background(
                        RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                            .fill(model.shapeKind == kind ? colors.accentContainer : colors.surface)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(kind.title)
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

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text(canvas: "Fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Spacing.s2) {
                    Button {
                        model.shapeFill = nil
                    } label: {
                        Image(systemName: "circle.slash")
                            .frame(width: 36, height: 36)
                            .background(Circle().strokeBorder(model.shapeFill == nil ? colors.accent : colors.outline, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(CanvasL10n.tr("No fill"))
                    ForEach(InkPalette.pens) { entry in
                        let fill = InkColor.normalized(String(entry.hex.prefix(7)) + "55")
                        Button {
                            model.shapeFill = fill
                        } label: {
                            Circle()
                                .fill(entry.color.opacity(0.35))
                                .frame(width: 30, height: 30)
                                .padding(3)
                                .overlay(Circle().strokeBorder(model.shapeFill == fill ? colors.accent : Color.clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(entry.title)
                    }
                }
            }
            Picker(selection: $model.shapeHeads) {
                Text(canvas: "No arrowheads").tag("none")
                Text(canvas: "At the start").tag("start")
                Text(canvas: "At the end").tag("end")
                Text(canvas: "At both ends").tag("both")
            } label: {
                Text(canvas: "Arrowheads")
            }
            .pickerStyle(.menu)
            Picker(selection: $model.shapeLineStyle) {
                ForEach(InkLineStyle.allCases) { style in
                    Text(verbatim: style.title).tag(style)
                }
            } label: {
                Text(canvas: "Line")
            }
            .pickerStyle(.segmented)
            Picker(selection: $model.connectorRoute) {
                Text(canvas: "Straight").tag("straight")
                Text(canvas: "Elbow").tag("elbow")
                Text(canvas: "Curved").tag("curved")
            } label: {
                Text(canvas: "Connectors")
            }
            .pickerStyle(.segmented)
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
