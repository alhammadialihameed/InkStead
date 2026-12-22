// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// The M4 part of the editor model: objects, layers, shapes, tools, outline,
// links, stickers, images, planners. It reaches the canvas API through the
// Canvas protocols with `as?`; on an M1 core every call here is a no-op and
// the editor keeps working with the M1 tools.

/// Sheets and popovers the M4 tools open.
enum CanvasSheet: Identifiable, Hashable {
    case shapes, stickers, photos, camera, files, videos, link, linkedFrom, export, exportPage, restyle, moveToPage, eraseAll
    case crop(String), altText(String)
    /// M5: the math sheet and the graph sheet (Math/MathSheet.swift). A new
    /// graph is removed again when its sheet closes without Save.
    case math(MathSource), graph(String, isNew: Bool = false)
    /// Photos, for Image in the long press menu: the picture goes where
    /// the finger rested (#194).
    case photosAt(x: Double, y: Double)

    var id: String {
        switch self {
        case .crop(let id): "crop-\(id)"
        case .altText(let id): "alt-\(id)"
        default: "\(self)"
        }
    }
}

/// What the lasso bar's "Align" menu offers (PEN-24).
enum AlignMode: String, CaseIterable, Identifiable {
    case left, center, right, top, middle, bottom
    var id: String { rawValue }

    var title: String {
        switch self {
        case .left: CanvasL10n.tr("Align left edges")
        case .center: CanvasL10n.tr("Align centers")
        case .right: CanvasL10n.tr("Align right edges")
        case .top: CanvasL10n.tr("Align top edges")
        case .middle: CanvasL10n.tr("Align middles")
        case .bottom: CanvasL10n.tr("Align bottom edges")
        }
    }
}

/// A link the editor can't open itself: another notebook, a note, a document.
struct CanvasOpenRequest: Equatable, Identifiable {
    let id = UUID()
    var path: String
    var pageID: String?

    static func == (a: CanvasOpenRequest, b: CanvasOpenRequest) -> Bool { a.id == b.id }
}

enum CanvasPasteboard {
    /// The fragment type (PEN-13): strokes and objects as `.inkj` JSON.
    static let fragmentType = "org.inkstead.inkj"
}

extension NotebookEditorModel {
    // MARK: Backends

    var board: CanvasPageBackend? { page as? CanvasPageBackend }
    var notebookCanvas: CanvasNotebookBackend? { notebook as? CanvasNotebookBackend }
    var libraryCanvas: CanvasLibraryBackend? { library as? CanvasLibraryBackend }

    /// Whether this core has the M4 canvas.
    var hasCanvas: Bool { board != nil }

    var isReadOnly: Bool { readMode || currentPageLocked }

    // MARK: Loading a page

    /// Objects, layers and template art for a page. Called before the strokes
    /// are read: the stub adds its demo items on the first `objects()` call.
    func canvasContent(for info: InkPageInfo) -> CanvasPageContent {
        var content = CanvasPageContent()
        content.objects = Perf.measure("content: objects") { (try? board?.objects()) ?? [] }
        boardMarkers = info.isWhiteboard && LumenFlags.shared.whiteboard ? content.objects.map(LumenBoardMarker.init) : []
        Perf.measure("content: layers") { reloadLayers() }
        content.layers = layers
        templateArt = Perf.measure("content: template") { notebookCanvas?.templateArt(pageID: info.id) }
        content.art = templateArt
        content.rtl = isRightToLeft
        content.render = renderContext
        if info.isWhiteboard, let box = try? board?.contentBounds(), !box.isNull, !box.isEmpty {
            content.focus = CGPoint(x: box.midX, y: box.midY)
        }
        canvasSelection = .empty
        selectionBounds = nil
        Perf.measure("content: events") { refreshEvents(for: info) }
        refreshBacklinks()
        return content
    }

    var renderContext: CanvasRenderContext { renderContext(for: board) }

    private func renderContext(for board: CanvasPageBackend?) -> CanvasRenderContext {
        var context = CanvasRenderContext()
        let notebook = notebookCanvas
        context.assetPath = { src in notebook?.assetPath(src) ?? src }
        let library = self.library
        context.markdownSpans = { text in library.markdownSpans(text) }
        context.fragmentSVG = { text in
            // A sticker drawn as ink: an `.inkj` fragment, drawn through its SVG.
            text.hasPrefix("{") ? (try? board?.fragmentSVG(text)) : nil
        }
        // The watercolor brush (PEN-34): the core's layers per stroke, on a dark page lightened.
        context.watercolorPaint = { id, darkPage in
            (try? board?.watercolorPaint(id, darkPage: darkPage, eInk: DisplaySettings.shared.eink)) ?? nil
        }
        context.watercolorTile = watercolorTile
        return context
    }

    // MARK: Pens

    var activePenStyleValue: InkPenStyle {
        if tool == .shape {
            var pen = InkPenStyle(styles[lastPen] ?? activeStyleValue)
            pen.fill = shapeFill
            pen.heads = shapeHeads
            pen.lineStyle = shapeLineStyle
            return pen
        }
        let style = activeStyleValue
        var pen = penExtras[style.tool] ?? InkPenStyle(style)
        pen.tool = style.tool
        pen.color = style.color
        pen.width = style.width
        if style.tool == .tape { pen.pattern = CanvasSettings.shared.tapePattern }
        return pen
    }

    func updatePenExtras(_ change: (inout InkPenStyle) -> Void) {
        let pen = tool.pen ?? lastPen
        var extras = penExtras[pen] ?? InkPenStyle(styles[pen] ?? activeStyleValue)
        change(&extras)
        penExtras[pen] = extras
        activePresetID = nil
    }

    /// The four M1 pens plus the M4 ones, with defaults for the new ones.
    static func m4Styles() -> [InkTool: InkStyle] {
        let settings = CanvasSettings.shared
        return [
            .calligraphy: InkStyle(tool: .calligraphy, color: InkPalette.pens[0].hex, width: Float(Units.mm(2))),
            .softpaint: InkStyle(tool: .softpaint, color: InkPalette.pens[2].hex, width: Float(Units.mm(6))),
            .brush: InkStyle(tool: .brush, color: InkPalette.pens[0].hex, width: Float(Units.mm(2))),
            // The watercolor brush (PEN-34): 14 mm on the design, Medium wetness, paper texture on.
            .watercolor: InkStyle(tool: .watercolor, color: InkPalette.pens[2].hex, width: Float(Units.mm(14))),
            .tape: InkStyle(tool: .tape, color: InkColor.normalized(settings.tapeColor), width: Float(Units.mm(settings.tapeWidthMM))),
        ]
    }

    // MARK: Editing helpers

    /// Book-keeping after the core changed the page; the canvas draws `change` itself.
    func updateBoardMarkers(_ change: InkPageChange) {
        guard !change.addedObjects.isEmpty || !change.removedObjects.isEmpty,
              currentPageIsWhiteboard, LumenFlags.shared.whiteboard else { return }
        let replaced = Set(change.removedObjects + change.addedObjects.map(\.id))
        boardMarkers = boardMarkers.filter { !replaced.contains($0.id) } + change.addedObjects.map(LumenBoardMarker.init)
    }

    func noteEdited(_ change: InkPageChange, pendingOnCanvas: Bool = false) {
        updateBoardMarkers(change)
        // Pen-up commits to the core before the canvas receives the change. Menu edits
        // have already updated the canvas, so counting their delta again would double it.
        if let canvas, !pendingOnCanvas {
            strokeCount = canvas.strokeCount
        } else {
            strokeCount = max(0, (canvas?.strokeCount ?? strokeCount) + change.added.count - change.removed.count)
        }
        refreshUndoState()
        if !change.isEmpty { markEdited() }
    }

    /// Applies a change the canvas didn't ask for (menus, panels).
    func applyCanvasChange(_ change: InkPageChange) {
        canvas?.apply(change)
        noteEdited(change)
    }

    private func run(_ body: () throws -> InkPageChange) {
        do {
            applyCanvasChange(try body())
        } catch {
            report(error)
        }
    }

    /// The active layer must be writable before ink lands (PEN-20, Q-PEN-6).
    func ensureWritableLayer() -> Bool {
        guard let layer = layers.first(where: { $0.id == activeLayerID }) else { return true }
        if layer.locked {
            toast = EditorToast(message: CanvasL10n.format("%@ is locked", layer.displayName))
            return false
        }
        guard !layer.isShown else { return true }
        switch CanvasSettings.shared.hiddenLayerChoice {
        case "switch":
            if let other = layers.filter({ $0.isShown && !$0.locked }).max(by: { $0.order < $1.order }) {
                setActiveLayer(other.id)
                toast = EditorToast(message: CanvasL10n.format("Writing on %@", other.name))
            }
            return true
        case "write":
            setLayer(layer.id, shown: true)
            return true
        default:
            let id = layer.id
            toast = EditorToast(message: CanvasL10n.format("%@ is hidden", layer.displayName), actionTitle: CanvasL10n.tr("Show")) { [weak self] in
                self?.setLayer(id, shown: true)
            }
            return false
        }
    }

    // MARK: Read mode and locks (PAG-20)

    func setReadMode(_ on: Bool) {
        guard readMode != on else { return }
        readMode = on
        if on {
            clearSelection()
            canvas?.endTextEditing()
        }
        canvas?.updateFingerMode()
    }

    func setOpensInRead(_ on: Bool) {
        do {
            try notebookCanvas?.setOpensInRead(on)
            opensInRead = on
        } catch {
            report(error)
        }
    }

    /// Vertical or horizontal page flow for this notebook (#199).
    func setFlowDirection(_ direction: FlowDirection) {
        guard direction != flowDirection else { return }
        do {
            try notebookCanvas?.setPageFlow(direction)
            flowDirection = direction
            canvas?.refreshFlow()
        } catch {
            report(error)
        }
    }

