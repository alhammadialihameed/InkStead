// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts the M4 canvas API of the UniFFI module `InksteadCore` to the canvas
// protocols in CanvasTypes.swift. Compiled only when the core is linked.
//
// Checked against the generated bindings: calls that cannot fail in the core
// are written without `try`.

#if canImport(InksteadCore)
import CoreGraphics
import Foundation
import InksteadCore

// MARK: - Conversions

private func rect(_ r: CGRect) -> Rect {
    Rect(x: Float(r.minX), y: Float(r.minY), width: Float(r.width), height: Float(r.height))
}

extension CoreNotebookBackend {
    func boardData(page: String, area: CGRect?, options: BoardExportOptions) throws -> Data {
        try notebook.exportWhiteboard(page: page, area: area.map(rect), background: options.paper, format: options.format.rawValue)
    }
}

private func cgRect(_ r: Rect) -> CGRect {
    CGRect(x: CGFloat(r.x), y: CGFloat(r.y), width: CGFloat(r.width), height: CGFloat(r.height))
}

private func affine(_ t: CGAffineTransform) -> Affine {
    Affine(a: Float(t.a), b: Float(t.b), c: Float(t.c), d: Float(t.d), tx: Float(t.tx), ty: Float(t.ty))
}

private func u32(_ value: Int) -> UInt32 {
    UInt32(clamping: max(0, value))
}

extension InkStroke {
    /// The M4 fields of a stroke; called from `init(_ view: StrokeView)`.
    mutating func applyCanvasFields(_ view: StrokeView) {
        layer = view.layer
        z = view.z
        shape = view.shape
        fillOutline = view.fillOutline
        fillColor = view.fillColor
        pattern = view.pattern
        mirrorOf = view.mirrorOf
        group = view.group
    }
}

extension InkPageChange {
    /// The objects of a change; called from `init(_ change: PageChange)`.
    mutating func applyCanvasFields(_ change: PageChange) {
        addedObjects = change.addedObjects.map(InkObject.init)
        removedObjects = change.removedObjects
    }
}

extension InkPageInfo {
    /// The M4 fields of a page summary; called from `init(_ summary: PageSummary)`.
    mutating func applyCanvasFields(_ summary: PageSummary) {
        kind = summary.kind
        locked = summary.locked
        plannerDate = summary.plannerDate
    }
}

extension InkLineStyle {
    var core: LineStyle {
        switch self {
        case .solid: .solid
        case .dashed: .dashed
        case .dotted: .dotted
        }
    }
}

extension InkPenStyle {
    var core: PenStyle {
        PenStyle(
            tool: tool.core, color: color, width: width, lineStyle: lineStyle.core, opacity: opacity,
            nibAngle: nibAngle, ratio: ratio, fill: fill,
            // An empty value lets the core use the shape's own heads (an arrow keeps its head).
            heads: heads == "none" ? "" : heads, pattern: pattern, wetness: wetness, texture: texture
        )
    }
}

extension InkShapeFit {
    init(_ fit: ShapeFit) {
        self.init(kind: fit.kind, params: fit.params, outline: fit.outline)
    }

    var core: ShapeFit {
        ShapeFit(kind: kind, params: params, outline: outline)
    }
}

extension InkMirror {
    var core: MirrorAxis { MirrorAxis(kind: kind, x: x, y: y, angleDeg: angleDeg) }
}

extension InkRulerPose {
    var core: RulerPose { RulerPose(kind: kind, x: x, y: y, angleDeg: angleDeg, scale: scale) }
}

extension InkObjectKind {
    init(_ kind: ObjectKind) {
        switch kind {
        case .text: self = .text
        case .table: self = .table
        case .image: self = .image
        case .sticker: self = .sticker
        case .link: self = .link
        case .linkCard: self = .linkCard
        case .frame: self = .frame
        case .connector: self = .connector
        case .checkbox: self = .checkbox
        case .unknown: self = .unknown
        }
    }
}

extension InkObject {
    init(_ object: CanvasObject) {
        self.init(
            id: object.id, kind: InkObjectKind(object.kind), layer: object.layer, z: object.z,
            x: object.x, y: object.y, w: object.w, h: object.h, rot: object.rot, locked: object.locked,
            group: object.group, link: object.link, json: object.json, path: object.path
        )
    }
}

