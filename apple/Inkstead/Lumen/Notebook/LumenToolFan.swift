// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The fan is drawn above the scroll view so neither its clip nor the glass
/// crops a tool. All positions are in the same physical space as the grip.
struct LumenFanLayout {
    let area: CGSize
    let dock: LumenTrayDock
    let centre: CGPoint
    let direction: LayoutDirection
    let tools: [ToolbarTool]

    init(area: CGSize, dock: LumenTrayDock, centre: CGPoint, direction: LayoutDirection, canvas: Bool) {
        self.area = area
        self.direction = direction
        self.tools = ["fountain", "ballpoint", "pencil", "brush", "softpaint", "calligraphy", "highlighter", "eraser", "lasso"]
            .map(ToolbarTool.init).filter { canvas || !$0.needsCanvas }
        self.dock = dock.isFloating && centre.y < area.height / 2 ? .top : dock
        func clamp(_ value: CGFloat, _ length: CGFloat) -> CGFloat {
            let inset = min(184, length / 2)
            return min(max(value, inset), length - inset)
        }
        self.centre = dock.isVertical ? CGPoint(x: centre.x, y: clamp(centre.y, area.height))
                                      : CGPoint(x: clamp(centre.x, area.width), y: centre.y)
    }

    func angle(_ index: Int) -> Double {
        let arc = (Double(index) - Double(tools.count - 1) / 2) * 17
        return LumenDockTool.angle(dock) + (direction == .rightToLeft ? -arc : arc)
    }

    func position(_ index: Int) -> CGPoint {
        let radians = angle(index) * .pi / 180
        let radius = min(150, (dock.isVertical ? area.height : area.width) / 2 - 30)
        return CGPoint(x: centre.x + sin(radians) * radius, y: centre.y - cos(radians) * radius)
    }

    func nearest(_ location: CGPoint) -> ToolbarTool? {
        func distance(_ index: Int) -> CGFloat {
            let point = position(index)
            return hypot(point.x - location.x, point.y - location.y)
        }
        guard let best = tools.indices.min(by: { distance($0) < distance($1) }), distance(best) < 40 else { return nil }
        return tools[best]
    }
}

struct LumenToolFan: View {
    let model: NotebookEditorModel
    let layout: LumenFanLayout
    let hover: ToolbarTool?
    @Environment(\.inkColors) private var colors

    var body: some View {
        ForEach(layout.tools.indices, id: \.self) { index in
            let tool = layout.tools[index]
            let active = tool == hover
            let ink = tool.editorTool?.pen.flatMap { model.styles[$0]?.color } ?? "#1B2547"
            LumenToolArt(glyph: TrayGlyph(tool.icon) ?? .ballpoint, ink: InkColor(hex: InkColor.opaque(ink))?.color ?? colors.accent)
                .frame(width: 26, height: 58)
                .frame(width: 34, height: 66)
                .background(active ? colors.accentContainer : colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
                .scaleEffect(active && InkMotion.lumenMode == .full ? 1.16 : 1)
                .rotationEffect(.degrees(layout.angle(index)))
                .position(layout.position(index))
                .zIndex(active ? 1 : 0)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