    func togglePageLock() {
        guard let page = currentPage, let notebookCanvas else { return }
        do {
            try notebookCanvas.setPageLocked(page.id, locked: !page.locked)
            try reloadPages()
            canvas?.updateFingerMode()
            toast = EditorToast(message: page.locked ? CanvasL10n.tr("Page unlocked") : CanvasL10n.tr("Page locked"))
        } catch {
            report(error)
        }
    }

    // MARK: Layers (PEN-20)

    func reloadLayers() {
        guard let notebookCanvas, let id = currentPage?.id else {
            layers = []
            return
        }
        layers = ((try? notebookCanvas.layers(pageID: id)) ?? []).sorted { $0.order < $1.order }
        let live = layers.filter { !$0.isDeleted }
        let remembered = UserDefaults.standard.string(forKey: activeLayerKey)
        if !live.contains(where: { $0.id == activeLayerID }) {
            activeLayerID = live.first(where: { $0.id == remembered })?.id ?? live.first?.id ?? ""
        }
        if !activeLayerID.isEmpty { try? board?.setActiveLayer(activeLayerID) }
    }

    private var activeLayerKey: String { "canvas.activeLayer.\(notebookID)" }

    private func layersChanged() {
        reloadLayers()
        canvas?.pageView.update(layers: layers)
        markEdited()
    }

    func setActiveLayer(_ id: String) {
        activeLayerID = id
        UserDefaults.standard.set(id, forKey: activeLayerKey)
        do {
            try board?.setActiveLayer(id)
        } catch {
            report(error)
        }
    }

    /// At most 64 layers per notebook (Q-PEN-6); the core does not check it.
    static let maxLayers = 64

    var canAddLayer: Bool { layers.filter { !$0.isDeleted }.count < Self.maxLayers }

    func addLayer() {
        guard let notebookCanvas, let pageID = currentPage?.id, canAddLayer else { return }
        let number = layers.filter { !$0.isDeleted }.count + 1
        let above = CanvasSettings.shared.newLayerAboveActive ? activeLayerID : layers.filter { !$0.isDeleted }.last?.id
        do {
            if let layer = try notebookCanvas.addLayer(name: CanvasL10n.format("Layer %lld", number), above: above, pageID: pageID) {
                setActiveLayer(layer.id)
            }
            layersChanged()
        } catch {
            report(error)
        }
    }

    func updateLayer(_ layer: InkLayer) {
        guard let notebookCanvas, let pageID = currentPage?.id else { return }
        do {
            try notebookCanvas.updateLayer(layer, pageID: pageID)
            layersChanged()
        } catch {
            report(error)
        }
    }

    /// Shows or hides a layer everywhere.
    func setLayer(_ id: String, shown: Bool) {
        guard var layer = layers.first(where: { $0.id == id }) else { return }
        if layer.hiddenOnPage, shown, let pageID = currentPage?.id {
            try? notebookCanvas?.setLayerHidden(id, on: pageID, hidden: false)
        }
        layer.visible = shown
        updateLayer(layer)
    }

    func setLayerHiddenOnPage(_ id: String, hidden: Bool) {
        guard let notebookCanvas, let pageID = currentPage?.id else { return }
        do {
            try notebookCanvas.setLayerHidden(id, on: pageID, hidden: hidden)
            layersChanged()
        } catch {
            report(error)
        }
    }

    func moveLayer(_ id: String, to index: Int) {
        do {
            try notebookCanvas?.moveLayer(id, to: index)
            layersChanged()
        } catch {
            report(error)
        }
    }

    func duplicateLayer(_ id: String) {
        guard let pageID = currentPage?.id else { return }
        do {
            _ = try notebookCanvas?.duplicateLayer(id, pageID: pageID)
            reloadCurrentPageContent()
        } catch {
            report(error)
        }
    }

    func deleteLayer(_ id: String) {
        guard layers.filter({ !$0.isDeleted }).count > 1 else {
            toast = EditorToast(message: CanvasL10n.tr("A notebook keeps at least one layer"))
            return
        }
        do {
            try notebookCanvas?.deleteLayer(id)
            if activeLayerID == id { activeLayerID = "" }
            reloadCurrentPageContent()
            toast = EditorToast(message: CanvasL10n.tr("Layer moved to Deleted layers"), actionTitle: CanvasL10n.tr("Undo")) { [weak self] in
                self?.restoreLayer(id)
            }
        } catch {
            report(error)
        }
    }

    func restoreLayer(_ id: String) {
        do {
            try notebookCanvas?.restoreLayer(id)
            reloadCurrentPageContent()
        } catch {
            report(error)
        }
    }

    func mergeLayerDown(_ id: String) {
        do {
            try notebookCanvas?.mergeLayerDown(id)
            reloadCurrentPageContent()
        } catch {
            report(error)
        }
    }

    /// Reads the open page again: after layer, space and page moves.
    func reloadCurrentPageContent() {
        saveNow()
        if let id = currentPage?.id {
            page = try? notebook.openPage(id: id)
        }
        showCurrentPage()
    }

    // MARK: Pen commit (PEN-12, PEN-18, PEN-21, PEN-29)

    func commitStroke(style: InkPenStyle, points: [InkSample], strokeId: String? = nil) -> InkPageChange? {
        guard let board, !points.isEmpty else { return nil }
        guard ensureWritableLayer() else { return InkPageChange() }
        let options = InkCommitOptions(
            scribble: CanvasSettings.shared.scribbleToErase && style.tool != .tape && style.tool != .highlighter,
            mirror: mirror, ruler: ruler, strokeId: strokeId
        )
        do {
            let result = try Perf.measure("pen-up: core commit") { try board.commit(style: style, points: points, options: options) }
            Perf.measure("pen-up: note edited") { noteEdited(result.change, pendingOnCanvas: true) }
            switch result.kind {
            case "scribble":
                toast = EditorToast(message: CanvasL10n.tr("Scribbled out"), actionTitle: CanvasL10n.tr("Undo")) { [weak self] in
                    self?.undo()
                }
            case "ruled" where result.lengthPt > 0:
                toast = EditorToast(message: lengthLabel(points: Double(result.lengthPt)))
            default:
                break
            }
            return result.change
        } catch {
            report(error)
            return InkPageChange()
        }
    }

    /// A length on the ruler's scale, in the user's unit and digits (PEN-21).
    func lengthLabel(points: Double) -> String {
        let settings = CanvasSettings.shared
        let value: Double
        let unit: String
        if settings.rulerImperial {
            value = points / 72 * settings.rulerScale
            unit = "in"
        } else {
            value = Units.toMM(points) / 10 * settings.rulerScale
            unit = "cm"
        }
        let text = RulerLabels.digits(String(format: "%.1f", value), eastern: settings.easternDigits)
        return "\(text) \(unit)"
    }

    func addShape(_ fit: InkShapeFit, style: InkPenStyle) -> InkPageChange {
        guard let board, ensureWritableLayer() else { return InkPageChange() }
        do {
            let change = try board.addShape(style: style, fit: fit)
            noteEdited(change)
            return change
        } catch {
            report(error)
            return InkPageChange()
        }
    }

    // MARK: Selection (PAG-19, PEN-13)

    var selectedObjects: [InkObject] {
        canvasSelection.objects.compactMap { canvas?.pageView.object($0) }
    }

    var selectedStrokes: [InkStroke] {
        canvasSelection.strokes.compactMap { canvas?.pageView.stroke($0) }
    }

    /// One selected object of a kind, for the lasso bar's object options.
    func selectedObject(of kind: InkObjectKind) -> InkObject? {
        let chosen = selectedObjects
        guard canvasSelection.strokes.isEmpty, chosen.count == 1, chosen[0].kind == kind else { return nil }
        return chosen[0]
    }

    func reselect(_ selection: InkSelection) {
        canvas?.pageView.select(selection)
    }

    private func selectionAction(_ body: (CanvasPageBackend, InkSelection) throws -> InkPageChange, keep: Bool = true) {
        guard let board, !canvasSelection.isEmpty else { return }
        let chosen = canvasSelection
        do {
            let change = try body(board, chosen)
            applyCanvasChange(change)
            if keep {
                // Replaced items keep their ids; select what is still there.
                reselect(chosen)
            }
        } catch {
            report(error)
        }
    }

    func reorderSelection(_ op: String) {
        selectionAction { try $0.reorder($1, op: op) }
    }

    func groupSelection() {
        guard let board, canvasSelection.count > 1 else { return }
        do {
            _ = try board.group(canvasSelection)
            markEdited()
            refreshUndoState()
            toast = EditorToast(message: CanvasL10n.tr("Grouped"))
        } catch {
            report(error)
        }
    }

    func ungroupSelection() {
        guard let board else { return }
        let groups = Set(selectedStrokes.compactMap(\.group) + selectedObjects.compactMap(\.group))
        let chosen = canvasSelection
        do {
            var change = InkPageChange()
            for group in groups { change = change.merged(with: try board.ungroup(group)) }
            applyCanvasChange(change)
            reselect(chosen)
        } catch {
            report(error)
        }
    }

    var selectionIsGrouped: Bool {
        selectedStrokes.contains { $0.group != nil } || selectedObjects.contains { $0.group != nil }
    }

    var selectionIsLocked: Bool {
        selectedObjects.contains(where: \.locked)
    }

    func setSelectionLocked(_ locked: Bool) {
        selectionAction { try $0.setLocked($1, locked: locked) }
    }

    func recolorSelection(_ hex: String) {
        selectionAction { try $0.setStyle($1, color: InkColor.normalized(hex), width: nil) }
    }

    func setSelectionWidth(_ points: Double) {
        selectionAction { try $0.setStyle($1, color: nil, width: Float(points)) }
    }

    func moveSelection(toLayer id: String) {
        selectionAction({ try $0.moveToLayer($1, layerID: id) }, keep: false)
        clearSelection()
        toast = EditorToast(message: CanvasL10n.format("Moved to %@", layers.first { $0.id == id }?.name ?? ""))
    }