extension InkSelectKinds {
    var core: SelectKinds {
        SelectKinds(ink: ink, highlights: highlights, shapes: shapes, tape: tape, images: images, text: text, stickers: stickers)
    }
}

extension InkSelection {
    init(_ selection: Selection) {
        self.init(strokes: selection.strokes, objects: selection.objects, lockedSkipped: Int(selection.lockedSkipped))
    }

    var core: Selection {
        Selection(strokes: strokes, objects: objects, lockedSkipped: u32(lockedSkipped))
    }
}

extension InkEraseFilter {
    var core: EraseFilter {
        EraseFilter(ink: ink, highlights: highlights, shapes: shapes, tape: tape, color: color, layer: layer)
    }
}

extension InkLayer {
    /// The core orders layers by a fractional index; the app needs only the
    /// position in the list, which is `order`.
    init(_ info: LayerInfo, order: Int) {
        self.init(
            id: info.id, name: info.name, order: order, visible: info.visible,
            locked: info.locked, opacity: info.opacity, hiddenOnPage: info.hiddenOnPage, deletedAtMs: info.deletedAtMs
        )
    }
}

extension InkOutlineItem {
    init(_ item: OutlineItem) {
        self.init(
            id: item.id, title: item.title, pageID: item.pageId, y: item.y, parent: item.parent,
            order: item.order, pageDeleted: item.pageDeleted
        )
    }
}

extension InkLinkTarget {
    init(_ target: LinkTarget) {
        self.init(
            kind: target.kind, path: target.path, pageID: target.pageId, heading: target.heading,
            page: target.page.map { Int($0) }, url: target.url
        )
    }
}

extension InkStickerPack {
    init(_ pack: StickerPack) {
        self.init(id: pack.id, name: pack.name, builtin: pack.builtin, hidden: pack.hidden)
    }
}

extension InkSticker {
    init(_ sticker: Sticker) {
        self.init(id: sticker.id, name: sticker.name, keywords: sticker.keywords, kind: sticker.kind, path: sticker.path)
    }
}

extension InkTemplateArt {
    init(_ art: TemplateArt) {
        self.init(
            paths: art.paths.map { InkArtPath(outline: $0.outline, color: $0.color, fill: $0.fill) },
            texts: art.texts.map {
                InkArtText(x: $0.x, y: $0.y, size: $0.size, text: $0.text, weight: Int($0.weight), align: $0.align, rtl: $0.rtl)
            },
            hotspots: art.hotspots.map { InkHotspot(rect: cgRect($0.rect), pageID: $0.pageId) },
            slots: art.slots.map { InkDaySlot(date: $0.date, rect: cgRect($0.rect)) }
        )
    }
}

// MARK: - Library

extension CoreLibraryBackend: CanvasLibraryBackend {
    func recognizeShape(style: InkPenStyle, points: [InkSample], always: Bool) -> InkShapeFit? {
        InksteadCore.recognizeShape(style: style.core, points: points.map(\.core), always: always).map(InkShapeFit.init)
    }

    func adjustShape(_ fit: InkShapeFit, x: Float, y: Float) -> InkShapeFit {
        InkShapeFit(InksteadCore.adjustShape(fit: fit.core, x: x, y: y))
    }

    func panelShape(kind: String, rect r: CGRect) -> InkShapeFit {
        InkShapeFit(InksteadCore.panelShape(kind: kind, rect: rect(r)))
    }

    func shapePanelGroups() -> [InkShapePanelGroup] {
        InksteadCore.shapePanelGroups().map { group in
            InkShapePanelGroup(id: group.id, kinds: group.kinds.compactMap { InkShapeKind(coreName: $0) })
        }
    }

    func shapeNewKinds() -> [InkShapeKind] {
        InksteadCore.shapeNewKinds().compactMap { InkShapeKind(coreName: $0) }
    }

    func pointShapeTap(points: [Float], x: Float, y: Float, doubleTap: Bool) -> InkPointTap {
        InkPointTap(rawValue: InksteadCore.pointShapeTap(points: points, x: x, y: y, doubleTap: doubleTap)) ?? .add
    }

