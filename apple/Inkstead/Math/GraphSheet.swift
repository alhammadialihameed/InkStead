// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// The graph sheet (AUD-19) for a graph object: its functions, one per
/// line, sliders for their parameters, and the plot. Drag to pan, pinch to
/// zoom, tap a curve for the coordinates of its nearest point. Zeros,
/// extrema and crossings can be marked. Nothing changes on the page until
/// Save; a graph inserted for this sheet goes away again without it.
struct GraphSheet: View {
    let model: NotebookEditorModel
    let objectID: String
    var isNew = false

    @State private var fields = InkGraphFields()
    @State private var base: [String: Any] = ["type": "graph"]
    @State private var loaded = false
    /// On at the start (f12-graph): zeros, extrema and crossings are marked.
    @State private var showFeatures = true
    /// The sliders that start at a value from this page's live math (f12-graph).
    @State private var fromPage: Set<String> = []
    @State private var traced: (point: CGPoint, series: Int)?
    @State private var gestureStart: InkGraphFields?
    @State private var settings = InkMathSettings.current
    @State private var saved = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    private var engine: MathBackend { MathEngine.shared }

    private var json: String { fields.json(base: base) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                plotArea
                    .frame(height: 320)
                    .padding(Tokens.Spacing.s4)
                Form {
                    seriesSection
                    if !fields.params.isEmpty { slidersSection }
                    viewSection
                    if showFeatures { featuresSection }
                }
            }
            .navigationTitle(MathL10n.tr("Graph"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(MathL10n.tr("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    // A new graph is inserted; one on the page is saved (f12-graph).
                    InkBarButton(isNew ? MathL10n.tr("Insert graph") : MathL10n.tr("Save graph")) {
                        model.saveGraph(objectID, fields: fields)
                        saved = true
                        dismiss()
                    }
                    .accessibilityIdentifier("graph.save")
                }
            }
        }
        .onAppear(perform: load)
        // Cancel or a swipe down: an empty graph would stay on the page.
        .onDisappear {
            if isNew, !saved { model.removeObject(objectID) }
        }
    }

    // MARK: Plot

