// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.display.DisplayBridge
import org.inkstead.app.display.DisplayRules

/**
 * The pressure curve (PEN-03): Settings › Pen and handwriting › Pressure. A setting of this device,
 * because every pen feels different. The core owns the curve; the canvas maps each stylus sample
 * through a lookup table of it before the core stores the stroke, so the curve changes new strokes
 * only and every device sees the same line.
 */
enum class PressureCurveChoice(val stored: String) {
    Light("light"),
    Default("default"),
    Firm("firm");

    companion object {
        fun fromName(name: String): PressureCurveChoice? = entries.firstOrNull { it.stored == name }
    }
}

object PenPressure {
    const val KEY = "pen.pressureCurve"
    private const val STEPS = 128

    @Volatile
    private var table: FloatArray = linear()

    /** Uses the stored curve ([stored] as the core writes it, null for the default). */
    fun use(stored: String?, rules: DisplayRules = DisplayBridge.rules) {
        table = table(stored, rules)
    }

    /** The curve's values at evenly spaced points from 0 to 1. */
    fun table(stored: String?, rules: DisplayRules = DisplayBridge.rules): FloatArray {
        val xy = rules.pressureCurveSamples(stored, STEPS + 1)
        if (xy.size != 2 * (STEPS + 1)) return linear()
        return FloatArray(STEPS + 1) { xy[2 * it + 1].coerceIn(0f, 1f) }
    }

    /** The card that shows as chosen; a custom curve shows none. */
    fun choice(stored: String?, rules: DisplayRules = DisplayBridge.rules): PressureCurveChoice? =
        PressureCurveChoice.fromName(rules.pressureCurveName(stored))

    /** A stylus pressure (0 to 1) through the current curve; unknown stays unknown. */
    fun map(p: Float): Float = map(table, p)

    fun map(table: FloatArray, p: Float): Float {
        if (p.isNaN() || p < 0f) return p
        val x = p.coerceAtMost(1f) * (table.size - 1)
        val i = x.toInt().coerceAtMost(table.size - 2)
        val f = x - i
        return table[i] + (table[i + 1] - table[i]) * f
    }

    private fun linear() = FloatArray(STEPS + 1) { it.toFloat() / STEPS }
}
