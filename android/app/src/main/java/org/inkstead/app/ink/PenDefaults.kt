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
        PenTool.Tape -> tapePalette.take(3)
        else -> listOf("#1A1A1AFF", "#1F5FBFFF", "#D62828FF")
    }

    fun paletteFor(tool: PenTool): List<String> = when (tool) {
        PenTool.Highlighter -> highlighterPalette + palette.take(4)
        PenTool.Tape -> tapePalette
        else -> palette.take(8) + highlighterPalette.take(2)
    }

    /** Twelve tape colors (PEN-22), soft yellow first. */
    val tapePalette: List<String> = listOf(
        "#F6E27AFF", "#F4B183FF", "#F49AC1FF", "#B9A3E3FF", "#8FC1E9FF", "#8ED1C6FF",
        "#A9D18EFF", "#D9D9D9FF", "#7F7F7FFF", "#E2C29FFF", "#FFFFFFFF", "#3B4A4CFF",
    )

    /** Tape patterns (PEN-22), drawn from the same small vector patterns everywhere. */
    val tapePatterns: List<String> = listOf("solid", "stripes", "dots", "checks", "washi")

    /** The twelve preset tape widths from 3 to 30 mm (PEN-22). */
    val tapeWidths: List<Float> = listOf(3f, 4f, 5f, 6f, 8f, 10f, 12f, 15f, 18f, 22f, 26f, 30f).map { mm(it) }

    /**
     * The three width steps of every platform, in mm (the owner chose three steps on 2026-11-24): 0.3, 0.5 and 1.0, as
     * on the width-picker page. Other widths come from the Width slider (long press, 0.1 to 20 mm).
     */
    private val widthStepsMm = listOf(0.3f, 0.5f, 1.0f)

    /**
     * The pen's three widths, thin to thick: the steps, times 4 for the highlighter and 8 for watercolor (its default
     * stays 14 mm), times 3 for the broad pens; tape keeps its own three.
     */
    fun widthOptions(tool: PenTool): List<Float> = when (tool) {
        PenTool.Tape -> listOf(5f, 8f, 12f)
        PenTool.Highlighter -> widthStepsMm.map { it * 4f }
        PenTool.Watercolor -> widthStepsMm.map { it * 8f }
        PenTool.Calligraphy, PenTool.Brush, PenTool.SoftPaint -> widthStepsMm.map { it * 3f }
        else -> widthStepsMm
    }.map { mm(it) }

    /** Slider range in pt: pens 0.1 to 20 mm, highlighter 1 to 30 mm, tape 3 to 30 mm. */
    fun widthRange(tool: PenTool): ClosedFloatingPointRange<Float> = when (tool) {
        PenTool.Highlighter -> mm(1f)..mm(30f)
        PenTool.Tape -> mm(3f)..mm(30f)
        else -> mm(0.1f)..mm(20f)
    }

    fun defaultStyle(tool: PenTool): StrokeStyle = when (tool) {
        PenTool.Ballpoint -> StrokeStyle(tool, "#1A1A1AFF", mm(0.5f))
        PenTool.Fountain -> StrokeStyle(tool, "#1F5FBFFF", mm(0.7f))
        PenTool.Pencil -> StrokeStyle(tool, "#6B6B6BFF", mm(0.6f))
        PenTool.Highlighter -> StrokeStyle(tool, "#FFE14DFF", mm(5f))
        PenTool.Calligraphy -> StrokeStyle(tool, "#1A1A1AFF", mm(2f))
        PenTool.SoftPaint -> StrokeStyle(tool, "#3FA7E0FF", mm(4f))
        PenTool.Brush -> StrokeStyle(tool, "#1A1A1AFF", mm(1.5f))
        PenTool.Tape -> StrokeStyle(tool, "#F6E27AFF", mm(8f))
        PenTool.Watercolor -> StrokeStyle(tool, "#1F5FBFFF", mm(14f))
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
        PenTool.SoftPaint -> 0.7f
        // The body of a watercolor stroke, as the core reports it; the full paint is drawn from WatercolorPaint.
        PenTool.Watercolor -> 0.36f
        else -> 1f
    }

    /** A4 portrait in pt, the default page size. */
    const val A4_WIDTH = 595.28f
    const val A4_HEIGHT = 841.89f
}
