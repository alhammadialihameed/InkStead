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
    @State private var draft = MathReadingDraft()
    @State private var correcting = false
    @State private var reading = false
    @State private var recognition: InkMathRecognition?
    @State private var readFailed = false
    @State private var outcome: MathOutcome?
    @State private var preview: UIImage?
    @State private var handwriting: UIImage?
    @State private var settings = InkMathSettings.current
    /// "LaTeX copied" shows in the sheet, not under it (f12-recognize-copied).
    @State private var copied = false
    @FocusState private var fieldFocused: Bool

    /// The symbol keys under the field (f12-mathsheet): what each puts in, and its label.
    static let symbols: [(label: String, insert: String)] = [
        ("π", "\\pi "), ("√", "\\sqrt{}"), ("x²", "^{2}"), ("a/b", "\\frac{}{}"), ("×", "\\times "),
        ("±", "\\pm "), ("θ", "\\theta "), ("Δ", "\\Delta "), ("≈", "\\approx "), ("≤", "\\le "),
    ]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.colorScheme) private var scheme
    @Environment(\.inkColors) private var colors

    private var engine: MathBackend { MathEngine.shared }
    /// The Lumen look of Math (`LumenFlags.math`, off by default): the answer as a card, capsule symbol keys.
    private var lumen: Bool { LumenFlags.shared.math }

    private var hasReading: Bool {
        lumen && !readFailed && recognition?.candidates.isEmpty == false
    }

    private var editingReading: Bool { hasReading && !draft.typing }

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

    /// The end of the answer or the solution, scrolled to when it comes (Lumen).
    static let outcomeEnd = "math.outcome.end"

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            Form {
                if reading {
                    Section {
                        HStack(spacing: Tokens.Spacing.s3) {
                            ProgressView()
                            Text(math: "Reading the handwriting…")
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                    }
                } else {
                    // f12-recognize-reading: only the status while reading; then the formula and what to do with it.
                    if readFailed {
                        // f12-recognize-fallback: the reason first, and the field ready to type.
                        Section {
                            Label { Text(math: "Inkstead could not read a formula here. Type it instead.") } icon: {
                                Image(systemName: "exclamationmark.triangle")
                            }
                            .foregroundStyle(colors.warning)
                            .accessibilityIdentifier("math.readFailed")
                        }
                    }
                    if lumen, let handwriting {
                        Section {
                            Image(uiImage: handwriting)
                                .resizable().scaledToFit()
                                .frame(maxWidth: handwriting.size.width, maxHeight: handwriting.size.height)
                                .frame(maxWidth: .infinity)
                                .accessibilityLabel(MathL10n.tr("The handwriting the formula was read from"))
                                .accessibilityIdentifier("math.handwriting")
                        } header: {
                            Text(verbatim: LumenMathStrings.tr("Your handwriting"))
                        }
                    }
                    formulaSection
                    if !lumen { alternativesSection }
                    if let outcome { outcomeSection(outcome) }
                    actionsSection
                    settingsSection
                }
            }
            // Lumen: the whole result card above the keyboard when the answer or the solution comes (the solution
            // card was half under it on an iPhone).
            .onChange(of: outcome) { _, new in
                guard lumen, new != nil else { return }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(120))
                    withAnimation(InkMotion.movement(Tokens.Motion.scroll)) { proxy.scrollTo(Self.outcomeEnd, anchor: .bottom) }
                }
            }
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
                        model.insertFormula(latex, source: lumen ? draft.insertion(for: source) : source)
                        dismiss()
                    }
                    .disabled(latex == nil)
                    .accessibilityIdentifier("math.insert")
                }
            }
        }
        .task {
            if case .typed = source { fieldFocused = true }
            await load()
            if readFailed {
                if lumen { formula = draft.switchInput(from: formula) }
                fieldFocused = true
            }
        }
        .task(id: "\(latex ?? "")|\(scheme == .dark)") { await renderPreview() }
        .task(id: scheme == .dark) { drawHandwriting() }
        .onChange(of: formula) { outcome = nil }
        .onChange(of: settings) { outcome = nil }
    }

    // MARK: Sections

    private var formulaSection: some View {
        Section {
            if !editingReading || correcting {
                let label = editingReading ? LumenMathStrings.tr("Correct reading") : MathL10n.tr("Type a formula or LaTeX")
                InkTextField(Text(verbatim: label), text: $formula,
                             prompt: Text(verbatim: label), kind: .multiline,
                             leftToRight: true, focus: $fieldFocused, labelHidden: true)
                    .font(.body.monospaced())
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    // Lumen: the left-to-right field laid out left to right too, so its inset is the same as in English
                    // (in Arabic the first character touched the edge).
                    .environment(\.layoutDirection, lumen ? .leftToRight : layoutDirection)
                    .accessibilityIdentifier("math.formula")
                symbolKeys
            }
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
            } else if latex == nil {
                Text(math: "The formula shows here as you type.")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(maxWidth: .infinity)
            }
            if editingReading, let recognition {
                let choices = MathReadingDraft.choices(recognition.candidates, current: formula)
                if choices.count > 1 {
                    LumenMathReadings(choices: choices, current: formula, display: { value in
                        (try? engine.displayText(value, settings: settings)) ?? value
                    }, choose: { value in
                        formula = value
                        fieldFocused = false
                        correcting = false
                    })
                }
            }
            if hasReading {
                readingControls
            }
            if lumen, latex != nil {
                let can = abilities
                LumenMathOperations(abilities: can, evaluate: { evaluateOrExplain(can) }, solve: solve, graph: graph)
            }
            if !lumen, let handwriting {
                // The strokes it is read from, at their own size: sharp, in the theme's ink (T3).
                Image(uiImage: handwriting)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(MathL10n.tr("The handwriting the formula was read from"))
                    .accessibilityIdentifier("math.handwriting")
            }
        } header: {
            if editingReading { Text(verbatim: LumenMathStrings.tr("Read as")) }
            else { Text(math: "Formula") }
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
                if !draft.typing, recognition?.fromText == true, !(recognition?.candidates.isEmpty ?? true) {
                    Text(math: "No math model is installed, so the text recognizer read this. Check it before you use it.")
                }
            }
        }
    }

    private var readingControls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { inputButtons }.fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 8) { inputButtons }
        }
    }

    @ViewBuilder private var inputButtons: some View {
        if editingReading {
            InkButton(variant: .quiet, action: {
                correcting.toggle()
                fieldFocused = correcting
            }) {
                Text(verbatim: correcting ? MathL10n.tr("Done") : LumenMathStrings.tr("Correct reading"))
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("math.correctReading")
        }
        InkButton(variant: .quiet, action: {
            formula = draft.switchInput(from: formula)
            correcting = false
            fieldFocused = draft.typing
            outcome = nil
        }) {
            Text(verbatim: draft.typing ? LumenMathStrings.tr("Use handwriting") : LumenMathStrings.tr("Type instead"))
                .frame(minHeight: 44)
        }
        .accessibilityIdentifier("math.switchInput")
    }

    /// π √ x² a/b × ± θ Δ ≈ ≤: each puts its LaTeX at the end of the formula.
    private var symbolKeys: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.s1) {
                ForEach(Self.symbols, id: \.label) { key in
                    InkTapArea {
                        formula += key.insert
                        fieldFocused = true
                    } label: {
                        Text(verbatim: key.label)
                            .font(.body.weight(.medium))
                            .foregroundStyle(colors.onSurface)
                            .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                            .background(RoundedRectangle(cornerRadius: lumen ? 100 : Tokens.Radius.m, style: .continuous)
                                .fill(colors.surfaceSunken))
                    }
                    .accessibilityLabel(Text(verbatim: key.label))
                    .accessibilityIdentifier("math.symbol.\(key.label)")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(math: "Symbols"))
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder
    private var alternativesSection: some View {
        let others = (recognition?.candidates ?? []).filter { $0.latex != formula }
        if !others.isEmpty, recognition != nil {
            Section {
                ForEach(others.prefix(2), id: \.self) { candidate in
                    InkMenuItemButton {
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
                if lumen {
                    // Lumen: the core's answer as a card, "= 7.5" left to right in every language.
                    LumenMathAnswer(caption: MathL10n.tr("Answer"), formula: "= " + text)
                        .id(Self.outcomeEnd)
                } else {
                    resultRow(MathL10n.tr("Answer"), value: text)
                }
            case .solutions(let variable, let texts, let exact):
                if texts.isEmpty {
                    Text(math: "No solution in this range")
                } else {
                    // f12-recognize-result: "Solved for L", the solution, and Insert result.
                    Text(verbatim: MathL10n.format("Solved for %@", variable))
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(Array(texts.enumerated()), id: \.offset) { _, text in
                        if lumen {
                            LumenMathAnswer(caption: nil, formula: "\(variable) = \(text)")
                        } else {
                            resultRow(variable, value: text)
                        }
                    }
                    InkTapArea {
                        model.insertFormula("\(variable) = \(texts[0])", source: .typed)
                        dismiss()
                    } label: {
                        Label { Text(math: "Insert result") } icon: { Image(systemName: "text.insert") }
                            .foregroundStyle(colors.accent)
                            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("math.insertResult")
                    Text(verbatim: MathL10n.format("Solve works with one unknown; here it is %@.", variable))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .id(exact ? Self.outcomeEnd : "math.outcome.note")
                    if !exact {
                        Text(verbatim: MathL10n.format(
                            "Found numerically between %@ and %@.",
                            GraphDrawing.tickText(Self.solveRange.lowerBound, separator: settings.separator),
                            GraphDrawing.tickText(Self.solveRange.upperBound, separator: settings.separator)
                        ))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .id(Self.outcomeEnd)
                    }
                }
            case .failure(let message):
                Text(verbatim: message).foregroundStyle(colors.danger)
                    .id(Self.outcomeEnd)
            }
        }
    }

    private func resultRow(_ label: String, value: String) -> some View {
        HStack {
            Text(verbatim: label).foregroundStyle(colors.onSurfaceMuted)
            Spacer()
            // The value is math, left to right; the label follows the app's language.
            Text(verbatim: value)
                .font(.body.monospacedDigit())
                .textSelection(.enabled)
                .environment(\.layoutDirection, .leftToRight)
        }
        .accessibilityElement(children: .combine)
    }

    private var actionsSection: some View {
        let can = lumen ? InkMathAbilities() : abilities
        return Section {
            // Evaluate is always offered; with unknowns it says what to use instead (f12-recognize-error).
            if !lumen {
                if latex != nil {
                    InkMenuItemButton(MathL10n.tr("Evaluate"), systemImage: "equal") { evaluateOrExplain(can) }
                        .accessibilityIdentifier("math.evaluate")
                }
                if can.solve, let unknown = can.unknowns.first {
                    InkMenuItemButton(MathL10n.format("Solve for %@", unknown), systemImage: "x.squareroot") { solve() }
                        .accessibilityIdentifier("math.solve")
                }
                if can.graph {
                    InkMenuItemButton(MathL10n.tr("Graph"), systemImage: "chart.xyaxis.line") { graph() }
                        .accessibilityIdentifier("math.graph")
                }
            }
            InkMenuItemButton(MathL10n.tr("Copy LaTeX"), systemImage: "doc.on.doc") {
                guard let latex else { return }
                UIPasteboard.general.string = latex
                copied = true
                UIAccessibility.post(notification: .announcement, argument: MathL10n.tr("LaTeX copied"))
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(2))
                    copied = false
                }
            }
            .disabled(latex == nil)
            if copied {
                Label { Text(math: "LaTeX copied") } icon: { Image(systemName: "checkmark") }
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityIdentifier("math.copied")
            }
        }
    }

    private var settingsSection: some View {
        Section {
            InkStepper(Text(verbatim: MathL10n.format("Decimal places: %lld", Int(settings.decimals))),
                       value: Binding(get: { Int(settings.decimals) }, set: { value in
                           settings.decimals = UInt32(value)
                           InkMathSettings.setDecimals(value)
                       }), in: 0...10)
            InkPicker(selection: Binding(get: { settings.degrees }, set: { on in
                settings.degrees = on
                InkMathSettings.setDegrees(on)
            })) {
                Text(math: "Radians").tag(false)
                Text(math: "Degrees").tag(true)
            } label: {
                Text(verbatim: MathL10n.tr("Angles"))
            }
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                HStack {
                    Text(math: "Answer pen color")
                        .font(.body)
                        .foregroundStyle(colors.onSurface)
                    Spacer()
                    Text(verbatim: settings.answerColor.title)
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Tokens.Spacing.s2) {
                        ForEach(InkMathAnswerColor.allCases) { choice in
                            let isSelected = settings.answerColor == choice
                            InkTapArea {
                                settings.answerColor = choice
                                InkMathSettings.setAnswerColor(choice)
                                model.refreshLiveMathAppearance()
                            } label: {
                                ZStack {
                                    if choice == .penColor {
                                        Circle()
                                            .fill(colors.surfaceSunken)
                                            .frame(width: 32, height: 32)
                                        Image(systemName: "pencil.tip")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(colors.onSurface)
                                            .accessibilityHidden(true)
                                    } else {
                                        Circle()
                                            .fill(Color(choice.resolvedUIColor(penHex: nil, highContrast: false)))
                                            .frame(width: 32, height: 32)
                                    }
                                    if isSelected {
                                        Image(systemName: "checkmark")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(choice == .penColor ? colors.accent : .white)
                                            .offset(y: choice == .penColor ? 11 : 0)
                                            .accessibilityHidden(true)
                                    }
                                }
                                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                                .inkSelected(isSelected, in: Circle(), unselectedFill: .clear)
                                .contentShape(Circle())
                            }
                            .accessibilityLabel(Text(verbatim: MathL10n.tr("Answer pen color") + ", " + choice.title))
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                            .accessibilityIdentifier("math.answerColor.\(choice.rawValue)")
                        }
                    }
                }
            }
            .padding(.vertical, 4)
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
                if let best = result.candidates.first, !lumen || !best.latex.isEmpty {
                    formula = best.latex
                } else {
                    readFailed = true
                }
            } catch {
                readFailed = true
            }
        }
    }

    private func evaluateOrExplain(_ can: InkMathAbilities) {
        if can.evaluate {
            evaluate()
        } else {
            let unknowns = ListFormatter.localizedString(byJoining: can.unknowns)
            outcome = .failure(MathL10n.tr("This has unknowns. Use Solve or Graph.")
                               + (can.unknowns.isEmpty ? "" : "\n" + MathL10n.format("Unknown here: %@", unknowns)))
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
        if lumen { preview = nil }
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