    func pointShape(kind: InkShapeKind, points: [Float], closed: Bool) -> InkPointShape? {
        InksteadCore.pointShape(kind: kind.coreName, points: points, closed: closed)
            .map { InkPointShape(fit: InkShapeFit($0.fit), thinned: $0.thinned) }
    }

    func shapeHandles(params: String) -> [InkShapeHandle] {
        InksteadCore.shapeHandles(paramsJson: params).map { InkShapeHandle(id: $0.id, x: $0.x, y: $0.y) }
    }

    func shapeHandle(params: String, at point: CGPoint, radius: Float) -> String? {
        InksteadCore.shapeHandleAt(paramsJson: params, x: Float(point.x), y: Float(point.y), radius: radius)
    }

    func dragShapeHandle(params: String, id: String, to point: CGPoint, all: Bool) -> InkShapeHandleDrag? {
        InksteadCore.dragShapeHandle(paramsJson: params, id: id, x: Float(point.x), y: Float(point.y), all: all)
            .map { InkShapeHandleDrag(fit: InkShapeFit($0.fit), valueKind: $0.valueKind, value: $0.value) }
    }

    func snapRulerAngle(_ degrees: Float) -> Float {
        InksteadCore.snapRulerAngle(deg: degrees)
    }

    func watercolorTile() -> InkWatercolorTile {
        InkWatercolorTile(values: [UInt8](InksteadCore.watercolorTile()), cellPt: Double(InksteadCore.watercolorTileCellPt()))
    }

    func watercolorWetnessSteps() -> [Float] {
        InksteadCore.watercolorWetnessSteps()
    }

    func watercolorImageDiff(_ a: Data, _ b: Data, tolerance: UInt8) -> Float {
        InksteadCore.watercolorImageDiff(a: a, b: b, tolerance: tolerance)
    }

    func rulerOutline(_ pose: InkRulerPose) -> [CGPoint] {
        Self.pairs(InksteadCore.rulerOutline(pose: pose.core))
    }

    func rulerTurned(_ pose: InkRulerPose, to degrees: Float) -> InkRulerPose {
        let t = InksteadCore.rulerTurned(pose: pose.core, angleDeg: degrees)
        return InkRulerPose(kind: t.kind, x: t.x, y: t.y, angleDeg: t.angleDeg, scale: t.scale)
    }

    func rulerStroke(_ points: [CGPoint], along pose: InkRulerPose) -> [CGPoint] {
        Self.pairs(InksteadCore.rulerStroke(points: points.flatMap { [Float($0.x), Float($0.y)] }, pose: pose.core))
    }

    private static func pairs(_ xy: [Float]) -> [CGPoint] {
        stride(from: 0, to: xy.count - 1, by: 2).map { CGPoint(x: CGFloat(xy[$0]), y: CGFloat(xy[$0 + 1])) }
    }

    func resolveInkLink(_ target: String, from path: String) throws -> InkLinkTarget {
        try InkLinkTarget(library.resolveInkLink(target: target, fromPath: path))
    }

    func pageBacklinks(notebookPath: String, pageID: String) throws -> [Mention] {
        try library.pageBacklinks(notebookPath: notebookPath, pageId: pageID).map(Mention.init)
    }

    func createWhiteboard(in parent: String, title: String) throws -> LibraryEntry {
        try LibraryEntry(library.createWhiteboard(parent: parent, title: title))
    }

    func stickerPacks() throws -> [InkStickerPack] {
        library.stickerPacks().map(InkStickerPack.init)
    }

    func stickers(packID: String, query: String, language: String) throws -> [InkSticker] {
        try library.stickers(packId: packID, query: query, lang: language).map(InkSticker.init)
    }

    func setPackHidden(_ id: String, hidden: Bool) throws {
        try library.setPackHidden(packId: id, hidden: hidden)
    }

    func exportPack(_ id: String, to destination: String) throws {
        try library.exportPack(packId: id, dest: destination)
    }

    func importPack(zip: String) throws -> InkStickerPack {
        try InkStickerPack(library.importPack(zip: zip))
    }