    /// Moves the selection to another page in one undo step (PEN-13), moved by `transform` in
    /// that page's points: none from "Move to page", the drag's when it went past the page's edge.
    func moveSelection(toPage target: String, by transform: CGAffineTransform = .identity) {
        guard let notebookCanvas, let from = currentPage?.id, from != target, !canvasSelection.isEmpty else { return }
        do {
            try notebookCanvas.moveItems(from: from, selection: canvasSelection, to: target, by: transform)
            clearSelection()
            reloadCurrentPageContent()
            thumbnails.invalidate(target)
            let number = (pages.firstIndex { $0.id == target } ?? 0) + 1
            toast = EditorToast(message: CanvasL10n.format("Moved to page %lld", number), actionTitle: CanvasL10n.tr("Go")) { [weak self] in
                self?.go(toPage: target)
            }
        } catch {
            report(error)
        }
    }

    func align(_ mode: AlignMode) {
        selectionAction { try $0.align($1, how: mode.rawValue) }
    }

    func distribute(horizontally: Bool) {
        selectionAction { try $0.distribute($1, axis: horizontally ? "horizontal" : "vertical") }
    }

    func straightenSelection() {
        selectionAction { try $0.straighten($1) }
        if errorMessage == nil { toast = EditorToast(message: CanvasL10n.tr("Lines straightened")) }
    }

    /// "Convert to shape" in the lasso menu (PEN-18, rule 6): every selected
    /// stroke the core recognizes is replaced with its clean shape, in the
    /// stroke's own pen. Strokes that already are shapes, or fit nothing, stay.
    func convertSelectionToShapes() {
        guard let board, let page, let recognizer = libraryCanvas, !canvasSelection.strokes.isEmpty else { return }
        guard !selectionIsLocked else {
            toast = EditorToast(message: CanvasL10n.tr("Unlock it first"))
            return
        }
        guard ensureWritableLayer() else { return }
        var converted = 0
        for stroke in selectedStrokes where stroke.shape == nil {
            let style = InkPenStyle(tool: stroke.style.tool, color: stroke.style.color, width: stroke.style.width, opacity: stroke.opacity)
            guard let fragment = try? board.copy(InkSelection(strokes: [stroke.id])),
                  let points = Self.fragmentPoints(fragment, origin: stroke.bbox.origin), points.count >= 2,
                  let fit = recognizer.recognizeShape(style: style, points: points, always: true)
            else { continue }
            do {
                applyCanvasChange(try page.delete(ids: [stroke.id]))
                applyCanvasChange(try board.addShape(style: style, fit: fit))
                converted += 1
            } catch {
                report(error)
                break
            }
        }
        clearSelection()
        toast = EditorToast(message: converted == 0
            ? CanvasL10n.tr("No shape recognized")
            : CanvasL10n.tr("Converted to clean shapes"))
    }

    /// The points of the one stroke in a copied fragment (an `.inkj` file whose
    /// origin is the stroke's box), back in page points.
    static func fragmentPoints(_ fragment: String, origin: CGPoint) -> [InkSample]? {
        guard let data = fragment.data(using: .utf8),
              let file = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let stroke = (file["strokes"] as? [[String: Any]])?.first,
              let layout = stroke["layout"] as? [String],
              let values = (stroke["pts"] as? [NSNumber])?.map(\.int64Value),
              !layout.isEmpty, values.count % layout.count == 0,
              let xi = layout.firstIndex(of: "x"), let yi = layout.firstIndex(of: "y")
        else { return nil }
        let delta = (stroke["encoding"] as? String ?? "delta") == "delta"
        let m = (stroke["transform"] as? [NSNumber])?.map(\.doubleValue) ?? [1, 0, 0, 1, 0, 0]
        guard m.count == 6 else { return nil }
        let pi = layout.firstIndex(of: "p"), ti = layout.firstIndex(of: "t")
        var acc = [Int64](repeating: 0, count: layout.count)
        var samples: [InkSample] = []
        samples.reserveCapacity(values.count / layout.count)
        var index = 0
        while index < values.count {
            for c in 0..<layout.count {
                acc[c] = delta ? acc[c] + values[index + c] : values[index + c]
            }
            index += layout.count
            // Fixed units: 1/100 pt for x and y, 1/1000 for pressure.
            let x = Double(acc[xi]) / 100, y = Double(acc[yi]) / 100
            let px = m[0] * x + m[2] * y + m[4] + origin.x
            let py = m[1] * x + m[3] * y + m[5] + origin.y
            let pressure = pi.map { acc[$0] >= 0 ? Float(acc[$0]) / 1000 : 0.5 } ?? 0.5
            let t = ti.map { UInt32(clamping: max(0, acc[$0])) } ?? UInt32(samples.count * 8)
            samples.append(InkSample(x: Float(px), y: Float(py), pressure: pressure, altitude: -1, azimuth: -1, tMs: t))
        }
        return samples
    }

    /// Reflows the handwriting to a width, in the language's direction (PEN-25).
    func reflowSelection(width: CGFloat? = nil) {
        let pageWidth = currentPage?.width ?? Units.a4.width
        let target = Float(width ?? max(120, pageWidth - 2 * 70))
        let rtl = CanvasSettings.shared.reflowRightToLeft ?? AppSettings.shared.isRightToLeft
        selectionAction { try $0.reflow($1, width: target, rtl: rtl) }
    }

    func restyleSelection(amount: Double) {
        selectionAction { try $0.restyle($1, amount: Float(amount)) }
    }

    func restorOriginalSelection() {
        selectionAction { try $0.restoreOriginal($1) }
    }

    func restylePreview(amount: Double) -> [InkStroke] {
        guard let board, !canvasSelection.isEmpty else { return [] }
        return (try? board.restylePreview(canvasSelection, amount: Float(amount))) ?? []
    }

    func measureSelection() {
        guard let board else { return }
        do {
            if let result = try board.measure(ids: canvasSelection.strokes, scale: Float(CanvasSettings.shared.rulerScale)) {
                measurement = result
                toast = EditorToast(message: RulerLabels.digits(result.label, eastern: CanvasSettings.shared.easternDigits))
            } else {
                toast = EditorToast(message: CanvasL10n.tr("Select a line, a shape or two lines to measure"))
            }
        } catch {
            report(error)
        }
    }

    func copySelectionAsMermaid() {
        guard let board else { return }
        do {
            UIPasteboard.general.string = try board.mermaid(canvasSelection)
            toast = EditorToast(message: CanvasL10n.tr("Copied as Mermaid"))
        } catch {
            report(error)
        }
    }

    func selectMirrorGroup() {
        guard let board, let id = canvasSelection.strokes.first else { return }
        if let group = try? board.mirrorGroup(id) { reselect(group) }
    }

    // MARK: Copy and paste (PEN-13)

    func copySelection(cut: Bool = false, pasteboard: UIPasteboard = .general) {
        guard let board, !canvasSelection.isEmpty else { return }
        do {
            let fragment = try board.copy(canvasSelection)
            var item: [String: Any] = [CanvasPasteboard.fragmentType: Data(fragment.utf8)]
            if let svg = try? board.fragmentSVG(fragment) {
                item[UTType.svg.identifier] = Data(svg.utf8)
                if let image = SVGImage(svg) {
                    let size = image.viewBox.size
                    if size.width > 0, size.height > 0,
                       let png = image.image(size: size, background: .clear, scale: 3).pngData() {
                        item[UTType.png.identifier] = png
                    }
                }
            }
            pasteboard.setItems([item])
            // A denied pasteboard read must never turn Cut into Delete.
            if cut, pasteboard.data(forPasteboardType: CanvasPasteboard.fragmentType) != Data(fragment.utf8) {
                errorMessage = CanvasL10n.tr("Could not verify the copy. The selection is still on the page.")
                return
            }
            let count = selectionCountPhrase
            if cut {
                deleteSelection()
                toast = EditorToast(message: CanvasL10n.format("Cut %@. Hold the page to paste.", count),
                                    actionTitle: CanvasL10n.tr("Undo")) { [weak self] in self?.undo() }
            } else {
                toast = EditorToast(message: CanvasL10n.format("%@ copied", count))
            }
        } catch {
            report(error)
        }
    }

    /// Pastes ink, an image or text at a page point (PAG-14).
    func paste(at point: CGPoint? = nil, pasteboard: UIPasteboard = .general) {
        guard let board, !isReadOnly else { return }
        let at = point ?? defaultInsertPoint
        do {
            if let data = pasteboard.data(forPasteboardType: CanvasPasteboard.fragmentType),
               let fragment = String(data: data, encoding: .utf8) {
                let change = try board.paste(fragment, x: Float(at.x), y: Float(at.y))
                applyCanvasChange(change)
                reselect(InkSelection(strokes: change.added.map(\.id), objects: change.addedObjects.map(\.id)))
            } else if let image = pasteboard.image, let data = image.pngData() {
                insertImage(data: data, ext: "png", at: at)
            } else if let text = pasteboard.string, !text.isEmpty {
                addTextBox(at: at, width: 260, text: text, edit: false)
            }
        } catch {
            report(error)
        }
    }

    func duplicateSelection() {
        guard let board, !canvasSelection.isEmpty, let box = selectionBounds else { return }
        do {
            let count = selectionCountPhrase
            let fragment = try board.copy(canvasSelection)
            let change = try board.paste(fragment, x: Float(box.minX + 24), y: Float(box.minY + 24))
            applyCanvasChange(change)
            reselect(InkSelection(strokes: change.added.map(\.id), objects: change.addedObjects.map(\.id)))
            toast = EditorToast(message: CanvasL10n.format("Duplicated %@", count),
                                actionTitle: CanvasL10n.tr("Undo")) { [weak self] in self?.undo() }
        } catch {
            report(error)
        }
    }

    /// The middle of the visible part of the page.
    var defaultInsertPoint: CGPoint {
        if viewport.width > 0 {
            return CGPoint(x: viewport.midX - 60, y: viewport.midY - 40)
        }
        let size = currentPage?.size ?? Units.a4
        return CGPoint(x: size.width / 2 - 60, y: size.height / 3)
    }

