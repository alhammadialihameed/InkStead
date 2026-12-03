// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The pen tray (design/app-frame.md): floating at the bottom centre with the
/// four pens, eraser and lasso, then the quick colors and the color wheel that
/// opens the pen box. Since M9 the tools, their order and the place are this
/// device's choice: a row along the top, a rail on either side, or floating.
struct ToolTray: View {
    @Bindable var model: NotebookEditorModel
    var placement: ToolbarPlacement = .floating

    @Environment(\.inkColors) private var colors
    @Environment(\.colorScheme) private var scheme
    @Environment(\.layoutDirection) private var layoutDirection
    /// The row's own width, so the scroll view hugs it.
    @State private var rowWidth: CGFloat = 0
    @State private var showsCustomize = false

    private var display: DisplaySettings { DisplaySettings.shared }

    var body: some View {
        Group {
            if placement.isVertical {
                // The rail runs the canvas's height, its tools from the top, and scrolls when the window is short.
                ScrollView(.vertical, showsIndicators: false) {
                    rail
                }
                .scrollBounceBehavior(.basedOnSize, axes: .vertical)
                .fixedSize(horizontal: true, vertical: false)
                .frame(maxHeight: .infinity, alignment: .top)
            } else {
                // The row scrolls sideways when it doesn't fit (the page panel open, a
                // narrow window, the eraser or tape options). With a fixed width it
                // pushed the whole editor wider than the screen.
                ScrollView(.horizontal, showsIndicators: false) {
                    row
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
                }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: rowWidth > 0 ? rowWidth : nil)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(ToolTrayTokens.fill(colors))
                // No shadow on e-ink: gray gradients are what the panel shows worst.
                .shadow(color: .black.opacity(display.eink ? 0 : placement.isVertical ? 0.16 : 0.10),
                        radius: placement.isVertical ? 12 : 18, y: placement.isVertical ? 8 : 10)
        )
        .overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                // The rail's edge is the tray's token (tool-tray-edge); the floating row keeps its lighter one.
                .strokeBorder(placement.isVertical ? ToolTrayTokens.edge(colors) : colors.outline, // outline-ok: the tray's container; its tools have their own
                              lineWidth: display.eink ? 2 : 1)
        )
        // The rail's 12 pt from the canvas edges is the editor's padding (tool-tray, Side rail); the row keeps its own.
        .padding(.horizontal, placement.isVertical ? 0 : Tokens.Spacing.s2)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tools")
        .accessibilityIdentifier("toolTray")
        .contextMenu {
            InkMenuItemButton {
                showsCustomize = true
            } label: {
                Label(DL.tr("Customize toolbar…"), systemImage: "slider.horizontal.3")
            }
            // Inline, not a submenu: the menu's preview is the whole tray, and on iOS 18.2 the submenu opened
            // under it, where its rows took no taps (E4 hand check, iPad Air 11).
            InkPicker(DL.tr("Toolbar position"), selection: Binding(
                get: { display.toolbar.placement }, set: { display.setToolbarPlacement($0) }
            ), kind: .inline) {
                ForEach(ToolbarPlacement.allCases) { place in
                    Text(verbatim: place.title).tag(place)
                }
            }
        }
        .sheet(isPresented: $showsCustomize) {
            NavigationStack {
                ToolbarCustomizeView()
            }
            .inkThemed()
        }
        // On the tray, not the color button, so the pencil can open it with
        // any tool active. The floating tray shows it as a panel above it
        // instead (flow 2, Pen settings A2), from the editor.
        .popover(isPresented: placement == .floating ? .constant(false) : $model.showsPenBox, arrowEdge: arrowEdge) {
            PenBoxView(model: model)
                .inkThemed()
        }
    }

    /// The side rail's corners (tool-tray `.tt.rail`: 16).
    private static let railCorner: CGFloat = 16
    /// The rail's width: a tool button (44 pt, larger on e-ink) with 6 pt on each side.
    static var railWidth: CGFloat { ToolButton.side + 12 }

    private var corner: CGFloat { placement.isVertical ? Self.railCorner : 30 }

    /// A rail swatch's tap slot: its 30 pt and the 6 pt gap shared with its neighbours.
    private static let swatchSlot: CGFloat = 36

    private var arrowEdge: Edge {
        switch placement {
        case .top: .top
        // Left and right are the screen's, in Arabic too (UI-06).
        case .left, .right: placement.edge(in: layoutDirection)
        case .floating: .bottom
        }
    }

    /// The tools of the tray; More tools comes last, after the colors (e2-write), so `more` picks
    /// either the tools or that one slot.
    @ViewBuilder
    private func toolButtons(vertical: Bool, more: Bool = false) -> some View {
        ForEach(model.toolbarTools.filter { ($0.editorTool == nil) == more }) { item in
            if item.editorTool == nil {
                // The editor-specific slot: the M4 pens and tools, and any tool
                // left off the toolbar (design/app-frame.md).
                let active = model.toolIsOffBar
                // The side rail's More is the design's three dots (tool-tray `.tt.rail`); the tray keeps its grid.
                ToolButton(
                    icon: active ? model.offBarIcon : vertical ? .more : .tools, label: item.title, id: item.accessibilityID,
                    isSelected: active, vertical: vertical,
                    dot: active ? model.tool.pen.flatMap { InkColor(hex: model.styles[$0]?.color ?? "")?.uiColor(scheme: scheme, colors: colors) } : nil
                ) {
                    model.pickToolbarTool(item)
                }
                .popover(isPresented: $model.showsMoreTools, arrowEdge: arrowEdge) {
                    MoreToolsView(model: model) { model.showsMoreTools = false }
                        .inkThemed()
                }
            } else {
                ToolButton(
                    icon: item.icon, label: item.title, id: item.accessibilityID, value: model.toolValue(item),
                    isSelected: model.tool == item.editorTool, vertical: vertical,
                    dot: item.editorTool?.pen.flatMap { InkColor(hex: model.styles[$0]?.color ?? "")?.uiColor(scheme: scheme, colors: colors) },
                    opensPenBox: item.editorTool?.pen != nil
                ) {
                    model.pickToolbarTool(item)
                }
            }
        }
    }

    private var row: some View {
        HStack(alignment: .bottom, spacing: Tokens.Spacing.s3) {
            toolButtons(vertical: false)

            Rectangle()
                .fill(colors.outline)
                .frame(width: 1, height: 44)
                .padding(.bottom, Tokens.Spacing.s2)

            trailing
                .frame(height: 60)

            toolButtons(vertical: false, more: true)
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.bottom, Tokens.Spacing.s2)
        .frame(height: 86, alignment: .bottom)
    }

    /// The side rail (tool-tray `.tt.rail`): the tools as 44 pt tool buttons, then the three quick colors of the
    /// current pen (22 pt, 4 pt above and below) and More tools, 6 pt apart in a 56 pt column with no divider and no
    /// wheel: tapping the chosen pen opens its pen box. The other tools' options show in a bar at the top of the
    /// canvas.
    private var rail: some View {
        VStack(spacing: 6) {
            toolButtons(vertical: true)
            ForEach(Array(InkPalette.quickColors(for: model.lastPen).prefix(3))) { entry in
                ColorSwatch(entry: entry, isSelected: model.tool.pen != nil && InkColor.opaque(model.styles[model.lastPen]?.color ?? "") == entry.hex,
                            size: 22, ringGap: 2, hitHeight: Self.swatchSlot) {
                    if model.tool == .shape { model.setShapeColor(entry.hex) } else { model.setColor(entry.hex) }
                }
                // Drawn 22 pt with 4 pt above and below as the design spaces them; each is tapped in its own 36 pt
                // slot (the 30 pt it takes and half the 6 pt gap on each side), so neighbours never share a tap.
                .padding(.vertical, (22 + 8 - Self.swatchSlot) / 2)
            }
            toolButtons(vertical: true, more: true)
        }
        .padding(.vertical, 6)
        .frame(width: Self.railWidth)
    }

    private var trailing: some View { ToolOptionsContent(model: model) }
}

