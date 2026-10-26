// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import kotlin.math.roundToInt

/**
 * Chapter-level EPUB CFIs. Positions and highlights are shared as a Readium Locator in JSON
 * (the `cfi` field of EpubLocation and Highlight holds `Locator.toJSON()`, on every platform);
 * this only reads and writes plain CFIs that point at a spine item, as a fallback for values
 * written by other tools.
 */
object EpubCfi {
    /** `epubcfi(/6/14!)` for spine item 6, or `epubcfi(/6/14!/4/2/1:0)` with a partial CFI. */
    fun forSpine(index: Int, partial: String? = null): String {
        val step = (index + 1) * 2
        val rest = partial?.trim()?.removePrefix("epubcfi(")?.removeSuffix(")")?.takeIf { it.isNotEmpty() }
            ?.let { if (it.startsWith("/")) it else "/$it" }
            .orEmpty()
        return "epubcfi(/6/$step!$rest)"
    }

    /** The spine index a CFI points into, or null when it is not one. */
    fun spineIndex(cfi: String?): Int? {
        val body = cfi?.trim()?.removePrefix("epubcfi(")?.removeSuffix(")") ?: return null
        val m = Regex("^/6/(\\d+)").find(body) ?: return null
        val step = m.groupValues[1].toIntOrNull() ?: return null
        if (step < 2 || step % 2 != 0) return null
        return step / 2 - 1
    }
}

/** The status line under an EPUB (DOC-08): "Page 112 of 340 · 33%". */
object EpubProgress {
    fun percent(progression: Float): Int = (progression.coerceIn(0f, 1f) * 100).roundToInt()

    /** Readium positions count from 1. */
    fun page(position: Int?, total: Int): Int? = position?.takeIf { total > 0 }?.coerceIn(1, total)
}

/** Reader typography (DOC-08). Kept per book on this device; Q-DOC-8 keeps it out of the `.md`. */
data class ReaderSettings(
    /** 0.5 to 3.0 in steps of 0.1. */
    val fontScale: Float = 1f,
    val theme: ReaderTheme = ReaderTheme.Light,
    val font: ReaderFont = ReaderFont.Publisher,
    /** 1.2 to 2.0. */
    val lineHeight: Float? = null,
    val scroll: Boolean = false,
) {
    fun withFontStep(delta: Int): ReaderSettings {
        val tenths = (fontScale * 10).roundToInt() + delta
        return copy(fontScale = tenths.coerceIn(MIN_TENTHS, MAX_TENTHS) / 10f)
    }

    val fontPercent: Int get() = (fontScale * 100).roundToInt()

    fun encode(): String = listOf(
        "v1",
        fontPercent.toString(),
        theme.name,
        font.name,
        lineHeight?.let { (it * 100).roundToInt().toString() }.orEmpty(),
        if (scroll) "1" else "0",
    ).joinToString(";")

    companion object {
        const val MIN_TENTHS = 5
        const val MAX_TENTHS = 30
        val lineHeights = listOf(1.2f, 1.5f, 2.0f)

        /** The default follows the app theme (DOC-08 settings). */
        fun default(dark: Boolean) = ReaderSettings(theme = if (dark) ReaderTheme.Dark else ReaderTheme.Light)

        fun decode(value: String?, dark: Boolean): ReaderSettings {
            val parts = value?.split(';') ?: return default(dark)
            if (parts.size < 6 || parts[0] != "v1") return default(dark)
            return ReaderSettings(
                fontScale = ((parts[1].toIntOrNull() ?: 100) / 10).coerceIn(MIN_TENTHS, MAX_TENTHS) / 10f,
                theme = ReaderTheme.entries.firstOrNull { it.name == parts[2] } ?: if (dark) ReaderTheme.Dark else ReaderTheme.Light,
                font = ReaderFont.entries.firstOrNull { it.name == parts[3] } ?: ReaderFont.Publisher,
                lineHeight = parts[4].toIntOrNull()?.let { it / 100f }?.coerceIn(1.2f, 2f),
                scroll = parts[5] == "1",
            )
        }
    }
}

enum class ReaderTheme { Light, Sepia, Dark }

enum class ReaderFont { Publisher, Serif, Sans }
