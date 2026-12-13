// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Floating parts of the editor for the M4 tools: the whiteboard minimap, the
// squeeze palette, the read mode bar and the planner's Today button.

// MARK: - Minimap (PAG-13)

/// The whole whiteboard small, with the visible part marked. Tap or drag to
/// move there. It sits at the trailing bottom corner, so at the bottom left in
/// a right-to-left layout.
struct MinimapView: View {
    let model: NotebookEditorModel
    /// Lumen (LumenFlags.whiteboard): a padded map with a tinted viewport edge when content is offscreen;
    /// Fit moves to the zoom pill.
    var lumen = false
    var mapWidth: CGFloat = 180

    @State private var image: UIImage?
    @State private var box: CGRect = .zero
    /// The area shown while a finger drags the view, so it stays under the finger.
    @State private var dragWorld: CGRect?
    @Environment(\.inkColors) private var colors

    private var size: CGSize {
        lumen ? CGSize(width: mapWidth, height: mapWidth * 117 / 180) : CGSize(width: 180, height: 120)
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: Tokens.Spacing.s1) {
            ZStack(alignment: .topLeading) {
                // The page as the canvas shows it, in either theme (#187); the
                // core draws the ink and object outlines.
                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                    .fill(NotebookPageLook.page(colors, darkPages: AppSettings.shared.darkPages))
                if let image, !box.isEmpty {
                    // The core's minimap covers the content box only; place it
                    // where that box sits in the world, next to the viewport.
                    let content = mapped(box)
                    Image(uiImage: image)
                        .resizable()
                        .frame(width: max(1, content.width), height: max(1, content.height))
                        .offset(x: content.minX, y: content.minY)
                }
                if !lumen || (!box.isEmpty && !model.viewport.contains(box)) {
                    let view = viewportRect
                    RoundedRectangle(cornerRadius: lumen ? 3 : 0, style: .continuous)
                        .strokeBorder(lumen ? colors.tint : colors.accent, lineWidth: 1.5)
                        .frame(width: max(6, view.width), height: max(6, view.height))
                        .offset(x: view.minX, y: view.minY)
                }
            }
            // The board, as it is: the minimap never mirrors in Arabic (its offsets are the board's own x).
            .environment(\.layoutDirection, .leftToRight)
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(colors.outline, lineWidth: 1)) // outline-ok: the minimap's frame, a picture
            // Lumen: on its own card, 8 from its edge (board `wb-map`).
            .padding(lumen ? 8 : 0)
            .modifier(LumenMinimapCard(isOn: lumen))
            .contentShape(Rectangle())
            // Tap to go somewhere, or drag the outlined view along (#187).
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if dragWorld == nil { dragWorld = world }
                    jump(to: value.location, animated: false)
                }
                .onEnded { value in
                    jump(to: value.location, animated: value.translation == .zero)
                    dragWorld = nil
                })
            .accessibilityElement()
            .accessibilityLabel(CanvasL10n.tr("Minimap"))
            .accessibilityIdentifier("canvas.minimap")
            .modifier(LumenMapAccess(isOn: lumen, fit: model.fitContent))

            if !lumen {
                InkTapArea {
                    model.fitContent()
                } label: {
                    Label { Text(canvas: "Fit content") } icon: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, Tokens.Spacing.s3)
                        .frame(minHeight: 32)
                        .background(Capsule().fill(colors.surfaceRaised))
                        .overlay(Capsule().strokeBorder(colors.outlineStrong, lineWidth: 1))
                }
                .accessibilityIdentifier("canvas.fitContent")
            }
        }
        .task(id: model.strokeCount) { refresh() }
        .onChange(of: size) { if lumen { refresh() } }
        .onChange(of: lumen ? model.boardMarkers : []) { refresh() }
        .onChange(of: lumen ? model.layers : []) { refresh() }
        .onChange(of: lumen ? model.currentPage?.id : nil) { refresh() }
    }

    /// The content box plus the viewport, mapped into the minimap.
    private var world: CGRect {
        if let dragWorld { return dragWorld }
        let content = box.isEmpty ? model.viewport : box.union(model.viewport)
        return content.isEmpty ? CGRect(x: -500, y: -500, width: 1000, height: 1000) : content.insetBy(dx: -content.width * 0.05, dy: -content.height * 0.05)
    }

    private var scale: CGFloat {
        min(size.width / max(world.width, 1), size.height / max(world.height, 1))
    }

    private var viewportRect: CGRect { mapped(model.viewport) }

    /// A rectangle in page space, in minimap points.
    private func mapped(_ rect: CGRect) -> CGRect {
        let w = world
        let s = scale
        let inset = CGPoint(x: (size.width - w.width * s) / 2, y: (size.height - w.height * s) / 2)
        return CGRect(x: inset.x + (rect.minX - w.minX) * s, y: inset.y + (rect.minY - w.minY) * s, width: rect.width * s, height: rect.height * s)
    }

    private func jump(to point: CGPoint, animated: Bool = true) {
        let w = world
        let s = scale
        let inset = CGPoint(x: (size.width - w.width * s) / 2, y: (size.height - w.height * s) / 2)
        let padding: CGFloat = lumen ? 8 : 0
        let page = CGPoint(x: w.minX + (point.x - padding - inset.x) / s, y: w.minY + (point.y - padding - inset.y) / s)
        model.centerWhiteboard(on: page, animated: animated && (!lumen || (!InkMotion.isOff && !InkMotion.isReduced)))
    }

    private func refresh() {
        box = (try? model.board?.contentBounds()) ?? .zero
        if box.isNull { box = .zero }
        guard let text = model.minimapSVG(), let svg = SVGImage(text) else {
            image = nil
            return
        }
        if box.isEmpty { box = svg.viewBox }
        // Rendered with the content's own aspect, so it is not stretched when placed.
        let fit = min(size.width / max(svg.viewBox.width, 1), size.height / max(svg.viewBox.height, 1))
        let target = CGSize(width: max(1, svg.viewBox.width * fit), height: max(1, svg.viewBox.height * fit))
        let base = svg.image(size: target, background: .clear)
        guard lumen, !box.isEmpty, model.boardMarkers.contains(where: { $0.paper != nil }) else {
            image = base
            return
        }
        // The core SVG starts at (0,0), even for negative board coordinates.
        // Tint the notes underneath its objects and ink once, never during a pan.
        let hidden = Set(model.layers.filter { !$0.isShown }.map(\.id))
        image = UIGraphicsImageRenderer(size: target).image { context in
            for marker in model.boardMarkers where !hidden.contains(marker.layer) {
                guard let paper = marker.paper, let ink = InkColor(hex: paper) else { continue }
                let rect = marker.rect.offsetBy(dx: -box.minX, dy: -box.minY)
                    .applying(CGAffineTransform(scaleX: target.width / box.width, y: target.height / box.height))
                context.cgContext.setFillColor(ink.cgColor)
                context.cgContext.fill(rect)
            }
            base.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

private struct LumenMapAccess: ViewModifier {
    let isOn: Bool
    let fit: () -> Void

    func body(content: Content) -> some View {
        if isOn {
            content.accessibilityAddTraits(.isButton)
                .accessibilityHint(Text(verbatim: LumenNotebookStrings.tr("Fit the board")))
                .accessibilityAction { fit() }
        } else {
            content
        }
    }
}

/// The Lumen minimap uses a stationary surface over the moving board.
private struct LumenMinimapCard: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if isOn {
            content.modifier(LumenWritingSurface(shape: RoundedRectangle(cornerRadius: 16, style: .continuous)))
        } else {
            content
        }
    }
}

