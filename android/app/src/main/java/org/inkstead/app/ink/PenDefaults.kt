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

    /**
     * Settings › Accessibility › Colors for color blindness (owner-kept rows, flow 8; spec 09 UI-22 item 4,
     * `a11y.colorblindPalette`): the pen box and the tray offer [colorBlindPalette] instead, set from the app's settings.
     * Strokes keep the colors they were written in.
     */
    @Volatile
    var colorBlind = false

    /** Pens for color blindness, from the Okabe-Ito palette: told apart under deuteranopia, protanopia and tritanopia. */
    val colorBlindPalette: List<String> = listOf(
        "#1A1A1AFF", "#0072B2FF", "#D55E00FF", "#009E73FF", "#E69F00FF", "#56B4E9FF", "#CC79A7FF", "#6B6B6BFF",
    )

    /** Highlighters for color blindness, Okabe-Ito's light colors. */
    val colorBlindHighlighters: List<String> = listOf("#F0E442FF", "#56B4E9FF", "#E69F00FF", "#CC79A7FF")

    private val pens get() = if (colorBlind) colorBlindPalette else palette
    private val highlighters get() = if (colorBlind) colorBlindHighlighters else highlighterPalette

    /** The three colors shown in the tray for a pen; the pen box shows the full palette. */
    fun trayColors(tool: PenTool): List<String> = when (tool) {
        PenTool.Highlighter -> highlighters.take(3)
        PenTool.Tape -> tapePalette.take(3)
        else -> if (colorBlind) colorBlindPalette.take(3) else listOf("#1A1A1AFF", "#1F5FBFFF", "#D62828FF")
    }

    fun paletteFor(tool: PenTool): List<String> = when (tool) {
        PenTool.Highlighter -> highlighters + pens.take(4)
        PenTool.Tape -> tapePalette
        else -> pens.take(8) + highlighters.take(2)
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
     * The pen's three widths, thin to thick, with its default in the middle (width-picker.json: three quick widths;
     * the owner chose three steps on 2026-11-24). Any other width comes from the Width slider.
     */
    fun widthOptions(tool: PenTool): List<Float> = when (tool) {
        PenTool.Ballpoint -> listOf(0.3f, 0.5f, 1.0f)
        PenTool.Fountain -> listOf(0.5f, 0.7f, 1.4f)
        PenTool.Pencil -> listOf(0.3f, 0.6f, 1.2f)
        PenTool.Highlighter -> listOf(3f, 5f, 8f)
        PenTool.Calligraphy -> listOf(1f, 2f, 4f)
        PenTool.SoftPaint -> listOf(2f, 4f, 8f)
        PenTool.Brush -> listOf(0.8f, 1.5f, 3f)
        PenTool.Tape -> listOf(5f, 8f, 12f)
        // A broad brush (PEN-34): 14 mm on the design.
        PenTool.Watercolor -> listOf(8f, 14f, 20f)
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
