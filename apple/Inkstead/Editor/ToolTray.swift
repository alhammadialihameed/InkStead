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
    /// The row's own width, so the scroll view hugs it.
    @State private var rowWidth: CGFloat = 0
    /// The rail's own height, so a side rail hugs its tools.
    @State private var railHeight: CGFloat = 0
    @State private var showsCustomize = false

    private var display: DisplaySettings { DisplaySettings.shared }

    var body: some View {
        Group {
            if placement.isVertical {
                // The rail scrolls when the window is short.
                ScrollView(.vertical, showsIndicators: false) {
                    rail
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { railHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize, axes: .vertical)
                .fixedSize(horizontal: true, vertical: false)
                .frame(maxHeight: railHeight > 0 ? railHeight : nil)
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
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(colors.surfaceRaised)
                // No shadow on e-ink: gray gradients are what the panel shows worst.
                .shadow(color: .black.opacity(display.eink ? 0 : 0.10), radius: 18, y: 10)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(colors.outline, lineWidth: display.eink ? 2 : 1)
        )
        .padding(placement.isVertical ? .vertical : .horizontal, Tokens.Spacing.s2)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tools")
        .accessibilityIdentifier("toolTray")
        .contextMenu {
            Button {
                showsCustomize = true
            } label: {
                Label(DL.tr("Customize toolbar…"), systemImage: "slider.horizontal.3")
            }
            Picker(DL.tr("Toolbar position"), selection: Binding(
                get: { display.toolbar.placement }, set: { display.setToolbarPlacement($0) }
            )) {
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

    private var arrowEdge: Edge {
        switch placement {
        case .top: .top
        case .left: .leading
        case .right: .trailing
        case .floating: .bottom
        }
    }

    @ViewBuilder
    private func toolButtons(vertical: Bool) -> some View {
        ForEach(model.toolbarTools) { item in
            if item.editorTool == nil {
                // The editor-specific slot: the M4 pens and tools, and any tool
                // left off the toolbar (design/app-frame.md).
                let active = model.toolIsOffBar
                ToolButton(
                    icon: active ? model.offBarIcon : .tools, label: item.title, id: item.accessibilityID,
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
                    icon: item.icon, label: item.title, id: item.accessibilityID,
                    isSelected: model.tool == item.editorTool, vertical: vertical,
                    dot: item.editorTool?.pen.flatMap { InkColor(hex: model.styles[$0]?.color ?? "")?.uiColor(scheme: scheme, colors: colors) }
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
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.bottom, Tokens.Spacing.s2)
        .frame(height: 86, alignment: .bottom)
    }

    /// The side rail: tools, then the quick colors of the current pen and the
    /// pen box. The other tools' options show in a bar at the bottom.
    private var rail: some View {
        VStack(spacing: Tokens.Spacing.s2) {
            toolButtons(vertical: true)
            Rectangle()
                .fill(colors.outline)
                .frame(width: 36, height: 1)
            ForEach(InkPalette.quickColors(for: model.lastPen)) { entry in
                ColorSwatch(entry: entry, isSelected: model.tool.pen != nil && InkColor.opaque(model.styles[model.lastPen]?.color ?? "") == entry.hex) {
                    if model.tool == .shape { model.setShapeColor(entry.hex) } else { model.setColor(entry.hex) }
                }
            }
            PenBoxButton(model: model)
        }
        .padding(.vertical, Tokens.Spacing.s4)
        .padding(.horizontal, Tokens.Spacing.s2)
    }

    private var trailing: some View { ToolOptionsContent(model: model) }
}

/// The active tool's options: colors, the eraser's mode and sizes, hints.
private struct ToolOptionsContent: View {
    @Bindable var model: NotebookEditorModel

    @Environment(\.inkColors) private var colors

    var body: some View {
        content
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
                Button {
                    model.canvasSheet = .shapes
                } label: {
                    ShapePreview(fit: model.libraryCanvas?.panelShape(kind: model.shapeKind.rawValue, rect: CGRect(x: 0, y: 0, width: 24, height: 24)))
                        .stroke(colors.onSurface, lineWidth: 1.6)
                        .frame(width: 26, height: 26)
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.accentContainer))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(CanvasL10n.tr("Shapes"))
                .accessibilityIdentifier("tool.shapePanel")
                ForEach(InkPalette.quickColors(for: model.lastPen)) { entry in
                    ColorSwatch(entry: entry, isSelected: InkColor.opaque(model.styles[model.lastPen]?.color ?? "") == entry.hex) {
                        model.setShapeColor(entry.hex)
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

/// The options of the active tool while the toolbar is a side rail: the
/// eraser's mode and sizes, the lasso's hint, tape, nibs. Pens' colors are on
/// the rail itself.
struct ToolOptionsBar: View {
    @Bindable var model: NotebookEditorModel

    @Environment(\.inkColors) private var colors

    var body: some View {
        ToolOptionsContent(model: model)
            .padding(.horizontal, Tokens.Spacing.s4)
            .frame(height: 60)
            .background(
                Capsule().fill(colors.surfaceRaised)
            )
            .overlay(Capsule().strokeBorder(colors.outline, lineWidth: DisplaySettings.shared.eink ? 2 : 1))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("toolOptions")
    }
}

/// The phone's compact tool bar: one pen button that fans out into the tools.
struct PhoneToolBar: View {
    @Bindable var model: NotebookEditorModel
    @State private var expanded = false

    @Environment(\.inkColors) private var colors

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

    var body: some View {
        // Eight buttons and the fan button are wider than a phone at full hit
        // target width, so the tool buttons may narrow a little.
        HStack(spacing: 0) {
            if expanded {
                // M9: the device's own toolbar, in its order (PhoneLayout).
                let fan = PhoneLayout.fanTools(model.toolbarTools)
                ForEach(fan) { item in
                    if item.editorTool == nil {
                        moreButton(item, offFan: !fan.contains { $0.editorTool == model.tool })
                    } else {
                        fanButton(icon: item.icon, label: item.title, id: item.accessibilityID, tool: item)
                    }
                }
                PenBoxButton(model: model)
                    .transition(.inkPop(anchor: .trailing))
            }
            Button {
                withInkAnimation(Tokens.Motion.select) { expanded.toggle() }
            } label: {
                ZStack(alignment: .bottomTrailing) {
                    InkIconView(icon: expanded ? .plus : currentIcon, size: 24)
                        .rotationEffect(.degrees(expanded ? 45 : 0))
                        .foregroundStyle(colors.onAccent)
                        .frame(width: 56, height: 56)
                        .background(Circle().fill(colors.accent))
                    if !expanded, model.tool.pen != nil {
                        Circle()
                            .fill(InkColor(hex: model.activeStyleValue.color)?.color ?? .black)
                            .frame(width: 14, height: 14)
                            .overlay(Circle().strokeBorder(colors.surfaceRaised, lineWidth: 2))
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(expanded ? Text("Close tools") : Text("Tools"))
            .accessibilityIdentifier("tool.fan")
        }
        .padding(Tokens.Spacing.s1)
        .background(
            Capsule()
                .fill(colors.surfaceRaised)
                .shadow(color: .black.opacity(0.10), radius: 14, y: 8)
                .opacity(expanded ? 1 : 0)
        )
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.horizontal, Tokens.Spacing.s4)
        .sheet(isPresented: $model.showsPenBox) {
            PenBoxView(model: model)
                .inkThemed()
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $model.showsMoreTools) {
            MoreToolsView(model: model) { model.showsMoreTools = false }
                .inkThemed()
                .presentationDetents([.medium, .large])
        }
    }

    private func fanButton(icon: InkIcon, label: String, id: String, tool item: ToolbarTool) -> some View {
        let isActive = model.tool == item.editorTool
        return Button {
            model.pickToolbarTool(item)
            withInkAnimation(Tokens.Motion.select) { expanded = false }
        } label: {
            InkIconView(icon: icon, size: 22)
                .foregroundStyle(isActive ? colors.onAccentContainer : colors.onSurface)
                .frame(width: 36, height: 36)
                .background(Circle().fill(isActive ? colors.accentContainer : Color.clear))
                .frame(minWidth: 36, maxWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .largeToolbarLabel(label)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .transition(.inkPop(anchor: .trailing))
    }

    /// More tools: the tools left off the fan, and the active one when it is
    /// one of them.
    private func moreButton(_ item: ToolbarTool, offFan: Bool) -> some View {
        Button {
            model.showsMoreTools = true
            withInkAnimation(Tokens.Motion.select) { expanded = false }
        } label: {
            InkIconView(icon: offFan ? model.offBarIcon : .tools, size: 22)
                .foregroundStyle(offFan ? colors.onAccentContainer : colors.onSurface)
                .frame(width: 36, height: 36)
                .background(Circle().fill(offFan ? colors.accentContainer : Color.clear))
                .frame(minWidth: 36, maxWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .largeToolbarLabel(item.title)
        .accessibilityIdentifier(item.accessibilityID)
        .transition(.inkPop(anchor: .trailing))
    }
}

/// A tool in the tray. The selected one rises, like a pen taken from the tray.
private struct ToolButton: View {
    let icon: InkIcon
    let label: String
    let id: String
    let isSelected: Bool
    var vertical = false
    let dot: Color?
    let action: () -> Void

    /// Larger in e-ink mode (M9).
    private var side: CGFloat { max(Tokens.Size.toolButton, DisplaySettings.shared.hitTarget) }

    @Environment(\.inkColors) private var colors

    var body: some View {
        Group {
            if !vertical, !DisplaySettings.shared.eink, let glyph = TrayGlyph(icon) {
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
        Button(action: action) {
            TrayObject(glyph: glyph, color: dot ?? colors.accent)
                .frame(width: 34, height: 100)
                .offset(y: isSelected ? 0 : 14)
                .frame(width: 34, height: 84, alignment: .top)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
                .inkAnimation(Tokens.Motion.select, value: isSelected)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.bottom, -Tokens.Spacing.s2)
        .accessibilityLabel(label)
        .largeToolbarLabel(label)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var iconButton: some View {
        Button(action: action) {
            VStack(spacing: Tokens.Spacing.s1) {
                InkIconView(icon: icon, size: 26)
                    .foregroundStyle(isSelected ? colors.accent : colors.onSurface)
                    .frame(width: side, height: side)
                    .background(
                        RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                            .fill(isSelected ? colors.accentContainer : Color.clear)
                    )
                    .overlay(
                        // E-ink shows the pick as a black frame rather than a gray fill alone.
                        RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                            .strokeBorder(isSelected && DisplaySettings.shared.eink ? colors.onSurface : Color.clear, lineWidth: 2)
                    )
                Capsule()
                    .fill(dot ?? Color.clear)
                    .frame(width: 18, height: 4)
            }
            .offset(y: isSelected && !vertical ? -10 : 0)
            .inkAnimation(Tokens.Motion.select, value: isSelected)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .largeToolbarLabel(label)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The tray objects of flow 2, in the prototype's 34 by 100 grid (the same drawing as Android's).
enum TrayGlyph {
    case ballpoint, fountain, pencil, highlighter, eraser, lasso, calligraphy, brush, softPaint, tape, shapes, text, laser, measure, space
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

    private static let barrel = [Color(hex: 0xDFE5E5), Color(hex: 0xFFFFFF), Color(hex: 0xD7DEDE)]
    private static let metal = [Color(hex: 0xC3CACB), Color(hex: 0xF3F5F5), Color(hex: 0xB9C1C2)]
    private static let dark = [Color(hex: 0x0D1719), Color(hex: 0x3B4A4C), Color(hex: 0x0B1416)]
    private static let gold = [Color(hex: 0xB8A674), Color(hex: 0xF1E6C6), Color(hex: 0xA8965F)]
    private static let wood = [Color(hex: 0xE2C79A), Color(hex: 0xF6E7C8), Color(hex: 0xD9BC8B)]
    private static let rubber = [Color(hex: 0xE9A29A), Color(hex: 0xF7C4BD), Color(hex: 0xE39990)]
    private static let ring = Color(hex: 0xB9C1C2)
    private static let shine = Color.white.opacity(0.9)

    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 34, y: size.height / 100)
            draw(&ctx)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func across(_ colors: [Color], _ x: CGFloat, _ w: CGFloat) -> GraphicsContext.Shading {
        .linearGradient(Gradient(colors: colors), startPoint: CGPoint(x: x, y: 0), endPoint: CGPoint(x: x + w, y: 0))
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
            ctx.fill(rect(10, 27, 14, 74), with: across(Self.barrel, 10, 14))
            ctx.fill(poly([(10.5, 27.5), (16, 6.5), (18, 6.5), (23.5, 27.5)]), with: across(Self.metal, 10, 14))
            ctx.fill(poly([(15.8, 8), (17, 2.6), (18.2, 8)]), with: ink)
            ctx.fill(rect(10, 26, 14, 2), with: .color(Self.ring))
            ctx.fill(rect(10, 42, 14, 3), with: ink)
            ctx.fill(rect(12.4, 30, 1.3, 70), with: .color(Self.shine))
        case .fountain, .calligraphy:
            ctx.fill(rect(10, 30, 14, 71), with: across(Self.dark, 10, 14))
            ctx.fill(rect(10.8, 24, 12.4, 7), with: .color(Color(hex: 0x1B2729)))
            if glyph == .fountain {
                var nib = Path()
                nib.move(to: CGPoint(x: 11.5, y: 25))
                nib.addCurve(to: CGPoint(x: 17, y: 2), control1: CGPoint(x: 11.5, y: 16), control2: CGPoint(x: 14.5, y: 8))
                nib.addCurve(to: CGPoint(x: 22.5, y: 25), control1: CGPoint(x: 19.5, y: 8), control2: CGPoint(x: 22.5, y: 16))
                nib.closeSubpath()
                ctx.fill(nib, with: across(Self.gold, 11, 12))
                var slit = Path()
                slit.move(to: CGPoint(x: 17, y: 6))
                slit.addLine(to: CGPoint(x: 17, y: 18))
                ctx.stroke(slit, with: ink, lineWidth: 1)
                ctx.fill(circle(17, 18.5, 1.4), with: ink)
            } else {
                // A broad, flat nib.
                ctx.fill(poly([(11, 25), (12, 6), (22, 3), (23, 25)]), with: across(Self.gold, 11, 12))
                var edge = Path()
                edge.move(to: CGPoint(x: 12, y: 5.5))
                edge.addLine(to: CGPoint(x: 22, y: 2.5))
                ctx.stroke(edge, with: ink, lineWidth: 1.6)
            }
            ctx.fill(rect(10, 44, 14, 3), with: ink)
        case .pencil:
            ctx.fill(rect(10, 27, 14, 74), with: across(Self.barrel, 10, 14))
            ctx.fill(poly([(10.5, 27.5), (16, 7), (18, 7), (23.5, 27.5)]), with: across(Self.wood, 10, 14))
            ctx.fill(poly([(15.4, 9), (17, 2.6), (18.6, 9)]), with: ink)
            ctx.fill(rect(10, 42, 14, 3), with: ink)
            ctx.fill(rect(12.4, 30, 1.3, 70), with: .color(Self.shine))
        case .highlighter:
            ctx.fill(rect(8, 30, 18, 71), with: across(Self.barrel, 8, 18))
            ctx.fill(rect(9, 18, 16, 13), with: across(Self.metal, 9, 16))
            ctx.fill(poly([(11, 18.5), (11, 9), (23, 4), (23, 18.5)]), with: ink)
            ctx.fill(rect(8, 44, 18, 3), with: ink)
            ctx.fill(rect(10.6, 33, 1.3, 66), with: .color(Self.shine))
        case .eraser:
            ctx.fill(Path(roundedRect: CGRect(x: 10, y: 5, width: 14, height: 27), cornerRadius: 4.5), with: across(Self.rubber, 10, 14))
            ctx.fill(Path(roundedRect: CGRect(x: 9, y: 25, width: 16, height: 76), cornerRadius: 3), with: across(Self.barrel, 9, 16))
            ctx.fill(rect(9, 38, 16, 2), with: .color(Color(hex: 0xC3CACB)))
            ctx.fill(rect(11.6, 29, 1.3, 70), with: .color(Self.shine))
        case .lasso:
            ctx.fill(rect(10, 27, 14, 74), with: across(Self.barrel, 10, 14))
            ctx.fill(poly([(10.5, 27.5), (16, 8.5), (18, 8.5), (23.5, 27.5)]), with: across(Self.metal, 10, 14))
            ctx.fill(rect(10, 26, 14, 2), with: .color(Self.ring))
            ctx.stroke(circle(17, 11, 6.5), with: ink, style: StrokeStyle(lineWidth: 1.5, dash: [2.4, 2.2]))
            ctx.fill(rect(10, 42, 14, 3), with: ink)
        case .brush, .softPaint:
            ctx.fill(rect(11, 34, 12, 67), with: across(Self.wood, 11, 12))
            ctx.fill(rect(10, 22, 14, 13), with: across(Self.metal, 10, 14))
            var tip = Path()
            tip.move(to: CGPoint(x: 10.5, y: 22.5))
            tip.addCurve(to: CGPoint(x: 17, y: glyph == .brush ? 2 : 5), control1: CGPoint(x: 10, y: 14), control2: CGPoint(x: 14, y: 6))
            tip.addCurve(to: CGPoint(x: 23.5, y: 22.5), control1: CGPoint(x: 20, y: 6), control2: CGPoint(x: 24, y: 14))
            tip.closeSubpath()
            ctx.fill(tip, with: .color(glyph == .softPaint ? color.opacity(0.7) : color))
            ctx.fill(rect(11, 46, 12, 3), with: ink)
        case .tape:
            ctx.fill(circle(17, 40, 14), with: across(Self.barrel, 3, 28))
            ctx.stroke(circle(17, 40, 14), with: ink, lineWidth: 5)
            ctx.fill(circle(17, 40, 5), with: .color(Color(hex: 0xC3CACB)))
            ctx.fill(rect(17, 50, 14, 6), with: ink)
        case .shapes:
            ctx.fill(rect(6, 50, 22, 51), with: across(Self.barrel, 6, 22))
            ctx.fill(rect(6, 60, 22, 3), with: ink)
            ctx.stroke(circle(12, 26, 7), with: ink, lineWidth: 1.6)
            ctx.stroke(poly([(21, 10), (29, 24), (13, 24)]), with: ink, lineWidth: 1.6)
            ctx.stroke(rect(17, 32, 11, 11), with: ink, lineWidth: 1.6)
        case .text:
            ctx.fill(rect(8, 44, 18, 57), with: across(Self.barrel, 8, 18))
            ctx.fill(rect(7, 8, 20, 3.2), with: ink)
            ctx.fill(rect(15.4, 8, 3.2, 26), with: ink)
            ctx.fill(rect(8, 56, 18, 3), with: ink)
        case .laser:
            ctx.fill(Path(roundedRect: CGRect(x: 11, y: 26, width: 12, height: 75), cornerRadius: 5), with: across(Self.dark, 11, 12))
            ctx.fill(circle(17, 14, 7), with: .color(color.opacity(0.25)))
            ctx.fill(circle(17, 14, 3.4), with: ink)
            ctx.fill(rect(15.5, 40, 3, 6), with: ink)
        case .measure:
            ctx.fill(rect(9, 6, 16, 95), with: across(Self.barrel, 9, 16))
            var ticks = Path()
            for k in 0..<9 {
                let y = 10 + CGFloat(k) * 6
                ticks.move(to: CGPoint(x: 9, y: y))
                ticks.addLine(to: CGPoint(x: k % 2 == 0 ? 17 : 13, y: y))
            }
            ctx.stroke(ticks, with: .color(Color(hex: 0x41494B)), lineWidth: 0.9)
            ctx.fill(rect(9, 64, 16, 3), with: ink)
        case .excerpt:
            ctx.fill(rect(10, 27, 14, 74), with: across(Self.barrel, 10, 14))
            ctx.fill(rect(11, 14, 12, 14), with: ink)
            ctx.stroke(rect(11, 2, 12, 9), with: ink, style: StrokeStyle(lineWidth: 1.4, dash: [2.4, 2]))
            ctx.fill(rect(10, 42, 14, 3), with: ink)
            ctx.fill(rect(12.4, 30, 1.3, 70), with: .color(Self.shine))
        case .space:
            ctx.fill(rect(10, 44, 14, 57), with: across(Self.barrel, 10, 14))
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
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.colorScheme) private var scheme

    /// Black and dark gray would sink into the dark tray, so they get a
    /// clear ring. The fill stays the true ink, since a PDF page stays white.
    private var sinksIntoTray: Bool {
        scheme == .dark && (InkColor(hex: entry.hex)?.isDarkNeutral ?? false)
    }

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(entry.color)
                .frame(width: size, height: size)
                .overlay(Circle().strokeBorder(sinksIntoTray ? colors.onSurfaceMuted : colors.outline,
                                               lineWidth: sinksIntoTray ? 2 : 1))
                .padding(3)
                .overlay(Circle().strokeBorder(isSelected ? colors.accent : Color.clear, lineWidth: 2))
                .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(entry.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The color wheel button; opens the pen box as a popover (a sheet on phones).
private struct PenBoxButton: View {
    @Bindable var model: NotebookEditorModel

    @Environment(\.inkColors) private var colors

    var body: some View {
        Button {
            model.showsPenBox.toggle()
        } label: {
            Circle()
                .fill(AngularGradient(
                    colors: [Tokens.Ink.inkRed, Tokens.Ink.inkOrange, Tokens.Ink.hlYellow, Tokens.Ink.inkGreen,
                             Tokens.Ink.inkLightBlue, Tokens.Ink.inkPurple, Tokens.Ink.inkRed],
                    center: .center
                ))
                .overlay(Circle().fill(colors.surfaceRaised).padding(9))
                .frame(width: 30, height: 30)
                .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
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
            Picker("Eraser", selection: $model.eraserMode) {
                ForEach(EraserMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(minWidth: 120, idealWidth: 200, maxWidth: 200)
            .layoutPriority(-1)
            .accessibilityIdentifier("eraser.mode")
            Button {
                model.canvasSheet = .eraseAll
            } label: {
                Image(systemName: model.eraserFilter.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    .font(.title3)
                    .foregroundStyle(model.eraserFilter.isActive ? colors.accent : colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            }
            .buttonStyle(.plain)
            .disabled(!model.hasCanvas)
            .accessibilityLabel(CanvasL10n.tr("What the eraser takes"))
            .accessibilityIdentifier("eraser.filter")
            ForEach([2.0, 5.0, 12.0], id: \.self) { size in
                Button {
                    model.eraserSizeMM = size
                } label: {
                    Circle()
                        .strokeBorder(colors.onSurface, lineWidth: 1.5)
                        .frame(width: 6 + size * 1.4, height: 6 + size * 1.4)
                        .frame(width: 36, height: Tokens.Size.hitTarget)
                        .background(
                            RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                                .fill(model.eraserSizeMM == size ? colors.accentContainer : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Eraser \(Int(size)) mm")
                .accessibilityAddTraits(model.eraserSizeMM == size ? .isSelected : [])
            }
        }
        .frame(maxHeight: .infinity)
    }
}
