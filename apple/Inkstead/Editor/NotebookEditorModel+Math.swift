// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

/// Where the math sheet's formula comes from.
enum MathSource: Hashable {
    /// Typed from the insert menu.
    case typed
    /// A lasso selection of strokes, read by the recognizer.
    case strokes([String])
    /// A formula object on the page, to edit.
    case object(String)
}

// Formulas and graphs in the notebook editor (AUD-18, AUD-19): reading a
// selection as a formula, inserting and editing formula and graph objects.
extension NotebookEditorModel {
    var mathPage: MathPageBackend? { page as? MathPageBackend }

    /// One selected formula or graph object, for the lasso bar.
    var selectedMathObject: InkObject? {
        let chosen = selectedObjects
        guard canvasSelection.strokes.isEmpty, chosen.count == 1, chosen[0].mathType != nil else { return nil }
        return chosen[0]
    }

    func openMath(for object: InkObject) {
        canvasSheet = object.isGraph ? .graph(object.id) : .math(.object(object.id))
    }

    /// "Math" on the lasso bar.
    func openMathForSelection() {
        guard !canvasSelection.strokes.isEmpty else { return }
        canvasSheet = .math(.strokes(canvasSelection.strokes))
    }

    /// Reads strokes as a formula, off the main thread.
    func recognizeMath(strokes ids: [String]) async throws -> InkMathRecognition {
        guard let reader = mathPage else { return InkMathRecognition(candidates: [], engine: "", fromText: true) }
        let settings = InkMathSettings.current
        let box = UncheckedMathPage(reader)
        return try await Task.detached(priority: .userInitiated) {
            try box.page.recognizeMath(strokes: ids, settings: settings)
        }.value
    }

    /// The bounds of strokes on the open page.
    func bounds(ofStrokes ids: [String]) -> CGRect {
        let boxes = ids.compactMap { canvas?.pageView.stroke($0)?.bbox }
        return boxes.reduce(CGRect.null) { $0.union($1) }
    }

    /// "Insert as formula": a formula object below the strokes it was read
    /// from (they stay on the page), or at the insert point; or the LaTeX
    /// of an existing formula object.
    func insertFormula(_ latex: String, source: MathSource) {
        switch source {
        case .object(let id):
            updateObject(id, ["latex": latex])
        case .strokes(let ids):
            let box = bounds(ofStrokes: ids)
            let at = box.isNull ? defaultInsertPoint : CGPoint(x: box.minX, y: box.maxY + 8)
            addObject(MathEngine.shared.mathObjectJSON(latex: latex, at: at, fromStrokes: ids))
        case .typed:
            addObject(MathEngine.shared.mathObjectJSON(latex: latex, at: defaultInsertPoint, fromStrokes: []))
        }
    }

    /// The strokes a formula is read from (a lasso selection) or was read
    /// from (a formula object's `fromStrokes` still on the page), for the
    /// sheet's handwriting preview (Formula T3).
    func mathStrokes(for source: MathSource) -> [InkStroke] {
        let ids: [String]
        switch source {
        case .typed: return []
        case .strokes(let chosen): ids = chosen
        case .object(let id): ids = formulaStrokeIDs(id)
        }
        return ids.compactMap { canvas?.pageView.stroke($0) }
    }

    /// The strokes of a formula object that are still on the page.
    func formulaStrokeIDs(_ id: String) -> [String] {
        guard let object = canvas?.pageView.object(id), object.isFormula else { return [] }
        let ids = object.fields["fromStrokes"] as? [String] ?? []
        return ids.filter { canvas?.pageView.stroke($0) != nil }
    }

    /// "Back to handwriting" (Formula T6): the formula object goes, and the
    /// strokes it was read from, which stayed on the page, are selected. One
    /// undo brings the formula back.
    func formulaBackToInk(_ id: String) {
        let strokes = formulaStrokeIDs(id)
        guard !strokes.isEmpty else { return }
        removeObject(id)
        canvas?.pageView.select(InkSelection(strokes: strokes))
    }

    /// A new graph with these series at the insert point; then the graph
    /// sheet opens on it.
    @discardableResult
    func insertGraph(_ exprs: [String]) -> InkObject? {
        let at = defaultInsertPoint
        let json = MathEngine.shared.graphObjectJSON(exprs: exprs, at: at, settings: InkMathSettings.current)
        return addObject(json)
    }

    /// Removes an object again, such as a new graph whose sheet closed
    /// without Save.
    func removeObject(_ id: String) {
        guard let page else { return }
        do {
            try apply(page.delete(ids: [id]))
        } catch {
            report(error)
        }
    }

    /// Saves the graph sheet's window, series and sliders.
    func saveGraph(_ id: String, fields: InkGraphFields) {
        updateObject(id, fields.patch)
    }

    /// The object's current JSON on the open page.
    func objectJSON(_ id: String) -> String? {
        canvas?.pageView.object(id)?.json
    }
}

/// Carries the page backend into the detached task; the core's page is
/// safe to call from any thread.
private struct UncheckedMathPage: @unchecked Sendable {
    let page: MathPageBackend
    init(_ page: MathPageBackend) { self.page = page }
}
