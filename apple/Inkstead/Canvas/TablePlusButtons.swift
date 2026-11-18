// SPDX-License-Identifier: GPL-3.0-or-later

import InkDesign
import SwiftUI
import UIKit

/// The plus buttons at a table's edges while one of its cells is open (PAG-16, Table T5): one
/// after the last column (on the left of a right-to-left table) adds a column, one under the last
/// row adds a row; typing goes on in the new cell. They keep their size at every zoom.
/// Provisional InkDesign buttons, pending #308.
@MainActor
final class TablePlusButtons {
    private var hosts: [UIHostingController<AnyView>] = []

    /// The size of a button on screen, in points (HIG: 44 at least).
    nonisolated static let side: CGFloat = 44

    /// The centres of the column and row buttons in page points, 4 pt (on screen) off the edges.
    nonisolated static func centres(of layout: TableLayout, zoom: CGFloat) -> (column: CGPoint, row: CGPoint) {
        let frame = layout.frame
        let out = (4 + side / 2) / max(zoom, 0.1)
        let x = layout.rightToLeft ? frame.minX - out : frame.maxX + out
        return (CGPoint(x: x, y: frame.midY), CGPoint(x: frame.midX, y: frame.maxY + out))
    }

    var views: [UIView] { hosts.map(\.view) }

    func show(in view: UIView, onColumn: @escaping () -> Void, onRow: @escaping () -> Void) {
        hide()
        func make(_ title: String, _ id: String, _ action: @escaping () -> Void) -> UIHostingController<AnyView> {
            let host = UIHostingController(rootView: AnyView(
                InkButton(title, systemImage: "plus", iconOnly: true, variant: .quiet, action: action)
                    .accessibilityIdentifier(id)
                    .inkThemed()
            ))
            host.view.backgroundColor = .clear
            host.view.bounds = CGRect(x: 0, y: 0, width: Self.side, height: Self.side)
            return host
        }
        hosts = [make(CanvasL10n.tr("Add column"), "table.plusColumn", onColumn), make(CanvasL10n.tr("Add row"), "table.plusRow", onRow)]
        hosts.forEach { view.addSubview($0.view) }
    }

    /// Puts the buttons at the table's edges; `origin` is the page point of the view's top left.
    func place(_ layout: TableLayout, origin: CGPoint, zoom: CGFloat) {
        guard hosts.count == 2 else { return }
        let (column, row) = Self.centres(of: layout, zoom: zoom)
        let scale = 1 / max(zoom, 0.1)
        for (host, centre) in zip(hosts, [column, row]) {
            host.view.transform = CGAffineTransform(scaleX: scale, y: scale)
            host.view.center = CGPoint(x: centre.x - origin.x, y: centre.y - origin.y)
        }
    }

    func hide() {
        hosts.forEach { $0.view.removeFromSuperview() }
        hosts = []
    }
}
