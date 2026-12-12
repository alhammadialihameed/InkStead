// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

extension EnvironmentValues {
    /// Where the Lumen tray's page area starts on the screen, so the grip can tell the core where the finger is in it.
    @Entry var lumenTrayAreaOrigin: CGPoint = .zero
}

// The Lumen pen tray over the page (board pen.js `tray`, `trayMini`, `zones`, `card`), behind `LumenFlags.notebook`.
//
// Pen latency and the touch arbiter (ADR 0001) stay as they are: this layer only hit-tests on the tray itself, and a
// drag starts only on the tray's grip, so every pencil and finger touch elsewhere still goes straight to the canvas.

/// The layer over the page area that holds the pen tray in its dock, the drop zones while it is dragged, and the pen
/// card that grows out of it. Positions are the screen's (left is left in Arabic too); what is inside the tray keeps
/// the app's direction.
struct LumenTrayLayer: View {
    @Bindable var model: NotebookEditorModel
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
    @State private var cardSize: CGSize = .zero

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
                        LumenTrayMini(model: model, dock: visibleDock, compact: isCompact) {
                            withAnimation(InkMotion.lumen(Tokens.Motion.quick)) { tray.folded = false }
                        }
                    } else {
                        LumenPenTray(model: model, tray: tray, dock: visibleDock, isCompact: isCompact, area: area, margin: margin)
                            .frame(maxWidth: tray.dock.isVertical ? nil : limit)
                    }
                }
                .environment(\.layoutDirection, appDirection)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { tray.measured($0) }
                .position(tray.centre(area: area, margin: margin))
                // Clear of the inspector: a layout offset only, the kept position stays. A jump with Reduce Motion.
                .offset(x: shift)
                .transaction(value: shift) { if InkMotion.isReduced { $0.animation = nil } }
                if let fan = tray.fan {
                    LumenToolFan(model: model, layout: fan, hover: tray.hover)
                }
                if model.showsPenBox, !isCompact, !tray.folded {
                    penCard(area, shift: shift)
                }
            }
            .frame(width: area.width, height: area.height, alignment: .topLeading)
            .environment(\.lumenTrayAreaOrigin, geo.frame(in: .global).origin)
        }
        // The screen's left and right (UI-06): the positions don't mirror; the tray's own contents do.
        .environment(\.layoutDirection, .leftToRight)
        .inkAnimation(Self.card, value: model.showsPenBox)
        .onChange(of: tray.dock) { _, _ in Tips.shared.dismiss(.penSettings) }
        .onChange(of: tray.folded) { _, folded in if folded { model.showsPenBox = false; Tips.shared.dismiss(.penSettings) } }
        .sheet(isPresented: Binding(get: { isCompact && model.showsPenBox },
                                    set: { if !$0 { model.showsPenBox = false } })) {
            LumenPenCard(model: model, tray: tray, compact: true)
                .inkThemed()
                .presentationDetents([.medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
    }

    /// The pen card's motion: it grows out of the tray in `long` (260 ms), and shrinks back the same way.
    static let card = Tokens.Motion.Named.tween(duration: Tokens.Motion.long, curve: Tokens.Motion.easeOut, exit: Tokens.Motion.easeIn)

    // MARK: Drop zones

    /// The four edges a dragged tray can dock to; the one it would land in now in the tint (board pen.js `zones`).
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

    // MARK: The pen card

    /// The pen box as a card beside the tray: above a bottom or floating tray, under a top one, beside a side one.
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

    private func penCard(_ area: CGSize, shift: CGFloat) -> some View {
        let base = tray.centre(area: area, margin: margin)
        let centre = CGPoint(x: base.x + shift, y: base.y)
        let traySize = tray.traySize
        let gap: CGFloat = Tokens.Spacing.s3
        let card = cardSize == .zero ? CGSize(width: 360, height: 300) : cardSize
        let x: CGFloat, y: CGFloat, anchor: UnitPoint
        switch visibleDock {
        case .top:
            x = centre.x; y = centre.y + traySize.height / 2 + gap + card.height / 2; anchor = .top
        case .left:
            x = centre.x + traySize.width / 2 + gap + card.width / 2; y = centre.y; anchor = .leading
        case .right:
            x = centre.x - traySize.width / 2 - gap - card.width / 2; y = centre.y; anchor = .trailing
        case .bottom, .floating:
            x = centre.x; y = centre.y - traySize.height / 2 - gap - card.height / 2; anchor = .bottom
        }
        // Whole on the page area.
        let clampedX = min(max(x, margin + card.width / 2), max(margin + card.width / 2, area.width - margin - card.width / 2))
        let clampedY = min(max(y, margin + card.height / 2), max(margin + card.height / 2, area.height - margin - card.height / 2))
        return LumenPenCard(model: model, tray: tray, compact: false)
            .frame(maxWidth: min(360, area.width - 2 * margin), maxHeight: max(44, area.height - (visibleDock.isVertical ? 0 : traySize.height + gap) - margin * 2))
            .shadow(color: .black.opacity(DisplaySettings.shared.eink ? 0 : 0.14), radius: 16, y: 10)
            .environment(\.layoutDirection, appDirection)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { cardSize = $0 }
            .position(x: clampedX, y: clampedY)
            .transition(.inkPop(anchor: anchor))
    }
}

/// The tray itself (board pen.js `tray`): the grip, then the tools and colors, on Liquid Glass (the solid token with
/// its edge on iOS 18, with Reduce Transparency, Increase Contrast and in e-ink mode), with a shadow except in e-ink.
struct LumenPenTray: View {
    @Bindable var model: NotebookEditorModel
    let tray: LumenTrayState
    let dock: LumenTrayDock
    let isCompact: Bool
    let area: CGSize
    let margin: CGFloat

    @Environment(\.inkEInk) private var eink

    @Environment(\.inkColors) private var colors

    private var vertical: Bool { tray.dock.isVertical }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: isCompact ? 28 : 30, style: .continuous)
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            LumenTrayGrip(tray: tray, vertical: vertical, isCompact: isCompact, area: area, margin: margin)
            content
        }
        .padding(vertical ? .vertical : .horizontal, vertical ? (isCompact ? 10 : 12) : (isCompact ? 4 : 8))
        .clipShape(shape)
        .lumenGlass(in: shape, interactive: false)
        .shadow(color: .black.opacity(eink ? 0 : (tray.isDragging ? 0.28 : 0.12)), radius: tray.isDragging ? 30 : 18,
                y: tray.isDragging ? 16 : 10)
        .scaleEffect(tray.isDragging ? 1.03 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: LumenNotebookStrings.tr("Pen tray")))
        // Where it is: "Pen tray docked on the left".
        .accessibilityValue(Text(verbatim: tray.dock.landedText))
        .accessibilityIdentifier("lumen.tray")
    }

    @ViewBuilder private var content: some View {
        LumenToolRow(model: model, tray: tray, compact: isCompact, dock: dock, area: area)
            .tipAnchor(InkTip.penSettings.anchorID)
    }
}