/// The active tool's options: colors, the eraser's mode and sizes, hints.
private struct ToolOptionsContent: View {
    @Bindable var model: NotebookEditorModel

    @Environment(\.inkColors) private var colors

    var body: some View {
        // Its slot in the tray is 60 pt and clipped: the options stop growing at the largest standard size, as the
        // selection bar does (Phase 5 AX5 audit: eraser segments and hints truncated).
        content
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    @ViewBuilder
    private var content: some View {
        switch model.tool {
        case .eraser:
            EraserOptions(model: model)
        case .lasso:
            HStack(spacing: Tokens.Spacing.s2) {
                Text(model.hasCanvas ? CanvasL10n.tr("Draw a loop, or tap something") : L10n.tr("Draw a loop around ink"))
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                if model.hasCanvas { LassoOptions(model: model) }
            }
            .frame(maxHeight: .infinity)
        case .shape:
            HStack(spacing: Tokens.Spacing.s3) {
                InkTapArea {
                    model.canvasSheet = .shapes
                } label: {
                    ShapePreview(fit: model.libraryCanvas?.panelShape(kind: model.shapeKind.coreName, rect: CGRect(x: 0, y: 0, width: 24, height: 24)))
                        .stroke(colors.onSurface, lineWidth: 1.6)
                        .frame(width: 26, height: 26)
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.accentContainer))
                }
                .accessibilityLabel(CanvasL10n.tr("Shapes"))
                .accessibilityIdentifier("tool.shapePanel")
                ForEach(InkPalette.quickColors(for: model.lastPen)) { entry in
                    ColorSwatch(entry: entry, isSelected: InkColor.opaque(model.styles[model.lastPen]?.color ?? "") == entry.hex) {
                        model.setShapeColor(entry.hex)
                    }
                }
                if model.shapeKind.isPointKind {
                    // Point by point (PEN-33, shapes T10): the hint, and Done as a real button once there is a line.
                    Text(canvas: "Tap the first point to close")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(2)
                        .frame(maxWidth: 220)
                    if model.pointShapePoints.count > 1 {
                        InkButton(CanvasL10n.tr("Done"), variant: .secondary) { model.finishPointShape() }
                            .accessibilityIdentifier("shape.pointsDone")
                    }
                }
            }
            .frame(maxHeight: .infinity)
        case .text, .laser, .space, .connector:
            Text(verbatim: model.toolHint)
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .frame(maxWidth: 260)
                .frame(maxHeight: .infinity)
        case .pen(let pen) where pen == .tape:
            TapeOptions(model: model)
                .frame(maxHeight: .infinity)
        case .pen(let pen):
            HStack(spacing: Tokens.Spacing.s3) {
                ForEach(InkPalette.quickColors(for: pen)) { entry in
                    ColorSwatch(entry: entry, isSelected: InkColor.opaque(model.styles[pen]?.color ?? "") == entry.hex) {
                        model.setColor(entry.hex)
                    }
                }
                if pen == .calligraphy || pen == .brush {
                    NibOptions(model: model)
                }
                PenBoxButton(model: model)
            }
            .frame(maxHeight: .infinity)
        }
    }
}

/// The options of the active tool while the toolbar is a side rail, in a bar at the top of the canvas: the
/// eraser's mode and sizes, the lasso's hint, tape, nibs. Pens' colors are on the rail itself.
struct ToolOptionsBar: View {
    @Bindable var model: NotebookEditorModel

    @Environment(\.inkColors) private var colors

    /// The bar's least height: its 8 pt padding around a row of 44 pt controls; it grows with large text.
    static let height: CGFloat = 60

    /// The chosen tool's name, first in the bar.
    private var title: String {
        model.tool.pen?.name ?? model.toolbarTools.first { $0.editorTool == model.tool }?.title ?? CanvasL10n.tr("More tools")
    }

