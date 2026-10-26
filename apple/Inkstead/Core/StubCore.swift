// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// An in-memory stand-in for the Rust core, used when the InksteadCore framework
// is not linked and by the unit tests. It follows the same contract as the core
// in a simple way: nothing is written to disk, outlines are plain offset
// polygons and the undo history is a list of (removed, added) steps. It is not
// meant to match the core's geometry, only its behavior.

private let stubLock = NSRecursiveLock()

private func locked<T>(_ body: () throws -> T) rethrows -> T {
    stubLock.lock()
    defer { stubLock.unlock() }
    return try body()
}

enum StubError: LocalizedError {
    case notFound(String)
    case invalid(String)

    var errorDescription: String? {
        switch self {
        case .notFound(let what): "Not found: \(what)"
        case .invalid(let what): "Invalid: \(what)"
        }
    }
}

private func newID(_ prefix: String) -> String {
    prefix + "-" + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(26))
}

private func nowMs() -> Int64 {
    Int64(Date().timeIntervalSince1970 * 1000)
}

// MARK: - Geometry

enum StubGeometry {
    static func opacity(for tool: InkTool) -> Float {
        switch tool {
        case .ballpoint, .fountain: 1
        case .pencil: 0.9
        case .highlighter: 0.35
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
        case .pencil: factor = 0.7 + 0.4 * p
        case .highlighter: factor = 1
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

// MARK: - Library

final class StubLibraryBackend: LibraryBackend {
    private struct Entry {
        var item: NotebookItem
        let notebook: StubNotebookBackend
    }

    private var entries: [Entry] = []
    private var presets: [InkPreset] = StubLibraryBackend.defaultPresets

    /// One library for the whole run of the app, so notebooks survive closing
    /// the editor.
    static let shared = StubLibraryBackend()

    var isStub: Bool { true }

    /// The six default presets of PEN-09.
    static var defaultPresets: [InkPreset] {
        [
            InkPreset(id: "pp-ballpoint-black", name: "Black",
                      style: InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: Float(Units.mm(0.5)))),
            InkPreset(id: "pp-ballpoint-blue", name: "Blue",
                      style: InkStyle(tool: .ballpoint, color: "#1F5FBFFF", width: Float(Units.mm(0.5)))),
            InkPreset(id: "pp-ballpoint-red", name: "Red",
                      style: InkStyle(tool: .ballpoint, color: "#D62828FF", width: Float(Units.mm(0.5)))),
            InkPreset(id: "pp-fountain-black", name: "Fountain",
                      style: InkStyle(tool: .fountain, color: "#1A1A1AFF", width: Float(Units.mm(0.7)))),
            InkPreset(id: "pp-pencil-gray", name: "Pencil",
                      style: InkStyle(tool: .pencil, color: "#6B6B6BFF", width: Float(Units.mm(0.6)))),
            InkPreset(id: "pp-highlighter-yellow", name: "Marker",
                      style: InkStyle(tool: .highlighter, color: "#FFE14DFF", width: Float(Units.mm(5)))),
        ]
    }

    func listNotebooks() throws -> [NotebookItem] {
        locked { entries.map(\.item).sorted { $0.modified > $1.modified } }
    }

    func createNotebook(title: String) throws -> NotebookItem {
        try locked {
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { throw StubError.invalid("empty title") }
            let notebook = StubNotebookBackend(id: newID("b"), title: trimmed)
            let item = NotebookItem(id: notebook.id, title: trimmed, kind: "ink", modified: Date())
            entries.append(Entry(item: item, notebook: notebook))
            return item
        }
    }

    func openNotebook(id: String) throws -> NotebookBackend {
        try locked {
            guard let entry = entries.first(where: { $0.item.id == id }) else { throw StubError.notFound(id) }
            return entry.notebook
        }
    }

    func penPresets() throws -> [InkPreset] {
        locked { presets }
    }

    func setPenPresets(_ presets: [InkPreset]) throws {
        locked { self.presets = presets }
    }

    func strokeOutline(style: InkStyle, points: [InkSample]) -> [Float] {
        StubGeometry.outline(style: style, points: points)
    }

    func builtinTemplates() -> [String] {
        PaperTemplate.fallbackNames
    }
}

// MARK: - Notebook

final class StubNotebookBackend: NotebookBackend {
    let id: String
    let title: String
    private var order: [StubPageStore] = []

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
            order.remove(at: index)
            // A notebook always keeps at least one page (PAG-08).
            if order.isEmpty {
                order.append(StubPageStore(template: template))
            }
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

    func openPage(id: String) throws -> PageBackend {
        try locked { try StubPageBackend(store: store(id), notebook: self) }
    }

    func pageSVG(pageID: String) throws -> String {
        try locked { try store(pageID).svg() }
    }

    fileprivate func index(of store: StubPageStore) -> Int {
        order.firstIndex { $0 === store } ?? 0
    }

    private func store(_ id: String) throws -> StubPageStore {
        guard let store = order.first(where: { $0.id == id }) else { throw StubError.notFound(id) }
        return store
    }
}

/// One page's content: strokes with their raw points, and its undo history.
private final class StubPageStore {
    struct Stroke {
        var id: String
        var style: InkStyle
        var points: [InkSample]

        var view: InkStroke {
            let outline = StubGeometry.outline(style: style, points: points)
            return InkStroke(
                id: id, style: style, bbox: StubGeometry.bbox(of: outline),
                outline: outline, opacity: StubGeometry.opacity(for: style.tool)
            )
        }
    }

    struct Step {
        var removed: [Stroke]
        var added: [Stroke]
    }

    let id: String
    var template: String
    var bookmarked = false
    var modifiedMs: Int64
    var strokes: [Stroke] = []
    var undoStack: [Step] = []
    var redoStack: [Step] = []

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
            width: Units.a4.width, height: Units.a4.height,
            bookmarked: bookmarked, modifiedMs: modifiedMs
        )
    }

