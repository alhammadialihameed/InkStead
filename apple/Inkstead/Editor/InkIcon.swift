// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Inkstead's line icons. The path data is copied from design/icons/*.svg
/// (24 by 24, 1.75 stroke); tool icons are always these, on every platform.
enum InkIcon: String {
    case pen, fountainPen, pencil, highlighter, eraser, lasso, undo, redo, sidebar, plus, more
    // M4: from design/icons where it has them (ruler, shapes, text, image,
    // lock), the others drawn on the same 24 grid with the same stroke.
    case calligraphy, brush, softpaint, tape, ruler, shapes, text, image, lock, watercolor
    case laser, layers, outline, sticker, table, checkbox, link, zoom, space, connector, mirror, tools
    // Media and devices, from design/icons (#637): the player, Send, and the devices of sync and sharing.
    case play, pause, stop, send, skipBack, skipForward, tablet, phone, laptop

    /// Filled as well as stroked, as its design file is.
    var isFilled: Bool { self == .play }

    /// On Apple a generic action is the SF Symbol Apple's own apps use for it; our line icons stay for Inkstead's
    /// own concepts: the pens, eraser, lasso, ruler, tape, laser, space, connector and mirror
    /// (docs/spec/09-interface.md, icons rule 3; HIG: SF Symbols). Nil keeps the line icon.
    var systemImage: String? {
        switch self {
        case .undo: "arrow.uturn.backward"
        case .redo: "arrow.uturn.forward"
        case .sidebar: "sidebar.leading"
        case .plus: "plus"
        case .more: "ellipsis"
        case .shapes: "square.on.circle"
        case .text: "textformat"
        case .image: "photo"
        case .lock: "lock"
        case .layers: "square.3.layers.3d"
        case .outline: "list.bullet.indent"
        case .sticker: "face.smiling"
        case .table: "tablecells"
        case .checkbox: "checkmark.square"
        case .link: "link"
        case .zoom: "plus.magnifyingglass"
        case .tools: "square.grid.2x2"
        // Filled, as Ali chose for play (#650), and the player's other buttons with it.
        case .play: "play.fill"
        case .pause: "pause.fill"
        case .stop: "stop.fill"
        case .send: "arrow.up"
        case .tablet: "ipad"
        case .phone: "iphone"
        case .laptop: "laptopcomputer"
        default: nil
        }
    }

