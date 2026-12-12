// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The PDF reader's pen tray in Lumen (board read/pdf.js: "one pen tray, the same one the notebook uses"), behind
// `LumenFlags.pdf`. The same tray state, grip, layout and core position as the notebook's (LumenTray.swift,
// LumenPenTray.swift), with the PDF's own tools inside. The PDF's touch handling is not touched: this layer only
// hit-tests on the tray, and a drag starts only on its grip.

/// The layer over the PDF that holds the annotation tray in its dock (the screen's left and right), the drop zones
/// while it is dragged, and the folded tray.
struct LumenPDFTrayLayer: View {
    @Bindable var model: PDFReaderModel
    let tray: LumenTrayState
    let isCompact: Bool
    /// The open inspector panel on the screen (iPad), which the tray is drawn clear of; nil when it is closed.
    var inspector: CGRect?
    var floatingInspector = false

    private var visibleDock: LumenTrayDock {
        LumenTrayLayout.visibleDock(tray.dock, floatingInspector: floatingInspector, direction: appDirection)
    }

    @Environment(\.layoutDirection) private var appDirection
    @Environment(\.inkColors) private var colors

    private var margin: CGFloat { LumenTrayLayout.margin(compact: isCompact) }

    var body: some View {
        GeometryReader { geo in
            let area = geo.size
            let desk = geo.frame(in: .global)
            let shift = clearing(desk, area: area)
            let limit = LumenTrayLayout.rowLimit(desk: desk, inspector: inspector, margin: margin)
            ZStack(alignment: .topLeading) {
                if tray.isDragging { dropZones(area) }
                Group {
                    if tray.folded {
                        LumenPDFTrayMini(model: model, dock: visibleDock, compact: isCompact) {
                            withAnimation(InkMotion.lumen(Tokens.Motion.quick)) { tray.folded = false }
                        }
                    } else {
                        LumenPDFTray(model: model, tray: tray, dock: visibleDock, isCompact: isCompact, area: area, margin: margin)
                            .frame(maxWidth: tray.dock.isVertical ? nil : limit)
                    }
                }
                .environment(\.layoutDirection, appDirection)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { tray.measured($0) }
                .position(tray.centre(area: area, margin: margin))
                // Clear of the inspector, as in the notebook: a layout offset only, the kept position stays. A jump
                // with Reduce Motion.
                .offset(x: shift)
                .transaction(value: shift) { if InkMotion.isReduced { $0.animation = nil } }
            }
            .frame(width: area.width, height: area.height, alignment: .topLeading)
            .environment(\.lumenTrayAreaOrigin, geo.frame(in: .global).origin)
        }
        // The screen's left and right (UI-06): the positions don't mirror; the tray's own contents do.
        .environment(\.layoutDirection, .leftToRight)
    }

    /// How far the tray is drawn sideways to stay clear of the open inspector: from its dock's place, so a drag
    /// doesn't change it.
    private func clearing(_ frame: CGRect, area: CGSize) -> CGFloat {
        if visibleDock != tray.dock {
            let from = LumenTrayLayout.centre(of: tray.dock, area: area, tray: tray.traySize, margin: margin)
            let to = LumenTrayLayout.centre(of: visibleDock, area: area, tray: tray.traySize, margin: margin)
            return to.x - from.x
        }
        guard let inspector, !isCompact else { return 0 }
        let covered = inspector.offsetBy(dx: -frame.minX, dy: -frame.minY)
        let docked = LumenTrayLayout.centre(of: tray.dock, area: area, tray: tray.traySize, margin: margin)
        return LumenTrayLayout.clearing(covered, centre: docked, tray: tray.traySize, area: area, margin: margin)
    }

    /// The four edges a dragged tray can dock to; the one it would land in now in the tint.
    private func dropZones(_ area: CGSize) -> some View {
        let thick: CGFloat = 6
        let along = 0.4
        return ZStack(alignment: .topLeading) {
            zone(.top, CGRect(x: area.width * (1 - along) / 2, y: margin / 2, width: area.width * along, height: thick))
            zone(.bottom, CGRect(x: area.width * (1 - along) / 2, y: area.height - margin / 2 - thick, width: area.width * along, height: thick))
            zone(.left, CGRect(x: margin / 2, y: area.height * (1 - along) / 2, width: thick, height: area.height * along))
            zone(.right, CGRect(x: area.width - margin / 2 - thick, y: area.height * (1 - along) / 2, width: thick, height: area.height * along))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .inkAnimation(Tokens.Motion.quick.named, value: tray.hotDock)
        .transition(.inkFade)
    }

    private func zone(_ dock: LumenTrayDock, _ rect: CGRect) -> some View {
        let hot = tray.hotDock == dock
        return Capsule()
            .fill(hot ? TrayDockTokens.target(colors) : colors.tintSoft)
            .frame(width: rect.width, height: rect.height)
            .scaleEffect(hot ? 1.0 : 0.9)
            .position(x: rect.midX, y: rect.midY)
    }
}

/// The PDF's tray on glass with the grip, as the notebook's (LumenPenTray): a row at the top, the bottom or
/// floating, a rail on a side.
struct LumenPDFTray: View {
    @Bindable var model: PDFReaderModel
    let tray: LumenTrayState
    let dock: LumenTrayDock
    let isCompact: Bool
    let area: CGSize
    let margin: CGFloat