    private var plotArea: some View {
        GeometryReader { geo in
            let size = geo.size
            let plot = engine.plot(json, size: size, settings: settings)
            let features = showFeatures ? engine.features(json, settings: settings) : []
            Canvas { context, canvasSize in
                var style = GraphDrawing.Style()
                style.background = UIColor(colors.surfaceRaised)
                style.grid = UIColor(colors.outline)
                style.axis = UIColor(colors.onSurfaceMuted)
                style.label = UIColor(colors.onSurfaceMuted)
                style.showGrid = fields.grid
                style.fontSize = 11
                context.withCGContext { cg in
                    GraphDrawing.draw(plot, in: CGRect(origin: .zero, size: canvasSize), ctx: cg, style: style, separator: settings.separator)
                }
                for feature in features {
                    let p = plot.point(CGPoint(x: feature.x, y: feature.y), in: canvasSize)
                    let ring = Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10))
                    context.stroke(ring, with: .color(colors.onSurface), lineWidth: 2)
                }
                if let traced {
                    let p = plot.point(traced.point, in: canvasSize)
                    context.fill(Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10)), with: .color(colors.accent))
                    let label = context.resolve(Text(verbatim: coordinates(traced.point)).font(.footnote.monospacedDigit()))
                    let labelSize = label.measure(in: canvasSize)
                    let x = min(max(p.x + 8, 4), canvasSize.width - labelSize.width - 4)
                    let y = p.y - labelSize.height - 8 < 4 ? p.y + 8 : p.y - labelSize.height - 8
                    let box = CGRect(x: x - 4, y: y - 2, width: labelSize.width + 8, height: labelSize.height + 4)
                    context.fill(Path(roundedRect: box, cornerRadius: Tokens.Radius.s), with: .color(colors.surfaceRaised))
                    context.draw(label, at: CGPoint(x: x, y: y), anchor: .topLeading)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(colors.outline, lineWidth: 1) // outline-ok: the graph preview's frame, a picture
            )
            .contentShape(Rectangle())
            .gesture(panGesture(plot: plot, size: size))
            .simultaneousGesture(zoomGesture(plot: plot))
            .onTapGesture { location in trace(at: location, plot: plot, size: size) }
            .accessibilityElement()
            .accessibilityLabel(MathL10n.format("Graph of %@", fields.series.map(\.expr).filter { !$0.isEmpty }.joined(separator: ", ")))
            .accessibilityValue(fields.series.map(\.expr).joined(separator: ", "))
            .overlay {
                if !plot.curves.contains(where: { !$0.segments.isEmpty || !$0.points.isEmpty }) {
                    nothingToPlot
                }
            }
        }
    }

    /// f12-graph-error: no function yet, or none that can be drawn (a value missing, a typo); each line below says why.
    private var nothingToPlot: some View {
        let typed = fields.series.contains { !$0.expr.trimmingCharacters(in: .whitespaces).isEmpty }
        return VStack(spacing: Tokens.Spacing.s1) {
            Text(statesTools: typed ? "Nothing to plot" : "Nothing to plot yet")
                .font(.headline)
                .foregroundStyle(colors.onSurface)
            Text(statesTools: typed ? "Check the functions below: each says what is missing." : "Type a function below, like y = x^2.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surface))
        .padding(Tokens.Spacing.s4)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("graph.nothing")
    }

    private func panGesture(plot: InkGraphPlot, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                let start = gestureStart ?? fieldsWithFixedY(plot)
                if gestureStart == nil { gestureStart = start }
                let width = start.xmax - start.xmin
                let height = (start.ymax ?? plot.ymax) - (start.ymin ?? plot.ymin)
                let dx = -Double(value.translation.width / max(size.width, 1)) * width
                let dy = Double(value.translation.height / max(size.height, 1)) * height
                var next = start
                next.xmin += dx
                next.xmax += dx
                next.ymin = (start.ymin ?? plot.ymin) + dy
                next.ymax = (start.ymax ?? plot.ymax) + dy
                fields = next
                traced = nil
            }
            .onEnded { _ in gestureStart = nil }
    }

    private func zoomGesture(plot: InkGraphPlot) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = gestureStart ?? fieldsWithFixedY(plot)
                if gestureStart == nil { gestureStart = start }
                let scale = max(0.05, min(20, Double(value.magnification)))
                let cx = (start.xmin + start.xmax) / 2
                let cy = ((start.ymin ?? plot.ymin) + (start.ymax ?? plot.ymax)) / 2
                let halfX = (start.xmax - start.xmin) / 2 / scale
                let halfY = ((start.ymax ?? plot.ymax) - (start.ymin ?? plot.ymin)) / 2 / scale
                guard halfX > 1e-9, halfX < 1e9, halfY > 1e-9, halfY < 1e9 else { return }
                var next = start
                next.xmin = cx - halfX
                next.xmax = cx + halfX
                next.ymin = cy - halfY
                next.ymax = cy + halfY
                fields = next
                traced = nil
            }
            .onEnded { _ in gestureStart = nil }
    }

    /// Panning or zooming an automatic y range fixes it at what is shown.
    private func fieldsWithFixedY(_ plot: InkGraphPlot) -> InkGraphFields {
        var copy = fields
        copy.ymin = copy.ymin ?? plot.ymin
        copy.ymax = copy.ymax ?? plot.ymax
        return copy
    }

    /// The nearest point of the curve closest to the tap, within reach.
    private func trace(at location: CGPoint, plot: InkGraphPlot, size: CGSize) {
        let value = plot.value(at: location, in: size)
        var best: (point: CGPoint, series: Int, distance: CGFloat)?
        for index in fields.series.indices {
            guard let p = engine.trace(json, series: index, at: value, settings: settings) else { continue }
            let screen = plot.point(p, in: size)
            let distance = hypot(screen.x - location.x, screen.y - location.y)
            if distance < (best?.distance ?? 32) { best = (point: p, series: index, distance: distance) }
        }
        traced = best.map { (point: $0.point, series: $0.series) }
    }

    private func coordinates(_ p: CGPoint) -> String {
        let x = engine.formatNumber(Double(p.x), settings: settings)
        let y = engine.formatNumber(Double(p.y), settings: settings)
        // A comma separator would read as two numbers; use a semicolon then.
        let between = settings.separator == "." ? ", " : "; "
        return "(\(x)\(between)\(y))"
    }

    // MARK: Sections

    private var seriesSection: some View {
        Section {
            ForEach($fields.series) { $series in
                let index = fields.series.firstIndex { $0.id == series.id } ?? 0
                VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                    HStack(spacing: Tokens.Spacing.s2) {
                        Circle()
                            .fill(Color(cgColor: CanvasRenderer.cgColor(series.color, fallback: UIColor.systemBlue.cgColor))) // ink-content: the curve's own color, as on the page
                            .frame(width: 12, height: 12)
                            .accessibilityHidden(true)
                        InkTextField(Text(verbatim: MathL10n.tr("y = a·x^2, x = 3, (cos t, sin t) or (1, 2), (3, 4)")), text: $series.expr,
                                     prompt: Text(verbatim: MathL10n.tr("y = a·x^2, x = 3, (cos t, sin t) or (1, 2), (3, 4)")),
                                     leftToRight: true, labelHidden: true)
                            .font(.body.monospaced())
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .onSubmit(syncParameters)
                            // The expression is math, left to right; the row and its message follow the language.
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    if let error = curveError(index) {
                        Text(verbatim: error)
                            .font(.footnote)
                            .foregroundStyle(colors.danger)
                            .accessibilityIdentifier("graph.curveError")
                    }
                }
            }
            .onDelete { offsets in
                fields.series.remove(atOffsets: offsets)
                syncParameters()
            }
            InkMenuItemButton(MathL10n.tr("Add function"), systemImage: "plus") {
                let palette = ["#1F6FEB", "#D1453B", "#1E8E3E", "#8A3FFC", "#E37400", "#00687A"]
                fields.series.append(.init(expr: "", color: palette[fields.series.count % palette.count], style: "solid"))
            }
            .accessibilityIdentifier("graph.addFunction")
        } header: {
            Text(math: "Functions")
        } footer: {
            Text(math: "Tap a curve to see its coordinates. Drag to move the view and pinch to zoom.")
        }
        .onChange(of: fields.series.map(\.expr)) { syncParameters() }
    }

    private func curveError(_ index: Int) -> String? {
        let plot = engine.plot(json, size: CGSize(width: 64, height: 64), settings: settings)
        guard index < plot.curves.count, let error = plot.curves[index].error, !fields.series[index].expr.isEmpty else { return nil }
        return error
    }

    private var slidersSection: some View {
        Section {
            ForEach(fields.params.keys.sorted(), id: \.self) { name in
                if let param = fields.params[name] {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                        Text(verbatim: "\(name) = \(engine.formatNumber(param.value, settings: settings))")
                            .font(.body.monospacedDigit())
                        // The name and value stand above it; the range's ends below, as the system slider's labels were.
                        InkSlider(Text(verbatim: name), value: Binding(get: { fields.params[name]?.value ?? param.value }, set: { value in
                            fields.params[name]?.value = value
                            traced = nil
                        }), in: param.min...max(param.max, param.min + 1e-9),
                                  valueText: Text(verbatim: engine.formatNumber(fields.params[name]?.value ?? param.value, settings: settings)),
                                  labelHidden: true)
                        HStack {
                            Text(verbatim: engine.formatNumber(param.min, settings: settings))
                            Spacer()
                            Text(verbatim: engine.formatNumber(param.max, settings: settings))
                        }
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .accessibilityHidden(true)
                    }
                    .environment(\.layoutDirection, .leftToRight)
                }
            }
        } header: {
            Text(math: "Sliders")
        } footer: {
            ForEach(fromPage.sorted(), id: \.self) { name in
                Text(verbatim: MathL10n.format("%1$@ is a name without a value here, so it gets a slider. It starts at %1$@ from this page.", name))
            }
        }
    }

    private var viewSection: some View {
        Section {
            InkToggle(MathL10n.tr("Grid"), isOn: $fields.grid)
            InkToggle(MathL10n.tr("Equal x and y scale"), isOn: $fields.equal)
            InkToggle(MathL10n.tr("Mark zeros, extrema and crossings"), isOn: $showFeatures)
            InkMenuItemButton(MathL10n.tr("Reset view"), systemImage: "arrow.counterclockwise") {
                fields.xmin = -10
                fields.xmax = 10
                fields.ymin = nil
                fields.ymax = nil
                traced = nil
            }
        } header: {
            Text(math: "View")
        }
    }

    private var featuresSection: some View {
        let features = engine.features(json, settings: settings)
        return Section {
            if features.isEmpty {
                Text(math: "Nothing to mark in this view")
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            ForEach(features, id: \.self) { feature in
                InkMenuItemButton {
                    traced = (point: CGPoint(x: feature.x, y: feature.y), series: feature.series)
                } label: {
                    HStack {
                        Text(verbatim: featureTitle(feature.kind))
                        Spacer()
                        Text(verbatim: coordinates(CGPoint(x: feature.x, y: feature.y)))
                            .font(.body.monospacedDigit())
                            .foregroundStyle(colors.onSurfaceMuted)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
            }
        } header: {
            Text(math: "Marked points")
        }
    }

    private func featureTitle(_ kind: InkGraphFeatureKind) -> String {
        switch kind {
        case .zero: MathL10n.tr("Zero")
        case .minimum: MathL10n.tr("Minimum")
        case .maximum: MathL10n.tr("Maximum")
        case .intersection: MathL10n.tr("Crossing")
        }
    }

    // MARK: Data

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let object = model.canvas?.pageView.object(objectID) else { return }
        let all = object.fields
        fields = InkGraphFields(all)
        var rest = all
        for key in ["view", "series", "params"] { rest.removeValue(forKey: key) }
        base = rest
        if fields.series.isEmpty {
            fields.series.append(.init(expr: "", color: "#1F6FEB", style: "solid"))
        }
    }

    /// Adds a slider for each new parameter and drops the ones no function
    /// uses any more.
    private func syncParameters() {
        let names = engine.parameters(fields.series.map(\.expr).filter { !$0.isEmpty }, settings: settings)
        var next: [String: InkGraphFields.Param] = [:]
        for name in names {
            if let kept = fields.params[name] {
                next[name] = kept
            } else if let value = Self.pageValue(name, in: model.liveMath) {
                // A name this page gives a value starts there (f12-graph: g starts at 9.86).
                next[name] = InkGraphFields.Param(value: value, min: min(0, value * 2), max: max(0, value * 2) + (value == 0 ? 1 : 0))
                fromPage.insert(name)
            } else {
                next[name] = InkGraphFields.Param(value: 1, min: -5, max: 5)
            }
        }
        fromPage = fromPage.intersection(names)
        if next != fields.params { fields.params = next }
    }

    /// The value live math gives `name` on this page, if it reads as a number.
    static func pageValue(_ name: String, in reading: LiveMathReading) -> Double? {
        guard let line = reading.lines.last(where: { $0.name == name && $0.status == "ok" }) else { return nil }
        let text = line.answer.replacingOccurrences(of: ",", with: ".").filter { "0123456789.-".contains($0) }
        return Double(text)
    }
}
