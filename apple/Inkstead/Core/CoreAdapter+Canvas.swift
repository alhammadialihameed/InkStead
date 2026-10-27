// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts the M4 canvas API of the UniFFI module `InksteadCore` to the canvas
// protocols in CanvasTypes.swift. Compiled only when the core is linked.
//
// Some calls of the contract don't say what they return (a PageChange or
// nothing). They go through `change(_:)`, which has an overload for each, so
// this file builds either way.

#if canImport(InksteadCore)
import CoreGraphics
import Foundation
import InksteadCore

// MARK: - Conversions

private func change(_ value: PageChange) -> InkPageChange { InkPageChange(value) }
private func change(_ value: Void) -> InkPageChange { InkPageChange() }

private func rect(_ r: CGRect) -> Rect {
    Rect(x: Float(r.minX), y: Float(r.minY), width: Float(r.width), height: Float(r.height))
}

private func cgRect(_ r: Rect) -> CGRect {
    CGRect(x: CGFloat(r.x), y: CGFloat(r.y), width: CGFloat(r.width), height: CGFloat(r.height))
}

private func affine(_ t: CGAffineTransform) -> Affine {
    Affine(a: Float(t.a), b: Float(t.b), c: Float(t.c), d: Float(t.d), tx: Float(t.tx), ty: Float(t.ty))
}

/// UniFFI maps `Vec<u8>` to `Data` or `[UInt8]` depending on its version.
private func coreBytes(_ value: Data) -> Data { value }
private func coreBytes(_ value: Data) -> [UInt8] { [UInt8](value) }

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
            nibAngle: nibAngle, ratio: ratio, fill: fill, heads: heads, pattern: pattern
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
    init(_ info: LayerInfo) {
        self.init(
            id: info.id, name: info.name, order: Int("\(info.order)") ?? 0, visible: info.visible,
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
        let fit: ShapeFit? = try? InksteadCore.recognizeShape(style: style.core, points: points.map(\.core), always: always)
        return fit.map(InkShapeFit.init)
    }

    func adjustShape(_ fit: InkShapeFit, x: Float, y: Float) -> InkShapeFit {
        (try? InkShapeFit(InksteadCore.adjustShape(fit: fit.core, x: x, y: y))) ?? fit
    }

    func panelShape(kind: String, rect r: CGRect) -> InkShapeFit {
        (try? InkShapeFit(InksteadCore.panelShape(kind: kind, rect: rect(r)))) ?? InkShapeFit(kind: kind, params: "{}", outline: [])
    }

    func snapRulerAngle(_ degrees: Float) -> Float {
        (try? InksteadCore.snapRulerAngle(deg: degrees)) ?? degrees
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
        try library.stickerPacks().map(InkStickerPack.init)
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
        try InkSticker(library.stickerFromImage(png: coreBytes(png), name: name, packId: packID))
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
        try notebook.layers(pageId: pageID).map(InkLayer.init)
    }

    /// Whatever the core returns, the new layer is the one that wasn't there before.
    func addLayer(name: String, above: String?, pageID: String) throws -> InkLayer? {
        let before = try Set(layers(pageID: pageID).map(\.id))
        _ = try notebook.addLayer(name: name, above: above)
        return try layers(pageID: pageID).first { !before.contains($0.id) }
    }

    /// The core's record is changed field by field, so fields the app doesn't
    /// know (and `order`, whose type it doesn't need) stay as they are.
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
        let before = try Set(layers(pageID: pageID).map(\.id))
        _ = try notebook.duplicateLayer(id: id)
        return try layers(pageID: pageID).first { !before.contains($0.id) }
    }

    func deleteLayer(_ id: String) throws {
        _ = try notebook.deleteLayer(id: id)
    }

    func restoreLayer(_ id: String) throws {
        _ = try notebook.restoreLayer(id: id)
    }

    func mergeLayerDown(_ id: String) throws {
        _ = try notebook.mergeLayerDown(id: id)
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
        (try? notebook.openInRead()) ?? false
    }

    func setOpensInRead(_ read: Bool) throws {
        try notebook.setOpenInRead(read: read)
    }

    func addWhiteboardPage(at index: Int) throws -> InkPageInfo {
        try InkPageInfo(notebook.addWhiteboardPage(at: u32(index)))
    }

    func outline() throws -> [InkOutlineItem] {
        try notebook.outline().map(InkOutlineItem.init)
    }

    func addOutline(title: String, pageID: String, y: Float, parent: String) throws -> InkOutlineItem? {
        let before = try Set(outline().map(\.id))
        _ = try notebook.addOutline(title: title, pageId: pageID, y: y, parent: parent)
        return try outline().first { !before.contains($0.id) }
    }

    func updateOutline(_ item: InkOutlineItem) throws {
        guard var core = try notebook.outline().first(where: { $0.id == item.id }) else { return }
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
        try notebook.addAsset(bytes: coreBytes(data), ext: ext)
    }

    func assetPath(_ src: String) -> String {
        (try? notebook.assetPath(src: src)) ?? src
    }

    func exportPDF(to destination: String, pageIDs: [String], layerIDs: [String], tape: Bool) throws {
        try notebook.exportPdf(dest: destination, pageIds: pageIDs, layerIds: layerIDs, tape: tape)
    }

    func plannerPage(date: String) -> String? {
        (try? notebook.plannerPage(date: date)) ?? nil
    }

    func templateArt(pageID: String) -> InkTemplateArt? {
        let art: TemplateArt? = (try? notebook.templateArt(pageId: pageID)) ?? nil
        return art.map(InkTemplateArt.init)
    }

    func placeSticker(packID: String, stickerID: String) throws -> String {
        try notebook.placeSticker(packId: packID, stickerId: stickerID)
    }
}

