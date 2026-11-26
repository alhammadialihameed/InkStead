// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// What Evaluate or Solve gave.
enum MathOutcome: Equatable {
    case answer(String)
    case solutions(variable: String, texts: [String], exact: Bool)
    case failure(String)
}

/// The math sheet (AUD-18): the formula read from a lasso selection, typed
/// from the insert menu, or of a formula object; rendered with KaTeX, with
/// its LaTeX below, and Evaluate, Solve, Graph, Copy LaTeX and Insert as
/// formula. The parser and solver are the core's.
struct MathSheet: View {
    let model: NotebookEditorModel
    let source: MathSource

    /// Solve looks for solutions in this range when it cannot solve exactly.
    static let solveRange: ClosedRange<Double> = -100...100

    @State private var formula = ""
    @State private var reading = false
    @State private var recognition: InkMathRecognition?
    @State private var readFailed = false
    @State private var outcome: MathOutcome?
    @State private var preview: UIImage?
    @State private var handwriting: UIImage?
    @State private var settings = InkMathSettings.current

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.inkColors) private var colors

    private var engine: MathBackend { MathEngine.shared }

    private var latex: String? {
        let trimmed = formula.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return try? engine.latex(trimmed, settings: settings)
    }

    private var parseError: String? {
        let trimmed = formula.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        do {
            _ = try engine.latex(trimmed, settings: settings)
            return nil
        } catch let failure as InkMathFailure {
            return failure.message
        } catch {
            return error.userMessage
        }
    }

    private var abilities: InkMathAbilities {
        (try? engine.abilities(formula, settings: settings)) ?? InkMathAbilities()
    }

    private var isEditing: Bool {
        if case .object = source { return true }
        return false
    }

    var body: some View {
        NavigationStack {
            Form {
                if reading {
                    Section {
                        HStack(spacing: Tokens.Spacing.s3) {
                            ProgressView()
                            Text(math: "Reading the handwriting…")
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                    }
                }
                formulaSection
                alternativesSection
                if let outcome { outcomeSection(outcome) }
                actionsSection
                settingsSection
            }
            .navigationTitle(MathL10n.tr("Formula"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(MathL10n.tr("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(isEditing ? MathL10n.tr("Save formula") : MathL10n.tr("Insert as formula")) {
                        guard let latex else { return }
                        model.insertFormula(latex, source: source)
                        dismiss()
                    }
                    .disabled(latex == nil)
                    .accessibilityIdentifier("math.insert")
                }
            }
        }
        .task { await load() }
        .task(id: "\(latex ?? "")|\(scheme == .dark)") { await renderPreview() }
        .task(id: scheme == .dark) { drawHandwriting() }
        .onChange(of: formula) { outcome = nil }
        .onChange(of: settings) { outcome = nil }
    }

    // MARK: Sections

    private var formulaSection: some View {
        Section {
            TextField(MathL10n.tr("Type a formula or LaTeX"), text: $formula, axis: .vertical) // ink-native: FormulaUITests reads this field by its identifier as a text field; InkTextField has no field identifier yet
                .font(.body.monospaced())
                .lineLimit(1...4)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityIdentifier("math.formula")
            if let preview {
                // At most its own size: the snapshot is drawn at the screen's
                // scale, and stretching it to the row blurred it (#171).
                Image(uiImage: preview)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: preview.size.width, maxHeight: min(120, preview.size.height))
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(MathL10n.tr("Formula") + ": " + formula)
            } else if latex != nil, let text = try? engine.displayText(formula, settings: settings) {
                Text(verbatim: text)
                    .font(.system(.title2, design: .serif))
                    .frame(maxWidth: .infinity)
                    .environment(\.layoutDirection, .leftToRight)
            }
            if let handwriting {
                // The strokes it is read from, at their own size: sharp, in the theme's ink (T3).
                Image(uiImage: handwriting)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(MathL10n.tr("The handwriting the formula was read from"))
                    .accessibilityIdentifier("math.handwriting")
            }
        } header: {
            Text(math: "Formula")
        } footer: {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                if let parseError {
                    Text(verbatim: parseError).foregroundStyle(colors.danger)
                } else if let latex {
                    Text(verbatim: latex)
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                        .environment(\.layoutDirection, .leftToRight)
                }
                if recognition?.fromText == true, !(recognition?.candidates.isEmpty ?? true) {
                    Text(math: "No math model is installed, so the text recognizer read this. Check it before you use it.")
                }
                if readFailed {
                    Text(math: "Inkstead could not read a formula here. Type it instead.")
                }
            }
        }
    }

    @ViewBuilder
    private var alternativesSection: some View {
        let others = (recognition?.candidates ?? []).filter { $0.latex != formula }
        if !others.isEmpty, recognition != nil {
            Section {
                ForEach(others.prefix(2), id: \.self) { candidate in
                    InkTapArea(inList: true) {
                        formula = candidate.latex
                    } label: {
                        Text(verbatim: (try? engine.displayText(candidate.latex, settings: settings)) ?? candidate.latex)
                            .font(.system(.body, design: .serif))
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    .accessibilityHint(MathL10n.tr("Use this reading"))
                }
            } header: {
                Text(math: "Other readings")
            }
        }
    }

    private func outcomeSection(_ outcome: MathOutcome) -> some View {
        Section {
            switch outcome {
            case .answer(let text):
                resultRow(MathL10n.tr("Answer"), value: text)
            case .solutions(let variable, let texts, let exact):
                if texts.isEmpty {
                    Text(math: "No solution in this range")
                } else {
                    ForEach(Array(texts.enumerated()), id: \.offset) { _, text in
                        resultRow(variable, value: text)
                    }
                    if !exact {
                        Text(verbatim: MathL10n.format(
                            "Found numerically between %@ and %@.",
                            GraphDrawing.tickText(Self.solveRange.lowerBound, separator: settings.separator),
                            GraphDrawing.tickText(Self.solveRange.upperBound, separator: settings.separator)
                        ))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                    }
                }
            case .failure(let message):
                Text(verbatim: message).foregroundStyle(colors.danger)
            }
        }
    }

    private func resultRow(_ label: String, value: String) -> some View {
        HStack {
            Text(verbatim: label).foregroundStyle(colors.onSurfaceMuted)
            Spacer()
            Text(verbatim: value)
                .font(.body.monospacedDigit())
                .textSelection(.enabled)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .combine)
    }

    private var actionsSection: some View {
        let can = abilities
        return Section {
            if can.evaluate {
                InkTapArea(inList: true) { evaluate() } label: { Label(MathL10n.tr("Evaluate"), systemImage: "equal").foregroundStyle(.tint) }
                    .accessibilityIdentifier("math.evaluate")
            }
            if can.solve, let unknown = can.unknowns.first {
                InkTapArea(inList: true) { solve() } label: { Label(MathL10n.format("Solve for %@", unknown), systemImage: "x.squareroot").foregroundStyle(.tint) }
                    .accessibilityIdentifier("math.solve")
            }
            if can.graph {
                InkTapArea(inList: true) { graph() } label: { Label(MathL10n.tr("Graph"), systemImage: "chart.xyaxis.line").foregroundStyle(.tint) }
                    .accessibilityIdentifier("math.graph")
            }
            InkTapArea(inList: true) {
                guard let latex else { return }
                UIPasteboard.general.string = latex
                model.toast = EditorToast(message: MathL10n.tr("LaTeX copied"))
            } label: {
                Label(MathL10n.tr("Copy LaTeX"), systemImage: "doc.on.doc").foregroundStyle(.tint)
            }
            .disabled(latex == nil)
        }
    }

    private var settingsSection: some View {
        Section {
            InkStepper(Text(verbatim: MathL10n.format("Decimal places: %lld", Int(settings.decimals))), value: Binding(get: { Int(settings.decimals) }, set: { value in
                settings.decimals = UInt32(value)
                InkMathSettings.setDecimals(value)
            }), in: 0...10)
            InkPicker(MathL10n.tr("Angles"), selection: Binding(get: { settings.degrees }, set: { on in
                settings.degrees = on
                InkMathSettings.setDegrees(on)
            })) {
                Text(math: "Radians").tag(false)
                Text(math: "Degrees").tag(true)
            }
        } header: {
            Text(math: "Settings")
        }
    }

    // MARK: Actions

    private func load() async {
        switch source {
        case .typed:
            break
        case .object(let id):
            formula = model.canvas?.pageView.object(id)?.string("latex") ?? ""
        case .strokes(let ids):
            reading = true
            defer { reading = false }
            do {
                let result = try await model.recognizeMath(strokes: ids)
                recognition = result
                if let best = result.candidates.first {
                    formula = best.latex
                } else {
                    readFailed = true
                }
            } catch {
                readFailed = true
            }
        }
    }

    private func evaluate() {
        do {
            outcome = .answer(try engine.evaluate(formula, settings: settings).text)
        } catch let failure as InkMathFailure {
            outcome = .failure(failure.message)
        } catch {
            outcome = .failure(error.userMessage)
        }
    }

    private func solve() {
        do {
            let s = try engine.solve(formula, settings: settings, from: Self.solveRange.lowerBound, to: Self.solveRange.upperBound)
            outcome = .solutions(variable: s.variable, texts: s.texts, exact: s.exact)
        } catch let failure as InkMathFailure {
            outcome = .failure(failure.message)
        } catch {
            outcome = .failure(error.userMessage)
        }
    }

    /// "Graph": a graph object with this formula, then the graph sheet.
    private func graph() {
        guard let object = model.insertGraph([formula]) else { return }
        model.canvasSheet = .graph(object.id, isNew: true)
    }

    /// The handwriting preview: the strokes' outlines in the theme's ink on the sheet's own color.
    private func drawHandwriting() {
        let strokes = model.mathStrokes(for: source)
        let bounds = strokes.reduce(CGRect.null) { $0.union($1.bbox) }
        guard !bounds.isNull else {
            handwriting = nil
            return
        }
        let size = MathHandwriting.size(of: bounds, maxWidth: 320)
        handwriting = MathHandwriting.image(strokes: strokes, size: size, scale: UITraitCollection.current.displayScale,
                                            ink: UIColor(colors.onSurface), background: nil)
    }

    private func renderPreview() async {
        guard let latex, RenderService.hasAssets else {
            preview = nil
            return
        }
        let dark = scheme == .dark
        let key = RenderKey.make(kind: "math", source: latex, display: true, dark: dark, library: model.library)
        let output = await RenderCache.output(kind: "math", source: latex, display: true, dark: dark, library: model.library, key: key)
        guard !Task.isCancelled else { return }
        if output.isValid {
            preview = await RenderService.shared.mathImage(
                html: output.markup, fontSize: 32, color: UIColor(colors.onSurface), display: true, key: key
            )
        } else {
            preview = nil
        }
    }
}
