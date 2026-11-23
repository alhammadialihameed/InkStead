// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// The stub's M4 canvas: objects, layers, outline, shapes, stickers and
// handwriting blocks, in memory. It follows the contract in a simple way so the
// app can be used and tested without the core; the geometry is not the core's
// (shapes are fitted crudely; Restyle, Straighten and Reflow change nothing).
//
// Outside unit tests every page gets a demo text box and a demo shape the first
// time the editor asks for its objects, so the M4 drawing can be seen without
// the core. A notebook starts with one layer.

/// Whether the stub adds its demo content: not under XCTest, so the tests see
/// empty pages as before.
enum StubCanvasDemo {
    static let isEnabled = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
}

/// Fractional indexes for the stub: fixed width, so they sort as strings.
enum StubZ {
    private static var top = 50_000_000
    private static var bottom = 50_000_000

    static func next() -> String {
        locked {
            top += 1
            return String(format: "z%09d", top)
        }
    }

    static func below() -> String {
        locked {
            bottom -= 1
            return String(format: "z%09d", bottom)
        }
    }
}

/// The M4 fields of a stub stroke.
struct StubStrokeExtra {
    var layer = StubNotebookCanvas.firstLayerID
    var z = ""
    var shape: String?
    var fillColor: String?
    var pattern: String?
    var mirrorOf: String?
    var group: String?

    func apply(to stroke: inout InkStroke, points: [InkSample]) {
        stroke.layer = layer
        stroke.z = z
        stroke.shape = shape
        stroke.fillColor = fillColor
        stroke.pattern = pattern
        stroke.mirrorOf = mirrorOf
        stroke.group = group
        if fillColor != nil {
            stroke.fillOutline = points.flatMap { [$0.x, $0.y] }
        }
    }
}

/// A layer as the stub keeps it.
struct StubLayer {
    var id: String
    var name: String
    var visible = true
    var locked = false
    var opacity: Float = 1
    var hiddenOn: Set<String> = []
    var deletedAtMs: Int64?
}

/// The notebook-wide M4 state of the stub.
struct StubNotebookCanvas {
    static let firstLayerID = "l-main"

    var layers: [StubLayer] = [StubLayer(id: StubNotebookCanvas.firstLayerID, name: "Layer 1")]
    var outline: [InkOutlineItem] = []
    var openInRead = false
    var pageFlow: FlowDirection = .vertical
}

/// Files the stub "stores" (assets and stickers), in a temporary folder.
enum StubFiles {
    static let folder: URL = {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-stub", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    static func url(_ name: String) -> URL {
        folder.appendingPathComponent(name)
    }

    /// Writes data under a hash of its content, like the core's assets folder.
    static func store(_ data: Data, ext: String) -> String {
        var hash: UInt64 = 1_469_598_103_934_665_603
        for byte in data {
            hash ^= UInt64(byte)
            hash = hash &* 1_099_511_628_211
        }
        let name = String(format: "%016llx", hash) + "." + ext.lowercased()
        let url = url(name)
        if !FileManager.default.fileExists(atPath: url.path) {
            try? data.write(to: url)
        }
        return "assets/" + name
    }

    static func path(forAsset src: String) -> String {
        let name = src.hasPrefix("assets/") ? String(src.dropFirst("assets/".count)) : src
        return url(name).path
    }
}

// MARK: - Object JSON

extension InkObject {
    /// Reads an object from its JSON fields.
    init?(fields: [String: Any]) {
        guard let id = fields["id"] as? String, let type = fields["type"] as? String else { return nil }
        func float(_ key: String) -> Float { (fields[key] as? NSNumber)?.floatValue ?? 0 }
        let kind: InkObjectKind
        switch type {
        case "text": kind = .text
        case "table": kind = .table
        case "image": kind = .image
        case "sticker": kind = .sticker
        case "link": kind = .link
        case "linkcard": kind = .linkCard
        case "frame": kind = .frame
        case "connector": kind = .connector
        case "checkbox": kind = .checkbox
        default: kind = .unknown
        }
        let json = (try? JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys]))
            .map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        self.init(
            id: id, kind: kind, layer: fields["layer"] as? String ?? StubNotebookCanvas.firstLayerID,
            z: fields["z"] as? String ?? "", x: float("x"), y: float("y"), w: float("w"),
            h: (fields["h"] as? NSNumber)?.floatValue ?? -1, rot: float("rot"),
            locked: (fields["locked"] as? NSNumber)?.boolValue ?? false,
            group: fields["group"] as? String, link: fields["link"] as? String, json: json, path: []
        )
    }

    /// Reads an object from JSON text.
    init?(jsonText: String) {
        guard let data = jsonText.data(using: .utf8),
              let fields = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        self.init(fields: fields)
    }

    /// RFC 7386: null removes a key, objects merge, anything else replaces.
    static func merge(_ target: [String: Any], _ patch: [String: Any]) -> [String: Any] {
        var result = target
        for (key, value) in patch {
            if value is NSNull {
                result[key] = nil
            } else if let nested = value as? [String: Any] {
                result[key] = merge(result[key] as? [String: Any] ?? [:], nested)
            } else {
                result[key] = value
            }
        }
        return result
    }

    func patched(_ patch: [String: Any]) -> InkObject {
        var next = InkObject(fields: InkObject.merge(fields, patch)) ?? self
        next.path = path
        return next
    }

    func copy(id newID: String) -> InkObject {
        patched(["id": newID])
    }
}

// MARK: - Notebook

extension StubNotebookBackend: CanvasNotebookBackend {
    private func layerInfo(_ layer: StubLayer, index: Int, pageID: String) -> InkLayer {
        InkLayer(
            id: layer.id, name: layer.name, order: index, visible: layer.visible, locked: layer.locked,
            opacity: layer.opacity, hiddenOnPage: layer.hiddenOn.contains(pageID), deletedAtMs: layer.deletedAtMs
        )
    }

    func layers(pageID: String) throws -> [InkLayer] {
        locked { canvas.layers.enumerated().map { layerInfo($0.element, index: $0.offset, pageID: pageID) } }
    }

    func addLayer(name: String, above: String?, pageID: String) throws -> InkLayer? {
        try locked {
            guard canvas.layers.filter({ $0.deletedAtMs == nil }).count < 64 else {
                throw StubError.invalid("a notebook holds 64 layers")
            }
            let layer = StubLayer(id: newID("l"), name: name)
            var index = canvas.layers.count
            if let above, let at = canvas.layers.firstIndex(where: { $0.id == above }) { index = at + 1 }
            canvas.layers.insert(layer, at: index)
            return layerInfo(layer, index: index, pageID: pageID)
        }
    }

    func updateLayer(_ layer: InkLayer, pageID: String) throws {
        locked {
            guard let index = canvas.layers.firstIndex(where: { $0.id == layer.id }) else { return }
            canvas.layers[index].name = layer.name
            canvas.layers[index].visible = layer.visible
            canvas.layers[index].locked = layer.locked
            canvas.layers[index].opacity = layer.opacity
        }
    }

    func setLayerHidden(_ id: String, on pageID: String, hidden: Bool) throws {
        locked {
            guard let index = canvas.layers.firstIndex(where: { $0.id == id }) else { return }
            if hidden {
                canvas.layers[index].hiddenOn.insert(pageID)
            } else {
                canvas.layers[index].hiddenOn.remove(pageID)
            }
        }
    }

    func moveLayer(_ id: String, to index: Int) throws {
        locked {
            guard let from = canvas.layers.firstIndex(where: { $0.id == id }) else { return }
            let layer = canvas.layers.remove(at: from)
            canvas.layers.insert(layer, at: min(max(0, index), canvas.layers.count))
        }
    }

    func duplicateLayer(_ id: String, pageID: String) throws -> InkLayer? {
        locked {
            guard let index = canvas.layers.firstIndex(where: { $0.id == id }) else { return nil }
            var copy = canvas.layers[index]
            copy.id = newID("l")
            copy.name = copy.name + " 2"
            canvas.layers.insert(copy, at: index + 1)
            let copyID = copy.id
            for store in order {
                let strokes = store.strokes.filter { $0.extra.layer == id }.map { stroke -> StubPageStore.Stroke in
                    var duplicate = stroke
                    duplicate.id = newID("s")
                    duplicate.extra.layer = copyID
                    duplicate.extra.z = StubZ.next()
                    return duplicate
                }
                let objects = store.objects.filter { $0.layer == id }.map { object -> InkObject in
                    object.patched(["id": newID("o"), "layer": copyID, "z": StubZ.next()])
                }
                store.strokes += strokes
                store.objects += objects
                store.touch()
            }
            return layerInfo(copy, index: index + 1, pageID: pageID)
        }
    }

    func deleteLayer(_ id: String) throws {
        try locked {
            let live = canvas.layers.filter { $0.deletedAtMs == nil }
            guard live.count > 1 else { throw StubError.invalid("the last layer can't be deleted") }
            guard let index = canvas.layers.firstIndex(where: { $0.id == id }) else { return }
            canvas.layers[index].deletedAtMs = nowMs()
        }
    }

    func restoreLayer(_ id: String) throws {
        locked {
            guard let index = canvas.layers.firstIndex(where: { $0.id == id }) else { return }
            canvas.layers[index].deletedAtMs = nil
        }
    }

    func mergeLayerDown(_ id: String) throws {
        locked {
            let live = canvas.layers.filter { $0.deletedAtMs == nil }
            guard let index = live.firstIndex(where: { $0.id == id }), index > 0 else { return }
            let below = live[index - 1].id
            for store in order {
                for i in store.strokes.indices where store.strokes[i].extra.layer == id {
                    store.strokes[i].extra.layer = below
                }
                store.objects = store.objects.map { $0.layer == id ? $0.patched(["layer": below]) : $0 }
                store.touch()
            }
            canvas.layers.removeAll { $0.id == id }
        }
    }

    func moveItems(from pageID: String, selection: InkSelection, to targetPageID: String, by t: CGAffineTransform) throws {
        try locked {
            let source = try store(pageID)
            let target = try store(targetPageID)
            let strokeIDs = Set(selection.strokes)
            let objectIDs = Set(selection.objects)
            let strokes = source.strokes.filter { strokeIDs.contains($0.id) }
            let objects = source.objects.filter { objectIDs.contains($0.id) }
            // A delete here and an insert there; the ids stay the same (PEN-13).
            _ = source.apply(.init(removed: strokes, added: [], removedObjects: objects, addedObjects: []))
            let moved = strokes.map { StubCanvasMath.transformed($0, by: t) }
            let movedObjects = objects.map { StubCanvasMath.transformed($0, by: t) }
            _ = target.apply(.init(removed: [], added: moved, removedObjects: [], addedObjects: movedObjects))
        }
    }

    func insertSpace(pageID: String, y: Float, dy: Float, pushToNext: Bool) throws -> [String] {
        try locked {
            let source = try store(pageID)
            let below = source.strokes.filter { $0.view.bbox.minY >= CGFloat(y) }
            let belowObjects = source.objects.filter { !$0.locked && $0.y >= y }
            let t = CGAffineTransform(translationX: 0, y: CGFloat(dy))
            let moved = below.map { StubCanvasMath.transformed($0, by: t) }
            let movedObjects = belowObjects.map { StubCanvasMath.transformed($0, by: t) }
            let height = Units.a4.height
            let overflow = moved.filter { pushToNext && $0.view.bbox.minY > height }
            let overflowIDs = Set(overflow.map(\.id))
            let kept = moved.filter { !overflowIDs.contains($0.id) }
            _ = source.apply(.init(removed: below, added: kept, removedObjects: belowObjects, addedObjects: movedObjects))
            guard !overflow.isEmpty else { return [pageID] }
            // The overflow lands at the top of the next page, made if needed.
            let index = self.index(of: source)
            let next: StubPageStore
            if index + 1 < order.count {
                next = order[index + 1]
            } else {
                next = StubPageStore(template: source.template)
                order.append(next)
            }
            let up = CGAffineTransform(translationX: 0, y: -height + 36)
            _ = next.apply(.init(removed: [], added: overflow.map { StubCanvasMath.transformed($0, by: up) }))
            return [pageID, next.id]
        }
    }

