// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The tray's one editor-specific slot (design/app-frame.md): the M4 pens,
/// tools, things to insert and drawing aids, in one popover.
struct MoreToolsView: View {
    @Bindable var model: NotebookEditorModel
    var onDone: () -> Void = {}

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Tiles of 76 or more; at the accessibility text sizes one tile a row, as a list, so each name has the width to
    /// wrap between words (HIG: Typography, larger text).
    private var columns: [GridItem] {
        typeSize.isAccessibilitySize
            ? [GridItem(.flexible(), spacing: Tokens.Spacing.s2)]
            : [GridItem(.adaptive(minimum: 76), spacing: Tokens.Spacing.s2)]
    }

    var body: some View {
        panel
            // UI tests scroll the panel to a tile below the fold: its grids are lazy. A container,
            // so the tiles keep their own identifiers.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("moreTools.panel")
    }

    private var panel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                section(CanvasL10n.tr("Pens")) {
                    ForEach([InkTool.calligraphy, .softpaint, .brush, .watercolor, .tape]) { pen in
                        tile(icon: InkIcon.forTool(pen), title: pen.name, id: "tool.\(pen.rawValue)", selected: model.tool == .pen(pen)) {
                            model.selectTool(.pen(pen))
                        }
                    }
                }
                section(CanvasL10n.tr("Tools")) {
                    tile(icon: .shapes, title: CanvasL10n.tr("Shapes"), id: "tool.shape", selected: model.tool == .shape) {
                        model.selectTool(.shape)
                        model.canvasSheet = .shapes
                    }
                    tile(icon: .text, title: CanvasL10n.tr("Text"), id: "tool.text", selected: model.tool == .text) {
                        model.selectTool(.text)
                    }
                    tile(icon: .connector, title: CanvasL10n.tr("Connector"), id: "tool.connector", selected: model.tool == .connector) {
                        model.selectTool(.connector)
                    }
                    tile(icon: .space, title: CanvasL10n.tr("Insert space"), id: "tool.space", selected: model.tool == .space) {
                        model.selectTool(.space)
                    }
                    tile(icon: .laser, title: CanvasL10n.tr("Laser"), id: "tool.laser", selected: model.tool == .laser) {
                        model.selectTool(.laser)
                    }
                }
                section(CanvasL10n.tr("Insert")) {
                    tile(icon: .image, title: CanvasL10n.tr("Photo"), id: "insert.photo") { model.canvasSheet = .photos }
                    if CameraPicker.isAvailable {
                        tile(icon: .image, title: CanvasL10n.tr("Camera"), id: "insert.camera", symbol: "camera") { model.canvasSheet = .camera }
                    }
                    tile(icon: .image, title: CanvasL10n.tr("From Files"), id: "insert.files", symbol: "folder") { model.canvasSheet = .files }
                    tile(icon: .sticker, title: CanvasL10n.tr("Sticker"), id: "insert.sticker") { model.canvasSheet = .stickers }
                    // PAG-26 (`Insert: sticky note and video`).
                    tile(icon: .text, title: CanvasL10n.tr("Sticky note"), id: "insert.sticky", symbol: "note.text") { model.insertStickyNote() }
                    tile(icon: .image, title: CanvasL10n.tr("Video"), id: "insert.video", symbol: "play.rectangle") { model.canvasSheet = .videos }
                    tile(icon: .table, title: CanvasL10n.tr("Table"), id: "insert.table") { model.addTable() }
                    tile(icon: .checkbox, title: CanvasL10n.tr("Checkbox"), id: "insert.checkbox") { model.addCheckbox() }
                    tile(icon: .text, title: MathL10n.tr("Formula"), id: "insert.formula", symbol: "function") { model.canvasSheet = .math(.typed) }
                    tile(icon: .shapes, title: MathL10n.tr("Graph"), id: "insert.graph", symbol: "chart.xyaxis.line") {
                        if let graph = model.insertGraph([]) { model.canvasSheet = .graph(graph.id, isNew: true) }
                    }
                    if model.currentPage?.isWhiteboard == true {
                        tile(icon: .shapes, title: CanvasL10n.tr("Frame"), id: "insert.frame", symbol: "rectangle.dashed") { model.addFrame() }
                    }
                }
                section(CanvasL10n.tr("Aids")) {
                    tile(icon: .ruler, title: CanvasL10n.tr("Ruler"), id: "aid.ruler", selected: model.ruler?.kind == "ruler") {
                        model.toggleRuler(kind: "ruler")
                    }
                    tile(icon: .ruler, title: CanvasL10n.tr("Set square"), id: "aid.setsquare", symbol: "triangle", selected: model.ruler?.kind == "setsquare") {
                        model.toggleRuler(kind: "setsquare")
                    }
                    tile(icon: .ruler, title: CanvasL10n.tr("Protractor"), id: "aid.protractor", symbol: "circle.bottomhalf.filled", selected: model.ruler?.kind == "protractor") {
                        model.toggleRuler(kind: "protractor")
                    }
                    tile(icon: .mirror, title: CanvasL10n.tr("Mirror"), id: "aid.mirror", selected: model.mirror != nil) {
                        switch model.mirror?.kind {
                        case nil: model.setMirror("vertical")
                        case "vertical"?: model.setMirror("horizontal")
                        case "horizontal"?: model.setMirror("both")
                        default: model.setMirror(nil)
                        }
                    }
                    tile(icon: .zoom, title: CanvasL10n.tr("Zoom window"), id: "aid.zoom", selected: model.showsZoomWindow) {
                        model.setZoomWindow(!model.showsZoomWindow)
                    }
                }
                if let mirror = model.mirror {
                    Text(verbatim: mirrorTitle(mirror.kind))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .padding(Tokens.Spacing.s4)
        }
        // 380 in a popover; no width of its own below that, so it fits a sheet in Slide Over (320).
        .frame(idealWidth: 380, minHeight: 300, idealHeight: 520)
        .background(colors.surfaceRaised)
    }

    /// The icon over the name in a tile; the icon before the name in a row at the accessibility text sizes.
    private var tileLayout: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
            : AnyLayout(VStackLayout(spacing: Tokens.Spacing.s1))
    }

    private func mirrorTitle(_ kind: String) -> String {
        switch kind {
        case "vertical": CanvasL10n.tr("Mirror: left and right")
        case "horizontal": CanvasL10n.tr("Mirror: top and bottom")
        default: CanvasL10n.tr("Mirror: four ways")
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Text(verbatim: title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: columns, alignment: .leading, spacing: Tokens.Spacing.s2) {
                content()
            }
        }
    }

    private func tile(
        icon: InkIcon, title: String, id: String, symbol: String? = nil, selected: Bool = false, action: @escaping () -> Void
    ) -> some View {
        InkTapArea {
            action()
            onDone()
        } label: {
            tileLayout {
                Group {
                    if let symbol {
                        Image(systemName: symbol).font(.system(size: 20))
                    } else {
                        InkIconView(icon: icon, size: 24)
                    }
                }
                .frame(width: 28, height: 28)
                Text(verbatim: title)
                    .font(.caption)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .center)
                    .fixedSize(horizontal: false, vertical: typeSize.isAccessibilitySize)
                    .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : nil, alignment: .leading)
            }
            .padding(.horizontal, typeSize.isAccessibilitySize ? Tokens.Spacing.s3 : 0)
            .padding(.vertical, typeSize.isAccessibilitySize ? Tokens.Spacing.s2 : 0)
            .foregroundStyle(selected ? colors.onAccentContainer : colors.onSurface)
            .frame(maxWidth: .infinity, minHeight: 68)
            .inkSelected(selected, in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous),
                         unselectedFill: colors.surface)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
