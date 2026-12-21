// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// An in-memory stand-in for the Rust core, used when the InksteadCore framework
// is not linked and by the unit tests. It follows the same contract as the core
// in a simple way: nothing is written to disk, outlines are plain offset
// polygons and the undo history is a list of (removed, added) steps. It is not
// meant to match the core's geometry, only its behavior.

let stubLock = NSRecursiveLock()

func locked<T>(_ body: () throws -> T) rethrows -> T {
    stubLock.lock()
    defer { stubLock.unlock() }
    return try body()
}

enum StubError: LocalizedError {
    case notFound(String)
    case invalid(String)
    /// As the core's InsecureTransport: plain http:// to a server outside
    /// the person's own network (#877).
    case insecureTransport

    var errorDescription: String? {
        switch self {
        case .notFound(let what): "Not found: \(what)"
        case .invalid(let what): "Invalid: \(what)"
        case .insecureTransport: "Use an https:// address. Plain http:// works only for a server on your own network."
        }
    }
}

func newID(_ prefix: String) -> String {
    prefix + "-" + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(26))
}

func nowMs() -> Int64 {
    Int64(Date().timeIntervalSince1970 * 1000)
}

// MARK: - Geometry

enum StubGeometry {
    static func opacity(for tool: InkTool) -> Float {
        switch tool {
        case .ballpoint, .fountain, .calligraphy, .brush: 1
        case .pencil: 0.9
        case .highlighter: 0.35
        case .softpaint: 0.6
        case .tape: 0.95
        // See-through while the pen is down; the full paint at pen-up (watercolor T6).
        case .watercolor: 0.36
        }
    }

    /// Half width at one sample, from the pen's pressure response (PEN-07).
    static func halfWidth(style: InkStyle, sample: InkSample) -> CGFloat {
        // Negative or NaN means the device could not measure it.
        let p = sample.pressure.isNaN || sample.pressure < 0 ? 0.5 : CGFloat(min(sample.pressure, 1))
        let factor: CGFloat
        switch style.tool {
        case .ballpoint: factor = 0.85 + 0.3 * p
        case .fountain: factor = 0.4 + 1.2 * p
        case .pencil: factor = (0.7 + 0.4 * p) * HoverPreview.pencilTiltFactor(altitude: CGFloat(sample.altitude))
        case .highlighter, .tape: factor = 1
        case .calligraphy: factor = 0.5 + 0.8 * p
        case .softpaint: factor = 0.9 + 0.2 * p
        case .brush: factor = 0.3 + 1.4 * p
        case .watercolor: factor = 0.8 + 0.5 * p
        }
        return max(0.25, CGFloat(style.width) * factor / 2)
    }

    /// A closed polygon around the polyline through `points`: the left side,
    /// a round cap, the right side backwards and a round cap.
    static func outline(style: InkStyle, points: [InkSample]) -> [Float] {
        var samples: [InkSample] = []
        for sample in points {
            if let last = samples.last, hypot(CGFloat(sample.x - last.x), CGFloat(sample.y - last.y)) < 0.05 {
                continue
            }
            samples.append(sample)
        }
        guard let first = samples.first else { return [] }
        if samples.count == 1 {
            return circle(center: first.point, radius: halfWidth(style: style, sample: first), segments: 16)
        }

        var left: [CGPoint] = []
        var right: [CGPoint] = []
        var normals: [CGPoint] = []
        for i in samples.indices {
            let previous = samples[max(0, i - 1)].point
            let next = samples[min(samples.count - 1, i + 1)].point
            var dx = next.x - previous.x
            var dy = next.y - previous.y
            let length = max(hypot(dx, dy), 0.0001)
            dx /= length
            dy /= length
            let normal = CGPoint(x: -dy, y: dx)
            normals.append(normal)
            let w = halfWidth(style: style, sample: samples[i])
            let p = samples[i].point
            left.append(CGPoint(x: p.x + normal.x * w, y: p.y + normal.y * w))
            right.append(CGPoint(x: p.x - normal.x * w, y: p.y - normal.y * w))
        }

        var polygon = left
        polygon += cap(
            center: samples[samples.count - 1].point,
            normal: normals[normals.count - 1],
            radius: halfWidth(style: style, sample: samples[samples.count - 1])
        )
        polygon += right.reversed()
        polygon += cap(
            center: samples[0].point,
            normal: CGPoint(x: -normals[0].x, y: -normals[0].y),
            radius: halfWidth(style: style, sample: samples[0])
        )
        return polygon.flatMap { [Float($0.x), Float($0.y)] }
    }