    func setPageLocked(_ pageID: String, locked isLocked: Bool) throws {
        try locked {
            let page = try store(pageID)
            page.locked = isLocked
            page.touch()
        }
    }

    func opensInRead() -> Bool {
        locked { canvas.openInRead }
    }

    func setOpensInRead(_ read: Bool) throws {
        locked { canvas.openInRead = read }
    }

    func pageFlow() -> FlowDirection {
        locked { canvas.pageFlow }
    }

    func setPageFlow(_ flow: FlowDirection) throws {
        locked { canvas.pageFlow = flow }
    }

    func addWhiteboardPage(at index: Int) throws -> InkPageInfo {
        locked {
            let at = min(max(0, index), order.count)
            let page = StubPageStore(template: "dotted")
            page.kind = "whiteboard"
            order.insert(page, at: at)
            return page.info(index: at)
        }
    }

    func outline() throws -> [InkOutlineItem] {
        locked {
            canvas.outline.map { item in
                var item = item
                item.pageDeleted = !order.contains { $0.id == item.pageID }
                return item
            }
        }
    }

    func addOutline(title: String, pageID: String, y: Float, parent: String) throws -> InkOutlineItem? {
        locked {
            let siblings = canvas.outline.filter { $0.parent == parent }
            let rank = String(format: "m%06d", (siblings.count + 1) * 100)
            let item = InkOutlineItem(id: newID("ol"), title: title, pageID: pageID, y: y, parent: parent, order: rank, pageDeleted: false)
            canvas.outline.append(item)
            return item
        }
    }

    func updateOutline(_ item: InkOutlineItem) throws {
        locked {
            guard let index = canvas.outline.firstIndex(where: { $0.id == item.id }) else { return }
            canvas.outline[index] = item
        }
    }

    func deleteOutline(_ id: String) throws {
        locked {
            // Children move up to the deleted item's parent.
            guard let item = canvas.outline.first(where: { $0.id == id }) else { return }
            canvas.outline.removeAll { $0.id == id }
            for index in canvas.outline.indices where canvas.outline[index].parent == id {
                canvas.outline[index].parent = item.parent
            }
        }
    }

    func sortOutlineByPage() throws {
        locked {
            var pageIndex: [String: Int] = [:]
            for (offset, store) in order.enumerated() { pageIndex[store.id] = offset }
            let groups = Dictionary(grouping: Array(canvas.outline.indices), by: { canvas.outline[$0].parent })
            for indices in groups.values {
                let sorted = indices.sorted { a, b in
                    let pa = pageIndex[canvas.outline[a].pageID] ?? Int.max
                    let pb = pageIndex[canvas.outline[b].pageID] ?? Int.max
                    return pa != pb ? pa < pb : canvas.outline[a].y < canvas.outline[b].y
                }
                for (rank, index) in sorted.enumerated() {
                    canvas.outline[index].order = String(format: "m%06d", (rank + 1) * 100)
                }
            }
        }
    }

    func addAsset(_ data: Data, ext: String) throws -> String {
        StubFiles.store(data, ext: ext)
    }

    func assetPath(_ src: String) -> String {
        StubFiles.path(forAsset: src)
    }

    func exportPDF(to destination: String, pageIDs: [String], layerIDs: [String], tape: Bool) throws {
        // A PDF of the strokes only, so exporting and sharing can be tried.
        let pages = try locked { try pageIDs.map { try store($0) } }
        var box = CGRect(origin: .zero, size: Units.a4)
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { throw StubError.invalid("pdf") }
        let layers = Set(layerIDs)
        for page in pages {
            ctx.beginPDFPage(nil)
            ctx.translateBy(x: 0, y: box.height)
            ctx.scaleBy(x: 1, y: -1)
            let strokes = locked { page.strokes }
            for stroke in strokes where layers.isEmpty || layers.contains(stroke.extra.layer) {
                if stroke.style.tool == .tape && !tape { continue }
                let view = stroke.view
                guard view.outline.count >= 6 else { continue }
                ctx.addPath(InkGeometry.path(outline: view.outline))
                let color = InkColor(hex: view.style.color) ?? InkColor(red: 0, green: 0, blue: 0)
                ctx.setFillColor(CGColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: color.alpha * Double(view.opacity)))
                ctx.fillPath(using: .winding)
            }
            ctx.endPDFPage()
        }
        ctx.closePDF()
        try (data as Data).write(to: URL(fileURLWithPath: destination))
    }

    func plannerPage(date: String) -> String? {
        locked { order.first { $0.plannerDate == date }?.id }
    }

    func templateArt(pageID: String) -> InkTemplateArt? {
        locked {
            guard let page = order.first(where: { $0.id == pageID }), let date = page.plannerDate else { return nil }
            return StubPlanner.art(for: date, pages: order.map { ($0.id, $0.plannerDate) }, notebookID: id)
        }
    }

    func placeSticker(packID: String, stickerID: String) throws -> String {
        guard let sticker = StubStickers.all.first(where: { $0.id == stickerID }) else { throw StubError.notFound(stickerID) }
        let data = (try? Data(contentsOf: URL(fileURLWithPath: sticker.path))) ?? Data()
        return StubFiles.store(data, ext: sticker.kind)
    }
}

// MARK: - Page

extension StubPageBackend: CanvasPageBackend {
    private var layers: [StubLayer] {
        notebook?.canvas.layers ?? [StubLayer(id: StubNotebookCanvas.firstLayerID, name: "Layer 1")]
    }

    /// Layers the eraser and lasso may touch: shown here and not locked.
    private var editableLayers: Set<String> {
        Set(layers.filter { $0.visible && !$0.locked && $0.deletedAtMs == nil && !$0.hiddenOn.contains(store.id) }.map(\.id))
    }

    private func isLayerLocked(_ id: String) -> Bool {
        layers.first { $0.id == id }?.locked ?? false
    }

    /// The demo text box and shape (see the top of this file).
    private func seedIfNeeded() {
        guard StubCanvasDemo.isEnabled, !store.seeded else { return }
        store.seeded = true
        guard store.kind == "paper", store.strokes.isEmpty, store.objects.isEmpty, notebook != nil else { return }
        let style: [String: Any] = ["font": "system", "size": 14, "color": "#1A1A1AFF", "align": "start", "dir": "auto"]
        let text = InkObject.json(type: "text", rect: CGRect(x: 72, y: 96, width: 260, height: 0), extra: [
            "id": newID("o"), "layer": store.activeLayer, "z": StubZ.next(), "h": -1,
            "md": "## " + CanvasL10n.tr("Text box") + "\n" + CanvasL10n.tr("Tap with the text tool to edit."),
            "style": style,
        ])
        if let object = InkObject(jsonText: text) {
            store.objects.append(object)
        }
        let fit = StubShapes.panel(kind: "ellipse", rect: CGRect(x: 380, y: 96, width: 120, height: 80))
        var shape = StubPageStore.Stroke(
            id: newID("s"), style: InkStyle(tool: .ballpoint, color: "#1F5FBFFF", width: Float(Units.mm(0.5))),
            points: StubCanvasMath.samples(fit.outline)
        )
        shape.extra.layer = store.activeLayer
        shape.extra.z = StubZ.next()
        shape.extra.shape = fit.params
        shape.extra.fillColor = "#8CCBFF55"
        store.strokes.append(shape)
    }

    // MARK: Pen

    func commit(style: InkPenStyle, points: [InkSample], options: InkCommitOptions) throws -> InkCommitResult {
        try locked {
            guard !points.isEmpty else { throw StubError.invalid("stroke without points") }
            guard !isLayerLocked(store.activeLayer) else { throw StubError.invalid(CanvasL10n.tr("Layer is locked")) }
            if options.scribble, style.tool != .highlighter, StubCanvasMath.isScribble(points) {
                let editable = editableLayers
                let hit = store.strokes.filter { stroke in
                    editable.contains(stroke.extra.layer)
                        && StubCanvasMath.coverage(of: stroke.points, by: points, radius: 6) >= 0.3
                }
                if !hit.isEmpty {
                    let change = store.apply(.init(removed: hit, added: []))
                    return InkCommitResult(change: change, kind: "scribble", lengthPt: 0)
                }
            }
            var kind = "stroke"
            var length: Float = 0
            var samples = points
            if let ruler = options.ruler, let ruled = StubCanvasMath.ruled(points, along: ruler) {
                samples = ruled
                kind = "ruled"
                if let first = ruled.first, let last = ruled.last {
                    length = Float(hypot(CGFloat(last.x - first.x), CGFloat(last.y - first.y)))
                }
            }
            let id = options.strokeId.flatMap { id in store.strokes.contains { $0.id == id } ? nil : id } ?? newID("s")
            var stroke = StubPageStore.Stroke(id: id, style: style.inkStyle, points: samples)
            stroke.extra.layer = store.activeLayer
            stroke.extra.z = StubZ.next()
            if style.tool == .tape { stroke.extra.pattern = style.pattern }
            if kind == "ruled" { stroke.extra.shape = "{\"type\":\"line\"}" }
            var added = [stroke]
            if let mirror = options.mirror {
                let group = newID("g")
                added[0].extra.group = group
                for t in StubCanvasMath.mirrorTransforms(mirror) {
                    var copy = StubCanvasMath.transformed(stroke, by: t)
                    copy.id = newID("s")
                    copy.extra.z = StubZ.next()
                    copy.extra.mirrorOf = stroke.id
                    copy.extra.group = group
                    added.append(copy)
                }
            }
            // Ink written while a video plays is tied to its time (PAG-27), as the core does.
            if let clock = store.videoClock {
                for s in added { store.videoTimes[s.id] = InkVideoTime(media: clock.media, atMs: clock.atMs) }
            }
            let change = store.apply(.init(removed: [], added: added))
            return InkCommitResult(change: change, kind: kind, lengthPt: length)
        }
    }

    func addShape(style: InkPenStyle, fit: InkShapeFit) throws -> InkPageChange {
        try locked {
            guard !isLayerLocked(store.activeLayer) else { throw StubError.invalid(CanvasL10n.tr("Layer is locked")) }
            var stroke = StubPageStore.Stroke(id: newID("s"), style: style.inkStyle, points: StubCanvasMath.samples(fit.outline))
            stroke.extra.layer = store.activeLayer
            stroke.extra.z = StubZ.next()
            stroke.extra.shape = fit.params
            stroke.extra.fillColor = style.fill
            return store.apply(.init(removed: [], added: [stroke]))
        }
    }

    func fitShapeToPage(_ fit: InkShapeFit) -> InkShapeFit {
        fit
    }

    /// The core's layers without the pools: enough to see the brush without the core.
    func watercolorPaint(_ id: String, darkPage: Bool, eInk: Bool) throws -> InkWatercolorPaint? {
        locked {
            guard let stroke = store.strokes.first(where: { $0.id == id }), stroke.style.tool == .watercolor else { return nil }
            let width = max(stroke.style.width, 0.5)
            var color = stroke.style.color
            if darkPage, let c = InkColor(hex: color) {
                func mix(_ v: Double) -> Double { v + (1 - v) * 0.45 }
                color = InkColor(red: mix(c.red), green: mix(c.green), blue: mix(c.blue), alpha: c.alpha).hex
            }
            if eInk {
                return InkWatercolorPaint(color: color, bodyAlpha: 0.45, edgeAlpha: 0, edgeWidthPt: 0, bleedPt: 0, bleedAlpha: 0,
                                          textureStrength: 0, stamps: [])
            }
            let w: Float = 0.5
            return InkWatercolorPaint(
                color: color, bodyAlpha: 0.42 - 0.12 * w, edgeAlpha: 0.16 + 0.20 * w, edgeWidthPt: width * (0.10 + 0.08 * w),
                bleedPt: width * (0.04 + 0.16 * w), bleedAlpha: 0.10 + 0.10 * w, textureStrength: 0.35, stamps: []
            )
        }
    }