    // MARK: Erasing (PEN-11)

    var eraserFilter: InkEraseFilter {
        get { CanvasSettings.shared.eraserFilter }
        set { CanvasSettings.shared.eraserFilter = newValue }
    }

    func countMatching(_ filter: InkEraseFilter) -> Int {
        (try? board?.countMatching(filter)) ?? 0
    }

    func eraseAll(_ filter: InkEraseFilter) {
        guard let board else { return }
        clearSelection()
        run { try board.eraseAll(filter) }
        toast = EditorToast(message: CanvasL10n.tr("Erased"), actionTitle: CanvasL10n.tr("Undo")) { [weak self] in
            self?.undo()
        }
    }

    // MARK: Objects (PAG-14 to PAG-18, LRN-01)

    @discardableResult
    func addObject(_ json: String, select: Bool = true) -> InkObject? {
        guard let board, ensureWritableLayer() else { return nil }
        do {
            let object = try board.addObject(json: json)
            applyCanvasChange(InkPageChange(addedObjects: [object]))
            if select { reselect(InkSelection(objects: [object.id])) }
            return object
        } catch {
            report(error)
            return nil
        }
    }

    func updateObject(_ id: String, _ fields: [String: Any]) {
        guard let board else { return }
        run { try board.updateObject(id, patch: InkObject.patch(fields)) }
    }

    static var defaultTextStyle: [String: Any] {
        ["font": "system", "size": 14, "color": "#1A1A1AFF", "align": "start", "dir": "auto"]
    }

    /// A new text box; with `edit` it opens for typing (PAG-15).
    func addTextBox(at point: CGPoint, width: CGFloat = 240, text: String = "", edit: Bool = true) {
        let json = InkObject.json(type: "text", rect: CGRect(x: point.x, y: point.y, width: max(60, width), height: 0), extra: [
            "h": NSNull(), "md": text, "style": Self.defaultTextStyle,
        ])
        guard let object = addObject(json, select: !edit) else { return }
        if edit {
            newTextBoxID = object.id
            beginEditing(object, cell: nil)
        }
    }

    func addTable(rows: Int = 3, columns: Int = 3, at point: CGPoint? = nil) {
        let at = point ?? defaultInsertPoint
        let rowIDs = (0..<rows).map { _ in "r" + UUID().uuidString.prefix(6).lowercased() }
        let columnIDs = (0..<columns).map { _ in "c" + UUID().uuidString.prefix(6).lowercased() }
        var order = 0
        func next() -> String {
            order += 1
            return String(format: "a%04d", order)
        }
        let rowList: [[String: Any]] = rowIDs.enumerated().map { index, id in ["id": id, "order": next(), "h": 28, "header": index == 0] }
        let columnList: [[String: Any]] = columnIDs.map { id in ["id": id, "order": next(), "w": 96] }
        let json = InkObject.json(
            type: "table", rect: CGRect(x: at.x, y: at.y, width: CGFloat(96 * columns), height: CGFloat(28 * rows)),
            extra: ["rows": rowList, "cols": columnList, "cells": [String: Any](),
                    "style": ["borders": "all", "dir": AppSettings.shared.isRightToLeft ? "rtl" : "ltr"] as [String: Any]]
        )
        addObject(json)
    }

    func addCheckbox(at point: CGPoint? = nil) {
        let at = point ?? defaultInsertPoint
        let json = InkObject.json(type: "checkbox", rect: CGRect(x: at.x, y: at.y, width: 18, height: 18), extra: [
            "checked": false, "label": [String](),
        ])
        addObject(json, select: false)
    }

    func toggleCheckbox(_ object: InkObject) {
        guard let board else { return }
        run { try board.toggleCheckbox(object.id) }
    }

    /// A frame on a whiteboard (PAG-13).
    func addFrame() {
        let at = defaultInsertPoint
        let json = InkObject.json(type: "frame", rect: CGRect(x: at.x - 200, y: at.y - 140, width: 480, height: 320), extra: [
            "name": CanvasL10n.tr("Frame"),
        ])
        addObject(json)
    }

    // MARK: Images (PAG-17)

    /// A photo from the camera: it exists nowhere else, so it waits as a draft until the page with it is saved.
    func insertCameraPhoto(data: Data, ext: String, root: URL? = nil) {
        let draft = PhotoDraft.keep(data, ext: ext, for: .notebook(notebookID), library: library, root: root)
        insertImage(data: data, ext: ext, draft: draft)
    }

    /// Adds the camera photos that never got onto a saved page of this notebook, on the page in view.
    func addWaitingPhotos(root: URL? = nil) {
        // Each try counts, so none is spent on a page or layer that takes nothing.
        guard notebookCanvas != nil, !isReadOnly,
              layers.first(where: { $0.id == activeLayerID })?.locked != true else { return }
        for draft in PhotoDraft.waiting(for: .notebook(notebookID), library: library, root: root) {
            guard let photo = draft.takeUp() else { continue }
            insertImage(data: photo.data, ext: photo.ext, draft: draft, isRetry: true)
        }
    }

    /// Whether a page of the notebook shows the picture `src`.
    private func hasImage(_ src: String) -> Bool {
        pages.contains { info in
            let page = info.id == currentPage?.id ? self.page : try? notebook.openPage(id: info.id)
            let objects = (try? (page as? CanvasPageBackend)?.objects()) ?? []
            return objects.contains { $0.string("src") == src }
        }
    }

    func insertImage(data: Data, ext: String, at point: CGPoint? = nil, draft: PhotoDraft? = nil, isRetry: Bool = false) {
        guard let notebookCanvas else { return }
        let settings = CanvasSettings.shared
        guard let prepared = ImageImport.prepare(data, ext: ext, original: settings.imageOriginal, stripLocation: settings.stripLocation) else {
            draft?.remove()
            toast = EditorToast(message: CanvasL10n.tr("This image can't be read"))
            return
        }
        do {
            let src = try notebookCanvas.addAsset(prepared.data, ext: prepared.ext)
            if isRetry, hasImage(src) {
                // Its page was saved after all; the same picture has the same name.
                draft?.remove()
                return
            }
            let pageWidth = (currentPage?.isWhiteboard ?? false) ? 600 : (currentPage?.width ?? Units.a4.width) - 140
            let scale = min(1, pageWidth / max(prepared.size.width, 1))
            let size = CGSize(width: prepared.size.width * scale, height: prepared.size.height * scale)
            let at = point ?? CGPoint(x: defaultInsertPoint.x - size.width / 2 + 60, y: defaultInsertPoint.y)
            let json = InkObject.json(type: "image", rect: CGRect(origin: at, size: size), extra: [
                "src": src, "alt": "", "opacity": 1, "flipH": false, "flipV": false,
                "locked": settings.lockImagesOnPlace,
            ])
            guard addObject(json) != nil else { return }
            // "Image added" once the page with it is written, not before (#1223).
            saveNow { [weak self] saved in
                guard saved else { return }
                draft?.remove()
                self?.addedToast(CanvasL10n.tr("Image added"))
            }
        } catch {
            report(error)
        }
    }

    /// "Image added" or "Sticker added", with Undo (flow 2, e2-image-placed and e2-sticker-placed).
    private func addedToast(_ message: String) {
        toast = EditorToast(message: message, actionTitle: CanvasL10n.tr("Undo")) { [weak self] in self?.undo() }
    }

    /// What the lasso holds, as the count tag says it: "14 strokes" or "3 items".
    var selectionCountPhrase: String {
        if canvasSelection.objects.isEmpty {
            return CanvasL10n.format("%lld strokes", max(canvasSelection.strokes.count, selection.count))
        }
        return CanvasL10n.format("%lld items", canvasSelection.count)
    }

    func flipImage(_ object: InkObject, horizontal: Bool) {
        let key = horizontal ? "flipH" : "flipV"
        updateObject(object.id, [key: !(object.bool(key) ?? false)])
    }

    /// Crops an image to `crop` (x, y, w, h as fractions of the image). The box
    /// shrinks or grows with the crop, so the picture keeps its scale and stays
    /// where it was, as on Android.
    func cropImage(_ id: String, to crop: CGRect) {
        guard let object = canvas?.pageView.object(id), crop.width > 0, crop.height > 0 else { return }
        var old = CGRect(x: 0, y: 0, width: 1, height: 1)
        if let values = object.fields["crop"] as? [NSNumber], values.count == 4, values.allSatisfy({ $0.doubleValue <= 1 }),
           values[2].doubleValue > 0, values[3].doubleValue > 0 {
            old = CGRect(x: values[0].doubleValue, y: values[1].doubleValue, width: values[2].doubleValue, height: values[3].doubleValue)
        }
        let fullWidth = CGFloat(object.w) / old.width
        let fullHeight = CGFloat(object.h) / old.height
        updateObject(id, [
            "crop": [crop.minX, crop.minY, crop.width, crop.height].map { Double($0) },
            "x": Double(CGFloat(object.x) + (crop.minX - old.minX) * fullWidth),
            "y": Double(CGFloat(object.y) + (crop.minY - old.minY) * fullHeight),
            "w": Double(crop.width * fullWidth),
            "h": Double(crop.height * fullHeight),
        ])
    }

    // MARK: Stickers (PAG-18)

    func placeSticker(_ sticker: InkSticker, packID: String) {
        guard let notebookCanvas else { return }
        do {
            let src = try notebookCanvas.placeSticker(packID: packID, stickerID: sticker.id)
            let at = defaultInsertPoint
            let json = InkObject.json(type: "sticker", rect: CGRect(x: at.x, y: at.y, width: 96, height: 96), extra: [
                "src": src, "pack": packID, "sticker": sticker.id, "name": sticker.name,
            ])
            if addObject(json) != nil { addedToast(CanvasL10n.tr("Sticker added")) }
        } catch {
            report(error)
        }
    }

