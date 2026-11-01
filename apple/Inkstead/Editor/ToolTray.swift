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
        // any tool active.
        .popover(isPresented: $model.showsPenBox, arrowEdge: arrowEdge) {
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
                ColorSwatch(entry: entry, isSelected: model.tool.pen != nil && InkColor.normalized(model.styles[model.lastPen]?.color ?? "") == entry.hex) {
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
                    ColorSwatch(entry: entry, isSelected: InkColor.normalized(model.styles[model.lastPen]?.color ?? "") == entry.hex) {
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
                    ColorSwatch(entry: entry, isSelected: InkColor.normalized(model.styles[pen]?.color ?? "") == entry.hex) {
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
                    .transition(.scale.combined(with: .opacity))
            }
            Button {
                withAnimation(Tokens.Motion.springSnappy.animation) { expanded.toggle() }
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
            withAnimation(Tokens.Motion.springSnappy.animation) { expanded = false }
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
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .transition(.scale(scale: 0.4, anchor: .trailing).combined(with: .opacity))
    }

    /// More tools: the tools left off the fan, and the active one when it is
    /// one of them.
    private func moreButton(_ item: ToolbarTool, offFan: Bool) -> some View {
        Button {
            model.showsMoreTools = true
            withAnimation(Tokens.Motion.springSnappy.animation) { expanded = false }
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
        .accessibilityIdentifier(item.accessibilityID)
        .transition(.scale(scale: 0.4, anchor: .trailing).combined(with: .opacity))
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
            .animation(Tokens.Motion.easeOut.animation(duration: Tokens.Motion.medium), value: isSelected)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct ColorSwatch: View {
    let entry: InkPalette.Entry
    let isSelected: Bool
    var size: CGFloat = 30
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(entry.color)
                .frame(width: size, height: size)
                .overlay(Circle().strokeBorder(colors.outline, lineWidth: 1))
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