    func watercolorReference(_ id: String, origin: CGPoint, width: Int, height: Int, scale: Float, darkPage: Bool) throws -> Data? {
        nil
    }

    func reshape(_ id: String, fit: InkShapeFit) throws -> InkPageChange {
        try locked {
            guard let old = store.strokes.first(where: { $0.id == id }), old.extra.shape != nil else {
                throw StubError.invalid("stroke \(id) is no shape")
            }
            guard !isLayerLocked(old.extra.layer) else { throw StubError.invalid(CanvasL10n.tr("Layer is locked")) }
            var new = old
            new.points = StubCanvasMath.samples(fit.outline)
            new.extra.shape = fit.params
            return store.apply(.init(removed: [old], added: [new]))
        }
    }

    func measure(ids: [String], scale: Float) throws -> InkMeasurement? {
        locked {
            let wanted = Set(ids)
            let chosen = store.strokes.filter { wanted.contains($0.id) }
            let factor = Double(max(scale, 0.0001)) / Units.pointsPerMM / 10
            if chosen.count == 2 {
                let a = StubCanvasMath.direction(chosen[0].points)
                let b = StubCanvasMath.direction(chosen[1].points)
                var angle = abs(atan2(a.dy, a.dx) - atan2(b.dy, b.dx)) * 180 / .pi
                if angle > 180 { angle = 360 - angle }
                return InkMeasurement(kind: "angle", value: Float(angle), label: String(format: "%.1f°", Double(angle)))
            }
            guard let stroke = chosen.first else { return nil }
            let pts = stroke.points.map(\.point)
            if stroke.extra.shape != nil, pts.count > 2, let first = pts.first, let last = pts.last,
               hypot(first.x - last.x, first.y - last.y) < 2 {
                let area = abs(Double(StubCanvasMath.area(pts))) * factor * factor
                return InkMeasurement(kind: "area", value: Float(area), label: String(format: "%.1f cm²", area))
            }
            let length = Double(StubCanvasMath.length(pts)) * factor
            return InkMeasurement(kind: "length", value: Float(length), label: String(format: "%.1f cm", length))
        }
    }

    // MARK: Objects

    func objects() throws -> [InkObject] {
        locked {
            seedIfNeeded()
            return store.objects.map { StubCanvasMath.withPath($0, on: store) }
        }
    }

    func objects(in rect: CGRect) throws -> [InkObject] {
        try objects().filter { $0.bounds.intersects(rect) }
    }

    func strokes(in rect: CGRect) throws -> [InkStroke] {
        try strokes().filter { $0.bbox.intersects(rect) }
    }

    func addObject(json: String) throws -> InkObject {
        try locked {
            guard let data = json.data(using: .utf8),
                  var fields = (try JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                throw StubError.invalid("object json")
            }
            if fields["id"] == nil { fields["id"] = newID("o") }
            if fields["layer"] == nil { fields["layer"] = store.activeLayer }
            if fields["z"] == nil { fields["z"] = StubZ.next() }
            guard let object = InkObject(fields: fields) else { throw StubError.invalid("object json") }
            _ = store.apply(.init(removed: [], added: [], removedObjects: [], addedObjects: [object]))
            return StubCanvasMath.withPath(object, on: store)
        }
    }

    func updateObject(_ id: String, patch: String) throws -> InkPageChange {
        try locked {
            guard let index = store.objects.firstIndex(where: { $0.id == id }) else { throw StubError.notFound(id) }
            guard let data = patch.data(using: .utf8),
                  let fields = (try JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                throw StubError.invalid("patch")
            }
            let before = store.objects[index]
            let after = before.patched(fields)
            let change = store.apply(.init(removed: [], added: [], removedObjects: [before], addedObjects: [after]))
            return withPaths(change.merged(with: rerouteConnectors(touching: [id])))
        }
    }

    func objectText(_ id: String, cell: String?) throws -> String {
        try locked {
            guard let object = store.objects.first(where: { $0.id == id }) else { throw StubError.notFound(id) }
            if let cell {
                return (object.value(at: "cells.\(cell).md") as? String) ?? ""
            }
            switch object.kind {
            case .connector: return object.string("label") ?? ""
            case .frame: return object.string("name") ?? ""
            default: return object.string("md") ?? ""
            }
        }
    }

    func setVideoPlaying(_ media: String?, atMs: UInt64) throws {
        locked { store.videoClock = media.map { ($0, atMs) } }
    }

    func videoTime(at point: CGPoint, radius: CGFloat) -> InkVideoTime? {
        guard let id = (try? hit(x: Float(point.x), y: Float(point.y), radius: Float(radius)))?.strokes.first else { return nil }
        return locked {
            store.videoTimes[id].flatMap { t in store.objects.contains { $0.id == t.media } ? t : nil }
        }
    }

    /// The stub keeps a note's text in `md`: Ungroup leaves it as a text box in the note's place.
    func ungroupSticky(_ id: String) throws -> InkPageChange {
        try locked {
            guard let note = store.objects.first(where: { $0.id == id }), note.isSticky else { throw StubError.notFound(id) }
            var added: [InkObject] = []
            let text = note.string("md") ?? ""
            if !text.isEmpty, let box = InkObject(fields: [
                "id": "o-" + UUID().uuidString.lowercased(), "type": "text", "layer": note.layer, "z": StubZ.next(),
                "x": Double(note.x) + 8, "y": Double(note.y) + 8, "w": Double(note.w) - 16, "md": text, "rot": Double(note.rot),
            ]) {
                added.append(box)
            }
            return store.apply(.init(removed: [], added: [], removedObjects: [note], addedObjects: added))
        }
    }

    func toggleCheckbox(_ id: String) throws -> InkPageChange {
        let checked = try locked {
            guard let object = store.objects.first(where: { $0.id == id }) else { throw StubError.notFound(id) }
            return object.bool("checked") ?? false
        }
        return try updateObject(id, patch: InkObject.patch(["checked": !checked]))
    }

    func editObjectText(_ id: String, cell: String?, start: Int, length: Int, text: String) throws -> InkPageChange {
        try locked {
            guard let index = store.objects.firstIndex(where: { $0.id == id }) else { throw StubError.notFound(id) }
            let object = store.objects[index]
            let key: String
            switch object.kind {
            case .connector: key = "label"
            case .frame: key = "name"
            default: key = "md"
            }
            let current: String
            if let cell {
                current = (object.value(at: "cells.\(cell).md") as? String) ?? ""
            } else {
                current = object.string(key) ?? ""
            }
            let ns = current as NSString
            let location = min(max(0, start), ns.length)
            let range = NSRange(location: location, length: min(max(0, length), ns.length - location))
            let next = ns.replacingCharacters(in: range, with: text)
            var patch: [String: Any] = [key: next]
            if let cell {
                let cellPatch: [String: Any] = ["md": next]
                let cells: [String: Any] = [cell: cellPatch]
                patch = ["cells": cells]
            }
            let after = object.patched(patch)
            return store.apply(.init(removed: [], added: [], removedObjects: [object], addedObjects: [after]))
        }
    }

    func tableEdit(_ id: String, op: String, index: Int, to: Int) throws -> InkPageChange {
        try locked {
            guard let at = store.objects.firstIndex(where: { $0.id == id }) else { throw StubError.notFound(id) }
            let before = store.objects[at]
            var rows = before.fields["rows"] as? [[String: Any]] ?? []
            var cols = before.fields["cols"] as? [[String: Any]] ?? []
            switch op {
            case "insertRow":
                let row: [String: Any] = ["id": newID("r"), "h": 28]
                rows.insert(row, at: min(max(0, index), rows.count))
            case "insertCol":
                let col: [String: Any] = ["id": newID("c"), "w": 120]
                cols.insert(col, at: min(max(0, index), cols.count))
            case "deleteRow":
                if rows.indices.contains(index), rows.count > 1 { rows.remove(at: index) }
            case "deleteCol":
                if cols.indices.contains(index), cols.count > 1 { cols.remove(at: index) }
            case "moveRow":
                if rows.indices.contains(index) {
                    let row = rows.remove(at: index)
                    rows.insert(row, at: min(max(0, to), rows.count))
                }
            case "moveCol":
                if cols.indices.contains(index) {
                    let col = cols.remove(at: index)
                    cols.insert(col, at: min(max(0, to), cols.count))
                }
            default:
                throw StubError.invalid(op)
            }
            let width = cols.reduce(0.0) { $0 + (($1["w"] as? NSNumber)?.doubleValue ?? 120) }
            let height = rows.reduce(0.0) { $0 + (($1["h"] as? NSNumber)?.doubleValue ?? 28) }
            let after = before.patched(["rows": rows, "cols": cols, "w": width, "h": height])
            return store.apply(.init(removed: [], added: [], removedObjects: [before], addedObjects: [after]))
        }
    }