    func makeStickerFromSelection(name: String, packID: String) {
        guard let libraryCanvas, let pageID = currentPage?.id, !canvasSelection.isEmpty else { return }
        do {
            _ = try libraryCanvas.stickerFromSelection(notebookID: notebookID, pageID: pageID, selection: canvasSelection, name: name, packID: packID)
            toast = EditorToast(message: CanvasL10n.tr("Saved to your stickers"))
        } catch {
            report(error)
        }
    }

    // MARK: Text editing

    func beginEditing(_ object: InkObject, cell: String?) {
        guard let board, let canvas else { return }
        do {
            let text = try board.objectText(object.id, cell: cell)
            var frame = canvas.pageView.itemBounds(of: object)
            if let cell {
                let layout = TableLayout(object)
                for r in layout.rows.indices {
                    for c in layout.columns.indices where layout.cellKey(row: r, column: c) == cell {
                        frame = layout.cellRect(row: r, column: c)
                    }
                }
            }
            frame.size.height = max(frame.height, 28)
            canvas.beginTextEditing(object: object, cell: cell, text: text, frame: frame, rightToLeft: AppSettings.shared.isRightToLeft)
        } catch {
            report(error)
        }
    }

    func textEdited(_ id: String, cell: String?, range: NSRange, text: String) {
        guard let board else { return }
        do {
            // The page's copy follows each edit, not only the end of typing: VoiceOver reads a
            // sticky note's first line from it, and the page draws the text under the editor
            // (as Android and HarmonyOS do).
            let change = try board.editObjectText(id, cell: cell, start: range.location, length: range.length, text: text)
            // Only the object as it is now, as at the end of typing: it keeps its place in the
            // drawing order.
            canvas?.apply(InkPageChange(addedObjects: change.addedObjects.filter { $0.id == id }))
            refreshUndoState()
            markEdited()
        } catch {
            report(error)
        }
    }

