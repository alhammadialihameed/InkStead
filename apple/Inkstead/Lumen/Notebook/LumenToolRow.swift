// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct LumenDockTool: View {
    let glyph: TrayGlyph
    let ink: Color
    let dock: LumenTrayDock
    let compact: Bool
    let selected: Bool

    static func angle(_ dock: LumenTrayDock) -> Double {
        switch dock {
        case .left: 90
        case .right: -90
        case .top: 180
        default: 0
        }
    }

    var body: some View {
        let thickness: CGFloat = compact ? 62 : 68
        let travel: CGFloat = selected ? 1 : (compact ? 10 : 11)
        LumenToolArt(glyph: glyph, ink: ink)
            .frame(width: compact ? 26 : 28, height: compact ? 58 : 64)
            .offset(y: travel)
            .rotationEffect(.degrees(Self.angle(dock)))
            .frame(width: dock.isVertical ? thickness : 44, height: dock.isVertical ? 44 : thickness)
            .clipped()
            .contentShape(Rectangle())
            .inkAnimation(LumenTrayLayer.card, value: selected)
    }
}

struct LumenToolRow: View {
    @Bindable var model: NotebookEditorModel
    let tray: LumenTrayState
    let compact: Bool
    let dock: LumenTrayDock
    let area: CGSize
    @Environment(\.layoutDirection) private var direction
    @Environment(\.lumenTrayAreaOrigin) private var origin
    @Environment(\.inkColors) private var colors
    @Environment(\.colorScheme) private var scheme
    @State private var customize = false

    private var board: Bool { model.currentPageIsWhiteboard && LumenFlags.shared.whiteboard }
    private var vertical: Bool { dock.isVertical }
    private var pen: InkTool { model.tool.pen ?? model.lastPen }
    private var current: String { InkColor.opaque(model.styles[pen]?.color ?? "#1B2547") }
    private var highlighter: Bool { pen == .highlighter }

    // The tablet row has 17 targets, including the grip and fold button.
    // 17 × 44 plus two 7 pt separators fills the 762 pt board exactly.
    static func endPadding(compact: Bool, vertical: Bool) -> CGFloat {
        vertical ? (compact ? 10 : 12) : (compact ? 3 : 0)
    }

    static func defaults(compact: Bool) -> [String] {
        compact ? ["fountain", "ballpoint", "highlighter", "eraser", "lasso"]
                : ["fountain", "ballpoint", "pencil", "highlighter", "eraser", "lasso", "ruler"]
    }

    static func favorites(compact: Bool, setup: [String]) -> [String] {
        let ids = setup == DisplaySettings.toolbarChoices.defaults ? defaults(compact: compact) : setup
        return ids.filter { $0 != "more" }
    }

    private var tools: [String] {
        let setup = DisplaySettings.shared.toolbar.tools
        if board {
            // Selection is the canvas lasso. Do not offer a second button for the same tool.
            if setup == DisplaySettings.toolbarChoices.defaults { return LumenBoardTools.pens(compact: compact) }
            return setup.filter { !["more", "lasso", "shapes", "connector"].contains($0) }
        }
        return Self.favorites(compact: compact, setup: setup).filter { id in
            (compact || id != "shapes") && (model.hasCanvas || (id != "ruler" && !ToolbarTool(id: id).needsCanvas))
        }
    }

    /// How many whole 44 pt tools fit on the phone tray beside its grip, separator, More, the pen box and two quick
    /// colors (the PDF tray's rule). The rest go behind More: a scroll view here lost every swipe to the tools'
    /// hold-for-fan gesture, so tools past the edge could not be reached.
    static func phoneToolCount(vertical: Bool) -> Int {
        let length: CGFloat = vertical ? 388 : 376
        let room = length - endPadding(compact: true, vertical: vertical) * 2 - Tokens.Size.hitTarget - 9
        return max(0, Int(room / Tokens.Size.hitTarget) - 4)
    }

    /// The tools on the tray itself; on a phone the favorites that fit, in order.
    private var shownTools: [String] {
        compact ? Array(tools.prefix(phoneCount)) : tools
    }

    /// On a board's phone tray the lasso and Draw with finger take two of the places.
    private var phoneCount: Int {
        max(0, Self.phoneToolCount(vertical: vertical) - (board ? 2 : 0))
    }

    /// Favorites that did not fit on the phone tray, offered first in More tools.
    private var overflowTools: [ToolbarTool] {
        compact ? tools.dropFirst(phoneCount).map(ToolbarTool.init(id:)) : []
    }