    private func tableRows(_ id: String) throws -> [[String]] {
        guard let object = store.objects.first(where: { $0.id == id }) else { throw StubError.notFound(id) }
        let rows = (object.fields["rows"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
        let cols = (object.fields["cols"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
        return rows.map { row in cols.map { col in (object.value(at: "cells.\(row):\(col).md") as? String) ?? "" } }
    }

    func tableMarkdown(_ id: String) throws -> String {
        try locked {
            let rows = try tableRows(id)
            guard let header = rows.first else { return "" }
            func line(_ cells: [String]) -> String {
                let escaped = cells.map {
                    $0.replacingOccurrences(of: "|", with: "\\|").replacingOccurrences(of: "\n", with: " ")
                }
                return "| " + escaped.joined(separator: " | ") + " |"
            }
            var lines = [line(header), "|" + String(repeating: " --- |", count: header.count)]
            lines += rows.dropFirst().map(line)
            return lines.joined(separator: "\n") + "\n"
        }
    }

    func tableTSV(_ id: String) throws -> String {
        try locked {
            let lines = try tableRows(id).map { row in
                row.map { $0.replacingOccurrences(of: "\t", with: " ") }.joined(separator: "\t")
            }
            return lines.joined(separator: "\n") + "\n"
        }
    }

    func anchors(_ id: String) throws -> [InkAnchor] {
        try locked {
            if let object = store.objects.first(where: { $0.id == id }) {
                return StubCanvasMath.anchors(of: object.bounds)
            }
            if let stroke = store.strokes.first(where: { $0.id == id }) {
                return StubCanvasMath.anchors(of: stroke.view.bbox)
            }
            throw StubError.notFound(id)
        }
    }

    func connect(from: InkConnectorEnd, to: InkConnectorEnd, route: String, heads: String) throws -> InkObject {
        try locked {
            func end(_ e: InkConnectorEnd) -> [String: Any] {
                if let id = e.objectID { return ["object": id, "anchor": e.anchor] }
                return ["point": [Double(e.x), Double(e.y)]]
            }
            let box = CGRect(x: CGFloat(min(from.x, to.x)), y: CGFloat(min(from.y, to.y)),
                             width: CGFloat(abs(to.x - from.x)), height: CGFloat(abs(to.y - from.y)))
            let style: [String: Any] = ["color": "#1A1A1AFF", "width": 1.42]
            let json = InkObject.json(type: "connector", rect: box, extra: [
                "id": newID("o"), "layer": store.activeLayer, "z": StubZ.next(),
                "from": end(from), "to": end(to), "route": route, "radius": 6, "heads": heads,
                "waypoints": [Any](), "label": "", "style": style,
            ])
            guard let object = InkObject(jsonText: json) else { throw StubError.invalid("connector") }
            _ = store.apply(.init(removed: [], added: [], removedObjects: [], addedObjects: [object]))
            return StubCanvasMath.withPath(object, on: store)
        }
    }

    func mermaid(_ selection: InkSelection) throws -> String {
        locked {
            var lines = ["flowchart TD"]
            var names: [String: String] = [:]
            func node(_ id: String) -> String {
                if let name = names[id] { return name }
                let name = "n\(names.count + 1)"
                names[id] = name
                return name
            }
            for id in selection.strokes {
                guard let stroke = store.strokes.first(where: { $0.id == id }), stroke.extra.shape != nil else { continue }
                lines.append("    \(node(id))[\" \"]")
            }
            for id in selection.objects {
                guard let object = store.objects.first(where: { $0.id == id }), object.kind == .text else { continue }
                let text = (object.string("md") ?? "").replacingOccurrences(of: "\"", with: "'")
                    .replacingOccurrences(of: "\n", with: " ")
                lines.append("    \(node(id))[\"\(text)\"]")
            }
            for id in selection.objects {
                guard let object = store.objects.first(where: { $0.id == id }), object.kind == .connector,
                      let a = object.value(at: "from.object") as? String,
                      let b = object.value(at: "to.object") as? String else { continue }
                let label = object.string("label") ?? ""
                lines.append("    \(node(a)) -->" + (label.isEmpty ? " " : "|\(label)| ") + node(b))
            }
            return lines.joined(separator: "\n") + "\n"
        }
    }

    // MARK: Selection

    private func matches(_ stroke: StubPageStore.Stroke, _ kinds: InkSelectKinds) -> Bool {
        switch stroke.style.tool {
        case .highlighter: return kinds.highlights
        case .tape: return kinds.tape
        default: return stroke.extra.shape != nil ? kinds.shapes : kinds.ink
        }
    }

    private func matches(_ object: InkObject, _ kinds: InkSelectKinds) -> Bool {
        switch object.kind {
        case .image: return kinds.images
        case .sticker: return kinds.stickers
        case .connector, .frame: return kinds.shapes
        default: return kinds.text
        }
    }

    private func selection(strokes: [StubPageStore.Stroke], objects: [InkObject], kinds: InkSelectKinds) -> InkSelection {
        let editable = editableLayers
        let pickedStrokes = strokes.filter { editable.contains($0.extra.layer) && matches($0, kinds) }
        let candidates = objects.filter { editable.contains($0.layer) && matches($0, kinds) }
        return InkSelection(
            strokes: pickedStrokes.map(\.id),
            objects: candidates.filter { !$0.locked }.map(\.id),
            lockedSkipped: candidates.filter(\.locked).count
        )
    }

    func select(polygon: [Float], mostly: Bool, kinds: InkSelectKinds) throws -> InkSelection {
        locked {
            let loop = InkGeometry.points(polygon)
            guard loop.count >= 3 else { return .empty }
            let share = mostly ? 0.6 : 1.0
            let strokes = store.strokes.filter { stroke in
                let inside = stroke.points.filter { InkGeometry.polygon(loop, contains: $0.point) }.count
                return Double(inside) >= share * Double(stroke.points.count)
            }
            let objects = store.objects.filter { object in
                let box = object.bounds
                if mostly { return InkGeometry.polygon(loop, contains: CGPoint(x: box.midX, y: box.midY)) }
                let corners = [CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
                               CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.maxY)]
                return corners.allSatisfy { InkGeometry.polygon(loop, contains: $0) }
            }
            return selection(strokes: strokes, objects: objects, kinds: kinds)
        }
    }

    func selectRect(_ rect: CGRect, mostly: Bool, kinds: InkSelectKinds) throws -> InkSelection {
        try select(polygon: rect.polygon, mostly: mostly, kinds: kinds)
    }

    /// The core's rule, kept small: a loop that closes within 8 mm, is 8 mm across and turns at
    /// least 270°, drawn with a tool that may select.
    func circleToLasso(tool: InkTool, fillMode: Bool, points: [Float], mostly: Bool, kinds: InkSelectKinds) -> InkSelection? {
        guard tool != .tape, !(tool == .highlighter && fillMode) else { return nil }
        let pts = InkGeometry.points(points)
        guard pts.count >= 8, let first = pts.first, let last = pts.last else { return nil }
        let reach = CGFloat(Units.mm(8))
        let box = InkGeometry.union(pts.map { CGRect(origin: $0, size: .zero) })
        guard hypot(last.x - first.x, last.y - first.y) <= reach, max(box.width, box.height) >= reach else { return nil }
        var turn: CGFloat = 0
        var previous: CGFloat?
        for (a, b) in zip(pts, pts.dropFirst()) where hypot(b.x - a.x, b.y - a.y) > 0.5 {
            let angle = atan2(b.y - a.y, b.x - a.x)
            if let previous {
                var d = angle - previous
                while d > .pi { d -= 2 * .pi }
                while d < -.pi { d += 2 * .pi }
                turn += d
            }
            previous = angle
        }
        guard abs(turn) >= 1.5 * .pi else { return nil }
        let picked = (try? select(polygon: points, mostly: mostly, kinds: kinds)) ?? .empty
        return picked.isEmpty ? nil : picked
    }

    func hit(x: Float, y: Float, radius: Float) throws -> InkSelection {
        locked {
            let point = CGPoint(x: CGFloat(x), y: CGFloat(y))
            let r = CGFloat(radius)
            let editable = editableLayers
            let object = store.objects
                .filter { editable.contains($0.layer) && $0.bounds.insetBy(dx: -r, dy: -r).contains(point) }
                .max { $0.z < $1.z }
            let stroke = store.strokes
                .filter { editable.contains($0.extra.layer) && InkGeometry.outline($0.view.outline, isWithin: r, of: point) }
                .max { $0.extra.z < $1.extra.z }
            if let object, object.z > (stroke?.extra.z ?? "") {
                return object.locked ? InkSelection(lockedSkipped: 1) : InkSelection(objects: [object.id])
            }
            if let stroke { return InkSelection(strokes: [stroke.id]) }
            return .empty
        }
    }

    func mirrorGroup(_ id: String) throws -> InkSelection {
        locked {
            guard let group = store.strokes.first(where: { $0.id == id })?.extra.group else { return InkSelection(strokes: [id]) }
            return InkSelection(strokes: store.strokes.filter { $0.extra.group == group }.map(\.id))
        }
    }

    // MARK: Arranging

    func transformItems(_ selection: InkSelection, by t: CGAffineTransform) throws -> InkPageChange {
        locked {
            let strokeIDs = Set(selection.strokes)
            let objectIDs = Set(selection.objects)
            let strokes = store.strokes.filter { strokeIDs.contains($0.id) }
            let objects = store.objects.filter { objectIDs.contains($0.id) && !$0.locked }
            let change = store.apply(.init(
                removed: strokes, added: strokes.map { StubCanvasMath.transformed($0, by: t) },
                removedObjects: objects, addedObjects: objects.map { StubCanvasMath.transformed($0, by: t) }
            ))
            return withPaths(change.merged(with: rerouteConnectors(touching: selection.ids)))
        }
    }

    /// Connectors with an end on a moved item, with fresh routes (no undo step of their own).
    private func rerouteConnectors(touching ids: [String]) -> InkPageChange {
        let moved = Set(ids)
        let connectors = store.objects.filter { object in
            guard object.kind == .connector else { return false }
            let a = object.value(at: "from.object") as? String ?? ""
            let b = object.value(at: "to.object") as? String ?? ""
            return moved.contains(a) || moved.contains(b)
        }
        return InkPageChange(addedObjects: connectors.map { StubCanvasMath.withPath($0, on: store) })
    }

    private func withPaths(_ change: InkPageChange) -> InkPageChange {
        var change = change
        change.addedObjects = change.addedObjects.map { StubCanvasMath.withPath($0, on: store) }
        return change
    }

    func reorder(_ selection: InkSelection, op: String) throws -> InkPageChange {
        locked {
            let toFront = op == "front" || op == "forward"
            let strokeIDs = Set(selection.strokes)
            let objectIDs = Set(selection.objects)
            let strokes = store.strokes.filter { strokeIDs.contains($0.id) }
            let objects = store.objects.filter { objectIDs.contains($0.id) }
            let movedStrokes = strokes.map { stroke -> StubPageStore.Stroke in
                var stroke = stroke
                stroke.extra.z = toFront ? StubZ.next() : StubZ.below()
                return stroke
            }
            let movedObjects = objects.map { object -> InkObject in
                object.patched(["z": toFront ? StubZ.next() : StubZ.below()])
            }
            return withPaths(store.apply(.init(removed: strokes, added: movedStrokes, removedObjects: objects, addedObjects: movedObjects)))
        }
    }

    private func setGroup(_ selection: InkSelection, to group: String?) -> InkPageChange {
        let strokeIDs = Set(selection.strokes)
        let objectIDs = Set(selection.objects)
        let strokes = store.strokes.filter { strokeIDs.contains($0.id) }
        let objects = store.objects.filter { objectIDs.contains($0.id) }
        let grouped = strokes.map { stroke -> StubPageStore.Stroke in
            var stroke = stroke
            stroke.extra.group = group
            return stroke
        }
        let value: Any = group ?? NSNull()
        let groupedObjects = objects.map { object -> InkObject in object.patched(["group": value]) }
        return withPaths(store.apply(.init(removed: strokes, added: grouped, removedObjects: objects, addedObjects: groupedObjects)))
    }

    func group(_ selection: InkSelection) throws -> String {
        locked {
            let id = newID("g")
            _ = setGroup(selection, to: id)
            return id
        }
    }

    func ungroup(_ id: String) throws -> InkPageChange {
        locked {
            let selection = InkSelection(
                strokes: store.strokes.filter { $0.extra.group == id }.map(\.id),
                objects: store.objects.filter { $0.group == id }.map(\.id)
            )
            return setGroup(selection, to: nil)
        }
    }

    func setLocked(_ selection: InkSelection, locked isLocked: Bool) throws -> InkPageChange {
        locked {
            let ids = Set(selection.objects)
            let objects = store.objects.filter { ids.contains($0.id) }
            let changed = objects.map { object -> InkObject in object.patched(["locked": isLocked]) }
            return withPaths(store.apply(.init(removed: [], added: [], removedObjects: objects, addedObjects: changed)))
        }
    }

    func setStyle(_ selection: InkSelection, color: String?, width: Float?) throws -> InkPageChange {
        locked {
            let ids = Set(selection.strokes)
            let strokes = store.strokes.filter { ids.contains($0.id) }
            let styled = strokes.map { stroke -> StubPageStore.Stroke in
                var stroke = stroke
                if let color { stroke.style.color = color }
                if let width { stroke.style.width = width }
                return stroke
            }
            let objectIDs = Set(selection.objects)
            let objects = store.objects.filter { objectIDs.contains($0.id) }
            var stylePatch: [String: Any] = [:]
            if let color { stylePatch["color"] = color }
            if let width { stylePatch["width"] = Double(width) }
            let styledObjects = objects.map { object -> InkObject in
                stylePatch.isEmpty ? object : object.patched(["style": stylePatch])
            }
            return withPaths(store.apply(.init(removed: strokes, added: styled, removedObjects: objects, addedObjects: styledObjects)))
        }
    }

    func moveToLayer(_ selection: InkSelection, layerID: String) throws -> InkPageChange {
        locked {
            let ids = Set(selection.strokes)
            let strokes = store.strokes.filter { ids.contains($0.id) }
            let moved = strokes.map { stroke -> StubPageStore.Stroke in
                var stroke = stroke
                stroke.extra.layer = layerID
                return stroke
            }
            let objectIDs = Set(selection.objects)
            let objects = store.objects.filter { objectIDs.contains($0.id) }
            let movedObjects = objects.map { object -> InkObject in object.patched(["layer": layerID]) }
            return withPaths(store.apply(.init(removed: strokes, added: moved, removedObjects: objects, addedObjects: movedObjects)))
        }
    }

    func setActiveLayer(_ layerID: String) throws {
        locked { store.activeLayer = layerID }
    }

    // MARK: Tidying

    private struct Item {
        var id: String
        var box: CGRect
    }

    /// The selected items with their bounds.
    private func items(_ selection: InkSelection) -> [Item] {
        let strokeIDs = Set(selection.strokes)
        let objectIDs = Set(selection.objects)
        let strokes = store.strokes.filter { strokeIDs.contains($0.id) }.map { Item(id: $0.id, box: $0.view.bbox) }
        let objects = store.objects.filter { objectIDs.contains($0.id) }.map { Item(id: $0.id, box: $0.bounds) }
        return strokes + objects
    }

    func snap(_ selection: InkSelection, dx: Float, dy: Float, grid: Bool, objects: Bool) throws -> InkSnap {
        locked {
            // The stub snaps the selection's top edge to an 8 mm grid.
            let box = InkGeometry.union(items(selection).map(\.box))
            let unchanged = InkSnap(dx: CGFloat(dx), dy: CGFloat(dy), guides: [], spacing: nil)
            guard grid, !box.isNull else { return unchanged }
            let step = CGFloat(Units.mm(8))
            let top = box.minY + CGFloat(dy)
            let snapped = (top / step).rounded() * step
            guard abs(snapped - top) < CGFloat(Units.mm(2)) else { return unchanged }
            let guide: [Float] = [0, Float(snapped), Float(Units.a4.width), Float(snapped)]
            return InkSnap(dx: CGFloat(dx), dy: CGFloat(dy) + snapped - top, guides: guide, spacing: nil)
        }
    }

    private func translate(_ moves: [String: CGVector]) -> InkPageChange {
        let strokes = store.strokes.filter { moves[$0.id] != nil }
        let objects = store.objects.filter { moves[$0.id] != nil && !$0.locked }
        let movedStrokes = strokes.map { stroke -> StubPageStore.Stroke in
            let v = moves[stroke.id] ?? .zero
            return StubCanvasMath.transformed(stroke, by: CGAffineTransform(translationX: v.dx, y: v.dy))
        }
        let movedObjects = objects.map { object -> InkObject in
            let v = moves[object.id] ?? .zero
            return StubCanvasMath.transformed(object, by: CGAffineTransform(translationX: v.dx, y: v.dy))
        }
        return withPaths(store.apply(.init(removed: strokes, added: movedStrokes, removedObjects: objects, addedObjects: movedObjects)))
    }

    func align(_ selection: InkSelection, how: String) throws -> InkPageChange {
        locked {
            let list = items(selection)
            let all = InkGeometry.union(list.map(\.box))
            guard list.count > 1, !all.isNull else { return InkPageChange() }
            var moves: [String: CGVector] = [:]
            for item in list {
                let b = item.box
                switch how {
                case "left": moves[item.id] = CGVector(dx: all.minX - b.minX, dy: 0)
                case "center": moves[item.id] = CGVector(dx: all.midX - b.midX, dy: 0)
                case "right": moves[item.id] = CGVector(dx: all.maxX - b.maxX, dy: 0)
                case "top": moves[item.id] = CGVector(dx: 0, dy: all.minY - b.minY)
                case "middle": moves[item.id] = CGVector(dx: 0, dy: all.midY - b.midY)
                default: moves[item.id] = CGVector(dx: 0, dy: all.maxY - b.maxY)
                }
            }
            return translate(moves)
        }
    }

    func distribute(_ selection: InkSelection, axis: String) throws -> InkPageChange {
        locked {
            let horizontal = axis == "horizontal"
            let list = items(selection).sorted { horizontal ? $0.box.midX < $1.box.midX : $0.box.midY < $1.box.midY }
            guard list.count > 2, let first = list.first, let last = list.last else { return InkPageChange() }
            let start = horizontal ? first.box.midX : first.box.midY
            let end = horizontal ? last.box.midX : last.box.midY
            let step = (end - start) / CGFloat(list.count - 1)
            var moves: [String: CGVector] = [:]
            for (index, item) in list.enumerated() {
                let target = start + step * CGFloat(index)
                moves[item.id] = horizontal
                    ? CGVector(dx: target - item.box.midX, dy: 0)
                    : CGVector(dx: 0, dy: target - item.box.midY)
            }
            return translate(moves)
        }
    }

    /// The stub re-reports the strokes as they are: this geometry lives in the core.
    private func unchanged(_ selection: InkSelection) -> InkPageChange {
        let ids = Set(selection.strokes)
        return InkPageChange(added: store.strokes.filter { ids.contains($0.id) }.map(\.view), removed: [])
    }

    func straighten(_ selection: InkSelection) throws -> InkPageChange {
        locked { unchanged(selection) }
    }

    func reflow(_ selection: InkSelection, width: Float, rtl: Bool?) throws -> InkPageChange {
        locked { unchanged(selection) }
    }

    func restyle(_ selection: InkSelection, amount: Float) throws -> InkPageChange {
        locked { unchanged(selection) }
    }

    func restoreOriginal(_ selection: InkSelection) throws -> InkPageChange {
        locked { unchanged(selection) }
    }

    func restylePreview(_ selection: InkSelection, amount: Float) throws -> [InkStroke] {
        locked { unchanged(selection).added }
    }

    // MARK: Erasing

    private func passes(_ stroke: StubPageStore.Stroke, _ filter: InkEraseFilter, editable: Set<String>) -> Bool {
        guard editable.contains(stroke.extra.layer) else { return false }
        if let layer = filter.layer, stroke.extra.layer != layer { return false }
        if let color = filter.color, InkColor.normalized(stroke.style.color) != InkColor.normalized(color) { return false }
        switch stroke.style.tool {
        case .highlighter: return filter.highlights
        case .tape: return filter.tape
        default: return stroke.extra.shape != nil ? filter.shapes : filter.ink
        }
    }

    func eraseStrokesFiltered(along path: [InkSample], radius: Float, filter: InkEraseFilter) throws -> InkPageChange {
        locked {
            let editable = editableLayers
            let probes = StubPageBackend.densify(path, step: max(CGFloat(radius) / 2, 0.5))
            let hit = store.strokes.filter { stroke in
                guard passes(stroke, filter, editable: editable) else { return false }
                let outline = stroke.view.outline
                return probes.contains { InkGeometry.outline(outline, isWithin: CGFloat(radius), of: $0) }
            }
            return store.apply(.init(removed: hit, added: []))
        }
    }

    func erasePartialFiltered(along path: [InkSample], radius: Float, filter: InkEraseFilter) throws -> InkPageChange {
        locked {
            let editable = editableLayers
            let probes = StubPageBackend.densify(path, step: max(CGFloat(radius) / 2, 0.5))
            var removed: [StubPageStore.Stroke] = []
            var added: [StubPageStore.Stroke] = []
            for stroke in store.strokes where passes(stroke, filter, editable: editable) {
                let reach = CGFloat(radius) + CGFloat(stroke.style.width) / 2
                let erased = stroke.points.map { sample in
                    probes.contains { hypot($0.x - sample.point.x, $0.y - sample.point.y) <= reach }
                }
                guard erased.contains(true) else { continue }
                removed.append(stroke)
                var run: [InkSample] = []
                for (sample, gone) in zip(stroke.points, erased) {
                    if gone {
                        if !run.isEmpty { added.append(StubCanvasMath.piece(of: stroke, points: run)) }
                        run = []
                    } else {
                        run.append(sample)
                    }
                }
                if !run.isEmpty { added.append(StubCanvasMath.piece(of: stroke, points: run)) }
            }
            return store.apply(.init(removed: removed, added: added))
        }
    }

    func eraseAll(_ filter: InkEraseFilter) throws -> InkPageChange {
        locked {
            let editable = editableLayers
            return store.apply(.init(removed: store.strokes.filter { passes($0, filter, editable: editable) }, added: []))
        }
    }

    func countMatching(_ filter: InkEraseFilter) throws -> Int {
        locked {
            let editable = editableLayers
            return store.strokes.filter { passes($0, filter, editable: editable) }.count
        }
    }

    // MARK: Clipboard and overview

    func copy(_ selection: InkSelection) throws -> String {
        locked {
            let strokeIDs = Set(selection.strokes)
            let objectIDs = Set(selection.objects)
            let strokes: [[String: Any]] = store.strokes.filter { strokeIDs.contains($0.id) }.map { stroke in
                var item: [String: Any] = [
                    "tool": stroke.style.tool.rawValue, "color": stroke.style.color, "width": Double(stroke.style.width),
                    "pts": stroke.points.flatMap { [Double($0.x), Double($0.y), Double($0.pressure)] },
                ]
                if let shape = stroke.extra.shape { item["shape"] = shape }
                if let fill = stroke.extra.fillColor { item["fill"] = fill }
                return item
            }
            let objects: [[String: Any]] = store.objects.filter { objectIDs.contains($0.id) }.map(\.fields)
            let fragment: [String: Any] = ["format": "org.inkstead.inkj", "version": 1, "strokes": strokes, "objects": objects]
            guard let data = try? JSONSerialization.data(withJSONObject: fragment, options: [.sortedKeys]) else { return "{}" }
            return String(decoding: data, as: UTF8.self)
        }
    }

    private func parse(_ fragment: String) -> (strokes: [StubPageStore.Stroke], objects: [InkObject]) {
        guard let data = fragment.data(using: .utf8),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return ([], []) }
        let strokes = (root["strokes"] as? [[String: Any]] ?? []).compactMap { item -> StubPageStore.Stroke? in
            let values = (item["pts"] as? [NSNumber] ?? []).map(\.floatValue)
            var points: [InkSample] = []
            var i = 0
            while i + 2 < values.count {
                points.append(InkSample(x: values[i], y: values[i + 1], pressure: values[i + 2], altitude: -1, azimuth: .nan, tMs: 0))
                i += 3
            }
            guard !points.isEmpty else { return nil }
            let tool = InkTool(rawValue: item["tool"] as? String ?? "") ?? .ballpoint
            let width = (item["width"] as? NSNumber)?.floatValue ?? 1.4
            let style = InkStyle(tool: tool, color: item["color"] as? String ?? "#1A1A1AFF", width: width)
            var stroke = StubPageStore.Stroke(id: newID("s"), style: style, points: points)
            stroke.extra.shape = item["shape"] as? String
            stroke.extra.fillColor = item["fill"] as? String
            return stroke
        }
        let objects = (root["objects"] as? [[String: Any]] ?? []).compactMap { InkObject(fields: $0) }
        return (strokes, objects)
    }

    func paste(_ fragment: String, x: Float, y: Float) throws -> InkPageChange {
        locked {
            let parsed = parse(fragment)
            let box = InkGeometry.union(parsed.strokes.map(\.view.bbox) + parsed.objects.map(\.bounds))
            guard !box.isNull else { return InkPageChange() }
            let t = CGAffineTransform(translationX: CGFloat(x) - box.midX, y: CGFloat(y) - box.midY)
            let layer = store.activeLayer
            let strokes = parsed.strokes.map { stroke -> StubPageStore.Stroke in
                var moved = StubCanvasMath.transformed(stroke, by: t)
                moved.extra.layer = layer
                moved.extra.z = StubZ.next()
                return moved
            }
            let objects = parsed.objects.map { object -> InkObject in
                StubCanvasMath.transformed(object, by: t).patched(["id": newID("o"), "layer": layer, "z": StubZ.next()])
            }
            return withPaths(store.apply(.init(removed: [], added: strokes, removedObjects: [], addedObjects: objects)))
        }
    }

    func fragmentSVG(_ fragment: String) throws -> String {
        let parsed = locked { parse(fragment) }
        let views = parsed.strokes.map(\.view)
        let union = InkGeometry.union(views.map(\.bbox))
        guard !union.isNull else { return "<svg xmlns=\"http://www.w3.org/2000/svg\"/>" }
        let box = union.insetBy(dx: -2, dy: -2)
        var body = ""
        for view in views where view.outline.count >= 6 {
            let dx = Float(box.minX), dy = Float(box.minY)
            var d = String(format: "M%.2f %.2f", view.outline[0] - dx, view.outline[1] - dy)
            var i = 2
            while i + 1 < view.outline.count {
                d += String(format: "L%.2f %.2f", view.outline[i] - dx, view.outline[i + 1] - dy)
                i += 2
            }
            body += "<path d=\"\(d)Z\" fill=\"\(view.style.color.prefix(7))\" fill-opacity=\"\(view.opacity)\"/>"
        }
        return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 \(box.width) \(box.height)\" "
            + "width=\"\(box.width)pt\" height=\"\(box.height)pt\">\(body)</svg>"
    }

    func contentBounds() throws -> CGRect {
        locked {
            InkGeometry.union(store.strokes.map(\.view.bbox) + store.objects.map(\.bounds))
        }
    }

    func minimapSVG() throws -> String {
        locked { store.svg() }
    }
}

// MARK: - Library

extension StubLibraryBackend: CanvasLibraryBackend {
    func recognizeShape(style: InkPenStyle, points: [InkSample], always: Bool) -> InkShapeFit? {
        StubShapes.recognize(points.map(\.point), highlighter: style.tool == .highlighter, always: always)
    }

    func adjustShape(_ fit: InkShapeFit, x: Float, y: Float) -> InkShapeFit {
        StubShapes.adjust(fit, to: CGPoint(x: CGFloat(x), y: CGFloat(y)))
    }

    func panelShape(kind: String, rect: CGRect) -> InkShapeFit {
        StubShapes.panel(kind: kind, rect: rect)
    }

    func watercolorTile() -> InkWatercolorTile {
        .flat
    }

    func watercolorWetnessSteps() -> [Float] {
        [0, 0.5, 1]
    }

    func watercolorImageDiff(_ a: Data, _ b: Data, tolerance: UInt8) -> Float {
        guard a.count == b.count, !a.isEmpty else { return 1 }
        var differ = 0
        for i in stride(from: 0, to: a.count - 3, by: 4) where (0..<4).contains(where: { k in
            abs(Int(a[a.startIndex + i + k]) - Int(b[b.startIndex + i + k])) > Int(tolerance)
        }) {
            differ += 1
        }
        return Float(differ) / Float(a.count / 4)
    }

    func shapePanelGroups() -> [InkShapePanelGroup] {
        InkShapePanelGroup.standard
    }

    func shapeNewKinds() -> [InkShapeKind] {
        InkShapeKind.newInM12
    }

    func pointShapeTap(points: [Float], x: Float, y: Float, doubleTap: Bool) -> InkPointTap {
        StubShapes.pointTap(InkGeometry.points(points), at: CGPoint(x: CGFloat(x), y: CGFloat(y)), doubleTap: doubleTap)
    }

    func pointShape(kind: InkShapeKind, points: [Float], closed: Bool) -> InkPointShape? {
        StubShapes.pointShape(kind: kind, points: InkGeometry.points(points), closed: closed)
    }

    func shapeHandles(params: String) -> [InkShapeHandle] {
        StubShapes.handles(params)
    }

    func shapeHandle(params: String, at point: CGPoint, radius: Float) -> String? {
        StubShapes.handles(params)
            .map { ($0.id, hypot($0.point.x - point.x, $0.point.y - point.y)) }
            .filter { $0.1 <= CGFloat(radius) }
            .min { $0.1 < $1.1 }?.0
    }

    func dragShapeHandle(params: String, id: String, to point: CGPoint, all: Bool) -> InkShapeHandleDrag? {
        StubShapes.drag(params, id: id, to: point)
    }

    func rulerOutline(_ pose: InkRulerPose) -> [CGPoint] {
        StubCanvasMath.rulerOutline(pose)
    }

    func rulerTurned(_ pose: InkRulerPose, to degrees: Float) -> InkRulerPose {
        StubCanvasMath.rulerTurned(pose, to: degrees)
    }

    func rulerStroke(_ points: [CGPoint], along pose: InkRulerPose) -> [CGPoint] {
        StubCanvasMath.ruledLine(points, along: pose)
    }

    func snapRulerAngle(_ degrees: Float) -> Float {
        let steps: [Float] = stride(from: -180, through: 180, by: 15).map { Float($0) }
        let nearest = steps.min { abs($0 - degrees) < abs($1 - degrees) } ?? degrees
        return abs(nearest - degrees) <= 2 ? nearest : degrees
    }

    func resolveInkLink(_ target: String, from path: String) throws -> InkLinkTarget {
        if target.hasPrefix("http://") || target.hasPrefix("https://") || target.hasPrefix("mailto:") {
            return InkLinkTarget(kind: "web", path: "", url: target)
        }
        var inner = target
        if inner.hasPrefix("[["), inner.hasSuffix("]]") { inner = String(inner.dropFirst(2).dropLast(2)) }
        let parts = inner.split(separator: "#", maxSplits: 1).map(String.init)
        let file = parts.first ?? ""
        let fragment = parts.count > 1 ? parts[1] : nil
        if let fragment, fragment.hasPrefix("p-") {
            return InkLinkTarget(kind: "page", path: file, pageID: fragment)
        }
        if let resolved = try resolveLink(file, from: path) {
            let ext = (resolved as NSString).pathExtension.lowercased()
            return InkLinkTarget(kind: ["pdf", "epub"].contains(ext) ? "document" : "note", path: resolved, heading: fragment)
        }
        return InkLinkTarget(kind: "missing", path: file)
    }

    func pageBacklinks(notebookPath: String, pageID: String) throws -> [Mention] {
        []
    }

    func createWhiteboard(in parent: String, title: String) throws -> LibraryEntry {
        let entry = try createNotebook(in: parent, title: title)
        if let id = entry.notebookID, let notebook = try openNotebook(id: id) as? StubNotebookBackend {
            locked {
                notebook.order.first?.kind = "whiteboard"
                notebook.order.first?.template = "dotted"
            }
        }
        return entry
    }

    func stickerPacks() throws -> [InkStickerPack] {
        locked { StubStickers.packs }
    }

    func stickers(packID: String, query: String, language: String) throws -> [InkSticker] {
        let all = StubStickers.all.filter { packID.isEmpty || $0.id.hasPrefix(packID + "/") }
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return all }
        return all.filter { $0.name.lowercased().contains(q) || $0.keywords.contains { $0.lowercased().contains(q) } }
    }

    func setPackHidden(_ id: String, hidden: Bool) throws {
        locked {
            if let index = StubStickers.packs.firstIndex(where: { $0.id == id }) { StubStickers.packs[index].hidden = hidden }
        }
    }

    func exportPack(_ id: String, to destination: String) throws {
        throw StubError.invalid(CanvasL10n.tr("This needs the Inkstead core"))
    }

    func importPack(zip: String) throws -> InkStickerPack {
        throw StubError.invalid(CanvasL10n.tr("This needs the Inkstead core"))
    }

    func stickerFromSelection(
        notebookID: String, pageID: String, selection: InkSelection, name: String, packID: String
    ) throws -> InkSticker {
        guard let notebook = try openNotebook(id: notebookID) as? StubNotebookBackend,
              let page = try notebook.openPage(id: pageID) as? StubPageBackend else { throw StubError.notFound(pageID) }
        let svg = try page.fragmentSVG(page.copy(selection))
        return StubStickers.add(data: Data(svg.utf8), ext: "svg", name: name, packID: packID)
    }

    func stickerFromImage(png: Data, name: String, packID: String) throws -> InkSticker {
        StubStickers.add(data: png, ext: "png", name: name, packID: packID)
    }

    func createPlanner(in parent: String, spec: InkPlannerSpec) throws -> LibraryEntry {
        let entry = try createNotebook(in: parent, title: spec.title)
        if let id = entry.notebookID, let notebook = try openNotebook(id: id) as? StubNotebookBackend {
            locked { StubPlanner.fill(notebook, spec: spec) }
        }
        return entry
    }

    func createInkBlock(notePath: String, width: Float, height: Float, background: String) throws -> InkBlockFile {
        let suffix = String(UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "").prefix(6))
        let stem = LibraryPath.stem(notePath) + "-" + suffix
        let folder = LibraryPath.join(LibraryPath.parent(notePath), "_ink")
        let inkj = LibraryPath.join(folder, stem + ".inkj")
        let svg = LibraryPath.join(folder, stem + ".svg")
        locked {
            let notebook = StubNotebookBackend(id: newID("ink"), title: stem)
            notebook.order.first?.template = background
            StubInkBlocks.blocks[inkj] = notebook
            StubInkBlocks.sizes[inkj] = CGSize(width: CGFloat(width), height: CGFloat(height))
        }
        return InkBlockFile(svgPath: svg, inkjPath: inkj, embed: "![[_ink/\(stem).svg]]", width: width, height: height)
    }