// MARK: - Page

extension CorePageBackend: CanvasPageBackend {
    func commit(style: InkPenStyle, points: [InkSample], options: InkCommitOptions) throws -> InkCommitResult {
        let opts = CommitOptions(scribble: options.scribble, mirror: options.mirror?.core, ruler: options.ruler?.core)
        let result = try page.commit(style: style.core, points: points.map(\.core), opts: opts)
        return InkCommitResult(change: InkPageChange(result.change), kind: result.kind, lengthPt: result.lengthPt)
    }

    func addShape(style: InkPenStyle, fit: InkShapeFit) throws -> InkPageChange {
        try InkPageChange(page.addShape(style: style.core, fit: fit.core))
    }

    func measure(ids: [String], scale: Float) throws -> InkMeasurement? {
        let result: InksteadCore.Measurement? = try page.measure(ids: ids, scale: scale)
        return result.map { InkMeasurement(kind: $0.kind, value: $0.value, label: $0.label) }
    }

    func objects() throws -> [InkObject] {
        try page.objects().map(InkObject.init)
    }

    func objects(in r: CGRect) throws -> [InkObject] {
        try page.objectsIn(rect: rect(r)).map(InkObject.init)
    }

    func strokes(in r: CGRect) throws -> [InkStroke] {
        try page.strokesIn(rect: rect(r)).map(InkStroke.init)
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

    func editObjectText(_ id: String, cell: String?, start: Int, length: Int, text: String) throws {
        _ = try page.editObjectText(id: id, cell: cell, start: u32(start), len: u32(length), text: text)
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
        try page.anchors(id: id).map { InkAnchor(name: $0.name, x: $0.x, y: $0.y) }
    }

    func connect(from: InkConnectorEnd, to: InkConnectorEnd, route: String, heads: String) throws -> InkObject {
        let a = ConnectorEnd(objectId: from.objectID, anchor: from.anchor, x: from.x, y: from.y)
        let b = ConnectorEnd(objectId: to.objectID, anchor: to.anchor, x: to.x, y: to.y)
        return try InkObject(page.connect(from: a, to: b, route: route, heads: heads))
    }

    func mermaid(_ selection: InkSelection) throws -> String {
        try page.mermaid(sel: selection.core)
    }

    func select(polygon: [Float], mostly: Bool, kinds: InkSelectKinds) throws -> InkSelection {
        try InkSelection(page.select(polygon: polygon, mostly: mostly, kinds: kinds.core))
    }

    func selectRect(_ r: CGRect, mostly: Bool, kinds: InkSelectKinds) throws -> InkSelection {
        try InkSelection(page.selectRect(rect: rect(r), mostly: mostly, kinds: kinds.core))
    }

    func hit(x: Float, y: Float, radius: Float) throws -> InkSelection {
        try InkSelection(page.hit(x: x, y: y, r: radius))
    }

    func mirrorGroup(_ id: String) throws -> InkSelection {
        try InkSelection(page.mirrorGroup(id: id))
    }

    func transformItems(_ selection: InkSelection, by t: CGAffineTransform) throws -> InkPageChange {
        try change(page.transformItems(sel: selection.core, m: affine(t)))
    }

    func reorder(_ selection: InkSelection, op: String) throws -> InkPageChange {
        try change(page.reorder(sel: selection.core, op: op))
    }

    func group(_ selection: InkSelection) throws -> String {
        try page.group(sel: selection.core)
    }

    func ungroup(_ id: String) throws -> InkPageChange {
        try change(page.ungroup(id: id))
    }

    func setLocked(_ selection: InkSelection, locked: Bool) throws -> InkPageChange {
        try change(page.setLocked(sel: selection.core, locked: locked))
    }

    func setStyle(_ selection: InkSelection, color: String?, width: Float?) throws -> InkPageChange {
        try change(page.setStyle(sel: selection.core, color: color, width: width))
    }

    func moveToLayer(_ selection: InkSelection, layerID: String) throws -> InkPageChange {
        try change(page.moveToLayer(sel: selection.core, layerId: layerID))
    }

    func setActiveLayer(_ layerID: String) throws {
        _ = try page.setActiveLayer(layerId: layerID)
    }

    func snap(_ selection: InkSelection, dx: Float, dy: Float, grid: Bool, objects: Bool) throws -> InkSnap {
        let result = try page.snap(sel: selection.core, dx: dx, dy: dy, grid: grid, objects: objects)
        return InkSnap(dx: CGFloat(result.dx), dy: CGFloat(result.dy), guides: result.guides, spacing: result.spacing)
    }

    func align(_ selection: InkSelection, how: String) throws -> InkPageChange {
        try change(page.align(sel: selection.core, how: how))
    }

    func distribute(_ selection: InkSelection, axis: String) throws -> InkPageChange {
        try change(page.distribute(sel: selection.core, axis: axis))
    }

    func straighten(_ selection: InkSelection) throws -> InkPageChange {
        try InkPageChange(page.straighten(sel: selection.core))
    }

    func reflow(_ selection: InkSelection, width: Float, rtl: Bool?) throws -> InkPageChange {
        try InkPageChange(page.reflow(sel: selection.core, width: width, rtl: rtl))
    }

    func restyle(_ selection: InkSelection, amount: Float) throws -> InkPageChange {
        try InkPageChange(page.restyle(sel: selection.core, amount: amount))
    }

    func restoreOriginal(_ selection: InkSelection) throws -> InkPageChange {
        try InkPageChange(page.restoreOriginal(sel: selection.core))
    }

    func restylePreview(_ selection: InkSelection, amount: Float) throws -> [InkStroke] {
        try page.restylePreview(sel: selection.core, amount: amount).map(InkStroke.init)
    }

    func eraseStrokesFiltered(along path: [InkSample], radius: Float, filter: InkEraseFilter) throws -> InkPageChange {
        try InkPageChange(page.eraseStrokesFiltered(path: path.map(\.core), radius: radius, filter: filter.core))
    }

    func erasePartialFiltered(along path: [InkSample], radius: Float, filter: InkEraseFilter) throws -> InkPageChange {
        try InkPageChange(page.erasePartialFiltered(path: path.map(\.core), radius: radius, filter: filter.core))
    }

    func eraseAll(_ filter: InkEraseFilter) throws -> InkPageChange {
        try InkPageChange(page.eraseAll(filter: filter.core))
    }

    func countMatching(_ filter: InkEraseFilter) throws -> Int {
        try Int(page.countMatching(filter: filter.core))
    }

    func copy(_ selection: InkSelection) throws -> String {
        try page.copy(sel: selection.core)
    }

    func paste(_ fragment: String, x: Float, y: Float) throws -> InkPageChange {
        try InkPageChange(page.paste(fragment: fragment, x: x, y: y))
    }

    func fragmentSVG(_ fragment: String) throws -> String {
        try InksteadCore.fragmentSvg(fragment: fragment)
    }

    func contentBounds() throws -> CGRect {
        try cgRect(page.contentBounds())
    }

    func minimapSVG() throws -> String {
        try page.minimapSvg()
    }
}
#endif