    // tool-options-panel, "Options bar with the side rail": one bar across the top of the canvas, the tool's name and
    // then its options, 8 pt by 12 pt padding, square corners, the panel's fill with its edge along the bottom and a
    // soft shadow.
    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            // The name grows with the text size and wraps (tool-options-panel: labels grow, rows get taller).
            Text(verbatim: title)
                .font(.body.weight(.semibold))
                .foregroundStyle(ToolOptionsPanelTokens.title(colors))
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
                .accessibilityAddTraits(.isHeader)
            ToolOptionsContent(model: model)
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .padding(.vertical, Tokens.Spacing.s2)
        .frame(maxWidth: .infinity, minHeight: Self.height, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(
            Rectangle()
                .fill(ToolOptionsPanelTokens.fill(colors))
                // No shadow on e-ink: gray gradients are what the panel shows worst.
                .shadow(color: .black.opacity(DisplaySettings.shared.eink ? 0 : 0.10), radius: 6, y: 4)
        )
        // The tool options panel's own edge (tool-options-panel: outline-strong), along the bottom.
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(ToolOptionsPanelTokens.edge(colors))
                .frame(height: DisplaySettings.shared.eink ? 2 : 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("toolOptions")
    }
}

/// The phone's floating tray (flow 2 `e2-phone-write`, #175): the pen in hand, three colors, the
/// color wheel, the width, More tools and Draw with finger. Tap the pen to open the tool fan, or
/// hold it and slide to a tool (`e2-phone-fan`): six tools and More on an arc above the tray.
struct PhoneToolBar: View {
    @Bindable var model: NotebookEditorModel
    @State private var fanOpen = false
    /// While the pen is held: the fan item under the finger.
    @State private var hovered: String?
    @State private var penCentre: CGPoint = .zero
    @State private var barWidth: CGFloat = 0
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.dynamicTypeSize) private var typeSize
    /// A press on the pen: still a tap, or (after 0.3 s) a hold that opened the fan.
    @State private var pressing = false
    @State private var openedByHold = false
    @State private var holdTask: Task<Void, Never>?

    @Environment(\.inkColors) private var colors

    private static let space = "phoneTray"
    private static let radius: CGFloat = 132
    private static let item: CGFloat = 48

    private var currentIcon: InkIcon {
        switch model.tool {
        case .pen(let pen): InkIcon.forTool(pen)
        case .eraser: .eraser
        case .lasso: .lasso
        case .shape: .shapes
        case .text: .text
        case .laser: .laser
        case .space: .space
        case .connector: .connector
        }
    }

    private var fan: [ToolbarTool] { PhoneLayout.fanTools(model.toolbarTools) }

    /// The name of the tool in hand.
    private var currentTitle: String {
        model.tool.pen?.name ?? model.toolbarTools.first { $0.editorTool == model.tool }?.title ?? CanvasL10n.tr("More tools")
    }

    var body: some View {
        // Narrow phones (the iPhone SE, the folded Duo): the width goes first, then the two colors
        // not in use, so the bar never runs off the screen (flow2.js, e2-phone-write at 400 and 380 pt).
        ViewThatFits(in: .horizontal) {
            bar(width: true, allColors: true)
            bar(width: false, allColors: true)
            bar(width: false, allColors: false)
        }
        // A bar: its glyphs stop growing at the largest standard size, and the Large Content Viewer names them
        // (HIG: Toolbars; Phase 5 AX5 audit: Draw with finger grew past its circle).
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { barWidth = $0 }
        .overlay(alignment: .topLeading) {
            if fanOpen { fanArc }
        }
        .coordinateSpace(name: Self.space)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("phoneTray")
        .padding(.horizontal, Tokens.Spacing.s2)
        .sheet(isPresented: $model.showsPenBox) {
            PenBoxView(model: model)
                .inkThemed()
                .presentationDetents(sheetDetents)
                // f12_fill_phone: no scrim; the page stays live under the pen box up to its middle height.
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
        .sheet(isPresented: $model.showsMoreTools) {
            MoreToolsView(model: model) { model.showsMoreTools = false }
                .inkThemed()
                .presentationDetents(sheetDetents)
        }
    }

    private func bar(width: Bool, allColors: Bool) -> some View {
        let current = InkColor.opaque(model.styles[model.lastPen]?.color ?? "")
        let quick = Array(InkPalette.quickColors(for: model.lastPen).prefix(3))
        let shown = allColors ? quick : quick.filter { model.tool.pen != nil && $0.hex == current }
        return HStack(spacing: 0) {
            penButton
            separator
            ForEach(shown) { entry in
                ColorSwatch(entry: entry, isSelected: model.tool.pen != nil && current == entry.hex) {
                    if model.tool == .shape { model.setShapeColor(entry.hex) } else { model.setColor(entry.hex) }
                }
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            }
            PenBoxButton(model: model)
            separator
            if width { widthButton }
            // A shape made point by point (shapes T10): Done ends it, on the phone too.
            if model.canvasDrawsPointShape, model.pointShapePoints.count > 1 {
                InkButton(CanvasL10n.tr("Done"), variant: .secondary) { model.finishPointShape() }
                    .fixedSize()
                    .accessibilityIdentifier("shape.pointsDone")
            }
            barIcon(model.toolIsOffBar ? model.offBarIcon : .tools, label: CanvasL10n.tr("More tools"), id: "tool.moreTools",
                    isOn: model.toolIsOffBar) {
                model.showsMoreTools = true
            }
            separator
            barSymbol("hand.draw", label: Text(canvas: "Draw with finger"), id: "editor.fingerDrawing", isOn: model.fingerDraws) {
                model.toggleFingerDrawing()
            }
        }
        .padding(.horizontal, Tokens.Spacing.s1)
        .padding(.vertical, Tokens.Spacing.s1)
        .background(
            Capsule()
                .fill(colors.surfaceRaised)
                .shadow(color: .black.opacity(0.10), radius: 14, y: 8)
        )
        .overlay(Capsule().strokeBorder(colors.outline, lineWidth: DisplaySettings.shared.eink ? 2 : 1)) // outline-ok: the fan's container
    }

    /// At the accessibility sizes the sheets open full height: the large text needs the room, and
    /// iOS 26 draws a sheet at the medium detent at about 96 %, which takes 44 pt targets under
    /// 44 (as #284).
    private var sheetDetents: Set<PresentationDetent> {
        typeSize.isAccessibilitySize ? [.large] : [.medium, .large]
    }

    private var separator: some View {
        Rectangle().fill(colors.outline).frame(width: 1, height: 28).padding(.horizontal, 3)
    }

    // MARK: The pen and its fan

    /// The pen in hand with its ink: tap opens the fan; hold and slide picks a tool.
    private var penButton: some View {
        ZStack(alignment: .bottomTrailing) {
            // The drawn pen, as on the iPad's tray (Ali, 27 Nov: drawn pens on the iPhone too); a tool without a
            // drawing, and e-ink, keep the glyph.
            if !DisplaySettings.shared.eink, let glyph = TrayGlyph(currentIcon) {
                PhoneToolDrawing(glyph: glyph, ink: inkColor(model.tool.pen), selected: true)
            } else {
                InkIconView(icon: currentIcon, size: 24)
                    .foregroundStyle(colors.onAccent)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .background(Circle().fill(colors.accent))
            }
            if model.tool.pen != nil {
                Circle()
                    .fill(InkColor(hex: model.activeStyleValue.color)?.color ?? .black)
                    .frame(width: 12, height: 12)
                    .overlay(Circle().strokeBorder(colors.surfaceRaised, lineWidth: 2))
            }
        }
        .onGeometryChange(for: CGPoint.self) { proxy in
            let f = proxy.frame(in: .named(Self.space))
            return CGPoint(x: f.midX, y: f.midY)
        } action: { penCentre = $0 }
        .contentShape(Circle())
        // One gesture for both: a tap opens or closes the fan; a hold opens it, and lifting over a
        // tool picks it.
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
                .onChanged { drag in
                    if !pressing {
                        pressing = true
                        openedByHold = false
                        holdTask = Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(300))
                            guard !Task.isCancelled, pressing else { return }
                            openedByHold = true
                            setFan(true)
                        }
                    }
                    if openedByHold { hovered = item(at: drag.location)?.accessibilityID }
                }
                .onEnded { drag in
                    holdTask?.cancel()
                    if openedByHold {
                        if let picked = item(at: drag.location) { pick(picked) }
                    } else {
                        setFan(!fanOpen)
                    }
                    pressing = false
                    openedByHold = false
                    hovered = nil
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        // The tool in hand, and how to reach the others: "Ballpoint pen, hold for tools" (e2-phone-write).
        .accessibilityLabel(fanOpen ? Text("Close the tools") : Text(verbatim: currentTitle))
        .accessibilityHint(Text("Hold for tools"))
        .accessibilityAction { setFan(!fanOpen) }
        .accessibilityIdentifier("tool.fan")
    }