    func openInkBlock(inkjPath: String) throws -> PageBackend {
        let notebook = locked { () -> StubNotebookBackend in
            if let existing = StubInkBlocks.blocks[inkjPath] { return existing }
            let created = StubNotebookBackend(id: newID("ink"), title: LibraryPath.stem(inkjPath))
            created.order.first?.template = "blank"
            StubInkBlocks.blocks[inkjPath] = created
            return created
        }
        guard let first = try notebook.pages().first else { throw StubError.notFound(inkjPath) }
        return try notebook.openPage(id: first.id)
    }

    func setInkBlockSize(inkjPath: String, width: Float, height: Float) throws {
        locked { StubInkBlocks.sizes[inkjPath] = CGSize(width: CGFloat(width), height: CGFloat(height)) }
    }
}

/// Handwriting blocks of the stub, by `.inkj` path.
enum StubInkBlocks {
    static var blocks: [String: StubNotebookBackend] = [:]
    static var sizes: [String: CGSize] = [:]
}

// MARK: - Geometry helpers

enum StubCanvasMath {
    static func samples(_ outline: [Float]) -> [InkSample] {
        stride(from: 0, to: outline.count - 1, by: 2).map {
            InkSample(x: outline[$0], y: outline[$0 + 1], pressure: 0.5, altitude: -1, azimuth: .nan, tMs: 0)
        }
    }