    func textEditingEnded(_ id: String, cell: String?) {
        guard let board else { return }
        let wasNew = newTextBoxID == id
        newTextBoxID = nil
        do {
            let text = try board.objectText(id, cell: cell)
            if wasNew, cell == nil, text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                // An empty new box goes away again.
                applyCanvasChange(try page?.delete(ids: [id]) ?? InkPageChange())
                return
            }
            if let object = try board.objects().first(where: { $0.id == id }) {
                applyCanvasChange(InkPageChange(addedObjects: [object]))
            }
        } catch {
            report(error)
        }
    }

    func tableAction(_ op: String, id: String, cell: String) {
        guard let board, let object = canvas?.pageView.object(id) else { return }
        let layout = TableLayout(object)
        var row = 0
        var column = 0
        for r in layout.rows.indices {
            for c in layout.columns.indices where layout.cellKey(row: r, column: c) == cell {
                row = r
                column = c
            }
        }
        if op == "nextCell" || op == "previousCell" {
            moveToCell(from: (row, column), forward: op == "nextCell", in: object)
            return
        }
        var op = op
        let index: Int
        var to = 0
        switch op {
        case "insertRow": index = row + 1
        case "insertCol": index = column + 1
        case "deleteRow": index = row
        // Moving rows (PAG-16 rule 3): the core's moveRow takes the new position.
        case "moveRowUp", "moveRowDown":
            let target = op == "moveRowUp" ? row - 1 : row + 1
            guard layout.rows.indices.contains(target) else { return }
            op = "moveRow"
            index = row
            to = target
        default: index = column
        }
        canvas?.endTextEditing()
        run { try board.tableEdit(id, op: op, index: index, to: to) }
        // Keep editing, in the cell the action leaves you in, so the bar stays
        // and a finger can add or remove several rows and columns (#173).
        guard let updated = canvas?.pageView.object(id) else { return }
        let after = TableLayout(updated)
        guard !after.rows.isEmpty, !after.columns.isEmpty else { return }
        var target = (row: row, column: column)
        switch op {
        case "insertRow": target.row = row + 1
        case "insertCol": target.column = column + 1
        case "moveRow": target.row = to
        default: break
        }
        target.row = min(max(target.row, 0), after.rows.count - 1)
        target.column = min(max(target.column, 0), after.columns.count - 1)
        if let key = after.cellKey(row: target.row, column: target.column) {
            beginEditing(updated, cell: key)
        }
    }

    /// Tab and Shift-Tab in a cell, as on Android: the next or previous cell,
    /// row by row; Tab in the last cell adds a row.
    private func moveToCell(from cell: (row: Int, column: Int), forward: Bool, in table: InkObject) {
        guard let board else { return }
        let layout = TableLayout(table)
        guard !layout.columns.isEmpty else { return }
        var row = cell.row
        var column = cell.column + (forward ? 1 : -1)
        if column >= layout.columns.count {
            column = 0
            row += 1
        } else if column < 0 {
            column = layout.columns.count - 1
            row -= 1
        }
        if let key = layout.cellKey(row: row, column: column) {
            beginEditing(table, cell: key)
        } else if forward {
            canvas?.endTextEditing()
            run { try board.tableEdit(table.id, op: "insertRow", index: layout.rows.count, to: 0) }
            if let updated = canvas?.pageView.object(table.id), let key = TableLayout(updated).cellKey(row: row, column: 0) {
                beginEditing(updated, cell: key)
            }
        }
    }

    func copyTable(_ object: InkObject, markdown: Bool) {
        guard let board else { return }
        do {
            UIPasteboard.general.string = markdown ? try board.tableMarkdown(object.id) : try board.tableTSV(object.id)
            toast = EditorToast(message: CanvasL10n.tr("Copied"))
        } catch {
            report(error)
        }
    }

    // MARK: Connectors (PAG-21)

    func connect(from start: CGPoint, to end: CGPoint) {
        guard let board else { return }
        func connectorEnd(at point: CGPoint) -> InkConnectorEnd {
            let hit = (try? board.hit(x: Float(point.x), y: Float(point.y), radius: 12)) ?? .empty
            if let id = hit.objects.last ?? hit.strokes.last, let anchors = try? board.anchors(id), !anchors.isEmpty {
                let nearest = anchors.min { hypot($0.point.x - point.x, $0.point.y - point.y) < hypot($1.point.x - point.x, $1.point.y - point.y) }!
                return InkConnectorEnd(objectID: id, anchor: nearest.name, x: nearest.x, y: nearest.y)
            }
            return InkConnectorEnd(objectID: nil, anchor: "", x: Float(point.x), y: Float(point.y))
        }
        do {
            let object = try board.connect(from: connectorEnd(at: start), to: connectorEnd(at: end), route: connectorRoute, heads: "end")
            applyCanvasChange(InkPageChange(addedObjects: [object]))
        } catch {
            report(error)
        }
    }

    // MARK: Insert space (PEN-25)

    func insertSpace(y: CGFloat, dy: CGFloat) {
        guard let notebookCanvas, let pageID = currentPage?.id else { return }
        do {
            saveNow()
            let touched = try notebookCanvas.insertSpace(pageID: pageID, y: Float(y), dy: Float(dy), pushToNext: CanvasSettings.shared.insertSpacePushes)
            try reloadPages()
            for id in touched { thumbnails.invalidate(id) }
            reloadCurrentPageContent()
            if touched.contains(where: { $0 != pageID }) {
                toast = EditorToast(message: CanvasL10n.tr("What didn't fit moved to the next page"))
            }
        } catch {
            report(error)
        }
    }

    // MARK: Links (PAG-12)

    /// Follows an object's link. Pages of this notebook open here; other
    /// targets go to the library.
    func follow(link target: String) {
        guard let libraryCanvas else { return }
        do {
            let resolved = try libraryCanvas.resolveInkLink(target, from: notebookPath)
            switch resolved.kind {
            case "web":
                if let text = resolved.url, let url = URL(string: text) { UIApplication.shared.open(url) }
            case "page" where resolved.path.isEmpty || resolved.path == notebookPath:
                if let pageID = resolved.pageID { go(toPage: pageID) }
            case "missing":
                toast = EditorToast(message: CanvasL10n.tr("Target not found"))
            default:
                saveNow()
                openRequest = CanvasOpenRequest(path: resolved.path, pageID: resolved.pageID)
            }
        } catch {
            report(error)
        }
    }

    /// Adds a link to the selection: on one object as its property, around ink as a link area.
    func addLink(_ target: String) {
        let chosen = selectedObjects
        if canvasSelection.strokes.isEmpty, chosen.count == 1 {
            updateObject(chosen[0].id, ["link": target])
            reselect(canvasSelection)
        } else if let box = selectionBounds {
            addObject(InkObject.json(type: "link", rect: box.insetBy(dx: -4, dy: -4), extra: ["target": target, "link": target]), select: false)
            clearSelection()
        }
        toast = EditorToast(message: CanvasL10n.tr("Link added"))
    }

    /// A target for a page of this notebook, in the PAG-12 form.
    func linkTarget(forPage id: String) -> String {
        "[[\(notebookPath)#\(id)]]"
    }

    /// "Linked from" for the page on screen. The search index answers it, and
    /// on a page change it can take tens of milliseconds while the index is
    /// busy, so it is read off the main thread; the list follows a moment
    /// after the page.
    func refreshBacklinks() {
        guard let libraryCanvas, let pageID = currentPage?.id, !notebookPath.isEmpty else {
            linkedFrom = []
            return
        }
        let path = notebookPath
        let backend = UncheckedSendable(libraryCanvas)
        Self.backlinksQueue.async { [weak self] in
            let links = (try? backend.value.pageBacklinks(notebookPath: path, pageID: pageID)) ?? []
            DispatchQueue.main.async {
                guard let self, self.currentPage?.id == pageID, self.notebookPath == path else { return }
                self.linkedFrom = links
            }
        }
    }

    static let backlinksQueue = DispatchQueue(label: "org.inkstead.backlinks", qos: .utility)

    // MARK: Outline (PAG-11)

    func reloadOutline() {
        outline = (try? notebookCanvas?.outline()) ?? []
    }

    func addOutlineItem(title: String, y: CGFloat? = nil) {
        guard let notebookCanvas, let pageID = currentPage?.id else { return }
        do {
            let at = Float(y ?? max(0, viewport.minY))
            _ = try notebookCanvas.addOutline(title: title, pageID: pageID, y: at, parent: "")
            reloadOutline()
            markEdited()
        } catch {
            report(error)
        }
    }

    func updateOutlineItem(_ item: InkOutlineItem) {
        do {
            try notebookCanvas?.updateOutline(item)
            reloadOutline()
            markEdited()
        } catch {
            report(error)
        }
    }

    func deleteOutlineItem(_ id: String) {
        do {
            try notebookCanvas?.deleteOutline(id)
            reloadOutline()
            markEdited()
        } catch {
            report(error)
        }
    }

    func sortOutline() {
        do {
            try notebookCanvas?.sortOutlineByPage()
            reloadOutline()
        } catch {
            report(error)
        }
    }

    func open(_ item: InkOutlineItem) {
        guard !item.pageDeleted else {
            toast = EditorToast(message: CanvasL10n.tr("This page was deleted"))
            return
        }
        go(toPage: item.pageID)
        let y = CGFloat(item.y)
        DispatchQueue.main.async { [weak self] in
            self?.canvas?.show(pageRect: CGRect(x: 0, y: y, width: 10, height: 10), animated: true)
        }
    }

    // MARK: Whiteboard (PAG-13)

    func fitContent() {
        guard let board, let box = try? board.contentBounds(), !box.isNull, !box.isEmpty else { return }
        let animate = !LumenFlags.shared.whiteboard || (!InkMotion.isOff && !InkMotion.isReduced)
        canvas?.show(pageRect: box, animated: animate)
    }

    func centerWhiteboard(on point: CGPoint, animated: Bool = true) {
        canvas?.center(onPage: point, animated: animated)
    }

    func addWhiteboardPage() {
        guard let notebookCanvas else { return }
        do {
            saveNow()
            let added = try notebookCanvas.addWhiteboardPage(at: currentIndex + 1)
            try reloadPages()
            go(toPage: added.id)
        } catch {
            report(error)
        }
    }

    func minimapSVG() -> String? {
        try? board?.minimapSVG()
    }

    // MARK: Tools (PEN-21 to PEN-29)

    func toggleRuler(kind: String = "ruler") {
        if let current = ruler, current.kind == kind {
            ruler = nil
        } else {
            let center = viewport.width > 0 ? CGPoint(x: viewport.midX, y: viewport.midY) : CGPoint(x: 300, y: 400)
            ruler = CanvasSettings.shared.rulerPose(notebookID).map { pose in
                var pose = pose
                pose.kind = kind
                return pose
            } ?? centred(InkRulerPose(kind: kind, x: Float(center.x), y: Float(center.y), angleDeg: 0, scale: Float(CanvasSettings.shared.rulerScale)), at: center)
        }
        canvas?.rulerChanged()
    }

    /// The pose moved so the middle of the tool is at `center`.
    private func centred(_ pose: InkRulerPose, at center: CGPoint) -> InkRulerPose {
        let body = canvasRulerOutline(pose)
        guard !body.isEmpty else { return pose }
        let n = CGFloat(body.count)
        var out = pose
        out.x += Float(center.x - body.map(\.x).reduce(0, +) / n)
        out.y += Float(center.y - body.map(\.y).reduce(0, +) / n)
        return out
    }

    func moveRuler(_ pose: InkRulerPose) {
        ruler = pose
        CanvasSettings.shared.setRulerPose(pose, for: notebookID)
        canvas?.rulerChanged()
    }

    /// Turns the ruler about its middle to an angle the person typed (ruler T5), as typed: no snap.
    func setRulerAngle(_ degrees: Double) {
        guard let pose = ruler else { return }
        moveRuler(canvasTurnRuler(pose, to: CGFloat(degrees)))
    }

    func setMirror(_ kind: String?) {
        if let kind {
            let center: CGPoint
            if let page = currentPage, !page.isWhiteboard {
                center = CGPoint(x: page.width / 2, y: page.height / 2)
            } else {
                center = CGPoint(x: viewport.midX, y: viewport.midY)
            }
            mirror = InkMirror(kind: kind, x: Float(center.x), y: Float(center.y), angleDeg: 0)
        } else {
            mirror = nil
        }
        canvas?.mirrorChanged()
    }

    func setZoomWindow(_ on: Bool) {
        showsZoomWindow = on
        canvas?.setZoomWindow(on)
        canvas?.zoomWindow?.onClose = { [weak self] in self?.setZoomWindow(false) }
    }

    // MARK: Planner (PAG-22)

    func goToToday() {
        guard let notebookCanvas else { return }
        let today = PlannerDates.today()
        for date in [PlannerDates.day(today), PlannerDates.week(today), PlannerDates.month(today), PlannerDates.year(today)] {
            if let id = notebookCanvas.plannerPage(date: date) {
                go(toPage: id)
                return
            }
        }
        toast = EditorToast(message: CanvasL10n.tr("This planner has no page for today"))
    }

    var isPlanner: Bool {
        pages.contains { $0.plannerDate != nil }
    }

    func refreshEvents(for info: InkPageInfo) {
        guard let art = templateArt, !art.slots.isEmpty else {
            canvas?.pageView.setEvents([])
            return
        }
        // The library's own agenda always shows; the system calendar when the
        // user turned on appointments for this planner.
        let system = CanvasSettings.shared.showsAppointments(notebookID)
        let calendars = CanvasSettings.shared.plannerCalendars(notebookID)
        PlannerCalendar.shared.events(
            for: art.slots, calendars: calendars, system: system, knowledge: library.knowledge
        ) { [weak self] chips in
            guard self?.currentPage?.id == info.id else { return }
            self?.canvas?.pageView.setEvents(chips)
        }
    }

    /// "Put on page": the event as a text box, a copy the user owns (Q-PAG-13).
    func putOnPage(_ event: PlannerEventChip) {
        let text = event.time.isEmpty ? event.title : "\(event.time) \(event.title)"
        addTextBox(at: CGPoint(x: event.rect.minX, y: event.rect.maxY + 2), width: max(120, event.rect.width), text: text, edit: false)
    }

    // MARK: Export (PEN-20)

    func exportPDF(pageIDs: [String], layerIDs: [String], tape: Bool) -> URL? {
        guard let notebookCanvas else { return nil }
        flushSaves()
        let name = title.replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).pdf")
        do {
            try? FileManager.default.removeItem(at: url)
            try notebookCanvas.exportPDF(to: url.path, pageIDs: pageIDs, layerIDs: layerIDs, tape: tape)
            return url
        } catch {
            report(error)
            return nil
        }
    }

    /// Estimates the output size in bytes for the notebook export sheet (`13:export*`).
    func estimateExportBytes(options: NotebookExportOptions, pageIDs: [String]) -> Int64 {
        let live = layers.filter { !$0.isDeleted }
        let visibleCount = max(1, live.filter(\.visible).count)
        let hiddenCount = live.filter { !$0.visible }.count
        let recordings = audioNotebook?.recordings() ?? audio.recordings
        let recordingBytes: Int64 = recordings.reduce(0) { sum, rec in
            let estimated = Int64(rec.durationMs) * Int64(max(rec.bitrate, 32_000)) / 8_000
            return sum + max(4_096, estimated)
        }
        let namedVersions = ((try? notebook.history?.pageVersions()) ?? []).filter {
            guard let name = $0.name else { return false }
            return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }.count
        return NotebookExportSizeEstimator.estimateBytes(
            options: options,
            selectedPageCount: max(1, pageIDs.count),
            totalPageCount: max(1, pages.count),
            visibleLayerCount: visibleCount,
            hiddenLayerCount: hiddenCount,
            strokeCount: strokeCount,
            recordingBytes: recordingBytes,
            namedVersionCount: namedVersions
        )
    }

    /// Exports the notebook as PDF, one PNG per chosen page, or an `.ink` notebook archive (`2:e2-export`, `13:export*`).
    func exportNotebook(options: NotebookExportOptions, pageIDs: [String], layerIDs: [String]) -> [URL]? {
        emptyBoardExport = false
        flushSaves()
        let safeName = title.replacingOccurrences(of: "/", with: "-")
        let exportDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-export-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: exportDir, withIntermediateDirectories: true)
        } catch {
            report(error)
            return nil
        }

        switch options.format {
        case .pdf:
            guard let notebookCanvas else { return nil }
            let url = exportDir.appendingPathComponent("\(safeName).pdf")
            do {
                try notebookCanvas.exportPDF(
                    to: url.path,
                    pageIDs: pageIDs,
                    layerIDs: layerIDs,
                    tape: options.includeTape
                )
                postProcessExportedPDF(at: url, pageIDs: pageIDs, options: options)
                return [url]
            } catch {
                report(error)
                return nil
            }

        case .images:
            return exportPagesAsPNG(
                to: exportDir,
                baseName: safeName,
                pageIDs: pageIDs,
                layerIDs: layerIDs,
                includeTemplate: options.includePageTemplate,
                includeTape: options.includeTape
            )

        case .notebook:
            return exportNotebookArchive(
                to: exportDir,
                baseName: safeName,
                includeRecordings: options.includeRecordings,
                includeNamedVersions: options.includeNamedVersions
            )
        }
    }

    /// Applies PDF-only export flags (`Links and bookmarks`, `Recognized text`) to the exported PDF file.
    private func postProcessExportedPDF(at url: URL, pageIDs: [String], options: NotebookExportOptions) {
        guard let doc = PDFDocument(url: url) else { return }
        var changed = false
        if !options.includeLinksAndBookmarks, doc.outlineRoot != nil {
            doc.outlineRoot = nil
            changed = true
        }
        if options.includeRecognizedText {
            var collected: [String] = []
            for (idx, pageID) in pageIDs.enumerated() {
                if let pageBackend = try? notebook.openPage(id: pageID),
                   let recognized = pageBackend.recognizedText()?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !recognized.isEmpty {
                    collected.append(recognized)
                    if let pdfPage = doc.page(at: idx) {
                        let bounds = pdfPage.bounds(for: .cropBox)
                        let annotation = PDFAnnotation(
                            bounds: CGRect(x: bounds.minX + 2, y: bounds.minY + 2, width: 1, height: 1),
                            forType: .freeText,
                            withProperties: nil
                        )
                        annotation.contents = recognized
                        annotation.color = .clear
                        annotation.fontColor = .clear
                        pdfPage.addAnnotation(annotation)
                        changed = true
                    }
                }
            }
            if !collected.isEmpty {
                var attrs = doc.documentAttributes ?? [:]
                attrs[PDFDocumentAttribute.keywordsAttribute] = collected
                doc.documentAttributes = attrs
                changed = true
            }
        }
        if changed {
            doc.write(to: url)
        }
    }

    /// Renders each selected page into a standalone PNG image (`13:export-images`).
    private func exportPagesAsPNG(
        to directory: URL,
        baseName: String,
        pageIDs: [String],
        layerIDs: [String],
        includeTemplate: Bool,
        includeTape: Bool
    ) -> [URL]? {
        let allowedLayers = Set(layerIDs)
        var urls: [URL] = []
        let pageLookup = Dictionary(uniqueKeysWithValues: pages.map { ($0.id, $0) })

        for (index, pageID) in pageIDs.enumerated() {
            guard let info = pageLookup[pageID] else { return nil }
            let fileURL = directory.appendingPathComponent("\(baseName)-page-\(index + 1).png")
            // Branch before allocating a page-sized bitmap, including for old synced boards.
            if info.isWhiteboard || !PaperTemplate.canDrawPage(info.size) {
                do {
                    let data = try boardPNG(info, allowedLayers: allowedLayers, includeTape: includeTape,
                                            includeTemplate: includeTemplate, single: pageIDs.count == 1)
                    try data.write(to: fileURL, options: [.atomic, .completeFileProtection])
                    urls.append(fileURL)
                } catch BoardPNGError.empty {
                    emptyBoardExport = true
                    return nil
                } catch {
                    report(error)
                    return nil
                }
                continue
            }
            let size = info.size
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2.0
            format.opaque = true
            let renderer = UIGraphicsImageRenderer(size: size, format: format)
            let strokes = (try? notebook.openPage(id: pageID).strokes()) ?? []

            let data = renderer.pngData { context in
                let cg = context.cgContext
                cg.setFillColor(UIColor.white.cgColor) // ink-content: exported PNG page paper background
                cg.fill(CGRect(origin: .zero, size: size))

                if includeTemplate, info.template != "blank" {
                    drawExportTemplate(info.template, in: cg, size: size)
                }

                for stroke in strokes where stroke.outline.count >= 6 {
                    if !allowedLayers.isEmpty, !stroke.layer.isEmpty, !allowedLayers.contains(stroke.layer) {
                        continue
                    }
                    if !includeTape, stroke.style.tool == .tape {
                        continue
                    }
                    let color = InkColor(hex: stroke.style.color) ?? InkColor(red: 0, green: 0, blue: 0)
                    cg.setFillColor(
                        UIColor(red: color.red, green: color.green, blue: color.blue, alpha: color.alpha * Double(stroke.opacity)).cgColor // ink-content: exported ink stroke color
                    )
                    cg.addPath(InkGeometry.path(outline: stroke.outline))
                    cg.fillPath()
                }
            }

            do {
                try data.write(to: fileURL, options: .atomic)
                urls.append(fileURL)
            } catch {
                report(error)
                return nil
            }
        }
        return urls.isEmpty ? nil : urls
    }

    /// Notebook PNG export can select layers and omit tape. Measure only the items
    /// that will actually be rendered, including objects left of the board origin.
    private func boardPNG(_ info: InkPageInfo, allowedLayers: Set<String>, includeTape: Bool,
                          includeTemplate: Bool, single: Bool) throws -> Data {
        guard info.isWhiteboard, !info.locked, let notebookCanvas else { throw CocoaError(.fileReadNoPermission) }
        let page = try notebook.openPage(id: info.id)
        guard let board = page as? CanvasPageBackend else { throw CocoaError(.featureUnsupported) }
        let strokes = try page.strokes().filter { includeTape || $0.style.tool != .tape }
        let objects = try board.objects()
        var layers = try notebookCanvas.layers(pageID: info.id)
        if !allowedLayers.isEmpty {
            for index in layers.indices {
                layers[index].visible = allowedLayers.contains(layers[index].id)
            }
        }
        let groups = CanvasRenderer.groups(
            strokes: Dictionary(uniqueKeysWithValues: strokes.map { ($0.id, $0) }),
            objects: Dictionary(uniqueKeysWithValues: objects.map { ($0.id, $0) }),
            sequence: Dictionary(uniqueKeysWithValues: strokes.enumerated().map { ($0.element.id, $0.offset) }),
            layers: layers, hidden: []
        )
        var bounds = CGRect.null
        for group in groups where group.opacity > 0 {
            for item in group.items {
                switch item {
                case .stroke(let stroke): bounds = bounds.union(stroke.bbox)
                case .object(let object): bounds = bounds.union(object.bounds)
                }
            }
        }
        if single && bounds.isNull { throw BoardPNGError.empty }
        // Keep the page in a multi-page export, even when it contains no marks.
        let area = (bounds.isNull ? CGRect(origin: .zero, size: Units.a4) : bounds).insetBy(dx: -36, dy: -36)
        guard area.width.isFinite, area.height.isFinite, area.minX.isFinite, area.minY.isFinite else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let scale = min(2, 4096 / max(area.width, area.height))
        let pixels = CGSize(width: min(4096, ceil(area.width * scale)), height: min(4096, ceil(area.height * scale)))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let paperColor = includeTemplate ? paper(of: info.id).color : ""
        let context = renderContext(for: board)
        return UIGraphicsImageRenderer(size: pixels, format: format).pngData { renderer in
            let cg = renderer.cgContext
            cg.setFillColor(PaperColors.uiColor(paperColor).cgColor)
            cg.fill(CGRect(origin: .zero, size: pixels))
            cg.scaleBy(x: scale, y: scale)
            cg.translateBy(x: -area.minX, y: -area.minY)
            CanvasRenderer.draw(groups, in: cg, context: context)
        }
    }

    private enum BoardPNGError: Error { case empty }

    private func drawExportTemplate(_ template: String, in cg: CGContext, size: CGSize) {
        guard PaperTemplate.canDrawPage(size) else { return }
        cg.saveGState()
        cg.setStrokeColor(UIColor.systemGray4.withAlphaComponent(0.6).cgColor) // ink-content: exported template lines
        cg.setLineWidth(0.5)
        let step: CGFloat = 24
        switch template {
        case "grid":
            var x = step
            while x < size.width {
                cg.move(to: CGPoint(x: x, y: 0))
                cg.addLine(to: CGPoint(x: x, y: size.height))
                x += step
            }
            var y = step
            while y < size.height {
                cg.move(to: CGPoint(x: 0, y: y))
                cg.addLine(to: CGPoint(x: size.width, y: y))
                y += step
            }
            cg.strokePath()
        case "dotted":
            cg.setFillColor(UIColor.systemGray3.withAlphaComponent(0.7).cgColor) // ink-content: exported template dots
            var y = step
            while y < size.height {
                var x = step
                while x < size.width {
                    cg.fillEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
                    x += step
                }
                y += step
            }
        default:
            var y = step * 2
            while y < size.height {
                cg.move(to: CGPoint(x: 24, y: y))
                cg.addLine(to: CGPoint(x: size.width - 24, y: y))
                y += step
            }
            cg.strokePath()
        }
        cg.restoreGState()
    }

    /// Exports the notebook itself as an `.ink` file bundle archive (`13:export-nb`),
    /// honouring `includeRecordings` and `includeNamedVersions` (named versions only).
    private func exportNotebookArchive(
        to directory: URL,
        baseName: String,
        includeRecordings: Bool,
        includeNamedVersions: Bool
    ) -> [URL]? {
        let archiveURL = directory.appendingPathComponent("\(baseName).ink")
        var pagePayloads: [[String: Any]] = []
        for page in pages {
            let strokes = (try? notebook.openPage(id: page.id).strokes()) ?? []
            pagePayloads.append([
                "id": page.id,
                "index": page.index,
                "template": page.template,
                "width": page.width,
                "height": page.height,
                "bookmarked": page.bookmarked,
                "strokeCount": strokes.count,
            ])
        }

        var manifest: [String: Any] = [
            "format": "inkstead.notebook",
            "version": 1,
            "id": notebookID,
            "title": title,
            "pages": pagePayloads,
            "includeRecordings": includeRecordings,
            "includeNamedVersions": includeNamedVersions,
        ]

        if includeRecordings {
            let recs = audioNotebook?.recordings() ?? audio.recordings
            manifest["recordings"] = recs.map { rec -> [String: Any] in
                [
                    "id": rec.id,
                    "title": rec.title,
                    "file": rec.file,
                    "durationMs": rec.durationMs,
                    "started": rec.started,
                ]
            }
        }

        if includeNamedVersions {
            let named = ((try? notebook.history?.pageVersions()) ?? []).filter {
                guard let name = $0.name else { return false }
                return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            manifest["namedVersions"] = named.map { ver -> [String: Any] in
                [
                    "id": ver.id,
                    "name": ver.name ?? "",
                    "timeMs": ver.timeMs,
                    "deviceName": ver.deviceName,
                ]
            }
        }

        do {
            let data = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: archiveURL, options: .atomic)
            return [archiveURL]
        } catch {
            report(error)
            return nil
        }
    }

    // MARK: Pencil (PEN-06)

    func handleDoubleTap() {
        switch CanvasSettings.shared.doubleTapAction {
        case "eraser": selectTool(tool == .eraser ? .pen(lastPen) : .eraser)
        case "previous": switchToPreviousTool()
        case "palette": showsPenBox.toggle()
        case "undo": undo()
        case "nothing": break
        default: systemDoubleTap()
        }
    }

    func handleSqueeze() {
        switch CanvasSettings.shared.squeezeAction {
        case "eraser": selectTool(tool == .eraser ? .pen(lastPen) : .eraser)
        case "previous": switchToPreviousTool()
        case "laser": selectTool(tool == .laser ? .pen(lastPen) : .laser)
        case "nothing": break
        default:
            if let point = canvas?.pageView.hoverPoint, let canvas {
                squeezePoint = canvas.viewPoint(ofPage: point)
            } else {
                squeezePoint = nil
            }
            showsSqueezePalette = true
        }
    }
}