    func stickerFromSelection(
        notebookID: String, pageID: String, selection: InkSelection, name: String, packID: String
    ) throws -> InkSticker {
        try InkSticker(library.stickerFromSelection(
            notebookId: notebookID, pageId: pageID, sel: selection.core, name: name, packId: packID
        ))
    }

    func stickerFromImage(png: Data, name: String, packID: String) throws -> InkSticker {
        try InkSticker(library.stickerFromImage(png: png, name: name, packId: packID))
    }

    func createPlanner(in parent: String, spec: InkPlannerSpec) throws -> LibraryEntry {
        let core = PlannerSpec(
            title: spec.title, from: spec.from, to: spec.to, pages: spec.pages, weekStart: spec.weekStart,
            locale: spec.locale, hijri: spec.hijri, style: spec.style, paper: spec.paper, weekLayout: spec.weekLayout
        )
        return try LibraryEntry(library.createPlanner(parent: parent, spec: core))
    }

    func createInkBlock(notePath: String, width: Float, height: Float, background: String) throws -> InkBlockFile {
        let info = try library.createInkBlock(notePath: notePath, width: width, height: height, background: background)
        return InkBlockFile(svgPath: info.svgPath, inkjPath: info.inkjPath, embed: info.embed, width: info.width, height: info.height)
    }

    func openInkBlock(inkjPath: String) throws -> PageBackend {
        try CorePageBackend(library.openInkBlock(inkjPath: inkjPath))
    }

    func setInkBlockSize(inkjPath: String, width: Float, height: Float) throws {
        try library.setInkBlockSize(inkjPath: inkjPath, width: width, height: height)
    }
}

// MARK: - Notebook

extension CoreNotebookBackend: CanvasNotebookBackend {
    func layers(pageID: String) throws -> [InkLayer] {
        try notebook.layers(pageId: pageID).enumerated().map { InkLayer($0.element, order: $0.offset) }
    }

    /// The new layer as the page sees it (with its position in the list).
    func addLayer(name: String, above: String?, pageID: String) throws -> InkLayer? {
        let info = try notebook.addLayer(name: name, above: above)
        return try layers(pageID: pageID).first { $0.id == info.id }
    }

    /// The core's record is changed field by field, so fields the app doesn't
    /// know stay as they are. The core ignores `order` here; moving a layer
    /// is `moveLayer`.
    func updateLayer(_ layer: InkLayer, pageID: String) throws {
        guard var info = try notebook.layers(pageId: pageID).first(where: { $0.id == layer.id }) else { return }
        info.name = layer.name
        info.visible = layer.visible
        info.locked = layer.locked
        info.opacity = layer.opacity
        try notebook.updateLayer(info: info)
    }

    func setLayerHidden(_ id: String, on pageID: String, hidden: Bool) throws {
        try notebook.setLayerHiddenOn(id: id, pageId: pageID, hidden: hidden)
    }

    func moveLayer(_ id: String, to index: Int) throws {
        try notebook.moveLayer(id: id, to: u32(index))
    }

    func duplicateLayer(_ id: String, pageID: String) throws -> InkLayer? {
        let info = try notebook.duplicateLayer(id: id)
        return try layers(pageID: pageID).first { $0.id == info.id }
    }

    func deleteLayer(_ id: String) throws {
        try notebook.deleteLayer(id: id)
    }

    func restoreLayer(_ id: String) throws {
        try notebook.restoreLayer(id: id)
    }

    func mergeLayerDown(_ id: String) throws {
        try notebook.mergeLayerDown(id: id)
    }

    func moveItems(from pageID: String, selection: InkSelection, to targetPageID: String, by t: CGAffineTransform) throws {
        _ = try notebook.moveItems(fromPage: pageID, sel: selection.core, toPage: targetPageID, m: affine(t))
    }

    func insertSpace(pageID: String, y: Float, dy: Float, pushToNext: Bool) throws -> [String] {
        try notebook.insertSpace(pageId: pageID, y: y, dy: dy, pushToNext: pushToNext)
    }

    func setPageLocked(_ pageID: String, locked: Bool) throws {
        try notebook.setPageLocked(pageId: pageID, locked: locked)
    }

    func opensInRead() -> Bool {
        notebook.openInRead()
    }

    func setOpensInRead(_ read: Bool) throws {
        try notebook.setOpenInRead(read: read)
    }