    /// Where the fan's items sit, in the tray's space: an arc above the pen, moved in so it stays
    /// on screen, from the leading side to the trailing (in Arabic from the right). The pen's centre
    /// and a drag are in the same space, so a hold and slide picks what it is over.
    private func positions() -> [CGPoint] {
        let count = fan.count
        guard count > 0 else { return [] }
        let r = Self.radius
        // The arc stays inside the bar on both sides: in Arabic the pen is at the right.
        let low = r * 0.94 + Self.item / 2, high = barWidth - low
        let centreX = high >= low ? min(max(penCentre.x, low), high) : barWidth / 2
        return (0..<count).map { i in
            // From 160° on the leading side to 20° on the trailing side.
            let angle = (160.0 - 140.0 * Double(i) / Double(max(count - 1, 1))) * .pi / 180
            let leading: CGFloat = layoutDirection == .rightToLeft ? -1 : 1
            return CGPoint(x: centreX + leading * r * CGFloat(cos(angle)), y: penCentre.y - Self.item / 2 - r * CGFloat(sin(angle)))
        }
    }

    private func item(at point: CGPoint) -> ToolbarTool? {
        let spots = positions()
        guard let best = zip(fan, spots).min(by: { hypot($0.1.x - point.x, $0.1.y - point.y) < hypot($1.1.x - point.x, $1.1.y - point.y) }),
              hypot(best.1.x - point.x, best.1.y - point.y) < Self.item * 0.8 else { return nil }
        return best.0
    }

    private var fanArc: some View {
        let spots = positions()
        return ZStack(alignment: .topLeading) {
            ForEach(Array(zip(fan, spots).enumerated()), id: \.element.0.id) { index, pair in
                fanItem(pair.0)
                    // `position` is mirrored right to left; the point is not, so it is mirrored back.
                    .position(layoutDirection == .rightToLeft ? CGPoint(x: barWidth - pair.1.x, y: pair.1.y) : pair.1)
                    .transition(.scale(scale: 0.4).combined(with: .opacity)
                        .animation(InkMotion.movement(Tokens.Motion.select)?.delay(Double(index) * 0.02)))
            }
            // f12_fan_phone: over the tool in hand, what a second tap does.
            if let active = zip(fan, spots).first(where: { isActive($0.0) }) {
                let spot = CGPoint(x: active.1.x, y: active.1.y - Self.item / 2 - Tokens.Spacing.s3)
                Text("Tap again for its panel")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(colors.onSurface)
                    .padding(.horizontal, Tokens.Spacing.s2)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(colors.surfaceRaised))
                    .fixedSize()
                    .position(layoutDirection == .rightToLeft ? CGPoint(x: barWidth - spot.x, y: spot.y) : spot)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
        }
        .frame(width: barWidth, height: 1, alignment: .topLeading)
    }

    /// Whether `item` is the tool in hand (More tools: a tool from there is).
    private func isActive(_ item: ToolbarTool) -> Bool {
        item.editorTool == nil ? model.toolIsOffBar : model.tool == item.editorTool
    }

    /// A pen's ink for its drawing, the accent for a tool without ink.
    private func inkColor(_ pen: InkTool?) -> Color {
        guard let pen, let hex = model.styles[pen]?.color else { return colors.accent }
        return InkColor(hex: hex)?.color ?? colors.accent
    }

