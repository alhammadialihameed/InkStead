// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// Page flow (PAG-09, #179): how a notebook's pages follow each other.
// Vertical: below each other, scrolling continuously (#198). Horizontal: side
// by side, one page at a time like a book (#199). The layout and where a
// swipe comes to rest are the core's; without a linked core the stub below
// follows the same rules.

/// How a notebook's pages follow each other; a notebook setting that syncs.
enum FlowDirection: String, CaseIterable {
    case vertical
    case horizontal
}

/// Where the pages of a notebook sit, in pt from the flow's top left.
/// "Along the flow" is down in a vertical flow and across in a horizontal one.
protocol NotebookPageFlow {
    var slots: [CGRect] { get }
    var size: CGSize { get }
    /// Side by side (the horizontal page flow).
    var isRow: Bool { get }
    /// The page a view from `start`, `length` long along the flow, is on.
    func page(atStart start: CGFloat, length: CGFloat) -> Int
    /// The pages to draw: within `margin` of the view.
    func near(start: CGFloat, length: CGFloat, margin: CGFloat) -> Range<Int>
    /// Where a view `length` long rests on page `page`: centred when it
    /// fits, else as close to `start` as the page allows.
    func rest(page: Int, start: CGFloat, length: CGFloat) -> CGFloat
    /// Where a swipe that lifts at `start`, would glide on to `projected` and
    /// moves at `speed` views per second comes to rest. One page at a time.
    func settle(from: Int, start: CGFloat, projected: CGFloat, length: CGFloat, speed: CGFloat) -> (page: Int, start: CGFloat)
}

enum PageFlow {
    static func layout(_ sizes: [CGSize], direction: FlowDirection = .vertical, rightToLeft: Bool = false) -> NotebookPageFlow {
        #if canImport(InksteadCore)
        return CorePageFlowLayout(sizes, direction: direction, rightToLeft: rightToLeft)
        #else
        return StubPageFlowLayout(sizes, gap: 8, direction: direction, rightToLeft: rightToLeft)
        #endif
    }
}

// MARK: - Stub (no core linked)

struct StubPageFlowLayout: NotebookPageFlow {
    let slots: [CGRect]
    let size: CGSize
    let isRow: Bool
    private let backwards: Bool

    init(_ sizes: [CGSize], gap: CGFloat, direction: FlowDirection = .vertical, rightToLeft: Bool = false) {
        isRow = direction == .horizontal
        backwards = isRow && rightToLeft
        let across = isRow ? sizes.map(\.height).max() ?? 0 : sizes.map(\.width).max() ?? 0
        var along: CGFloat = 0
        var slots: [CGRect] = []
        for (k, page) in sizes.enumerated() {
            if k > 0 { along += gap }
            slots.append(isRow
                ? CGRect(x: along, y: (across - page.height) / 2, width: page.width, height: page.height)
                : CGRect(x: (across - page.width) / 2, y: along, width: page.width, height: page.height))
            along += isRow ? page.width : page.height
        }
        if backwards {
            slots = slots.map { CGRect(x: along - $0.maxX, y: $0.minY, width: $0.width, height: $0.height) }
        }
        self.slots = slots
        size = isRow ? CGSize(width: along, height: across) : CGSize(width: across, height: along)
    }

    private func span(_ k: Int) -> (CGFloat, CGFloat) {
        isRow ? (slots[k].minX, slots[k].maxX) : (slots[k].minY, slots[k].maxY)
    }

    func page(atStart start: CGFloat, length: CGFloat) -> Int {
        let middle = start + length / 2
        let found = backwards
            ? slots.indices.first { middle > span($0).0 }
            : slots.indices.first { middle < span($0).1 }
        return found ?? max(0, slots.count - 1)
    }

    func near(start: CGFloat, length: CGFloat, margin: CGFloat) -> Range<Int> {
        let close = slots.indices.filter { span($0).1 > start - margin && span($0).0 < start + length + margin }
        if let first = close.first, let last = close.last { return first..<(last + 1) }
        guard !slots.isEmpty else { return 0..<0 }
        let k = page(atStart: start, length: length)
        return k..<(k + 1)
    }

    func rest(page k: Int, start: CGFloat, length: CGFloat) -> CGFloat {
        guard !slots.isEmpty else { return start }
        let (lo, hi) = span(min(max(0, k), slots.count - 1))
        return hi - lo <= length ? (lo + hi - length) / 2 : min(max(start, lo), hi - length)
    }

    func settle(from: Int, start: CGFloat, projected: CGFloat, length: CGFloat, speed: CGFloat) -> (page: Int, start: CGFloat) {
        guard !slots.isEmpty else { return (0, start) }
        let from = min(max(0, from), slots.count - 1)
        let (lo, hi) = span(from)
        let flick: CGFloat = 0.3
        let middle = start + length / 2
        let pulled = length * 0.01
        let forward = speed > -flick && (middle > hi || (speed >= flick && start > rest(page: from, start: .infinity, length: length) + pulled))
        let back = speed < flick && (middle < lo || (speed <= -flick && start < rest(page: from, start: -.infinity, length: length) - pulled))
        var step = forward == back ? 0 : (forward ? 1 : -1)
        if backwards { step = -step }
        let page = min(max(0, from + step), slots.count - 1)
        return (page, rest(page: page, start: page == from ? projected : start, length: length))
    }
}