    func pageFlow() -> FlowDirection {
        FlowDirection(notebook.pageFlow())
    }

    func setPageFlow(_ flow: FlowDirection) throws {
        try notebook.setPageFlow(flow: flow.core)
    }

    func addWhiteboardPage(at index: Int) throws -> InkPageInfo {
        try InkPageInfo(notebook.addWhiteboardPage(at: u32(index)))
    }

    func outline() throws -> [InkOutlineItem] {
        notebook.outline().map(InkOutlineItem.init)
    }

    func addOutline(title: String, pageID: String, y: Float, parent: String) throws -> InkOutlineItem? {
        try InkOutlineItem(notebook.addOutline(title: title, pageId: pageID, y: y, parent: parent))
    }

    func updateOutline(_ item: InkOutlineItem) throws {
        guard var core = notebook.outline().first(where: { $0.id == item.id }) else { return }
        core.title = item.title
        core.pageId = item.pageID
        core.y = item.y
        core.parent = item.parent
        core.order = item.order
        try notebook.updateOutline(item: core)
    }

    func deleteOutline(_ id: String) throws {
        try notebook.deleteOutline(id: id)
    }

    func sortOutlineByPage() throws {
        try notebook.sortOutlineByPage()
    }

    func addAsset(_ data: Data, ext: String) throws -> String {
        try notebook.addAsset(bytes: data, ext: ext)
    }

    func assetPath(_ src: String) -> String {
        (try? notebook.assetPath(src: src)) ?? src
    }

    func exportPDF(to destination: String, pageIDs: [String], layerIDs: [String], tape: Bool) throws {
        try notebook.exportPdf(dest: destination, pageIds: pageIDs, layerIds: layerIDs, tape: tape)
    }

    func plannerPage(date: String) -> String? {
        notebook.plannerPage(date: date)
    }

    func templateArt(pageID: String) -> InkTemplateArt? {
        notebook.templateArt(pageId: pageID).map(InkTemplateArt.init)
    }

    func placeSticker(packID: String, stickerID: String) throws -> String {
        try notebook.placeSticker(packId: packID, stickerId: stickerID)
    }
}

// MARK: - Page

extension CorePageBackend: CanvasPageBackend {
    func commit(style: InkPenStyle, points: [InkSample], options: InkCommitOptions) throws -> InkCommitResult {
        let opts = CommitOptions(scribble: options.scribble, mirror: options.mirror?.core, ruler: options.ruler?.core,
                                 id: options.strokeId)
        let result = try page.commit(style: style.core, points: points.map(\.core), opts: opts)
        return InkCommitResult(change: InkPageChange(result.change), kind: result.kind, lengthPt: result.lengthPt)
    }

    func addShape(style: InkPenStyle, fit: InkShapeFit) throws -> InkPageChange {
        try InkPageChange(page.addShape(style: style.core, fit: fit.core))
    }

    func fitShapeToPage(_ fit: InkShapeFit) -> InkShapeFit {
        InkShapeFit(page.fitShapeToPage(fit: fit.core))
    }

    func reshape(_ id: String, fit: InkShapeFit) throws -> InkPageChange {
        try InkPageChange(page.reshape(id: id, fit: fit.core))
    }

    func watercolorPaint(_ id: String, darkPage: Bool, eInk: Bool) throws -> InkWatercolorPaint? {
        try page.watercolorPaint(id: id, darkPage: darkPage, eInk: eInk).map {
            InkWatercolorPaint(
                color: $0.color, bodyAlpha: $0.bodyAlpha, edgeAlpha: $0.edgeAlpha, edgeWidthPt: $0.edgeWidthPt,
                bleedPt: $0.bleedPt, bleedAlpha: $0.bleedAlpha, textureStrength: $0.textureStrength, stamps: $0.stamps
            )
        }
    }

    func watercolorReference(_ id: String, origin: CGPoint, width: Int, height: Int, scale: Float, darkPage: Bool) throws -> Data? {
        try page.watercolorReference(
            id: id, x: Float(origin.x), y: Float(origin.y), width: u32(width), height: u32(height), scale: scale, darkPage: darkPage
        )
    }