    private func fanItem(_ item: ToolbarTool) -> some View {
        let isMore = item.editorTool == nil
        let isActive = self.isActive(item)
        let isHovered = hovered == item.accessibilityID
        let icon = isMore ? (model.toolIsOffBar ? model.offBarIcon : .tools) : item.icon
        return InkTapArea {
            pick(item)
        } label: {
            Group {
                // Drawn pens and tools, as on the iPad (Ali, 27 Nov); only More tools is a glyph.
                if !isMore, !DisplaySettings.shared.eink, let glyph = TrayGlyph(icon) {
                    TrayObject(glyph: glyph, color: inkColor(item.editorTool?.pen))
                        .frame(width: 16, height: 47)
                        .offset(y: 9)
                } else {
                    InkIconView(icon: icon, size: 22)
                        .foregroundStyle(isActive ? colors.onAccentContainer : colors.onSurface)
                }
            }
            .frame(width: Self.item, height: Self.item)
            .clipShape(Circle())
            .background(Circle().fill(isActive || isHovered ? colors.accentContainer : colors.surfaceRaised))
            .overlay(Circle().strokeBorder(isHovered || isActive ? colors.accent : colors.outlineStrong, lineWidth: isHovered || isActive ? 2 : 1))
            .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
            .scaleEffect(isHovered ? 1.12 : 1)
            .contentShape(Circle())
        }
        .accessibilityLabel(item.title)
        .accessibilityValue(Text(verbatim: model.toolValue(item) ?? ""))
        .largeToolbarLabel(item.title)
        .accessibilityIdentifier(item.accessibilityID)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityHint(isActive ? Text("Tap again for its panel") : Text(verbatim: ""))
    }

    private func pick(_ item: ToolbarTool) {
        if item.editorTool == nil {
            model.showsMoreTools = true
        } else {
            model.pickToolbarTool(item)
        }
        setFan(false)
    }

    private func setFan(_ open: Bool) {
        guard open != fanOpen else { return }
        withInkAnimation(Tokens.Motion.select) { fanOpen = open }
    }

    // MARK: The rest of the tray

    /// The width of the pen in hand, as a dot; it opens the pen box.
    private var widthButton: some View {
        let width = CGFloat(model.activeStyleValue.width)
        return InkTapArea {
            model.showsPenBox = true
        } label: {
            Circle()
                .fill(colors.onSurface)
                .frame(width: min(max(width * 2, 4), 18), height: min(max(width * 2, 4), 18))
                .frame(width: 32, height: 32)
                .background(Circle().strokeBorder(colors.outlineStrong, lineWidth: 1))
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(canvas: "Width"))
        .largeToolbarLabel(Text(canvas: "Width"))
        .accessibilityValue(Text(verbatim: String(format: "%.1f pt", Double(width))))
        .accessibilityIdentifier("tool.width")
    }

