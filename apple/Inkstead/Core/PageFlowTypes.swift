// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// Page flow (PAG-09, #179): a notebook's pages below each other, scrolling
// continuously. The layout is the core's; without a linked core the stub
// below follows the same rules.

/// Where the pages of a notebook sit, in pt from the first page's top left.
protocol NotebookPageFlow {
    var slots: [CGRect] { get }
    var size: CGSize { get }
    /// The page the view (from `top`, `height` tall) is on.
    func page(atTop top: CGFloat, height: CGFloat) -> Int
    /// The pages to draw: within `margin` of the view.
    func near(top: CGFloat, height: CGFloat, margin: CGFloat) -> Range<Int>
}

enum PageFlow {
    static func layout(_ sizes: [CGSize]) -> NotebookPageFlow {
        #if canImport(InksteadCore)
        return CorePageFlowLayout(sizes)
        #else
        return StubPageFlowLayout(sizes, gap: 8)
        #endif
    }
}

// MARK: - Stub (no core linked)

struct StubPageFlowLayout: NotebookPageFlow {
    let slots: [CGRect]
    let size: CGSize

    init(_ sizes: [CGSize], gap: CGFloat) {
        let width = sizes.map(\.width).max() ?? 0
        var y: CGFloat = 0
        var slots: [CGRect] = []
        for (k, page) in sizes.enumerated() {
            if k > 0 { y += gap }
            slots.append(CGRect(x: (width - page.width) / 2, y: y, width: page.width, height: page.height))
            y += page.height
        }
        self.slots = slots
        size = CGSize(width: width, height: y)
    }

    func page(atTop top: CGFloat, height: CGFloat) -> Int {
        let middle = top + height / 2
        return slots.firstIndex { middle < $0.maxY } ?? max(0, slots.count - 1)
    }

    func near(top: CGFloat, height: CGFloat, margin: CGFloat) -> Range<Int> {
        let from = top - margin, to = top + height + margin
        if let first = slots.firstIndex(where: { $0.maxY > from }),
           let last = slots.lastIndex(where: { $0.minY < to }), first <= last {
            return first..<(last + 1)
        }
        guard !slots.isEmpty else { return 0..<0 }
        let k = page(atTop: top, height: height)
        return k..<(k + 1)
    }
}
