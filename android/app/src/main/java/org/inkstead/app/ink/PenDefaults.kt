// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

/** Default pens, widths and colors from PEN-07, PEN-08, PEN-09 and PEN-10. */
object PenDefaults {

    const val PT_PER_MM = 72f / 25.4f

    fun mm(value: Float): Float = value * PT_PER_MM

    /** The default palette (PEN-08), as "#RRGGBBAA". Same values as the `ink-*` tokens. */
    val palette: List<String> = listOf(
        "#1A1A1AFF", "#6B6B6BFF", "#1F5FBFFF", "#3FA7E0FF", "#D62828FF", "#E0559BFF",
        "#2A9D4BFF", "#7A8B2EFF", "#F07F1AFF", "#8A5A2BFF", "#7B3FB8FF", "#FFFFFFFF",
    )

    /** Highlighter colors, the `hl-*` tokens. */
    val highlighterPalette: List<String> = listOf("#FFE14DFF", "#9BE67AFF", "#FF9CCBFF", "#8CCBFFFF")

    /** The three colors shown in the tray for a pen; the pen box shows the full palette. */
    fun trayColors(tool: PenTool): List<String> = when (tool) {
        PenTool.Highlighter -> highlighterPalette.take(3)
        else -> listOf("#1A1A1AFF", "#1F5FBFFF", "#D62828FF")
    }

    fun paletteFor(tool: PenTool): List<String> =
        if (tool == PenTool.Highlighter) highlighterPalette + palette.take(4) else palette.take(8) + highlighterPalette.take(2)

    /** Width buttons in mm, as in the flow 2 pen box. The highlighter uses four times these. */
    private val penWidthsMm = listOf(0.3f, 0.5f, 0.7f, 1.0f, 1.4f)

    fun widthOptions(tool: PenTool): List<Float> =
        penWidthsMm.map { mm(if (tool == PenTool.Highlighter) it * 4f else it) }

    /** Slider range in pt: pens 0.1 to 20 mm, highlighter 1 to 30 mm. */
    fun widthRange(tool: PenTool): ClosedFloatingPointRange<Float> =
        if (tool == PenTool.Highlighter) mm(1f)..mm(30f) else mm(0.1f)..mm(20f)

    fun defaultStyle(tool: PenTool): StrokeStyle = when (tool) {
        PenTool.Ballpoint -> StrokeStyle(tool, "#1A1A1AFF", mm(0.5f))
        PenTool.Fountain -> StrokeStyle(tool, "#1F5FBFFF", mm(0.7f))
        PenTool.Pencil -> StrokeStyle(tool, "#6B6B6BFF", mm(0.6f))
        PenTool.Highlighter -> StrokeStyle(tool, "#FFE14DFF", mm(5f))
    }

    /** The six default presets of PEN-09. The core keeps its own copy; the stub uses these. */
    val presets: List<PenPreset> = listOf(
        PenPreset("pen-ballpoint-black", "Black", StrokeStyle(PenTool.Ballpoint, "#1A1A1AFF", mm(0.5f))),
        PenPreset("pen-ballpoint-blue", "Blue", StrokeStyle(PenTool.Ballpoint, "#1F5FBFFF", mm(0.5f))),
        PenPreset("pen-ballpoint-red", "Red", StrokeStyle(PenTool.Ballpoint, "#D62828FF", mm(0.5f))),
        PenPreset("pen-fountain-black", "Ink", StrokeStyle(PenTool.Fountain, "#1A1A1AFF", mm(0.7f))),
        PenPreset("pen-pencil-gray", "Sketch", StrokeStyle(PenTool.Pencil, "#6B6B6BFF", mm(0.6f))),
        PenPreset("pen-highlighter-yellow", "Mark", StrokeStyle(PenTool.Highlighter, "#FFE14DFF", mm(5f))),
    )

    const val MAX_PRESETS = 24

    /** Eraser sizes (diameter) of PEN-10: 2, 5 and 12 mm. */
    val eraserSizes: List<Float> = listOf(mm(2f), mm(5f), mm(12f))

    /** Display opacity per pen, as the core reports it in StrokeView.opacity. */
    fun opacity(tool: PenTool): Float = when (tool) {
        PenTool.Highlighter -> 0.35f
        PenTool.Pencil -> 0.9f
        else -> 1f
    }

    /** A4 portrait in pt, the default page size. */
    const val A4_WIDTH = 595.28f
    const val A4_HEIGHT = 841.89f
}