    static func transformed(_ stroke: StubPageStore.Stroke, by t: CGAffineTransform) -> StubPageStore.Stroke {
        var moved = stroke
        moved.points = stroke.points.map { sample in
            let p = sample.point.applying(t)
            var s = sample
            s.x = Float(p.x)
            s.y = Float(p.y)
            return s
        }
        moved.style.width = Float(CGFloat(stroke.style.width) * sqrt(abs(t.a * t.d - t.b * t.c)))
        return moved
    }

    static func transformed(_ object: InkObject, by t: CGAffineTransform) -> InkObject {
        let r = object.rect
        let center = CGPoint(x: r.midX, y: r.midY).applying(t)
        let scale = sqrt(abs(t.a * t.d - t.b * t.c))
        let w = r.width * scale
        let h = r.height * scale
        let turn = atan2(t.b, t.a) * 180 / .pi
        var patch: [String: Any] = [
            "x": Double(center.x - w / 2), "y": Double(center.y - h / 2),
            "w": Double(w), "rot": Double(CGFloat(object.rot) + turn),
        ]
        // A growing height stays growing.
        if object.h >= 0 { patch["h"] = Double(h) }
        if object.kind == .connector {
            // Loose ends move with the connector.
            for end in ["from", "to"] {
                if let point = object.value(at: "\(end).point") as? [NSNumber], point.count == 2 {
                    let p = CGPoint(x: CGFloat(point[0].doubleValue), y: CGFloat(point[1].doubleValue)).applying(t)
                    let moved: [String: Any] = ["point": [Double(p.x), Double(p.y)]]
                    patch[end] = moved
                }
            }
        }
        return object.patched(patch)
    }