// MARK: - Squeeze palette (PEN-06)

/// What a Pencil Pro squeeze opens next to the pen: tools and colors.
struct SqueezePalette: View {
    @Bindable var model: NotebookEditorModel
    @Environment(\.inkColors) private var colors
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: Tokens.Spacing.s2) {
            HStack(spacing: Tokens.Spacing.s1) {
                ForEach(InkTool.allCases) { pen in
                    tool(InkIcon.forTool(pen), pen.name, .pen(pen))
                }
                tool(.eraser, L10n.tr("Eraser"), .eraser)
                tool(.lasso, L10n.tr("Lasso"), .lasso)
                tool(.laser, CanvasL10n.tr("Laser"), .laser)
            }
            if let pen = model.tool.pen {
                HStack(spacing: Tokens.Spacing.s1) {
                    ForEach(InkPalette.quickColors(for: pen)) { entry in
                        ColorSwatch(entry: entry, isSelected: InkColor.opaque(model.styles[pen]?.color ?? "") == entry.hex, size: 24) {
                            model.setColor(entry.hex)
                            model.showsSqueezePalette = false
                        }
                    }
                }
            }
        }
        .padding(Tokens.Spacing.s2)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.xl, style: .continuous)
                .fill(colors.surfaceRaised)
                .shadow(color: .black.opacity(0.16), radius: 18, y: 8)
        )
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.xl, style: .continuous).strokeBorder(colors.outline, lineWidth: 1)) // outline-ok: the squeeze palette's container
        .accessibilityIdentifier("canvas.squeezePalette")
    }

    private func tool(_ icon: InkIcon, _ label: String, _ value: EditorTool) -> some View {
        InkTapArea {
            model.selectTool(value)
            model.showsSqueezePalette = false
        } label: {
            InkIconView(icon: icon, size: 22)
                .foregroundStyle(model.tool == value ? colors.onAccentContainer : colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .inkSelected(model.tool == value, in: Circle())
        }
        .accessibilityLabel(label)
    }
}

// MARK: - Read mode (PAG-20)

struct ReadModeBar: View {
    @Bindable var model: NotebookEditorModel
    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: model.currentPage?.locked == true ? "lock.fill" : "book")
            Text(verbatim: model.currentPage?.locked == true && !model.readMode ? CanvasL10n.tr("This page is locked") : CanvasL10n.tr("Read mode"))
                .font(.subheadline.weight(.medium))
            InkTapArea {
                if model.readMode {
                    model.setReadMode(false)
                } else {
                    model.togglePageLock()
                }
            } label: {
                Text(verbatim: model.readMode ? CanvasL10n.tr("Edit") : CanvasL10n.tr("Unlock"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    .frame(minHeight: Tokens.Size.hitTarget)
            }
            .accessibilityIdentifier("readMode.edit")
        }
        .foregroundStyle(colors.onSurface)
        .padding(.horizontal, Tokens.Spacing.s4)
        .background(Capsule().fill(colors.surfaceRaised).shadow(color: .black.opacity(0.10), radius: 14, y: 6))
        .overlay(Capsule().strokeBorder(colors.outline, lineWidth: 1)) // outline-ok: the read-mode bar's container
    }
}

// MARK: - Planner (PAG-22)

struct PlannerTodayButton: View {
    let model: NotebookEditorModel
    @Environment(\.inkColors) private var colors

    var body: some View {
        InkTapArea(action: model.goToToday) {
            Label { Text(canvas: "Today") } icon: { Image(systemName: "calendar") }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, Tokens.Spacing.s3)
                .frame(minHeight: 36)
                .background(Capsule().fill(colors.surfaceRaised))
                .overlay(Capsule().strokeBorder(colors.outlineStrong, lineWidth: 1))
        }
        .accessibilityIdentifier("planner.today")
    }
}