    private func barIcon(_ icon: InkIcon, label: String, id: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        InkTapArea(pressedFill: true, action: action) {
            InkIconView(icon: icon, size: 22)
                .foregroundStyle(isOn ? colors.onAccentContainer : colors.onSurface)
                .frame(width: 36, height: 36)
                .inkSelected(isOn, in: Circle())
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .largeToolbarLabel(label)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func barSymbol(_ symbol: String, label: Text, id: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        InkTapArea(pressedFill: true, action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.medium))
                .foregroundStyle(isOn ? colors.onAccentContainer : colors.onSurface)
                .frame(width: 36, height: 36)
                .inkSelected(isOn, in: Circle())
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .largeToolbarLabel(label)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct ToolButton: View {
    let icon: InkIcon
    let label: String
    let id: String
    /// What the tool is set to, read after its name (the eraser's mode).
    var value: String?
    let isSelected: Bool
    var vertical = false
    let dot: Color?
    /// A pen: tapping it again while chosen opens the pen box.
    var opensPenBox = false
    let action: () -> Void

    /// Larger in e-ink mode (M9).
    private var side: CGFloat { Self.side }
    static var side: CGFloat { max(Tokens.Size.toolButton, DisplaySettings.shared.hitTarget) }
    /// The width a tool object is tapped in.
    private static let target = Tokens.Size.hitTarget

    @Environment(\.inkColors) private var colors

    var body: some View {
        Group {
            if vertical {
                railButton
            } else if !DisplaySettings.shared.eink, let glyph = TrayGlyph(icon) {
                objectButton(glyph)
            } else {
                iconButton
            }
        }
        .tipAnchor(id)
    }

    /// The tool as the prototype draws it on the floating row (flow 2, Writing A2): an object
    /// standing in the tray, the chosen one raised. E-ink and the side rails keep the icons.
    private func objectButton(_ glyph: TrayGlyph) -> some View {
        InkTapArea(action: action) {
            TrayObject(glyph: glyph, color: dot ?? colors.accent)
                .frame(width: 34, height: 100)
                .offset(y: isSelected ? 0 : 14)
                .frame(width: 34, height: 84, alignment: .top)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
                .inkAnimation(Tokens.Motion.select, value: isSelected)
                // At least 44 pt to tap (HIG: Buttons), the object still 34 wide; the padding
                // below gives the row its spacing back, so the tray looks as it did.
                .frame(width: Self.target, height: 84)
                .contentShape(Rectangle())
        }
        .padding(.horizontal, -(Self.target - 34) / 2)
        .padding(.bottom, -Tokens.Spacing.s2)
        .accessibilityLabel(label)
        .accessibilityValue(Text(verbatim: value ?? ""))
        .largeToolbarLabel(label)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// A tool button of the side rail (tool-tray `.tb`): a 44 pt square with 10 pt corners and the icon in the
    /// middle; a pen has its ink as a 14 by 4 bar inside the button, under the icon. Chosen, it takes the selected
    /// fill and the 1.5 pt accent edge, and the icon moves up 2 pt.
    private var railButton: some View {
        // Pressed, the button fills with the tray's highlight (tool-tray-highlight); the pointer highlights it too.
        InkTapArea(pressedFill: true, action: action) {
            InkIconView(icon: icon, size: 24, lineOnly: icon == .more)
                .foregroundStyle(isSelected ? ToolTrayTokens.selectedIcon(colors) : ToolTrayTokens.icon(colors))
                .offset(y: -((dot != nil ? 3 : 0) + (isSelected ? 2 : 0)))
                .frame(width: side, height: side)
                .overlay(alignment: .bottom) {
                    if let dot {
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(dot)
                            .overlay(RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .strokeBorder(ToolTrayTokens.swatchRing(colors), lineWidth: 1))
                            .frame(width: 14, height: 4)
                            .padding(.bottom, 5)
                    }
                }
                // The fill and an accent edge (black on e-ink, the theme's accent), not the fill alone.
                .inkSelected(isSelected, in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous),
                             edgeWidth: DisplaySettings.shared.eink ? 2 : 1.5)
                .inkAnimation(Tokens.Motion.select, value: isSelected)
                .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
        }
        .hoverEffect(.highlight)
        // More is a 40 pt button in the design (`.btn`); it is still tapped in 44 pt (HIG).
        .padding(.vertical, icon == .more && !isSelected ? -2 : 0)
        // The rail has no wheel: tapping the chosen pen again opens the pen box (more colors).
        .accessibilityHint(isSelected && opensPenBox ? CanvasL10n.tr("Opens more colors and pen settings.") : "")
        .accessibilityLabel(label)
        .accessibilityValue(Text(verbatim: value ?? ""))
        .largeToolbarLabel(label)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var iconButton: some View {
        InkTapArea(action: action) {
            VStack(spacing: Tokens.Spacing.s1) {
                InkIconView(icon: icon, size: 26)
                    .foregroundStyle(isSelected ? colors.accent : colors.onSurface)
                    .frame(width: side, height: side)
                    // The fill and an accent edge (black on e-ink, the theme's accent), not the fill alone.
                    .inkSelected(isSelected, in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous),
                                 edgeWidth: DisplaySettings.shared.eink ? 2 : 1.5)
                Capsule()
                    .fill(dot ?? Color.clear)
                    .frame(width: 18, height: 4)
            }
            .offset(y: isSelected && !vertical ? -10 : 0)
            .inkAnimation(Tokens.Motion.select, value: isSelected)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .accessibilityValue(Text(verbatim: value ?? ""))
        .largeToolbarLabel(label)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The tray objects of flow 2, in the prototype's 34 by 100 grid (the same drawing as Android's).
enum TrayGlyph {
    case ballpoint, fountain, pencil, highlighter, eraser, lasso, calligraphy, brush, softPaint, tape, shapes, text, laser, measure, space, watercolor
    /// The PDF reader's Excerpt pen (flow 4): a marker with a dashed frame over its tip.
    case excerpt

    init?(_ icon: InkIcon) {
        switch icon {
        case .pen: self = .ballpoint
        case .fountainPen: self = .fountain
        case .pencil: self = .pencil
        case .highlighter: self = .highlighter
        case .eraser: self = .eraser
        case .lasso: self = .lasso
        case .calligraphy: self = .calligraphy
        case .brush: self = .brush
        case .softpaint: self = .softPaint
        case .watercolor: self = .watercolor
        case .tape: self = .tape
        case .shapes: self = .shapes
        case .text: self = .text
        case .laser: self = .laser
        case .ruler: self = .measure
        case .space: self = .space
        default: return nil
        }
    }
}

struct TrayObject: View {
    let glyph: TrayGlyph
    let color: Color

    @Environment(\.inkColors) private var colors

    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 34, y: size.height / 100)
            draw(&ctx)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    /// A part of the tool: flat in the page color with its 1 pt edge (tool-tray: the owner's flat pens, 2026-11-24).
    private func barrel(_ ctx: inout GraphicsContext, _ path: Path) {
        ctx.fill(path, with: .color(ToolTrayTokens.barrel(colors)))
        ctx.stroke(path, with: .color(ToolTrayTokens.penEdge(colors)), lineWidth: 1)
    }

    private func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
        Path(CGRect(x: x, y: y, width: w, height: h))
    }

    private func poly(_ points: [(CGFloat, CGFloat)]) -> Path {
        var p = Path()
        p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        p.closeSubpath()
        return p
    }

    private func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
    }

    private func draw(_ ctx: inout GraphicsContext) {
        let ink = GraphicsContext.Shading.color(color)
        switch glyph {
        case .ballpoint:
            barrel(&ctx, rect(10, 27, 14, 74))
            barrel(&ctx, poly([(10.5, 27.5), (16, 6.5), (18, 6.5), (23.5, 27.5)]))
            ctx.fill(poly([(15.8, 8), (17, 2.6), (18.2, 8)]), with: ink)
            ctx.fill(rect(10, 26, 14, 2), with: .color(ToolTrayTokens.penEdge(colors)))
            ctx.fill(rect(10, 42, 14, 3), with: ink)
        case .fountain, .calligraphy:
            barrel(&ctx, rect(10, 30, 14, 71))
            ctx.fill(rect(10.8, 24, 12.4, 7), with: .color(ToolTrayTokens.penEdge(colors)))
            if glyph == .fountain {
                var nib = Path()
                nib.move(to: CGPoint(x: 11.5, y: 25))
                nib.addCurve(to: CGPoint(x: 17, y: 2), control1: CGPoint(x: 11.5, y: 16), control2: CGPoint(x: 14.5, y: 8))
                nib.addCurve(to: CGPoint(x: 22.5, y: 25), control1: CGPoint(x: 19.5, y: 8), control2: CGPoint(x: 22.5, y: 16))
                nib.closeSubpath()
                barrel(&ctx, nib)
                var slit = Path()
                slit.move(to: CGPoint(x: 17, y: 6))
                slit.addLine(to: CGPoint(x: 17, y: 18))
                ctx.stroke(slit, with: ink, lineWidth: 1)
                ctx.fill(circle(17, 18.5, 1.4), with: ink)
            } else {
                // A broad, flat nib.
                barrel(&ctx, poly([(11, 25), (12, 6), (22, 3), (23, 25)]))
                var edge = Path()
                edge.move(to: CGPoint(x: 12, y: 5.5))
                edge.addLine(to: CGPoint(x: 22, y: 2.5))
                ctx.stroke(edge, with: ink, lineWidth: 1.6)
            }
            ctx.fill(rect(10, 44, 14, 3), with: ink)
        case .pencil:
            barrel(&ctx, rect(10, 27, 14, 74))
            barrel(&ctx, poly([(10.5, 27.5), (16, 7), (18, 7), (23.5, 27.5)]))
            ctx.fill(poly([(15.4, 9), (17, 2.6), (18.6, 9)]), with: ink)
            ctx.fill(rect(10, 42, 14, 3), with: ink)
        case .highlighter:
            barrel(&ctx, rect(8, 30, 18, 71))
            barrel(&ctx, rect(9, 18, 16, 13))
            ctx.fill(poly([(11, 18.5), (11, 9), (23, 4), (23, 18.5)]), with: ink)
            ctx.fill(rect(8, 44, 18, 3), with: ink)
        case .eraser:
            barrel(&ctx, Path(roundedRect: CGRect(x: 10, y: 5, width: 14, height: 27), cornerRadius: 4.5))
            barrel(&ctx, Path(roundedRect: CGRect(x: 9, y: 25, width: 16, height: 76), cornerRadius: 3))
            ctx.fill(rect(9, 38, 16, 2), with: .color(ToolTrayTokens.penEdge(colors)))
        case .lasso:
            barrel(&ctx, rect(10, 27, 14, 74))
            barrel(&ctx, poly([(10.5, 27.5), (16, 8.5), (18, 8.5), (23.5, 27.5)]))
            ctx.fill(rect(10, 26, 14, 2), with: .color(ToolTrayTokens.penEdge(colors)))
            ctx.stroke(circle(17, 11, 6.5), with: ink, style: StrokeStyle(lineWidth: 1.5, dash: [2.4, 2.2]))
            ctx.fill(rect(10, 42, 14, 3), with: ink)
        case .brush, .softPaint, .watercolor:
            barrel(&ctx, rect(11, 34, 12, 67))
            barrel(&ctx, rect(10, 22, 14, 13))
            var tip = Path()
            tip.move(to: CGPoint(x: 10.5, y: 22.5))
            tip.addCurve(to: CGPoint(x: 17, y: glyph == .brush ? 2 : 5), control1: CGPoint(x: 10, y: 14), control2: CGPoint(x: 14, y: 6))
            tip.addCurve(to: CGPoint(x: 23.5, y: 22.5), control1: CGPoint(x: 20, y: 6), control2: CGPoint(x: 24, y: 14))
            tip.closeSubpath()
            ctx.fill(tip, with: .color(glyph == .softPaint ? color.opacity(0.7) : glyph == .watercolor ? color.opacity(0.45) : color))
            if glyph == .watercolor {
                // A wet pool under the tip.
                ctx.fill(circle(17, 26, 3), with: .color(color.opacity(0.35)))
            }
            ctx.fill(rect(11, 46, 12, 3), with: ink)
        case .tape:
            barrel(&ctx, circle(17, 40, 14))
            ctx.stroke(circle(17, 40, 14), with: ink, lineWidth: 5)
            ctx.fill(circle(17, 40, 5), with: .color(ToolTrayTokens.penEdge(colors)))
            ctx.fill(rect(17, 50, 14, 6), with: ink)
        case .shapes:
            barrel(&ctx, rect(6, 50, 22, 51))
            ctx.fill(rect(6, 60, 22, 3), with: ink)
            ctx.stroke(circle(12, 26, 7), with: ink, lineWidth: 1.6)
            ctx.stroke(poly([(21, 10), (29, 24), (13, 24)]), with: ink, lineWidth: 1.6)
            ctx.stroke(rect(17, 32, 11, 11), with: ink, lineWidth: 1.6)
        case .text:
            barrel(&ctx, rect(8, 44, 18, 57))
            ctx.fill(rect(7, 8, 20, 3.2), with: ink)
            ctx.fill(rect(15.4, 8, 3.2, 26), with: ink)
            ctx.fill(rect(8, 56, 18, 3), with: ink)
        case .laser:
            barrel(&ctx, Path(roundedRect: CGRect(x: 11, y: 26, width: 12, height: 75), cornerRadius: 5))
            ctx.fill(circle(17, 14, 7), with: .color(color.opacity(0.25)))
            ctx.fill(circle(17, 14, 3.4), with: ink)
            ctx.fill(rect(15.5, 40, 3, 6), with: ink)
        case .measure:
            barrel(&ctx, rect(9, 6, 16, 95))
            var ticks = Path()
            for k in 0..<9 {
                let y = 10 + CGFloat(k) * 6
                ticks.move(to: CGPoint(x: 9, y: y))
                ticks.addLine(to: CGPoint(x: k % 2 == 0 ? 17 : 13, y: y))
            }
            ctx.stroke(ticks, with: .color(ToolTrayTokens.penEdge(colors)), lineWidth: 0.9)
            ctx.fill(rect(9, 64, 16, 3), with: ink)
        case .excerpt:
            barrel(&ctx, rect(10, 27, 14, 74))
            ctx.fill(rect(11, 14, 12, 14), with: ink)
            ctx.stroke(rect(11, 2, 12, 9), with: ink, style: StrokeStyle(lineWidth: 1.4, dash: [2.4, 2]))
            ctx.fill(rect(10, 42, 14, 3), with: ink)
        case .space:
            barrel(&ctx, rect(10, 44, 14, 57))
            var lines = Path()
            lines.move(to: CGPoint(x: 4, y: 6)); lines.addLine(to: CGPoint(x: 30, y: 6))
            lines.move(to: CGPoint(x: 4, y: 34)); lines.addLine(to: CGPoint(x: 30, y: 34))
            lines.move(to: CGPoint(x: 17, y: 10)); lines.addLine(to: CGPoint(x: 17, y: 30))
            lines.move(to: CGPoint(x: 13, y: 14)); lines.addLine(to: CGPoint(x: 17, y: 9.5)); lines.addLine(to: CGPoint(x: 21, y: 14))
            lines.move(to: CGPoint(x: 13, y: 26)); lines.addLine(to: CGPoint(x: 17, y: 30.5)); lines.addLine(to: CGPoint(x: 21, y: 26))
            ctx.stroke(lines, with: ink, lineWidth: 1.6)
        }
    }
}

struct ColorSwatch: View {
    let entry: InkPalette.Entry
    let isSelected: Bool
    var size: CGFloat = 30
    /// The gap between the swatch and its chosen ring (the side rail: 2 pt, tool-tray `.sw.sel`).
    var ringGap: CGFloat = 1
    /// The height it is tapped in; 44 pt except where neighbours sit closer (the side rail's slots).
    var hitHeight: CGFloat = Tokens.Size.hitTarget
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.colorScheme) private var scheme

    /// Black and dark gray would sink into the dark tray, so they get a
    /// clear ring. The fill stays the true ink, since a PDF page stays white.
    private var sinksIntoTray: Bool {
        scheme == .dark && (InkColor(hex: entry.hex)?.isDarkNeutral ?? false)
    }

    var body: some View {
        InkTapArea(action: action) {
            Circle()
                .fill(entry.color)
                .frame(width: size, height: size)
                .overlay(Circle().strokeBorder(sinksIntoTray ? colors.onSurfaceMuted : colors.outlineStrong,
                                               lineWidth: sinksIntoTray ? 2 : 1))
                .padding(ringGap + 2)
                .overlay(Circle().strokeBorder(isSelected ? colors.accent : Color.clear, lineWidth: 2))
                .frame(minWidth: Tokens.Size.hitTarget, minHeight: hitHeight)
                .contentShape(hitHeight < Tokens.Size.hitTarget ? AnyShape(Rectangle()) : AnyShape(Circle()))
        }
        .accessibilityLabel(entry.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The color wheel button; opens the pen box as a popover (a sheet on phones).
private struct PenBoxButton: View {
    @Bindable var model: NotebookEditorModel
    /// 30 pt in the tray, 22 pt on the side rail (as its swatches).
    var size: CGFloat = 30

    @Environment(\.inkColors) private var colors

    var body: some View {
        InkTapArea {
            model.showsPenBox.toggle()
        } label: {
            Circle()
                .fill(AngularGradient(
                    colors: [Tokens.Ink.inkRed, Tokens.Ink.inkOrange, Tokens.Ink.hlYellow, Tokens.Ink.inkGreen,
                             Tokens.Ink.inkLightBlue, Tokens.Ink.inkPurple, Tokens.Ink.inkRed],
                    center: .center
                ))
                .overlay(Circle().fill(colors.surfaceRaised).padding(size * 0.3))
                .frame(width: size, height: size)
                .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                .contentShape(Circle())
        }
        .accessibilityLabel("More colors and pen settings")
        .accessibilityIdentifier("tool.penBox")
    }
}

private struct EraserOptions: View {
    @Bindable var model: NotebookEditorModel

    @Environment(\.inkColors) private var colors

    var body: some View {
        // Compressible: with the eraser options the tray is the widest it gets,
        // and a fixed width overflowed an 11-inch iPad in portrait, which pushed
        // the whole editor wider than the screen.
        HStack(spacing: Tokens.Spacing.s2) {
            InkSegmentedControl(Text("Eraser"), selection: $model.eraserMode,
                segments: EraserMode.allCases.map { InkSegment($0, Text($0.title)) })
            .frame(minWidth: 120, idealWidth: 200, maxWidth: 200)
            .layoutPriority(-1)
            .accessibilityIdentifier("eraser.mode")
            InkTapArea {
                model.canvasSheet = .eraseAll
            } label: {
                Image(systemName: model.eraserFilter.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    .font(.title3)
                    // The tray doesn't grow; held, the symbol shows large (HIG Large content viewer).
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    // Disabled in its own color, never faded (#237).
                    .foregroundStyle(!model.hasCanvas ? colors.onSurfaceDisabled
                                     : model.eraserFilter.isActive ? colors.accent : colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .disabled(!model.hasCanvas)
            .accessibilityLabel(CanvasL10n.tr("What the eraser takes"))
            .largeToolbarLabel(CanvasL10n.tr("What the eraser takes"))
            .accessibilityIdentifier("eraser.filter")
            ForEach([2.0, 5.0, 12.0], id: \.self) { size in
                InkTapArea {
                    model.eraserSizeMM = size
                } label: {
                    Circle()
                        .strokeBorder(colors.onSurface, lineWidth: 1.5)
                        .frame(width: 6 + size * 1.4, height: 6 + size * 1.4)
                        .frame(width: 36, height: Tokens.Size.hitTarget)
                        .inkSelected(model.eraserSizeMM == size,
                                     in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
                        // Tapped in 44 pt, laid out in 36: the 8 pt gaps hold the rest.
                        .frame(width: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .padding(.horizontal, -(Tokens.Size.hitTarget - 36) / 2)
                .accessibilityLabel("Eraser \(Int(size)) mm")
                .accessibilityAddTraits(model.eraserSizeMM == size ? .isSelected : [])
            }
        }
        .frame(maxHeight: .infinity)
    }
}

extension ToolbarPlacement {
    /// The side a Left or Right rail docks to, as an edge of the layout: left and right stay physical in Arabic
    /// (spec 09, UI-06), so in a right-to-left layout Left is the trailing edge.
    func edge(in direction: LayoutDirection) -> Edge {
        let left = self == .left
        return left == (direction == .leftToRight) ? .leading : .trailing
    }
}

/// The pen in hand on the iPhone's bar: its drawing standing in a 44 pt circle with the accent ring (tool-tray,
/// iPhone: drawn pens as on the iPad).
struct PhoneToolDrawing: View {
    let glyph: TrayGlyph
    let ink: Color
    var selected = false

    @Environment(\.inkColors) private var colors

    var body: some View {
        TrayObject(glyph: glyph, color: ink)
            .frame(width: 16, height: 47)
            .offset(y: 9)
            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            .clipShape(Circle())
            .background(Circle().fill(colors.surfaceRaised))
            .overlay(Circle().strokeBorder(selected ? colors.accent : colors.outlineStrong, lineWidth: selected ? 2 : 1))
    }
}