    func measure(ids: [String], scale: Float) throws -> InkMeasurement? {
        page.measure(ids: ids, scale: scale).map { InkMeasurement(kind: $0.kind, value: $0.value, label: $0.label) }
    }

    func objects() throws -> [InkObject] {
        page.objects().map(InkObject.init)
    }

    func objects(in r: CGRect) throws -> [InkObject] {
        page.objectsIn(rect: rect(r)).map(InkObject.init)
    }

    func strokes(in r: CGRect) throws -> [InkStroke] {
        page.strokesIn(rect: rect(r)).map(InkStroke.init)
    }

    func addObject(json: String) throws -> InkObject {
        try InkObject(page.addObject(json: json))
    }

    func updateObject(_ id: String, patch: String) throws -> InkPageChange {
        try InkPageChange(page.updateObject(id: id, patch: patch))
    }

    func objectText(_ id: String, cell: String?) throws -> String {
        try page.objectText(id: id, cell: cell)
    }

    /// `start` and `length` count UTF-16 units, as NSRange does and as the core expects.
    func editObjectText(_ id: String, cell: String?, start: Int, length: Int, text: String) throws -> InkPageChange {
        try InkPageChange(page.editObjectText(id: id, cell: cell, start: u32(start), len: u32(length), text: text))
    }

    func toggleCheckbox(_ id: String) throws -> InkPageChange {
        try InkPageChange(page.toggleCheckbox(id: id))
    }

    func ungroupSticky(_ id: String) throws -> InkPageChange {
        try InkPageChange(page.ungroupSticky(id: id))
    }

    func setVideoPlaying(_ media: String?, atMs: UInt64) throws {
        page.setVideoPlaying(media: media, atMs: atMs)
    }

    func videoTime(at point: CGPoint, radius: CGFloat) -> InkVideoTime? {
        page.videoTimeAt(x: Float(point.x), y: Float(point.y), r: Float(radius)).map { InkVideoTime(media: $0.media, atMs: $0.atMs) }
    }

    func tableEdit(_ id: String, op: String, index: Int, to: Int) throws -> InkPageChange {
        try InkPageChange(page.tableEdit(id: id, op: op, index: u32(index), to: u32(to)))
    }

    func tableMarkdown(_ id: String) throws -> String {
        try page.tableMarkdown(id: id)
    }

    func tableTSV(_ id: String) throws -> String {
        try page.tableTsv(id: id)
    }

    func anchors(_ id: String) throws -> [InkAnchor] {
        page.anchors(id: id).map { InkAnchor(name: $0.name, x: $0.x, y: $0.y) }
    }

    func connect(from: InkConnectorEnd, to: InkConnectorEnd, route: String, heads: String) throws -> InkObject {
        let a = ConnectorEnd(objectId: from.objectID, anchor: from.anchor, x: from.x, y: from.y)
        let b = ConnectorEnd(objectId: to.objectID, anchor: to.anchor, x: to.x, y: to.y)
        return try InkObject(page.connect(from: a, to: b, route: route, heads: heads))
    }

    func mermaid(_ selection: InkSelection) throws -> String {
        page.mermaid(sel: selection.core)
    }

    func select(polygon: [Float], mostly: Bool, kinds: InkSelectKinds) throws -> InkSelection {
        InkSelection(page.select(polygon: polygon, mostly: mostly, kinds: kinds.core))
    }

    func selectRect(_ r: CGRect, mostly: Bool, kinds: InkSelectKinds) throws -> InkSelection {
        InkSelection(page.selectRect(rect: rect(r), mostly: mostly, kinds: kinds.core))
    }

    func circleToLasso(tool: InkTool, fillMode: Bool, points: [Float], mostly: Bool, kinds: InkSelectKinds) -> InkSelection? {
        page.circleToLasso(tool: tool.core, fillMode: fillMode, points: points, mostly: mostly, kinds: kinds.core).map(InkSelection.init)
    }

    func hit(x: Float, y: Float, radius: Float) throws -> InkSelection {
        InkSelection(page.hit(x: x, y: y, r: radius))
    }

    func mirrorGroup(_ id: String) throws -> InkSelection {
        InkSelection(page.mirrorGroup(id: id))
    }