    @Environment(\.inkEInk) private var eink

    private var vertical: Bool { tray.dock.isVertical }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: isCompact ? 28 : 30, style: .continuous)
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            LumenTrayGrip(tray: tray, vertical: vertical, isCompact: isCompact, area: area, margin: margin)
            PDFPenTray(model: model, lumen: true, vertical: vertical, dock: dock, compact: isCompact)
        }
        .padding(vertical ? .vertical : .horizontal, isCompact ? 4 : 8)
        .clipShape(shape)
        .lumenGlass(in: shape, interactive: false)
        .shadow(color: .black.opacity(eink ? 0 : (tray.isDragging ? 0.28 : 0.12)), radius: tray.isDragging ? 30 : 18,
                y: tray.isDragging ? 16 : 10)
        .scaleEffect(tray.isDragging ? 1.03 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: LumenNotebookStrings.tr("Pen tray")))
        .accessibilityValue(Text(verbatim: tray.dock.landedText))
        .accessibilityIdentifier("lumen.tray")
    }
}

/// The folded PDF tray: the pen on glass at the same dock; a tap brings the tray back.
struct LumenPDFTrayMini: View {
    let model: PDFReaderModel
    let dock: LumenTrayDock
    let compact: Bool

    private var glyph: TrayGlyph {
        switch model.tool {
        case .lasso: .lasso
        case .eraser: .eraser
        case .excerpt: .excerpt
        default: TrayGlyph(InkIcon.forTool(model.tool.penTool ?? model.lastPen)) ?? .ballpoint
        }
    }

    let action: () -> Void

    @Environment(\.inkEInk) private var eink
    var body: some View {
        let length: CGFloat = compact ? 58 : 64
        let shape = RoundedRectangle(cornerRadius: compact ? 28 : 30)
        let style = model.style(for: model.tool.penTool ?? model.lastPen)
        InkTapArea(action: action) {
            LumenDockTool(glyph: glyph, ink: InkColor(hex: InkColor.opaque(style.color))?.color ?? .black,
                          dock: dock, compact: compact, selected: true)
                .frame(width: dock.isVertical ? nil : length, height: dock.isVertical ? length : nil)
                .contentShape(shape)
        }
        .clipShape(shape)
        .lumenGlass(in: shape)
        .shadow(color: .black.opacity(eink ? 0 : 0.12), radius: 14, y: 8)
        .accessibilityLabel(Text(verbatim: LumenNotebookStrings.tr("Show the pen tray")))
        .accessibilityIdentifier("lumen.tray.mini")
    }
}

/// Lumen: the page pill ("12 / 48") over the PDF, its number rolling with the paging; a tap opens the contents and
/// pages. Its own view, so a page change draws only the pill again.
struct LumenPDFPagePill: View {
    let model: PDFReaderModel
    let onTap: () -> Void
    @State private var forward = true

    var body: some View {
        let page = model.currentPage
        let count = max(model.pageCount, 1)
        InkPagePill(page: page + 1, of: count, label: Text("Page \(page + 1) of \(count)"), rollsForward: forward, action: onTap)
            .onChange(of: page) { old, new in forward = new >= old }
            .accessibilityIdentifier("pdf.pagePill")
    }
}

/// Lumen: room under the bars at the bottom of the PDF (hints, toasts) for a tray docked there.
struct LumenPDFTrayRoom: ViewModifier {
    let tray: LumenTrayState?
    let isCompact: Bool

    func body(content: Content) -> some View {
        let room: CGFloat = if let tray, tray.dock == .bottom, !tray.folded {
            tray.traySize.height + LumenTrayLayout.margin(compact: isCompact)
        } else {
            0
        }
        content.padding(.bottom, room)
    }
}