// MARK: - Canvas delegate, M4 part

extension NotebookEditorModel {
    /// Read mode, and Replay strokes: tools are off while it plays (`e2-replay`).
    var canvasReadOnly: Bool { isReadOnly || strokeReplay != nil }
    var activePenStyle: InkPenStyle { activePenStyleValue }
    var mirrorAxis: InkMirror? { mirror }
    var rulerPose: InkRulerPose? { ruler }

    func canvasCommit(style: InkPenStyle, points: [InkSample], strokeId: String?) -> InkPageChange? {
        commitStroke(style: style, points: points, strokeId: strokeId)
    }

    func canvasRecognizeShape(style: InkPenStyle, points: [InkSample]) -> InkShapeFit? {
        libraryCanvas?.recognizeShape(style: style, points: points, always: false)
    }

    func canvasAdjustShape(_ fit: InkShapeFit, to point: CGPoint) -> InkShapeFit {
        libraryCanvas?.adjustShape(fit, x: Float(point.x), y: Float(point.y)) ?? fit
    }

    func canvasPanelShape(in rect: CGRect) -> InkShapeFit? {
        panelShapeOnPage(in: rect)
    }

    func canvasAddShape(_ fit: InkShapeFit, style: InkPenStyle) -> InkPageChange {
        addShape(fit, style: style)
    }

