// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// The watercolor brush (PEN-34, docs/spec/tools/watercolor.md): the paper tile the renderer
// lays the paint on, made by the core once, and the pen's Wetness and Paper texture.

extension NotebookEditorModel {
    /// The core's paper tile, fetched once; a core without the brush gives plain paper.
    var watercolorTile: InkWatercolorTile {
        if let tile = WatercolorRenderer.tile { return tile }
        let tile = libraryCanvas?.watercolorTile() ?? .flat
        let usable = tile.values.count == InkWatercolorTile.size * InkWatercolorTile.size ? tile : .flat
        WatercolorRenderer.tile = usable
        return usable
    }

    /// The watercolor pen's wetness, 0 (Dry) to 1 (Wet), kept with the pen (T4, T9).
    var watercolorWetness: Float {
        get { (penExtras[.watercolor] ?? InkPenStyle(tool: .watercolor, color: "", width: 0)).wetness }
        set { updateWatercolor { $0.wetness = min(max(newValue, 0), 1) } }
    }

    /// The paper texture of the watercolor pen.
    var watercolorTexture: Bool {
        get { (penExtras[.watercolor] ?? InkPenStyle(tool: .watercolor, color: "", width: 0)).texture }
        set { updateWatercolor { $0.texture = newValue } }
    }

    private func updateWatercolor(_ change: (inout InkPenStyle) -> Void) {
        var extras = penExtras[.watercolor] ?? InkPenStyle(styles[.watercolor] ?? Self.m4Styles()[.watercolor]!)
        change(&extras)
        penExtras[.watercolor] = extras
        activePresetID = nil
    }
}