    var pathData: String {
        switch self {
        case .pen: "M17.5 3.6a2.1 2.1 0 0 1 3 3L9 18.1l-4 1 1-4z M15.4 5.7l3 3"
        case .fountainPen: "M12 3l5 6-2 9H9L7 9z M12 3v7.5 M12 12.2a1.3 1.3 0 1 0 0 .01 M9 18h6v2.5H9z"
        case .pencil:
            "M4.5 19.5l1.1-4.6L15.6 4.9a2 2 0 0 1 2.8 0l.7.7a2 2 0 0 1 0 2.8L9.1 18.4z M14.2 6.3l3.5 3.5 M5.6 14.9l3.5 3.5"
        case .highlighter:
            "M8.5 13.5l7.3-9.2a1.4 1.4 0 0 1 2-.2l2.1 2.1a1.4 1.4 0 0 1-.2 2l-9.2 7.3z M8.5 13.5l-1 3.5 1.5 1.5 3.5-1 M7.5 18.5L5 21h4"
        case .eraser:
            "M8.5 19.5L3.9 14.9a1.5 1.5 0 0 1 0-2.1l8.9-8.9a1.5 1.5 0 0 1 2.1 0l5.2 5.2a1.5 1.5 0 0 1 0 2.1L12 19.5z M8.2 8.6l7.2 7.2 M12 19.5h8"
        case .lasso:
            "M12 4.5c4.4 0 8 2.1 8 4.7s-3.6 4.6-8 4.6-8-2-8-4.6 3.6-4.7 8-4.7z M7.4 13.1c-1 .6-1.5 1.5-1.2 2.4.5 1.6 2.6 1.9 3.2 3.5.3.7.1 1.4-.4 2"
        case .undo: "M9 6.5L4.5 11 9 15.5 M5 11h9.5a5 5 0 0 1 0 10H12"
        case .redo: "M15 6.5l4.5 4.5-4.5 4.5 M19 11H9.5a5 5 0 0 0 0 10H12"
        case .sidebar: "M4 5h16v14H4z M9.5 5v14"
        case .plus: "M12 5v14 M5 12h14"
        case .more: "M6 12h.01 M12 12h.01 M18 12h.01"
        case .calligraphy: "M14.5 3.5l6 6-8.5 8.5-6-6z M6 12l-2.5 8.5L12 18 M3.5 20.5l4-4"
        case .brush: "M19.5 4.5c-3 1.5-7 5.5-8.5 8l2 2c2.5-1.5 6.5-5.5 8-8.5z M11 12.5c-2.5 0-4 1.5-4 4 0 1.5-1 2.5-2.5 3 3 1 7.5.5 8.5-3z"
        case .softpaint: "M12 3.5c3 4 5.5 7 5.5 10a5.5 5.5 0 0 1-11 0c0-3 2.5-6 5.5-10z M9.5 14.5a2.5 2.5 0 0 0 2.5 2.5"
        case .tape: "M3.5 9.5l15-5 2 6-15 5z M7 8.3l2 6 M11 7l2 6 M15 5.6l2 6 M5.5 15.5l-1 4 4-1.5"
        // A brush over a drop of paint (PEN-34), on the same 24 grid.
        case .watercolor: "M20 4c-2.5 1.3-6 4.8-7.3 7l1.8 1.8c2.2-1.3 5.7-4.8 7-7.3z M12.7 11c-2 0-3.2 1.2-3.2 3.2 0 1.2-.8 2-2 2.4 2.4.8 6 .4 6.8-2.4z M6 13.5c-1.2 1.6-2 2.7-2 3.7a2 2 0 0 0 4 0"
        case .ruler: "M3.5 15.5l12-12 5 5-12 12z M7 12l2 2 M9.8 9.2l1.5 1.5 M12.6 6.4l2 2 M6.2 14.8l1.2 1.2"
        case .shapes: "M4 4h7v7H4z M17.5 13.5a3.5 3.5 0 1 1 0 7 3.5 3.5 0 0 1 0-7z M17.5 3.5l4 7h-8z M4 20.5l7-7"
        case .text: "M5 6.5v-2h14v2 M12 4.5v15 M9 19.5h6"
        case .image: "M4 5h16v14H4z M4 16l5-5 4 4 2-2 5 5 M15.5 8.5a1.3 1.3 0 1 0 0 .01"
        case .lock: "M6.5 10.5h11v9h-11z M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5"
        case .laser: "M12 9.5a2.5 2.5 0 1 1 0 5 2.5 2.5 0 0 1 0-5z M12 3.5v2.5 M12 18v2.5 M3.5 12H6 M18 12h2.5 M6 6l1.8 1.8 M16.2 16.2L18 18"
        case .layers: "M12 4l8.5 4.5L12 13 3.5 8.5z M3.5 12.5L12 17l8.5-4.5 M3.5 16.5L12 21l8.5-4.5"
        case .outline: "M4.5 6h.01 M8.5 6h11 M8.5 12h.01 M12.5 12h7 M8.5 18h.01 M12.5 18h7"
        case .sticker: "M4.5 4.5h15v9l-6 6h-9z M13.5 19.5v-6h6 M9 10h.01 M15 10h.01 M9 14c1 1 3 1.3 4.5.5"
        case .table: "M4 5h16v14H4z M4 10h16 M4 14.5h16 M10 5v14"
        case .checkbox: "M4.5 4.5h15v15h-15z M8 12l3 3 5-6"
        case .link: "M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1 M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1"
        case .zoom: "M10.5 4a6.5 6.5 0 1 1 0 13 6.5 6.5 0 0 1 0-13z M15.5 15.5l5 5 M10.5 8v5 M8 10.5h5"
        case .space: "M4 8h16 M4 16h16 M12 3.5v4 M12 16.5v4 M10 5.5l2-2 2 2 M10 18.5l2 2 2-2"
        case .connector: "M4 4h5v5H4z M15 15h5v5h-5z M9 6.5h3.5a2 2 0 0 1 2 2V15 M12.5 13l2 2 2-2"
        case .mirror: "M12 3v18 M9 6.5L4 17.5h5z M15 6.5l5 11h-5z"
        case .tools: "M4 4h6v6H4z M14 4h6v6h-6z M4 14h6v6H4z M17 14v6 M14 17h6"
        case .play: "M7.5 4.8v14.4a.8.8 0 0 0 1.2.7l11.4-7.2a.8.8 0 0 0 0-1.4L8.7 4.1a.8.8 0 0 0-1.2.7z"
        case .pause: "M8.5 5v14 M15.5 5v14"
        case .stop: "M7.5 6h9a1.5 1.5 0 0 1 1.5 1.5v9a1.5 1.5 0 0 1-1.5 1.5h-9A1.5 1.5 0 0 1 6 16.5v-9A1.5 1.5 0 0 1 7.5 6z"
        case .send: "M12 19.5v-15 M5.5 11L12 4.5l6.5 6.5"
        case .skipBack: "M4.5 12a7.5 7.5 0 1 0 2.2-5.3 M4.5 3.5v3.7h3.7 M10 10v5 M13 10h2.5 M13 10v2.2h1.2a1.4 1.4 0 0 1 0 2.8H13"
        case .skipForward: "M19.5 12a7.5 7.5 0 1 1-2.2-5.3 M19.5 3.5v3.7h-3.7 M9.5 10v5 M12.5 10H15 M12.5 10v2.2h1.2a1.4 1.4 0 0 1 0 2.8h-1.2"
        case .tablet: "M6.5 3.5h11a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1h-11a1 1 0 0 1-1-1v-15a1 1 0 0 1 1-1z M11 17.5h2"
        case .phone: "M8.5 3.5h7a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1h-7a1 1 0 0 1-1-1v-15a1 1 0 0 1 1-1z M11 17.5h2"
        case .laptop: "M5.5 6h13a1 1 0 0 1 1 1v9h-15V7a1 1 0 0 1 1-1z M2.5 18.5h19"
        }
    }

