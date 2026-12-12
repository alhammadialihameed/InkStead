// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The whiteboard page in Lumen (LumenFlags.whiteboard, A16; board ink/whiteboard.js): the notebook's Lumen chrome
// around it (title pill, glass groups, the draggable pen tray at the core's place), and on the board itself the glass
// minimap, the zoom pill and the empty board. Only the chrome is new: the canvas, its touch arbiter and the strokes
// are the notebook's own, and only what the app already does is offered (the minimap, Fit, pinch to zoom).

/// The board's zoom as a whole percentage: the board area's width over the width of the page in view.
enum LumenWhiteboardZoom {
    static func percent(areaWidth: CGFloat, viewport: CGRect) -> Int? {
        guard areaWidth > 0, viewport.width > 0 else { return nil }
        return Int((areaWidth / viewport.width * 100).rounded())
    }
}

/// What the board shows over its page: the empty board while it has no strokes, and in the lower trailing corner the
/// glass minimap above the zoom pill (board `wb-map`, `zoomCtl`). One column, so the empty board's lines sit above
/// the corner and never under it, at any text size or in landscape.
struct LumenWhiteboardOverlay: View {
    let model: NotebookEditorModel
    /// The board area's width, for the zoom.
    let areaWidth: CGFloat
    let showsMinimap: Bool

    var body: some View {
        let empty = model.strokeCount == 0
        VStack(spacing: Tokens.Spacing.s3) {
            if empty, !model.isReadOnly {
                Spacer(minLength: 0)
                LumenEmptyBoard()
                    .frame(maxWidth: .infinity)
                    .transition(.inkFade)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: Tokens.Spacing.s2) {
                // An empty board has nothing to map.
                if showsMinimap, !empty { MinimapView(model: model, lumen: true) }
                LumenWhiteboardZoomPill(model: model, areaWidth: areaWidth)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

/// The colors for text drawn on the board's page rather than on the app's surfaces. The dark theme keeps pages light
/// unless Dark pages is on, so the page, not the theme, decides: the theme's own colors when they suit its brightness,
/// else the light or dark theme's.
enum LumenBoardInk {
    static func colors(page: Color, theme: Tokens.Color) -> Tokens.Color {
        let pageIsLight = luminance(page) > 0.5
        if (luminance(theme.surface) > 0.5) == pageIsLight { return theme }
        return pageIsLight ? Tokens.light : Tokens.dark
    }

    /// The page of the board in `theme`, as the canvas draws it.
    static func page(_ theme: Tokens.Color, darkPages: Bool) -> Color {
        darkPages ? theme.pageTinted : theme.page
    }

    /// Relative luminance (WCAG 2), for contrast.
    static func luminance(_ color: Color) -> CGFloat {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        func lin(_ c: CGFloat) -> CGFloat { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    static func contrast(_ a: Color, _ b: Color) -> CGFloat {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }
}

/// The zoom pill (board `zoomCtl`): the zoom in view, and Fit the board. The board's − and + buttons and its 50, 100
/// and 200 % menu are not here: the canvas zooms by pinching only (open item, A16).
struct LumenWhiteboardZoomPill: View {
    let model: NotebookEditorModel
    let areaWidth: CGFloat

    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 44

    var body: some View {
        let percent = LumenWhiteboardZoom.percent(areaWidth: areaWidth, viewport: model.viewport)
        HStack(spacing: 0) {
            if let percent {
                Text(verbatim: "\(percent)%")
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(colors.onSurface)
                    .frame(minWidth: 52)
                    .padding(.leading, Tokens.Spacing.s2)
                    .accessibilityLabel(Text(verbatim: LumenNotebookStrings.tr("Zoom")))
                    .accessibilityValue(Text(verbatim: "\(percent)%"))
                    .accessibilityIdentifier("whiteboard.zoom")
            }
            InkTapArea {
                model.fitContent()
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.body.weight(.medium))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(verbatim: LumenNotebookStrings.tr("Fit the board")))
            .accessibilityIdentifier("canvas.fitContent")
        }
        .padding(.horizontal, 4)
        .frame(minHeight: height)
        // The raised surface under the glass: the dark theme keeps the board's page light, and the glass alone took
        // that white, so the label in the dark theme's light text was lost on it.
        .background(colors.surfaceRaised, in: Capsule())
        .lumenGlass(in: Capsule(), interactive: false)
    }
}

/// An empty board (board `empty`): the drawing, a title and what can be done here. It lets touches through to the
/// canvas.
struct LumenEmptyBoard: View {
    @Environment(\.inkColors) private var theme

    var body: some View {
        // On the page, in the page's colors: the dark theme's light text was lost on its light page.
        let ink = LumenBoardInk.colors(page: LumenBoardInk.page(theme, darkPages: AppSettings.shared.darkPages), theme: theme)
        // The app's empty state (UI-16), with the whiteboard's own symbol from New.
        InkEmptyState(systemImage: "square.dashed", title: Text(verbatim: LumenNotebookStrings.tr("An empty board")),
                      message: Text(verbatim: LumenNotebookStrings.tr("Write or draw anywhere. Pinch to zoom, drag to move around.")))
            .environment(\.inkColors, ink)
            .frame(maxWidth: 360)
            .allowsHitTesting(false)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("whiteboard.empty")
    }
}
