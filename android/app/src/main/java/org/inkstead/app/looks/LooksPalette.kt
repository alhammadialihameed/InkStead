// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.looks

import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.ui.graphics.Color
import org.inkstead.app.R

/**
 * The core's palette and symbol names mapped to this app's colors, icons and labels (M9). Unknown
 * names map to null: a folder with a color or symbol from a newer app version draws as if it had
 * none.
 */
object LooksPalette {
    /** Light and dark color of each palette name, from the shared spec. */
    private val colors: Map<String, Pair<Long, Long>> = linkedMapOf(
        "red" to (0xFFD62828 to 0xFFF06A6A),
        "orange" to (0xFFE8740F to 0xFFF59A4A),
        "yellow" to (0xFFD9A300 to 0xFFF2C94C),
        "green" to (0xFF2A9D4B to 0xFF5CC27A),
        "teal" to (0xFF14968C to 0xFF4CC4BA),
        "blue" to (0xFF1F5FBF to 0xFF6A9BEF),
        "purple" to (0xFF7B3FB8 to 0xFFA97AE0),
        "pink" to (0xFFD94690 to 0xFFEE85BA),
        "brown" to (0xFF8A5A2B to 0xFFC08A5A),
        "gray" to (0xFF6B6B6B to 0xFFA0A0A0),
    )

    private val colorLabels = mapOf(
        "red" to R.string.looks_color_red,
        "orange" to R.string.looks_color_orange,
        "yellow" to R.string.looks_color_yellow,
        "green" to R.string.looks_color_green,
        "teal" to R.string.looks_color_teal,
        "blue" to R.string.looks_color_blue,
        "purple" to R.string.looks_color_purple,
        "pink" to R.string.looks_color_pink,
        "brown" to R.string.looks_color_brown,
        "gray" to R.string.looks_color_gray,
    )

    /** Each symbol's Material icon (the closest one), as in the shared spec. */
    private val symbols: Map<String, Pair<Int, Int>> = linkedMapOf(
        "star" to (R.drawable.ic_sym_star to R.string.looks_symbol_star),
        "heart" to (R.drawable.ic_sym_heart to R.string.looks_symbol_heart),
        "book" to (R.drawable.ic_sym_book to R.string.looks_symbol_book),
        "briefcase" to (R.drawable.ic_sym_briefcase to R.string.looks_symbol_briefcase),
        "school" to (R.drawable.ic_sym_school to R.string.looks_symbol_school),
        "science" to (R.drawable.ic_sym_science to R.string.looks_symbol_science),
        "lightbulb" to (R.drawable.ic_sym_lightbulb to R.string.looks_symbol_lightbulb),
        "music" to (R.drawable.ic_sym_music to R.string.looks_symbol_music),
        "home" to (R.drawable.ic_sym_home to R.string.looks_symbol_home),
        "globe" to (R.drawable.ic_sym_globe to R.string.looks_symbol_globe),
        "calendar" to (R.drawable.ic_sym_calendar to R.string.looks_symbol_calendar),
        "pencil" to (R.drawable.ic_sym_pencil to R.string.looks_symbol_pencil),
    )

    private val coverLabels = mapOf(
        "navy-linen" to R.string.looks_cover_navy_linen,
        "forest-linen" to R.string.looks_cover_forest_linen,
        "coral-dots" to R.string.looks_cover_coral_dots,
        "sand-dots" to R.string.looks_cover_sand_dots,
        "ocean-stripes" to R.string.looks_cover_ocean_stripes,
        "plum-stripes" to R.string.looks_cover_plum_stripes,
        "slate-grid" to R.string.looks_cover_slate_grid,
        "teal-waves" to R.string.looks_cover_teal_waves,
        "amber-sun" to R.string.looks_cover_amber_sun,
        "mint-blocks" to R.string.looks_cover_mint_blocks,
        "ink-marble" to R.string.looks_cover_ink_marble,
        "kraft" to R.string.looks_cover_kraft,
    )

    /** The palette names this app can draw, in picker order. */
    val colorNames: List<String> get() = colors.keys.toList()

    /** The symbol names this app has icons for, in picker order. */
    val symbolNames: List<String> get() = symbols.keys.toList()

    /** The color of palette name [name] in the light or [dark] theme; null for none or an unknown name. */
    fun color(name: String?, dark: Boolean): Color? {
        val pair = colors[name ?: return null] ?: return null
        return Color(if (dark) pair.second else pair.first)
    }

    @StringRes
    fun colorLabel(name: String): Int? = colorLabels[name]

    /** The icon of symbol [name]; null for none or an unknown name. */
    @DrawableRes
    fun symbolIcon(name: String?): Int? = symbols[name ?: return null]?.first

    @StringRes
    fun symbolLabel(name: String): Int? = symbols[name]?.second

    /** The translated name of built-in cover [id]; null for one this app does not know. */
    @StringRes
    fun coverLabel(id: String): Int? = coverLabels[id]

    /** The icon of a folder in small places: its symbol when it has one, else the folder. */
    @DrawableRes
    fun smallFolderIcon(symbol: String?): Int = symbolIcon(symbol) ?: R.drawable.ic_folder

    /** The tile background behind a colored folder: about 15 % of the color mixed into the tile, opaque. */
    const val TILE_TINT_MIX = 0.15f
}