    static func piece(of stroke: StubPageStore.Stroke, points: [InkSample]) -> StubPageStore.Stroke {
        var piece = stroke
        piece.id = newID("s")
        piece.points = points
        // Precise erasing opens a filled shape into a line (PEN-19).
        piece.extra.fillColor = nil
        return piece
    }

    static func length(_ points: [CGPoint]) -> CGFloat {
        zip(points, points.dropFirst()).reduce(CGFloat(0)) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
    }

    static func area(_ points: [CGPoint]) -> CGFloat {
        guard points.count > 2 else { return 0 }
        var sum: CGFloat = 0
        for i in points.indices {
            let a = points[i], b = points[(i + 1) % points.count]
            sum += a.x * b.y - b.x * a.y
        }
        return sum / 2
    }

    static func direction(_ points: [InkSample]) -> CGVector {
        guard let first = points.first, let last = points.last else { return CGVector(dx: 1, dy: 0) }
        return CGVector(dx: CGFloat(last.x - first.x), dy: CGFloat(last.y - first.y))
    }

    /// Four or more turns back and forth within 800 ms (PEN-12).
    static func isScribble(_ points: [InkSample]) -> Bool {
        guard points.count > 8, let first = points.first, let last = points.last,
              last.tMs >= first.tMs, last.tMs - first.tMs <= 800 else { return false }
        var turns = 0
        var lastSign: Float = 0
        for (a, b) in zip(points, points.dropFirst()) {
            let d = b.x - a.x
            guard abs(d) > 0.5 else { continue }
            let sign: Float = d > 0 ? 1 : -1
            if lastSign != 0, sign != lastSign { turns += 1 }
            lastSign = sign
        }
        return turns >= 4
    }

    /// The share of a stroke's points within `radius` of the scribble.
    static func coverage(of points: [InkSample], by scribble: [InkSample], radius: CGFloat) -> Double {
        guard !points.isEmpty else { return 0 }
        let probes = StubPageBackend.densify(scribble, step: 2)
        let covered = points.filter { p in probes.contains { hypot($0.x - p.point.x, $0.y - p.point.y) <= radius } }.count
        return Double(covered) / Double(points.count)
    }

    /// A straight line along the ruler's edge when the stroke runs within 4 mm of it.
    /// The tool's body in page points, as the core draws it (#168): the
    /// pose is where the measuring edge starts (the protractor's centre),
    /// the body lies below the edge. Ruler 30 × 4 cm, set square 16 cm,
    /// protractor radius 8 cm.
    static func rulerOutline(_ pose: InkRulerPose) -> [CGPoint] {
        let cm = 72 / 2.54
        let a = Double(pose.angleDeg) * .pi / 180
        func at(_ lx: Double, _ ly: Double) -> CGPoint {
            CGPoint(x: Double(pose.x) + (lx * cos(a) - ly * sin(a)) * cm,
                    y: Double(pose.y) + (lx * sin(a) + ly * cos(a)) * cm)
        }
        switch pose.kind {
        case "setsquare":
            return [at(0, 0), at(16, 0), at(8, 8)]
        case "protractor":
            return [at(-8, 0), at(8, 0)] + (1..<36).map { i in
                let t = Double.pi * Double(i) / 36
                return at(8 * cos(t), 8 * sin(t))
            }
        default:
            return [at(0, 0), at(30, 0), at(30, 4), at(0, 4)]
        }
    }

    /// The pose turned to `degrees` around the middle of the tool.
    static func rulerTurned(_ pose: InkRulerPose, to degrees: Float) -> InkRulerPose {
        let body = rulerOutline(pose)
        let n = CGFloat(body.count)
        let mx = body.map(\.x).reduce(0, +) / n, my = body.map(\.y).reduce(0, +) / n
        let d = CGFloat(degrees - pose.angleDeg) * .pi / 180
        let vx = CGFloat(pose.x) - mx, vy = CGFloat(pose.y) - my
        var out = pose
        out.x = Float(mx + vx * cos(d) - vy * sin(d))
        out.y = Float(my + vx * sin(d) + vy * cos(d))
        out.angleDeg = degrees
        return out
    }

    /// A stroke along a straight edge of the body becomes a line on it when
    /// its ends are within 4 mm of that edge (the core uses every point).
    static func ruledLine(_ points: [CGPoint], along pose: InkRulerPose) -> [CGPoint] {
        guard let first = points.first, let last = points.last, points.count >= 2 else { return [] }
        let body = rulerOutline(pose)
        let sides = pose.kind == "protractor" ? [(body[0], body[1])] : body.indices.map { (body[$0], body[($0 + 1) % body.count]) }
        func project(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> (CGPoint, CGFloat) {
            let dx = b.x - a.x, dy = b.y - a.y
            let len2 = max(dx * dx + dy * dy, 1e-9)
            let t = min(max(((p.x - a.x) * dx + (p.y - a.y) * dy) / len2, 0), 1)
            let q = CGPoint(x: a.x + t * dx, y: a.y + t * dy)
            return (q, hypot(p.x - q.x, p.y - q.y))
        }
        let reach = CGFloat(Units.mm(4))
        for (a, b) in sides where hypot(b.x - a.x, b.y - a.y) > 72 / 2.54 * 5 {
            let s = project(first, a, b), e = project(last, a, b)
            if s.1 <= reach, e.1 <= reach { return [s.0, e.0] }
        }
        return []
    }

    static func ruled(_ points: [InkSample], along ruler: InkRulerPose) -> [InkSample]? {
        let line = ruledLine(points.map(\.point), along: ruler)
        guard line.count == 2, var start = points.first, var end = points.last else { return nil }
        start.x = Float(line[0].x)
        start.y = Float(line[0].y)
        end.x = Float(line[1].x)
        end.y = Float(line[1].y)
        return [start, end]
    }

    static func mirrorTransforms(_ axis: InkMirror) -> [CGAffineTransform] {
        let center = CGAffineTransform(translationX: CGFloat(axis.x), y: CGFloat(axis.y))
        let turn = CGAffineTransform(rotationAngle: CGFloat(axis.angleDeg) * .pi / 180)
        func around(_ m: CGAffineTransform) -> CGAffineTransform {
            center.inverted().concatenating(turn.inverted()).concatenating(m).concatenating(turn).concatenating(center)
        }
        let vertical = around(CGAffineTransform(scaleX: -1, y: 1))
        let horizontal = around(CGAffineTransform(scaleX: 1, y: -1))
        switch axis.kind {
        case "horizontal": return [horizontal]
        case "both": return [vertical, horizontal, around(CGAffineTransform(scaleX: -1, y: -1))]
        default: return [vertical]
        }
    }

    static func anchors(of box: CGRect) -> [InkAnchor] {
        [
            InkAnchor(name: "top", x: Float(box.midX), y: Float(box.minY)),
            InkAnchor(name: "right", x: Float(box.maxX), y: Float(box.midY)),
            InkAnchor(name: "bottom", x: Float(box.midX), y: Float(box.maxY)),
            InkAnchor(name: "left", x: Float(box.minX), y: Float(box.midY)),
            InkAnchor(name: "top-left", x: Float(box.minX), y: Float(box.minY)),
            InkAnchor(name: "top-right", x: Float(box.maxX), y: Float(box.minY)),
            InkAnchor(name: "bottom-right", x: Float(box.maxX), y: Float(box.maxY)),
            InkAnchor(name: "bottom-left", x: Float(box.minX), y: Float(box.maxY)),
        ]
    }

    /// A connector with its route computed from its ends.
    static func withPath(_ object: InkObject, on store: StubPageStore) -> InkObject {
        guard object.kind == .connector else { return object }
        func end(_ key: String) -> CGPoint? {
            if let id = object.value(at: "\(key).object") as? String {
                let anchor = object.value(at: "\(key).anchor") as? String ?? "right"
                var box: CGRect?
                if let target = store.objects.first(where: { $0.id == id }) {
                    box = target.bounds
                } else if let stroke = store.strokes.first(where: { $0.id == id }) {
                    box = stroke.view.bbox
                }
                guard let box else { return nil }
                return anchors(of: box).first { $0.name == anchor }?.point ?? CGPoint(x: box.midX, y: box.midY)
            }
            if let point = object.value(at: "\(key).point") as? [NSNumber], point.count == 2 {
                return CGPoint(x: CGFloat(point[0].doubleValue), y: CGFloat(point[1].doubleValue))
            }
            return nil
        }
        guard let a = end("from"), let b = end("to") else { return object }
        let route: [CGPoint]
        switch object.string("route") ?? "elbow" {
        case "straight":
            route = [a, b]
        case "curved":
            let c1 = CGPoint(x: (a.x + b.x) / 2, y: a.y)
            let c2 = CGPoint(x: (a.x + b.x) / 2, y: b.y)
            route = (0...16).map { i in
                let t = CGFloat(i) / 16
                let u = 1 - t
                let x = u * u * u * a.x + 3 * u * u * t * c1.x + 3 * u * t * t * c2.x + t * t * t * b.x
                let y = u * u * u * a.y + 3 * u * u * t * c1.y + 3 * u * t * t * c2.y + t * t * t * b.y
                return CGPoint(x: x, y: y)
            }
        default:
            let midX = (a.x + b.x) / 2
            route = [a, CGPoint(x: midX, y: a.y), CGPoint(x: midX, y: b.y), b]
        }
        var result = object
        result.path = InkGeometry.flatten(route)
        return result
    }
}

// MARK: - Shapes

enum StubShapes {
    private static func params(_ kind: String, _ rect: CGRect) -> String {
        "{\"type\":\"\(kind)\",\"x\":\(rect.minX),\"y\":\(rect.minY),\"w\":\(rect.width),\"h\":\(rect.height)}"
    }

    private static func ellipse(_ r: CGRect, segments: Int = 48) -> [CGPoint] {
        (0...segments).map { i in
            let a = 2 * CGFloat.pi * CGFloat(i) / CGFloat(segments)
            return CGPoint(x: r.midX + cos(a) * r.width / 2, y: r.midY + sin(a) * r.height / 2)
        }
    }

    private static func regular(_ r: CGRect, corners: Int, startAngle: CGFloat = -.pi / 2) -> [CGPoint] {
        (0...corners).map { i in
            let a = startAngle + 2 * CGFloat.pi * CGFloat(i) / CGFloat(corners)
            return CGPoint(x: r.midX + cos(a) * r.width / 2, y: r.midY + sin(a) * r.height / 2)
        }
    }

    private static func closed(_ points: [CGPoint]) -> [CGPoint] {
        guard let first = points.first else { return points }
        return points + [first]
    }