    static func swatches(current: String, recent: [String], highlighter: Bool) -> [String] {
        let base = highlighter ? ["#FFE24D", "#68D391", "#FF9CCB", "#8CCBFF"]
                               : ["#C8372D", "#2457C5", "#0E7C74", "#111114", "#2F7A3B"]
        var seen = Set([InkColor.opaque(current)])
        return (recent + base).map(InkColor.opaque).filter { seen.insert($0).inserted }
    }

    private func ink(_ hex: String) -> Color {
        // The swatch of the ink as written; notebook pages stay white (NotebookPageLook), so no lifted table here.
        let opaque = InkColor.opaque(hex)
        return InkColor(hex: opaque)?.uiColor(scheme: scheme, colors: colors) ?? colors.onSurface
    }

    var body: some View {
        let _ = EditorBodies.ran(.toolRow)
        let thickness: CGFloat = compact ? 62 : 68
        let length: CGFloat = compact ? (vertical ? 388 : (board ? 391 : 376))
            : (vertical ? 668 : (board ? 718 : 762))
        let inset = Self.endPadding(compact: compact, vertical: vertical) * 2
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            if compact {
                // Whole tools only, no scrolling: what does not fit is behind More (board: five tools, More and the
                // colors in one row).
                layout { toolButtons }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("phoneTray")
                separator
                more
                if board { finger }
                palette
            } else {
                ScrollView(vertical ? .vertical : .horizontal, showsIndicators: false) {
                    layout {
                        toolButtons
                        separator
                        if board { boardActions } else if model.hasCanvas { shapes }
                        more
                        if board { finger }
                        separator
                        palette
                        fold
                    }
                }
                .scrollBounceBehavior(.basedOnSize, axes: vertical ? .vertical : .horizontal)
                .accessibilityIdentifier("lumen.tools")
            }
        }
        .frame(width: vertical ? thickness : nil, height: vertical ? nil : thickness)
        .frame(maxWidth: vertical ? nil : length - inset - 44, maxHeight: vertical ? length - inset - 44 : nil)
        .sheet(isPresented: $customize) {
            NavigationStack { ToolbarCustomizeView() }.inkThemed()
        }
        .onDisappear { tray.fan = nil; tray.hover = nil }
    }

    @ViewBuilder private var boardActions: some View {
        LumenBoardButton(symbol: "note.text", title: CanvasL10n.tr("Sticky note"), id: "board.sticky") {
            model.insertStickyNote()
        }
        LumenBoardButton(symbol: "square.on.circle", title: CanvasL10n.tr("Shapes"), id: "tool.shape",
                         selected: model.tool == .shape) { model.pickToolbarTool(ToolbarTool(id: "shapes")) }
        LumenBoardButton(symbol: "point.topleft.down.to.point.bottomright.curvepath",
                         title: CanvasL10n.tr("Connector"), id: "board.connector",
                         selected: model.tool == .connector) { model.selectTool(.connector) }
    }

    private var finger: some View {
        LumenBoardButton(symbol: "hand.draw", title: CanvasL10n.tr("Draw with finger"),
                         id: "board.finger", selected: model.fingerDraws, action: model.toggleFingerDrawing)
    }

    @ViewBuilder private var toolButtons: some View {
        if board {
            LumenBoardButton(symbol: "hand.raised", title: ToolbarTool(id: "lasso").title,
                             id: "tool.lasso", selected: model.tool == .lasso) { model.selectTool(.lasso) }
        }
        ForEach(shownTools, id: \.self) { id in
            if id == "ruler" {
                tool(.measure, color: colors.accent, selected: model.ruler?.kind == "ruler",
                     title: CanvasL10n.tr("Ruler"), id: "aid.ruler") { model.toggleRuler() }
            } else {
                toolButton(ToolbarTool(id: id))
            }
        }
    }

    private func toolButton(_ item: ToolbarTool) -> some View {
        let color = item.editorTool?.pen.flatMap { model.styles[$0]?.color }.map(ink) ?? colors.accent
        return Group {
            if let glyph = TrayGlyph(item.icon) {
                tool(glyph, color: color, selected: model.tool == item.editorTool, title: item.title, id: item.accessibilityID) {
                    model.pickToolbarTool(item)
                }
            } else {
                InkTapArea { model.pickToolbarTool(item) } label: {
                    InkIconView(icon: item.icon, size: 22).frame(width: 44, height: 44)
                }
                .accessibilityLabel(item.title)
                .accessibilityIdentifier(item.accessibilityID)
            }
        }
        .accessibilityValue(Text(verbatim: model.toolValue(item) ?? ""))
        .simultaneousGesture(holdForFan, isEnabled: compact)
    }

    private var holdForFan: some Gesture {
        LongPressGesture(minimumDuration: 0.38, maximumDistance: 8)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .onChanged { phase in
                guard case .second(true, let drag) = phase else { return }
                if tray.fan == nil {
                    let centre = tray.centre(area: area, margin: LumenTrayLayout.margin(compact: compact))
                    tray.fan = LumenFanLayout(area: area, dock: dock, centre: centre, direction: direction, canvas: model.hasCanvas)
                    model.showsPenBox = false
                    Tips.shared.dismiss(.penSettings)
                }
                if let drag {
                    tray.hover = tray.fan?.nearest(CGPoint(x: drag.location.x - origin.x, y: drag.location.y - origin.y))
                }
            }
            .onEnded { _ in
                if let tool = tray.hover { model.pickToolbarTool(tool) }
                tray.hover = nil
                tray.fan = nil
            }
    }

    private func tool(_ glyph: TrayGlyph, color: Color, selected: Bool, title: String, id: String,
                      action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            LumenDockTool(glyph: glyph, ink: color, dock: dock, compact: compact, selected: selected)
        }
        .accessibilityLabel(title)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var separator: some View {
        Rectangle().fill(colors.outlineStrong)
            .frame(width: vertical ? 26 : 1, height: vertical ? 1 : 26)
            .padding(vertical ? .vertical : .horizontal, compact ? 4 : (vertical ? 6 : 3))
            .accessibilityHidden(true)
    }

    private var shapes: some View {
        InkTapArea { model.pickToolbarTool(ToolbarTool(id: "shapes")) } label: {
            Image(systemName: "square.on.circle").font(.system(size: 20))
                .foregroundStyle(model.tool == .shape ? colors.accent : colors.onSurface)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(Text(canvas: "Shapes"))
        .accessibilityIdentifier("tool.shape")
        .accessibilityAddTraits(model.tool == .shape ? .isSelected : [])
    }

    private var more: some View {
        InkTapArea { model.showsMoreTools.toggle() } label: {
            Image(systemName: board ? "plus" : "ellipsis").font(.body.bold()).foregroundStyle(colors.onSurface)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(Text(canvas: "More tools"))
        .accessibilityIdentifier("tool.more")
        .contextMenu {
            InkMenuItemButton { customize = true } label: {
                Label(DL.tr("Customize toolbar…"), systemImage: "slider.horizontal.3")
            }
        }
        .popover(isPresented: $model.showsMoreTools) {
            MoreToolsView(model: model, lumen: true, trayOverflow: overflowTools, onCustomize: {
                model.showsMoreTools = false
                customize = true
            }) { model.showsMoreTools = false }
                .inkThemed()
                .presentationDetents([.medium, .large])
        }
    }

    @ViewBuilder private var palette: some View {
        InkTapArea { tray.fullPenBox = !model.showsPenBox; model.showsPenBox.toggle() } label: {
            LumenInkDot(ink: ink(current), current: true)
        }
        .accessibilityLabel(Text("Pen box"))
        .accessibilityValue(L10n.color(InkPalette.name(for: current)))
        .accessibilityIdentifier("tool.penBox")
        let recent = highlighter ? tray.highlights : tray.recent
        let entries = board ? LumenBoardTools.swatches(current: current, pen: pen, presets: model.presets, recent: recent)
                            : Self.swatches(current: current, recent: recent, highlighter: highlighter)
        let count = board ? (compact ? 1 : 3) : (compact || vertical ? 2 : 4)
        ForEach(entries.prefix(count), id: \.self) { hex in
            InkTapArea {
                if highlighter { tray.highlights = [current] + tray.highlights.filter { $0 != current }.prefix(7) }
                else { tray.recent = [current] + tray.recent.filter { $0 != current }.prefix(7) }
                if model.tool == .shape { model.setShapeColor(hex) } else { model.setColor(hex) }
            } label: {
                LumenInkDot(ink: ink(hex))
            }
            .accessibilityLabel(L10n.color(InkPalette.name(for: hex)))
            .accessibilityIdentifier("tool.quickColor")
        }
        if !board && !vertical && !compact {
            InkTapArea { tray.fullPenBox = !model.showsPenBox; model.showsPenBox.toggle() } label: {
                Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                    .frame(width: 21, height: 21).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(Text("More colors"))
        }
    }

    private var fold: some View {
        InkTapArea {
            withAnimation(InkMotion.lumen(Tokens.Motion.quick)) { tray.folded = true }
        } label: {
            Image(systemName: "chevron.down").font(.footnote.bold()).foregroundStyle(colors.onSurface)
                .rotationEffect(.degrees(LumenDockTool.angle(dock)))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(LumenNotebookStrings.tr("Pen tray handle"))
        .accessibilityIdentifier("lumen.tray.fold")
    }
}
