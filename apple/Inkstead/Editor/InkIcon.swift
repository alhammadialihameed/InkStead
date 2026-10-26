// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Inkstead's line icons. The path data is copied from design/icons/*.svg
/// (24 by 24, 1.75 stroke); tool icons are always these, on every platform.
enum InkIcon: String {
    case pen, fountainPen, pencil, highlighter, eraser, lasso, undo, redo, sidebar, plus, more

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
        }
    }

    var lineWidth: CGFloat { self == .more ? 2.5 : 1.75 }

    static func forTool(_ tool: InkTool) -> InkIcon {
        switch tool {
        case .ballpoint: .pen
        case .fountain: .fountainPen
        case .pencil: .pencil
        case .highlighter: .highlighter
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

    var body: some View {
        IconShape(cgPath: SVGPath.parse(icon.pathData))
            .stroke(style: StrokeStyle(
                lineWidth: icon.lineWidth * size / 24, lineCap: .round, lineJoin: .round
            ))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