    static func panel(kind: String, rect: CGRect) -> InkShapeFit {
        let r = rect.standardized
        let points: [CGPoint]
        switch kind {
        case "line", "arrow", "double-arrow":
            points = [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY)]
        case "curved-arrow":
            points = (0...16).map { i in
                let t = CGFloat(i) / 16
                let x = rect.minX + (rect.maxX - rect.minX) * t
                let y = rect.minY + (rect.maxY - rect.minY) * t - sin(t * .pi) * abs(rect.width) * 0.25
                return CGPoint(x: x, y: y)
            }
        case "circle":
            let side = min(r.width, r.height)
            points = ellipse(CGRect(x: r.minX, y: r.minY, width: side, height: side))
        case "ellipse", "cloud":
            points = ellipse(r)
        case "triangle":
            points = closed([CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)])
        case "right-triangle":
            points = closed([CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)])
        case "diamond":
            points = closed([CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.maxX, y: r.midY),
                             CGPoint(x: r.midX, y: r.maxY), CGPoint(x: r.minX, y: r.midY)])
        case "parallelogram":
            let s = r.width * 0.2
            points = closed([CGPoint(x: r.minX + s, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                             CGPoint(x: r.maxX - s, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)])
        case "trapezoid":
            let s = r.width * 0.2
            points = closed([CGPoint(x: r.minX + s, y: r.minY), CGPoint(x: r.maxX - s, y: r.minY),
                             CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)])
        case "pentagon":
            points = regular(r, corners: 5)
        case "hexagon":
            points = regular(r, corners: 6, startAngle: 0)
        case "octagon":
            points = regular(r, corners: 8, startAngle: .pi / 8)
        case "star":
            points = (0...10).map { i in
                let a = -CGFloat.pi / 2 + CGFloat.pi * CGFloat(i) / 5
                let k: CGFloat = i % 2 == 0 ? 0.5 : 0.2
                return CGPoint(x: r.midX + cos(a) * r.width * k, y: r.midY + sin(a) * r.height * k)
            }
        case "square":
            let side = min(r.width, r.height)
            points = closed([CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.minX + side, y: r.minY),
                             CGPoint(x: r.minX + side, y: r.minY + side), CGPoint(x: r.minX, y: r.minY + side)])
        case "axes":
            points = [CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX, y: r.minY)]
        case "polyline", "polygon", "curve":
            // A zigzag, an irregular polygon and an S curve that fill the box, as the core draws them.
            func at(_ fx: CGFloat, _ fy: CGFloat) -> CGPoint { CGPoint(x: r.minX + fx * r.width, y: r.minY + fy * r.height) }
            let pts: [CGPoint] = switch kind {
            case "polyline": [at(0, 1), at(0.35, 0.2), at(0.65, 0.8), at(1, 0)]
            case "polygon": [at(0.1, 0), at(1, 0.25), at(0.8, 1), at(0, 0.7)]
            default: [at(0, 0.8), at(0.33, 0.1), at(0.66, 0.9), at(1, 0.2)]
            }
            return fit(type: kind, points: pts, closed: kind == "polygon")
        case "arc":
            points = (0...24).map { i in
                let a = CGFloat.pi + CGFloat.pi * CGFloat(i) / 24
                return CGPoint(x: r.midX + cos(a) * r.width / 2, y: r.maxY + sin(a) * r.height)
            }
        case "sine":
            points = (0...48).map { i in
                let t = CGFloat(i) / 48
                return CGPoint(x: r.minX + t * r.width, y: r.midY - sin(t * 4 * .pi) * r.height / 2)
            }
        case "pie":
            let side = min(r.width, r.height)
            let c = CGPoint(x: r.minX + side / 2, y: r.minY + side / 2)
            points = [c] + (0...36).map { i in
                let a = -CGFloat.pi / 2 + 1.5 * CGFloat.pi * CGFloat(i) / 36
                return CGPoint(x: c.x + cos(a) * side / 2, y: c.y + sin(a) * side / 2)
            } + [c]
        case "brace":
            points = [CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.midX, y: r.minY + r.height * 0.1),
                      CGPoint(x: r.midX, y: r.midY - r.height * 0.05), CGPoint(x: r.minX, y: r.midY),
                      CGPoint(x: r.midX, y: r.midY + r.height * 0.05), CGPoint(x: r.midX, y: r.maxY - r.height * 0.1),
                      CGPoint(x: r.maxX, y: r.maxY)]
        default:
            points = closed([CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                             CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)])
        }
        return InkShapeFit(kind: kind, params: params(kind, rect), outline: InkGeometry.flatten(points))
    }

    // MARK: Point by point and handles (PEN-33): the core's rules, kept small.

    /// The 44 pt touch target's half width, as the core's `POINT_HIT_PT`.
    static let pointHit: CGFloat = 22

    static func pointTap(_ points: [CGPoint], at tap: CGPoint, doubleTap: Bool) -> InkPointTap {
        func near(_ p: CGPoint) -> Bool { hypot(p.x - tap.x, p.y - tap.y) <= pointHit }
        if doubleTap { return .finish }
        if points.count >= 3, let first = points.first, near(first) { return .close }
        if points.count >= 2, let last = points.last, near(last) { return .finish }
        return .add
    }

    /// The core keeps at most 500 points of a shape made point by point.
    static let maxPoints = 500

    static func pointShape(kind: InkShapeKind, points: [CGPoint], closed: Bool) -> InkPointShape? {
        var pts: [CGPoint] = []
        for p in points where p.x.isFinite && p.y.isFinite {
            if let last = pts.last, hypot(p.x - last.x, p.y - last.y) < 0.01 { continue }
            pts.append(p)
        }
        guard pts.count >= 2 else { return nil }
        let thinned = pts.count > maxPoints
        if thinned {
            let step = Double(pts.count - 1) / Double(maxPoints - 1)
            pts = (0..<maxPoints).map { pts[Int((Double($0) * step).rounded())] }
        }
        let isClosed = (closed || kind == .polygon) && pts.count >= 3
        let type = kind == .curve ? "curve" : isClosed ? "polygon" : "polyline"
        return InkPointShape(fit: fit(type: type, points: pts, closed: isClosed), thinned: thinned)
    }

    private static func fit(type: String, points: [CGPoint], closed: Bool) -> InkShapeFit {
        let list = points.map { "[\($0.x),\($0.y)]" }.joined(separator: ",")
        let params = "{\"closed\":\(closed),\"points\":[\(list)],\"type\":\"\(type)\"}"
        return InkShapeFit(kind: type, params: params, outline: InkGeometry.flatten(closed ? self.closed(points) : points))
    }

    private static func parse(_ params: String) -> [String: Any]? {
        guard let data = params.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private static func points(of fields: [String: Any]) -> [CGPoint] {
        (fields["points"] as? [[NSNumber]] ?? []).compactMap { pair in
            pair.count == 2 ? CGPoint(x: pair[0].doubleValue, y: pair[1].doubleValue) : nil
        }
    }

    /// One handle per point of a polyline, closed polyline or curve; the stub has no others.
    static func handles(_ params: String) -> [InkShapeHandle] {
        guard let fields = parse(params), let type = fields["type"] as? String,
              ["polyline", "polygon", "curve"].contains(type) else { return [] }
        return points(of: fields).enumerated().map { InkShapeHandle(id: "p\($0.offset)", x: Float($0.element.x), y: Float($0.element.y)) }
    }

    static func drag(_ params: String, id: String, to point: CGPoint) -> InkShapeHandleDrag? {
        guard let fields = parse(params), let type = fields["type"] as? String, id.hasPrefix("p"),
              let index = Int(id.dropFirst()) else { return nil }
        var pts = points(of: fields)
        guard pts.indices.contains(index) else { return nil }
        pts[index] = point
        let closed = (fields["closed"] as? Bool) ?? (type == "polygon")
        return InkShapeHandleDrag(fit: fit(type: type, points: pts, closed: closed), valueKind: "none", value: 0)
    }

    /// Lines and closed loops only, larger than 8 mm (PEN-18).
    static func recognize(_ points: [CGPoint], highlighter: Bool, always: Bool) -> InkShapeFit? {
        guard let first = points.first, let last = points.last, points.count > 2 else { return nil }
        let box = InkGeometry.union(points.map { CGRect(origin: $0, size: .zero) })
        guard always || max(box.width, box.height) >= CGFloat(Units.mm(8)) else { return nil }
        let length = StubCanvasMath.length(points)
        let chord = hypot(last.x - first.x, last.y - first.y)
        if chord > 0.9 * length {
            return panel(kind: "line", rect: CGRect(x: first.x, y: first.y, width: last.x - first.x, height: last.y - first.y))
        }
        guard !highlighter, chord < 0.2 * length else { return nil }
        return panel(kind: "ellipse", rect: box)
    }

    static func adjust(_ fit: InkShapeFit, to point: CGPoint) -> InkShapeFit {
        guard fit.outline.count >= 4 else { return fit }
        let start = CGPoint(x: CGFloat(fit.outline[0]), y: CGFloat(fit.outline[1]))
        if ["line", "arrow", "double-arrow", "curved-arrow"].contains(fit.kind) {
            return panel(kind: fit.kind, rect: CGRect(x: start.x, y: start.y, width: point.x - start.x, height: point.y - start.y))
        }
        let box = InkGeometry.union(InkGeometry.points(fit.outline).map { CGRect(origin: $0, size: .zero) })
        let size = CGSize(width: max(4, point.x - box.minX), height: max(4, point.y - box.minY))
        return panel(kind: fit.kind, rect: CGRect(origin: box.origin, size: size))
    }
}

// MARK: - Stickers

enum StubStickers {
    static var packs: [InkStickerPack] = [
        InkStickerPack(id: "school", name: "School", builtin: true, hidden: false),
        InkStickerPack(id: "planner", name: "Planner", builtin: true, hidden: false),
        InkStickerPack(id: "mine", name: "My stickers", builtin: false, hidden: false),
    ]

    private static var custom: [InkSticker] = []

    private struct Builtin {
        var id: String
        var name: String
        var keywords: [String]
        var body: String
    }

    private static let builtin: [Builtin] = [
        Builtin(id: "school/star", name: "Star", keywords: ["star", "ster", "نجمة"],
                body: "<path d='M50 6 L62 38 L96 38 L68 58 L79 92 L50 71 L21 92 L32 58 L4 38 L38 38 Z' fill='#FFE14D' stroke='#1A1A1A' stroke-width='3'/>"),
        Builtin(id: "school/check", name: "Check", keywords: ["check", "vinkje", "صح"],
                body: "<path d='M14 54 L40 80 L88 22' fill='none' stroke='#2A9D4B' stroke-width='12' stroke-linecap='round' stroke-linejoin='round'/>"),
        Builtin(id: "school/heart", name: "Heart", keywords: ["heart", "hart", "قلب"],
                body: "<path d='M50 88 C10 60 4 34 22 20 C36 10 48 18 50 28 C52 18 64 10 78 20 C96 34 90 60 50 88 Z' fill='#E0559B'/>"),
        Builtin(id: "planner/arrow", name: "Arrow", keywords: ["arrow", "pijl", "سهم"],
                body: "<path d='M10 50 L78 50 M58 28 L82 50 L58 72' fill='none' stroke='#1F5FBF' stroke-width='10' stroke-linecap='round' stroke-linejoin='round'/>"),
        Builtin(id: "planner/flag", name: "Flag", keywords: ["flag", "vlag", "علم"],
                body: "<path d='M20 92 L20 10 M20 12 L80 12 L66 32 L80 52 L20 52' fill='#D62828' stroke='#1A1A1A' stroke-width='5' stroke-linejoin='round'/>"),
    ]

    static var all: [InkSticker] {
        let made = builtin.map { item -> InkSticker in
            let url = StubFiles.url(item.id.replacingOccurrences(of: "/", with: "-") + ".svg")
            if !FileManager.default.fileExists(atPath: url.path) {
                let svg = "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 100 100' width='100' height='100'>\(item.body)</svg>"
                try? Data(svg.utf8).write(to: url)
            }
            return InkSticker(id: item.id, name: item.name, keywords: item.keywords, kind: "svg", path: url.path)
        }
        return made + locked { custom }
    }

    static func add(data: Data, ext: String, name: String, packID: String) -> InkSticker {
        let src = StubFiles.store(data, ext: ext)
        let sticker = InkSticker(id: "\(packID)/\(newID("st"))", name: name, keywords: [], kind: ext, path: StubFiles.path(forAsset: src))
        locked { custom.append(sticker) }
        return sticker
    }
}