/// The tray's handle (board pen.js `pen-grip`): the only place a drag moves the tray, so a pencil or finger on the
/// page or on a tool never does. Drag to dock or float it; tap to fold it into its active tool.
struct LumenTrayGrip: View {
    let tray: LumenTrayState
    let vertical: Bool
    let isCompact: Bool
    let area: CGSize
    let margin: CGFloat

    @Environment(\.inkColors) private var colors
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.lumenTrayAreaOrigin) private var areaOrigin

    private func finger(_ global: CGPoint) -> CGPoint {
        CGPoint(x: global.x - areaOrigin.x, y: global.y - areaOrigin.y)
    }

    var body: some View {
        let long: CGFloat = 22, thin: CGFloat = 5
        let size = Tokens.Size.hitTarget
        Capsule()
            .fill(contrast == .increased ? colors.onSurface : TrayDockTokens.grip(colors))
            .frame(width: vertical ? long : thin, height: vertical ? thin : long)
            // A fixed strip across the tray, 44 pt long, that takes the touch. Not stretched to the tray's thickness:
            // a stretching grip and the tools' scroll view would size each other without end.
            .frame(width: vertical ? Tokens.Size.hitTarget : size, height: vertical ? size : Tokens.Size.hitTarget)
            .contentShape(Rectangle())
            .gesture(
                // In the screen's points, less the page area's corner: the finger in the page area, left to right
                // whatever the language.
                DragGesture(minimumDistance: 6, coordinateSpace: .global)
                    .onChanged { value in
                        tray.dragged(by: value.translation, finger: finger(value.location), area: area)
                    }
                    .onEnded { value in
                        land(at: finger(value.location), velocity: value.velocity)
                    }
            )
            .onTapGesture {
                withAnimation(InkMotion.lumen(Tokens.Motion.quick)) { tray.folded = true }
            }
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: LumenNotebookStrings.tr("Pen tray handle")))
            .accessibilityHint(Text(verbatim: LumenNotebookStrings.tr("Drag to move the tray. Double-tap to fold it.")))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { withAnimation(InkMotion.lumen(Tokens.Motion.quick)) { tray.folded = true } }
            .accessibilityAction(named: Text(verbatim: LumenNotebookStrings.tr("Dock at the bottom"))) { place(.bottom) }
            .accessibilityAction(named: Text(verbatim: LumenNotebookStrings.tr("Dock at the top"))) { place(.top) }
            .accessibilityAction(named: Text(verbatim: LumenNotebookStrings.tr("Dock on the left"))) { place(.left) }
            .accessibilityAction(named: Text(verbatim: LumenNotebookStrings.tr("Dock on the right"))) { place(.right) }
            .accessibilityIdentifier("lumen.tray.grip")
    }

    /// Let go: the core says where; the tray springs there with the release velocity (standard), or jumps with
    /// Reduce Motion and in e-ink mode. A selection haptic when it docks, in every mode.
    private func land(at finger: CGPoint, velocity: CGSize) {
        let from = tray.centre(area: area, margin: margin)
        let turns = LumenTraySnap.landing(centre: finger, area: area, tray: tray.traySize).isVertical != tray.dock.isVertical
        // A tray that turns (a row becoming a side rail, or back) changes shape at once: its tools sit in a scroll view
        // that UIKit draws, and a scroll view swapped in during an animated move is left where the move began.
        let motion = turns ? nil : Self.landing(from: from, finger: finger, velocity: velocity, area: area, margin: margin, tray: tray)
        var landing = LumenTrayDock.bottom
        withAnimation(InkMotion.lumenMode == .full ? motion : nil) {
            landing = tray.drop(finger: finger, area: area)
        }
        if !landing.isFloating { UISelectionFeedbackGenerator().selectionChanged() }
        UIAccessibility.post(notification: .announcement, argument: landing.landedText)
    }

    private func place(_ dock: LumenTrayDock) {
        let turns = dock.isVertical != tray.dock.isVertical
        withAnimation(InkMotion.lumenMode == .full && !turns ? Tokens.Motion.springStandard.animation : nil) { tray.place(dock) }
        UISelectionFeedbackGenerator().selectionChanged()
        UIAccessibility.post(notification: .announcement, argument: dock.landedText)
    }

    /// The standard spring, started at the speed the grip was let go at toward where the tray lands; nil (a jump)
    /// with Reduce Motion and in e-ink mode.
    @MainActor
    static func landing(from: CGPoint, finger: CGPoint, velocity: CGSize, area: CGSize, margin: CGFloat,
                       tray: LumenTrayState) -> Animation? {
        guard InkMotion.lumenMode == .full else { return nil }
        let target = LumenTrayLayout.centre(
            of: LumenTraySnap.landing(centre: finger, area: area, tray: tray.traySize), area: area, tray: tray.traySize, margin: margin)
        let distance = hypot(target.x - from.x, target.y - from.y)
        let spring = Tokens.Motion.springStandard
        let stiffness = pow(2 * .pi / spring.response, 2)
        let damping = 4 * .pi * spring.dampingFraction / spring.response
        return .interpolatingSpring(mass: 1, stiffness: stiffness, damping: damping,
                                    initialVelocity: startSpeed(velocity: velocity, from: from, to: target))
    }

    /// The release speed toward where the tray lands, as a share of that way per second (SwiftUI's unit), at most 8:
    /// a flick's last touch can report thousands of points a second, which would throw the tray off the screen.
    static func startSpeed(velocity: CGSize, from: CGPoint, to target: CGPoint) -> CGFloat {
        let dx = target.x - from.x, dy = target.y - from.y
        let squared = dx * dx + dy * dy
        guard squared > 1 else { return 0 }
        let along = (velocity.width * dx + velocity.height * dy) / squared
        return min(max(along, -8), 8)
    }
}

