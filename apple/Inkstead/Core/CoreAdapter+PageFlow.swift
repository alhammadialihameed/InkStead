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

    init(_ sizes: [CGSize]) {
        layout = PageFlowLayout(sizes: sizes.map { PageFlowSize(width: Double($0.width), height: Double($0.height)) }, gap: pageFlowGap())
        slots = layout.slots().map { CGRect(x: $0.x, y: $0.y, width: $0.width, height: $0.height) }
        size = CGSize(width: layout.width(), height: layout.height())
    }

    func page(atTop top: CGFloat, height: CGFloat) -> Int {
        Int(layout.pageAt(top: Double(top), height: Double(height)))
    }

    func near(top: CGFloat, height: CGFloat, margin: CGFloat) -> Range<Int> {
        let r = layout.near(top: Double(top), height: Double(height), margin: Double(margin))
        return Int(r.start)..<Int(max(r.start, r.end))
    }
}
#endif