    /// Half circle points from +normal around the forward side to -normal.
    private static func cap(center: CGPoint, normal: CGPoint, radius: CGFloat) -> [CGPoint] {
        let start = atan2(normal.y, normal.x)
        let steps = 6
        return (1..<steps).map { i in
            let angle = start - CGFloat.pi * CGFloat(i) / CGFloat(steps)
            return CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
        }
    }

    static func circle(center: CGPoint, radius: CGFloat, segments: Int) -> [Float] {
        (0..<segments).flatMap { i -> [Float] in
            let angle = 2 * CGFloat.pi * CGFloat(i) / CGFloat(segments)
            return [Float(center.x + cos(angle) * radius), Float(center.y + sin(angle) * radius)]
        }
    }

    static func bbox(of outline: [Float]) -> CGRect {
        guard outline.count >= 2 else { return .null }
        var minX = CGFloat.infinity, minY = CGFloat.infinity
        var maxX = -CGFloat.infinity, maxY = -CGFloat.infinity
        var i = 0
        while i + 1 < outline.count {
            let x = CGFloat(outline[i]), y = CGFloat(outline[i + 1])
            minX = min(minX, x); maxX = max(maxX, x)
            minY = min(minY, y); maxY = max(maxY, y)
            i += 2
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}

// MARK: - Notebook

final class StubNotebookBackend: NotebookBackend {
    let id: String
    let title: String
    var order: [StubPageStore] = []
    /// Deleted pages, newest first, with their old place (PAG-08).
    var deleted: [StubDeletedPage] = []
    /// The empty page that replaced the deleted last page, as (deleted, empty).
    var replacedLast: (String, String)?
    /// M4: the notebook's layers, outline and settings (StubCanvas.swift).
    var canvas = StubNotebookCanvas()
    /// Paper for new pages, direction and headings (StubPaper.swift).
    let paperState = StubNotebookPaper()

    init(id: String, title: String) {
        self.id = id
        self.title = title
        order = [StubPageStore(template: "lined")]
    }

    func pages() throws -> [InkPageInfo] {
        locked { order.enumerated().map { $0.element.info(index: $0.offset) } }
    }

    func addPage(at index: Int, template: String) throws -> InkPageInfo {
        locked {
            let at = min(max(0, index), order.count)
            let store = StubPageStore(template: template)
            order.insert(store, at: at)
            return store.info(index: at)
        }
    }

    func movePage(from: Int, to: Int) throws {
        try locked {
            guard order.indices.contains(from) else { throw StubError.notFound("page \(from)") }
            let store = order.remove(at: from)
            order.insert(store, at: min(max(0, to), order.count))
        }
    }

    func duplicatePage(id: String) throws -> InkPageInfo {
        try locked {
            guard let index = order.firstIndex(where: { $0.id == id }) else { throw StubError.notFound(id) }
            let copy = order[index].copy()
            order.insert(copy, at: index + 1)
            return copy.info(index: index + 1)
        }
    }

    func deletePage(id: String) throws {
        try locked {
            guard let index = order.firstIndex(where: { $0.id == id }) else { throw StubError.notFound(id) }
            let template = order[index].template
            deleted.insert(StubDeletedPage(store: order.remove(at: index), index: index,
                                           deletedMs: Int64(Date().timeIntervalSince1970 * 1000)), at: 0)
            // A notebook always keeps at least one page (PAG-08).
            if order.isEmpty {
                let empty = StubPageStore(template: template)
                order.append(empty)
                replacedLast = (id, empty.id)
            }
        }
    }

    func deletedPages() -> [InkDeletedPage] {
        locked {
            let now = Int64(Date().timeIntervalSince1970 * 1000)
            return deleted.map {
                let left = max(0, $0.deletedMs + 30 * 86_400_000 - now)
                return InkDeletedPage(page: $0.store.info(index: min($0.index, order.count)), deletedMs: $0.deletedMs,
                                      daysLeft: Int((left + 86_400_000 - 1) / 86_400_000))
            }
        }
    }

    func restorePage(id: String) throws -> InkPageInfo {
        try locked {
            guard let at = deleted.firstIndex(where: { $0.store.id == id }) else { throw StubError.notFound(id) }
            let page = deleted.remove(at: at)
            if let (was, empty) = replacedLast, was == id, order.count == 1, order[0].id == empty,
               order[0].strokes.isEmpty, order[0].objects.isEmpty {
                order.removeAll()
            }
            replacedLast = nil
            let index = min(page.index, order.count)
            order.insert(page.store, at: index)
            return page.store.info(index: index)
        }
    }

    func setTemplate(pageID: String, template: String) throws {
        try locked {
            try store(pageID).template = template
            try store(pageID).touch()
        }
    }

    func setBookmark(pageID: String, bookmarked: Bool) throws {
        try locked {
            try store(pageID).bookmarked = bookmarked
            try store(pageID).touch()
        }
    }

    func rotatePages(ids: [String], quarters: Int) throws -> [InkPageInfo] {
        try locked {
            var turned: [InkPageInfo] = []
            for id in ids {
                let page = try store(id)
                guard page.kind != "whiteboard" else { continue }
                page.rotation = InkPageTurn.turned(page.rotation, by: quarters)
                page.touch()
                turned.append(page.info(index: order.firstIndex { $0 === page } ?? 0))
            }
            return turned
        }
    }

    func openPage(id: String) throws -> PageBackend {
        try locked { try StubPageBackend(store: store(id), notebook: self) }
    }

    func pageSVG(pageID: String) throws -> String {
        // Deleted pages have a thumbnail too (PAG-08).
        try locked { try (deleted.first { $0.store.id == pageID }?.store ?? store(pageID)).svg() }
    }

    func index(of store: StubPageStore) -> Int {
        order.firstIndex { $0 === store } ?? 0
    }

    func store(_ id: String) throws -> StubPageStore {
        guard let store = order.first(where: { $0.id == id }) else { throw StubError.notFound(id) }
        return store
    }
}

/// One page's content: strokes with their raw points, and its undo history.
struct StubDeletedPage {
    let store: StubPageStore
    let index: Int
    let deletedMs: Int64
}

final class StubPageStore {
    /// Tests: how many of the next saves fail, as a full disk would; and how many saves reached the page.
    var failingSaves = 0
    private(set) var saves = 0

    func save() throws {
        if failingSaves > 0 {
            failingSaves -= 1
            throw StubError.invalid("the page could not be written")
        }
        saves += 1
    }
    struct Stroke {
        var id: String
        var style: InkStyle
        var points: [InkSample]
        /// M4 fields: layer, z, shape, fill, pattern, mirror and group.
        var extra = StubStrokeExtra()

        var view: InkStroke {
            let outline = StubGeometry.outline(style: style, points: points)
            var stroke = InkStroke(
                id: id, style: style, bbox: StubGeometry.bbox(of: outline),
                outline: outline, opacity: StubGeometry.opacity(for: style.tool)
            )
            extra.apply(to: &stroke, points: points)
            return stroke
        }
    }

    struct Step {
        var removed: [Stroke]
        var added: [Stroke]
        var removedObjects: [InkObject] = []
        var addedObjects: [InkObject] = []

        /// The step backwards.
        var inverse: Step {
            Step(removed: added, added: removed, removedObjects: addedObjects, addedObjects: removedObjects)
        }
    }

    let id: String
    var template: String
    var bookmarked = false
    var modifiedMs: Int64
    var strokes: [Stroke] = []
    var undoStack: [Step] = []
    var redoStack: [Step] = []
    /// M4: objects, page kind and lock (StubCanvas.swift).
    var objects: [InkObject] = []
    var kind = "paper"
    var locked = false
    var plannerDate: String?
    var activeLayer = StubNotebookCanvas.firstLayerID
    /// Whether the demo text box and shape were added (StubCanvas.swift).
    var seeded = false
    /// Paper options (StubPaper.swift).
    var size = Units.a4
    var sizeName = "A4"
    var orientation = "portrait"
    var paperColor = ""
    /// PAG-28: 0, 90, 180 or 270.
    var rotation = 0
    /// PAG-27: the video playing on the page and where it is, and the ink tied to a video time.
    var videoClock: (media: String, atMs: UInt64)?
    var videoTimes: [String: InkVideoTime] = [:]

    init(template: String) {
        id = newID("p")
        self.template = template
        modifiedMs = nowMs()
    }

    func touch() {
        modifiedMs = max(nowMs(), modifiedMs + 1)
    }

    func info(index: Int) -> InkPageInfo {
        InkPageInfo(
            id: id, index: index, template: template,
            width: size.width, height: size.height,
            bookmarked: bookmarked, modifiedMs: modifiedMs,
            kind: kind, locked: locked, plannerDate: plannerDate, rotation: rotation
        )
    }

    func copy() -> StubPageStore {
        let copy = StubPageStore(template: template)
        copy.size = size
        copy.sizeName = sizeName
        copy.orientation = orientation
        copy.paperColor = paperColor
        copy.rotation = rotation
        copy.strokes = strokes.map { stroke in
            var stroke = stroke
            stroke.id = newID("s")
            return stroke
        }
        copy.objects = objects.map { $0.copy(id: newID("o")) }
        copy.kind = kind
        return copy
    }

    /// Applies a step and records it for undo. Returns what to redraw.
    func apply(_ step: Step, record: Bool = true) -> InkPageChange {
        let removedIDs = Set(step.removed.map(\.id))
        strokes.removeAll { removedIDs.contains($0.id) }
        strokes.append(contentsOf: step.added)
        let removedObjectIDs = Set(step.removedObjects.map(\.id))
        objects.removeAll { removedObjectIDs.contains($0.id) }
        objects.append(contentsOf: step.addedObjects)
        let isEmpty = step.removed.isEmpty && step.added.isEmpty && step.removedObjects.isEmpty && step.addedObjects.isEmpty
        if record, !isEmpty {
            undoStack.append(step)
            redoStack.removeAll()
        }
        touch()
        // An object that is replaced (removed and added with the same id) is
        // only reported as added.
        let addedObjectIDs = Set(step.addedObjects.map(\.id))
        return InkPageChange(
            added: step.added.map(\.view), removed: step.removed.map(\.id),
            addedObjects: step.addedObjects,
            removedObjects: step.removedObjects.map(\.id).filter { !addedObjectIDs.contains($0) }
        )
    }

    func svg() -> String {
        let size = Units.a4
        var body = ""
        let ordered = strokes.filter { $0.style.tool == .highlighter } + strokes.filter { $0.style.tool != .highlighter }
        for stroke in ordered {
            let outline = StubGeometry.outline(style: stroke.style, points: stroke.points)
            guard outline.count >= 6 else { continue }
            var d = String(format: "M%.2f %.2f", outline[0], outline[1])
            var i = 2
            while i + 1 < outline.count {
                d += String(format: "L%.2f %.2f", outline[i], outline[i + 1])
                i += 2
            }
            d += "Z"
            let color = String(stroke.style.color.prefix(7))
            let opacity = StubGeometry.opacity(for: stroke.style.tool)
            body += "<path d=\"\(d)\" fill=\"\(color)\" fill-opacity=\"\(opacity)\"/>"
        }
        return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 \(size.width) \(size.height)\" "
            + "width=\"\(size.width)pt\" height=\"\(size.height)pt\">\(body)</svg>"
    }
}

// MARK: - Page

final class StubPageBackend: PageBackend {
    let store: StubPageStore
    weak var notebook: StubNotebookBackend?

    init(store: StubPageStore, notebook: StubNotebookBackend?) {
        self.store = store
        self.notebook = notebook
    }

    func summary() throws -> InkPageInfo {
        locked { store.info(index: notebook?.index(of: store) ?? 0) }
    }

    func strokes() throws -> [InkStroke] {
        locked { store.strokes.map(\.view) }
    }

    func addStroke(style: InkStyle, points: [InkSample]) throws -> InkStroke {
        try locked {
            guard !points.isEmpty else { throw StubError.invalid("stroke without points") }
            var stroke = StubPageStore.Stroke(id: newID("s"), style: style, points: points)
            stroke.extra.layer = store.activeLayer
            stroke.extra.z = StubZ.next()
            _ = store.apply(.init(removed: [], added: [stroke]))
            return stroke.view
        }
    }

    func eraseStrokes(along path: [InkSample], radius: Float) throws -> InkPageChange {
        locked {
            let probes = Self.densify(path, step: max(CGFloat(radius) / 2, 0.5))
            let hit = store.strokes.filter { stroke in
                let view = stroke.view
                return probes.contains { InkGeometry.outline(view.outline, isWithin: CGFloat(radius), of: $0) }
            }
            return store.apply(.init(removed: hit, added: []))
        }
    }

    func erasePartial(along path: [InkSample], radius: Float) throws -> InkPageChange {
        locked {
            let probes = Self.densify(path, step: max(CGFloat(radius) / 2, 0.5))
            var removed: [StubPageStore.Stroke] = []
            var added: [StubPageStore.Stroke] = []
            for stroke in store.strokes {
                let reach = CGFloat(radius) + CGFloat(stroke.style.width) / 2
                let erased = stroke.points.map { sample in
                    probes.contains { hypot($0.x - sample.point.x, $0.y - sample.point.y) <= reach }
                }
                guard erased.contains(true) else { continue }
                removed.append(stroke)
                var run: [InkSample] = []
                for (sample, gone) in zip(stroke.points, erased) {
                    if gone {
                        if !run.isEmpty {
                            added.append(.init(id: newID("s"), style: stroke.style, points: run, extra: stroke.extra))
                        }
                        run = []
                    } else {
                        run.append(sample)
                    }
                }
                if !run.isEmpty {
                    added.append(.init(id: newID("s"), style: stroke.style, points: run, extra: stroke.extra))
                }
            }
            return store.apply(.init(removed: removed, added: added))
        }
    }

    func selectLasso(polygon: [Float]) throws -> [String] {
        locked {
            let loop = InkGeometry.points(polygon)
            guard loop.count >= 3 else { return [] }
            return store.strokes.compactMap { stroke in
                let inside = stroke.points.filter { InkGeometry.polygon(loop, contains: $0.point) }.count
                // "Mostly inside": at least 60 % of the points (PEN-13).
                return Double(inside) >= 0.6 * Double(stroke.points.count) ? stroke.id : nil
            }
        }
    }

    func transform(ids: [String], by t: CGAffineTransform) throws -> InkPageChange {
        locked {
            let wanted = Set(ids)
            let scale = sqrt(abs(t.a * t.d - t.b * t.c))
            let before = store.strokes.filter { wanted.contains($0.id) }
            let after = before.map { stroke -> StubPageStore.Stroke in
                var moved = stroke
                moved.points = stroke.points.map { sample in
                    let p = sample.point.applying(t)
                    var s = sample
                    s.x = Float(p.x)
                    s.y = Float(p.y)
                    return s
                }
                moved.style.width = Float(CGFloat(stroke.style.width) * scale)
                return moved
            }
            return store.apply(.init(removed: before, added: after))
        }
    }

    func delete(ids: [String]) throws -> InkPageChange {
        locked {
            let wanted = Set(ids)
            // Object ids delete objects too (M4).
            return store.apply(.init(
                removed: store.strokes.filter { wanted.contains($0.id) }, added: [],
                removedObjects: store.objects.filter { wanted.contains($0.id) }, addedObjects: []
            ))
        }
    }

    func undo() throws -> InkPageChange {
        locked {
            guard let step = store.undoStack.popLast() else { return InkPageChange() }
            store.redoStack.append(step)
            return store.apply(step.inverse, record: false)
        }
    }

    func redo() throws -> InkPageChange {
        locked {
            guard let step = store.redoStack.popLast() else { return InkPageChange() }
            store.undoStack.append(step)
            return store.apply(step, record: false)
        }
    }

    func canUndo() -> Bool {
        locked { !store.undoStack.isEmpty }
    }

    func canRedo() -> Bool {
        locked { !store.redoStack.isEmpty }
    }

    /// The stub has no other devices.
    func takeRemoteChange() -> InkPageChange {
        InkPageChange()
    }

    func save() throws {
        try locked { try store.save() }
    }

    /// Points along the path no further apart than `step`.
    static func densify(_ path: [InkSample], step: CGFloat) -> [CGPoint] {
        guard var previous = path.first?.point else { return [] }
        var result = [previous]
        for sample in path.dropFirst() {
            let p = sample.point
            let distance = hypot(p.x - previous.x, p.y - previous.y)
            let count = Int(distance / step)
            if count > 0 {
                for i in 1...count {
                    let f = CGFloat(i) / CGFloat(count + 1)
                    result.append(CGPoint(x: previous.x + (p.x - previous.x) * f, y: previous.y + (p.y - previous.y) * f))
                }
            }
            result.append(p)
            previous = p
        }
        return result
    }
}