    func copy() -> StubPageStore {
        let copy = StubPageStore(template: template)
        copy.strokes = strokes.map { stroke in
            var stroke = stroke
            stroke.id = newID("s")
            return stroke
        }
        return copy
    }

    /// Applies a step and records it for undo. Returns what to redraw.
    func apply(_ step: Step, record: Bool = true) -> InkPageChange {
        let removedIDs = Set(step.removed.map(\.id))
        strokes.removeAll { removedIDs.contains($0.id) }
        strokes.append(contentsOf: step.added)
        if record, !(step.removed.isEmpty && step.added.isEmpty) {
            undoStack.append(step)
            redoStack.removeAll()
        }
        touch()
        return InkPageChange(added: step.added.map(\.view), removed: step.removed.map(\.id))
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
    private let store: StubPageStore
    private weak var notebook: StubNotebookBackend?

    fileprivate init(store: StubPageStore, notebook: StubNotebookBackend) {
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
            let stroke = StubPageStore.Stroke(id: newID("s"), style: style, points: points)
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
                            added.append(.init(id: newID("s"), style: stroke.style, points: run))
                        }
                        run = []
                    } else {
                        run.append(sample)
                    }
                }
                if !run.isEmpty {
                    added.append(.init(id: newID("s"), style: stroke.style, points: run))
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
            return store.apply(.init(removed: store.strokes.filter { wanted.contains($0.id) }, added: []))
        }
    }

    func undo() throws -> InkPageChange {
        locked {
            guard let step = store.undoStack.popLast() else { return InkPageChange() }
            store.redoStack.append(step)
            return store.apply(.init(removed: step.added, added: step.removed), record: false)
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

    func save() throws {}

    /// Points along the path no further apart than `step`.
    private static func densify(_ path: [InkSample], step: CGFloat) -> [CGPoint] {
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