    // The design draws More's dots with a 3 px stroke (tool-tray `.btn`).
    var lineWidth: CGFloat { self == .more ? 3 : 1.75 }

    static func forTool(_ tool: InkTool) -> InkIcon {
        switch tool {
        case .ballpoint: .pen
        case .fountain: .fountainPen
        case .pencil: .pencil
        case .highlighter: .highlighter
        case .calligraphy: .calligraphy
        case .softpaint: .softpaint
        case .brush: .brush
        case .tape: .tape
        case .watercolor: .watercolor
        }
    }
}

private struct IconShape: Shape {
    let cgPath: CGPath

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        var t = CGAffineTransform(translationX: rect.midX - 12 * scale, y: rect.midY - 12 * scale)
            .scaledBy(x: scale, y: scale)
        return Path(cgPath.copy(using: &t) ?? cgPath)
    }
}

/// Draws an icon at `size` points in the current foreground style.
struct InkIconView: View {
    let icon: InkIcon
    var size: CGFloat = 22
    /// Draws the design's line icon even where Apple has a symbol (the side rail's More: tool-tray `.tt.rail`).
    var lineOnly = false

    var body: some View {
        if !lineOnly, let symbol = icon.systemImage {
            // One weight and scale in every bar: regular, at the size of the line icon it stands in for.
            Image(systemName: symbol)
                .font(.system(size: size * 0.82, weight: .regular))
                .imageScale(.medium)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            lineIcon
        }
    }

    private var lineIcon: some View {
        let shape = IconShape(cgPath: SVGPath.parse(icon.pathData))
        return shape
            .stroke(style: StrokeStyle(
                lineWidth: icon.lineWidth * size / 24, lineCap: .round, lineJoin: .round
            ))
            // The filled icons of design/icons (play: Ali's choice, #650) fill the same path as well.
            .background { if icon.isFilled { shape.fill() } }
            .frame(width: size, height: size)
            // Inkstead's own icons (the pens, eraser, lasso, ...) never flip in Arabic: they are drawn objects, not
            // directions (tool-tray: "Pens, icons and the wheel don't flip").
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityHidden(true)
    }
}