    func transformItems(_ selection: InkSelection, by t: CGAffineTransform) throws -> InkPageChange {
        InkPageChange(page.transformItems(sel: selection.core, m: affine(t)))
    }

    func reorder(_ selection: InkSelection, op: String) throws -> InkPageChange {
        try InkPageChange(page.reorder(sel: selection.core, op: op))
    }

    func group(_ selection: InkSelection) throws -> String {
        try page.group(sel: selection.core)
    }

    func ungroup(_ id: String) throws -> InkPageChange {
        InkPageChange(page.ungroup(id: id))
    }

    func setLocked(_ selection: InkSelection, locked: Bool) throws -> InkPageChange {
        InkPageChange(page.setLocked(sel: selection.core, locked: locked))
    }

    func setStyle(_ selection: InkSelection, color: String?, width: Float?) throws -> InkPageChange {
        try InkPageChange(page.setStyle(sel: selection.core, color: color, width: width))
    }

    func moveToLayer(_ selection: InkSelection, layerID: String) throws -> InkPageChange {
        try InkPageChange(page.moveToLayer(sel: selection.core, layerId: layerID))
    }

    func setActiveLayer(_ layerID: String) throws {
        try page.setActiveLayer(layerId: layerID)
    }

    func snap(_ selection: InkSelection, dx: Float, dy: Float, grid: Bool, objects: Bool) throws -> InkSnap {
        let result = page.snap(sel: selection.core, dx: dx, dy: dy, grid: grid, objects: objects)
        return InkSnap(dx: CGFloat(result.dx), dy: CGFloat(result.dy), guides: result.guides, spacing: result.spacing)
    }

    func align(_ selection: InkSelection, how: String) throws -> InkPageChange {
        try InkPageChange(page.align(sel: selection.core, how: how))
    }

    func distribute(_ selection: InkSelection, axis: String) throws -> InkPageChange {
        try InkPageChange(page.distribute(sel: selection.core, axis: axis))
    }

    func straighten(_ selection: InkSelection) throws -> InkPageChange {
        InkPageChange(page.straighten(sel: selection.core))
    }

    func reflow(_ selection: InkSelection, width: Float, rtl: Bool?) throws -> InkPageChange {
        InkPageChange(page.reflow(sel: selection.core, width: width, rtl: rtl))
    }

    func restyle(_ selection: InkSelection, amount: Float) throws -> InkPageChange {
        InkPageChange(page.restyle(sel: selection.core, amount: amount))
    }

    func restoreOriginal(_ selection: InkSelection) throws -> InkPageChange {
        InkPageChange(page.restoreOriginal(sel: selection.core))
    }

    func restylePreview(_ selection: InkSelection, amount: Float) throws -> [InkStroke] {
        page.restylePreview(sel: selection.core, amount: amount).map(InkStroke.init)
    }

    func eraseStrokesFiltered(along path: [InkSample], radius: Float, filter: InkEraseFilter) throws -> InkPageChange {
        InkPageChange(page.eraseStrokesFiltered(path: path.map(\.core), radius: radius, filter: filter.core))
    }

    func erasePartialFiltered(along path: [InkSample], radius: Float, filter: InkEraseFilter) throws -> InkPageChange {
        InkPageChange(page.erasePartialFiltered(path: path.map(\.core), radius: radius, filter: filter.core))
    }

    func eraseAll(_ filter: InkEraseFilter) throws -> InkPageChange {
        InkPageChange(page.eraseAll(filter: filter.core))
    }

    func countMatching(_ filter: InkEraseFilter) throws -> Int {
        Int(page.countMatching(filter: filter.core))
    }

    func copy(_ selection: InkSelection) throws -> String {
        page.copy(sel: selection.core)
    }

    func paste(_ fragment: String, x: Float, y: Float) throws -> InkPageChange {
        try InkPageChange(page.paste(fragment: fragment, x: x, y: y))
    }

    func fragmentSVG(_ fragment: String) throws -> String {
        try InksteadCore.fragmentSvg(fragment: fragment)
    }

    func contentBounds() throws -> CGRect {
        cgRect(page.contentBounds())
    }

    func minimapSVG() throws -> String {
        page.minimapSvg()
    }
}
#endif
