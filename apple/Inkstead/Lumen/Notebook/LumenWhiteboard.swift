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

/// The board's lower trailing corner: the glass minimap above the zoom pill (board `wb-map`, `zoomCtl`).
struct LumenWhiteboardCorner: View {
    let model: NotebookEditorModel
    /// The board area's width, for the zoom.
    let areaWidth: CGFloat
    let showsMinimap: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: Tokens.Spacing.s2) {
            if showsMinimap { MinimapView(model: model, lumen: true) }
            LumenWhiteboardZoomPill(model: model, areaWidth: areaWidth)
        }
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
        .background(colors.surfaceRaised.opacity(0.9), in: Capsule())
        .lumenGlass(in: Capsule(), interactive: false)
    }
}

/// An empty board (board `empty`): the drawing, a title and what can be done here. It lets touches through to the
/// canvas.
struct LumenEmptyBoard: View {
    var body: some View {
        // The app's empty state (UI-16), with the whiteboard's own symbol from New.
        InkEmptyState(systemImage: "square.dashed", title: Text(verbatim: LumenNotebookStrings.tr("An empty board")),
                      message: Text(verbatim: LumenNotebookStrings.tr("Write or draw anywhere. Pinch to zoom, drag to move around.")))
            .frame(maxWidth: 360)
            .allowsHitTesting(false)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("whiteboard.empty")
    }
}