    func canvasSelect(polygon: [Float]) -> InkSelection? {
        guard let board else { return nil }
        let settings = CanvasSettings.shared
        let picked = (try? board.select(polygon: polygon, mostly: settings.lassoMostly, kinds: settings.lassoKinds)) ?? .empty
        noteLockedSkipped(picked)
        return picked
    }

    func canvasSelect(rect: CGRect) -> InkSelection? {
        guard let board else { return nil }
        let settings = CanvasSettings.shared
        let picked = (try? board.selectRect(rect, mostly: settings.lassoMostly, kinds: settings.lassoKinds)) ?? .empty
        noteLockedSkipped(picked)
        return picked
    }

    private func noteLockedSkipped(_ picked: InkSelection) {
        if picked.lockedSkipped > 0 {
            toast = EditorToast(message: CanvasL10n.format("%lld locked items left out", picked.lockedSkipped))
        }
    }

    func canvasHit(at point: CGPoint, radius: CGFloat) -> InkSelection {
        (try? board?.hit(x: Float(point.x), y: Float(point.y), radius: Float(radius))) ?? .empty
    }

    func canvasTransform(_ selection: InkSelection, by transform: CGAffineTransform) -> InkPageChange {
        guard let board else { return canvasTransform(ids: selection.strokes, by: transform) }
        do {
            let change = try board.transformItems(selection, by: transform)
            noteEdited(change)
            return change
        } catch {
            report(error)
            return InkPageChange()
        }
    }

    func canvasMoveSelection(_ selection: InkSelection, toPage id: String, by transform: CGAffineTransform) {
        canvasSelection = selection
        moveSelection(toPage: id, by: transform)
    }

    func canvasSnap(_ selection: InkSelection, dx: CGFloat, dy: CGFloat) -> InkSnap? {
        let settings = CanvasSettings.shared
        return try? board?.snap(selection, dx: Float(dx), dy: Float(dy), grid: settings.snapToGrid, objects: settings.snapToObjects)
    }

    func canvasSelectionChanged(_ selection: InkSelection, bounds: CGRect?) {
        if !selection.isEmpty { Tips.shared.done(.lasso, message: L10n.tr("Selected. Drag it anywhere.")) }
        canvasSelection = selection
        selectionBounds = bounds
        self.selection = selection.ids
        measurement = nil
    }

    func canvasTap(at point: CGPoint, hit: InkSelection) -> Bool {
        let objects = hit.objects.compactMap { canvas?.pageView.object($0) }
        // A folded sticky note opens; the one a tap opened folds back on a tap elsewhere (PAG-26).
        if !isReadOnly, stickyTap(objects: objects) { return true }
        // A video plays in place or pauses; ink written while it played plays it from there (PAG-27).
        if let video = objects.last(where: { $0.isVideo }) {
            toggleVideo(video)
            return true
        }
        if videoTimeTap(at: point) { return true }
        let followsLinks = isReadOnly || CanvasSettings.shared.penFollowsLinks
        for object in objects.reversed() {
            if object.kind == .checkbox, !isReadOnly {
                toggleCheckbox(object)
                return true
            }
            if followsLinks, let target = object.link ?? (object.kind == .link ? object.string("target") : nil) {
                follow(link: target)
                return true
            }
            if followsLinks, object.kind == .linkCard, let text = object.string("url"), let url = URL(string: text) {
                UIApplication.shared.open(url)
                return true
            }
        }
        return false
    }

    func canvasTextTap(at point: CGPoint, hit: InkSelection, width: CGFloat?) {
        guard hasCanvas, !isReadOnly else { return }
        let objects = hit.objects.compactMap { canvas?.pageView.object($0) }
        if let note = objects.last(where: { $0.isSticky }), StickyNote(note)?.folded == false {
            // The text tool types in an open sticky note, as in a text box (PAG-26).
            beginStickyEditing(note)
        } else if let text = objects.last(where: { $0.kind == .text }) {
            guard !text.locked else {
                toast = EditorToast(message: CanvasL10n.tr("This text box is locked"))
                return
            }
            beginEditing(text, cell: nil)
        } else if let table = objects.last(where: { $0.kind == .table }) {
            let layout = TableLayout(table)
            if let cell = layout.nearestCell(to: point), let key = layout.cellKey(row: cell.row, column: cell.column) {
                beginEditing(table, cell: key)
            }
        } else {
            addTextBox(at: point, width: width ?? 240)
        }
    }

    func canvasInsertSpace(y: CGFloat, dy: CGFloat) {
        insertSpace(y: y, dy: dy)
    }

    func canvasConnect(from: CGPoint, to: CGPoint) {
        connect(from: from, to: to)
    }

    func canvasOpenPage(_ id: String) {
        go(toPage: id)
    }

    func canvasMenu(_ action: CanvasMenuAction, at point: CGPoint) {
        switch action {
        case .cut: copySelection(cut: true)
        case .copy: copySelection()
        case .paste: paste(at: point)
        case .delete: deleteSelection()
        case .duplicate: duplicateSelection()
        case .bringToFront: reorderSelection("front")
        case .sendToBack: reorderSelection("back")
        case .lock: setSelectionLocked(true)
        case .unlock: setSelectionLocked(false)
        case .textBox: addTextBox(at: point)
        case .table: addTable(at: point)
        case .image:
            canvasSheet = .photosAt(x: point.x, y: point.y)
        case .crop:
            if let image = selectedObject(of: .image) { canvasSheet = .crop(image.id) }
        case .altText:
            if let image = selectedObject(of: .image) { canvasSheet = .altText(image.id) }
        case .addLink: canvasSheet = .link
        case .editText:
            if let text = selectedObject(of: .text) { beginEditing(text, cell: nil) }
        case .addRow:
            if let table = selectedObject(of: .table) { tableActionAtEnd(table, op: "insertRow") }
        case .addColumn:
            if let table = selectedObject(of: .table) { tableActionAtEnd(table, op: "insertCol") }
        case .check:
            if let box = selectedObject(of: .checkbox) { toggleCheckbox(box) }
        }
    }

    func canvasSnapRulerAngle(_ degrees: CGFloat) -> CGFloat {
        guard CanvasSettings.shared.snapAngles, let libraryCanvas else { return degrees }
        return CGFloat(libraryCanvas.snapRulerAngle(Float(degrees)))
    }

    func canvasRulerMoved(_ pose: InkRulerPose) {
        moveRuler(pose)
    }

    func canvasRulerOutline(_ pose: InkRulerPose) -> [CGPoint] {
        libraryCanvas?.rulerOutline(pose) ?? StubCanvasMath.rulerOutline(pose)
    }

    func canvasTurnRuler(_ pose: InkRulerPose, to degrees: CGFloat) -> InkRulerPose {
        libraryCanvas?.rulerTurned(pose, to: Float(degrees)) ?? StubCanvasMath.rulerTurned(pose, to: Float(degrees))
    }

    func canvasRulerStroke(_ points: [CGPoint], along pose: InkRulerPose) -> [CGPoint] {
        libraryCanvas?.rulerStroke(points, along: pose) ?? StubCanvasMath.ruledLine(points, along: pose)
    }

    func canvasViewportChanged(_ rect: CGRect) {
        viewport = rect
    }

    func canvasTextEdited(_ id: String, cell: String?, range: NSRange, text: String) {
        textEdited(id, cell: cell, range: range, text: text)
    }

    func canvasTextEditingEnded(_ id: String, cell: String?) {
        textEditingEnded(id, cell: cell)
    }

    func canvasTableAction(_ op: String, id: String, cell: String) {
        tableAction(op, id: id, cell: cell)
    }

    func canvasEventTapped(_ event: PlannerEventChip) {
        pendingEvent = event
    }
}