/// The folded tray (board pen.js `trayMini`): the active tool alone on glass, at the same dock. A tap brings the tray
/// back.
struct LumenTrayMini: View {
    let model: NotebookEditorModel
    let dock: LumenTrayDock
    let compact: Bool
    let action: () -> Void

    @Environment(\.inkEInk) private var eink
    var body: some View {
        let length: CGFloat = compact ? 58 : 64
        let shape = RoundedRectangle(cornerRadius: compact ? 28 : 30)
        InkTapArea(action: action) {
            Group {
                if let glyph = TrayGlyph(Self.icon(model.tool)) {
                    LumenDockTool(glyph: glyph, ink: InkColor(hex: InkColor.opaque(model.activeStyleValue.color))?.color ?? .black,
                                  dock: dock, compact: compact, selected: true)
                } else {
                    InkIconView(icon: Self.icon(model.tool), size: 26).frame(width: 44, height: 44)
                }
            }
            .frame(width: dock.isVertical ? nil : length, height: dock.isVertical ? length : nil)
            .contentShape(shape)
        }
        .clipShape(shape)
        .lumenGlass(in: shape)
        .shadow(color: .black.opacity(eink ? 0 : 0.12), radius: 14, y: 8)
        .accessibilityLabel(Text(verbatim: LumenNotebookStrings.tr("Show the pen tray")))
        .accessibilityIdentifier("lumen.tray.mini")
    }

    static func icon(_ tool: EditorTool) -> InkIcon {
        switch tool {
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
}
