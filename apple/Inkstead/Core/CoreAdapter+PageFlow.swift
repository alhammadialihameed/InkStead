// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(InksteadCore)
import CoreGraphics
import Foundation
import InksteadCore

/// The page flow through the core (PAG-09).
struct CorePageFlowLayout: NotebookPageFlow {
    private let layout: PageFlowLayout
    let slots: [CGRect]
    let size: CGSize
    let isRow: Bool

    init(_ sizes: [CGSize], direction: FlowDirection, rightToLeft: Bool) {
        let sizes = sizes.map { PageFlowSize(width: Double($0.width), height: Double($0.height)) }
        isRow = direction == .horizontal
        layout = isRow
            ? PageFlowLayout.row(sizes: sizes, gap: pageFlowGap(), rtl: rightToLeft)
            : PageFlowLayout(sizes: sizes, gap: pageFlowGap())
        slots = layout.slots().map { CGRect(x: $0.x, y: $0.y, width: $0.width, height: $0.height) }
        size = CGSize(width: layout.width(), height: layout.height())
    }

    func page(atStart start: CGFloat, length: CGFloat) -> Int {
        Int(layout.pageAt(start: Double(start), length: Double(length)))
    }

    func near(start: CGFloat, length: CGFloat, margin: CGFloat) -> Range<Int> {
        let r = layout.near(start: Double(start), length: Double(length), margin: Double(margin))
        return Int(r.start)..<Int(max(r.start, r.end))
    }

    func rest(page: Int, start: CGFloat, length: CGFloat) -> CGFloat {
        CGFloat(layout.rest(page: UInt32(max(0, page)), start: Double(start), length: Double(length)))
    }

    func settle(from: Int, start: CGFloat, projected: CGFloat, length: CGFloat, speed: CGFloat) -> (page: Int, start: CGFloat) {
        let r = layout.settle(
            from: UInt32(max(0, from)), start: Double(start), projected: Double(projected),
            length: Double(length), speed: Double(speed)
        )
        return (Int(r.page), CGFloat(r.start))
    }
}

extension FlowDirection {
    init(_ core: PageFlowDirection) {
        self = core == .horizontal ? .horizontal : .vertical
    }

    var core: PageFlowDirection { self == .horizontal ? .horizontal : .vertical }
}
#endif
