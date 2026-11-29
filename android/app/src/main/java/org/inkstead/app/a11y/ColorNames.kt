// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.a11y

import androidx.annotation.StringRes
import org.inkstead.app.R

/**
 * Pen colors read as names, not hex codes (UI-20 item 12): a palette color by its own name, any
 * other color by the closest one in the fixed list.
 */
object ColorNames {
    private val named: List<Pair<Int, Int>> = listOf(
        0x1A1A1A to R.string.a11y_color_black,
        0x6B6B6B to R.string.a11y_color_gray,
        0x1F5FBF to R.string.a11y_color_blue,
        0x3FA7E0 to R.string.a11y_color_light_blue,
        0xD62828 to R.string.a11y_color_red,
        0xE0559B to R.string.a11y_color_pink,
        0x2A9D4B to R.string.a11y_color_green,
        0x7A8B2E to R.string.a11y_color_olive,
        0xF07F1A to R.string.a11y_color_orange,
        0x8A5A2B to R.string.a11y_color_brown,
        0x7B3FB8 to R.string.a11y_color_purple,
        0xFFFFFF to R.string.a11y_color_white,
        0xFFE14D to R.string.a11y_color_yellow,
        0x9BE67A to R.string.a11y_color_light_green,
        0xFF9CCB to R.string.a11y_color_light_pink,
        0x8CCBFF to R.string.a11y_color_light_blue,
        // Colors for color blindness (Okabe-Ito, flow 8).
        0x0072B2 to R.string.a11y_color_blue,
        0xD55E00 to R.string.a11y_color_vermilion,
        0x009E73 to R.string.a11y_color_bluish_green,
        0xE69F00 to R.string.a11y_color_orange,
        0x56B4E9 to R.string.a11y_color_sky_blue,
        0xCC79A7 to R.string.a11y_color_reddish_purple,
        0xF0E442 to R.string.a11y_color_yellow,
    )

    /** The name of `#RRGGBB` or `#RRGGBBAA`; the closest named color for any other. */
    @StringRes
    fun of(hex: String): Int {
        val rgb = hex.removePrefix("#").take(6).toIntOrNull(16) ?: return R.string.a11y_color_black
        return named.minBy { (c, _) -> distance(c, rgb) }.second
    }

    private fun distance(a: Int, b: Int): Int {
        fun ch(c: Int, shift: Int) = (c shr shift) and 0xFF
        val dr = ch(a, 16) - ch(b, 16)
        val dg = ch(a, 8) - ch(b, 8)
        val db = ch(a, 0) - ch(b, 0)
        // Weighted for the eye: green counts most, blue least.
        return 2 * dr * dr + 4 * dg * dg + 3 * db * db
    }
}
