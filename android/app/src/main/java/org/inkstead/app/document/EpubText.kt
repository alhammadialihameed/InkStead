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

    /**
     * Reading time left from [position] to the end of [total] positions, in minutes. A Readium
     * position is about 1024 characters, some 170 words: a little under a minute of reading.
     */
    fun minutesLeft(position: Int?, total: Int): Int? {
        val p = page(position, total) ?: return null
        return ((total - p + 1).coerceAtLeast(0) * MINUTES_PER_POSITION).roundToInt()
    }

    /** Minutes for [positions] positions, for a chapter. */
    fun minutesFor(positions: Int): Int = (positions.coerceAtLeast(0) * MINUTES_PER_POSITION).roundToInt()

    /** Hours and minutes of [minutes]: 130 is (2, 10). */
    fun hoursAndMinutes(minutes: Int): Pair<Int, Int> = minutes.coerceAtLeast(0).let { it / 60 to it % 60 }

    const val MINUTES_PER_POSITION = 0.75f
}

/** Reader typography (DOC-08). Kept per book on this device; Q-DOC-8 keeps it out of the `.md`. */
data class ReaderSettings(
    /** 0.5 to 3.0 in steps of 0.1. */
    val fontScale: Float = 1f,
    /** [ReaderTheme.Auto] until the reader picks one; then the pick always wins. */
    val theme: ReaderTheme = ReaderTheme.Auto,
    val font: ReaderFont = ReaderFont.Publisher,
    /** 1.2 to 2.0. */
    val lineHeight: Float? = null,
    val scroll: Boolean = false,
    /** Page margins: 0 narrow, 1 normal, 2 wide. */
    val margins: Int = 1,
    val justify: Boolean = true,
    val hyphenate: Boolean = true,
    /** Two columns side by side on a wide page in landscape. */
    val twoColumns: Boolean = true,
) {
    fun withFontStep(delta: Int): ReaderSettings {
        val tenths = (fontScale * 10).roundToInt() + delta
        return copy(fontScale = tenths.coerceIn(MIN_TENTHS, MAX_TENTHS) / 10f)
    }

    val fontPercent: Int get() = (fontScale * 100).roundToInt()

    fun encode(): String = listOf(
        "v3",
        fontPercent.toString(),
        theme.name,
        font.name,
        lineHeight?.let { (it * 100).roundToInt().toString() }.orEmpty(),
        if (scroll) "1" else "0",
        margins.toString(),
        if (justify) "1" else "0",
        if (hyphenate) "1" else "0",
        if (twoColumns) "1" else "0",
    ).joinToString(";")

    companion object {
        const val MIN_TENTHS = 5
        const val MAX_TENTHS = 30
        val lineHeights = listOf(1.2f, 1.5f, 2.0f)

        /** A book opened for the first time, at Settings › Text size for new books ([percent]). */
        fun forNewBook(percent: Int): ReaderSettings = ReaderSettings(fontScale = percent.coerceIn(MIN_TENTHS * 10, MAX_TENTHS * 10) / 100f)

        fun decode(value: String?): ReaderSettings {
            val parts = value?.split(';') ?: return ReaderSettings()
            if (parts.size < 6 || parts[0] !in setOf("v1", "v2", "v3")) return ReaderSettings()
            val v3 = parts[0] == "v3" && parts.size >= 10
            val stored = ReaderTheme.entries.firstOrNull { it.name == parts[2] } ?: ReaderTheme.Auto
            return ReaderSettings(
                // In percent, so 115 % for new books (flow 8) stays 115 %; older values are whole tenths.
                fontScale = (parts[1].toIntOrNull() ?: 100).coerceIn(MIN_TENTHS * 10, MAX_TENTHS * 10) / 100f,
                // Builds before v2 stored the default they derived from the app theme (Light or
                // Dark) on every open, so those were never chosen: they follow the app again.
                // Sepia was never a default, so it stays.
                theme = if (parts[0] == "v1" && stored != ReaderTheme.Sepia) ReaderTheme.Auto else stored,
                font = ReaderFont.entries.firstOrNull { it.name == parts[3] } ?: ReaderFont.Publisher,
                lineHeight = parts[4].toIntOrNull()?.let { it / 100f }?.coerceIn(1.2f, 2f),
                scroll = parts[5] == "1",
                margins = if (v3) (parts[6].toIntOrNull() ?: 1).coerceIn(0, 2) else 1,
                justify = if (v3) parts[7] == "1" else true,
                hyphenate = if (v3) parts[8] == "1" else true,
                twoColumns = if (v3) parts[9] == "1" else true,
            )
        }
    }
}

/** The reader theme as picked. [Auto] ("Like the app") follows [EpubPage.resolve]. */
enum class ReaderTheme { Auto, Light, Sepia, Dark, Black }

/** "Pages in dark theme" (design/dark-pages.md): `ui.theme.darkPages`, `paper` or `tinted`. */
enum class DarkPages(val stored: String) {
    Paper("paper"),
    Tinted("tinted"),
    ;

    companion object {
        fun fromStored(value: String?): DarkPages = entries.firstOrNull { it.stored == value } ?: Paper
    }
}

/**
 * The page an EPUB is shown on, with the same values on every platform. [Tinted] is the dark
 * page of design/dark-pages.md: `page-tinted` with text at `ink-display-cap` (rule 1 for black
 * text), 11.6:1.
 */
enum class EpubPage(val background: Long?, val text: Long?) {
    Light(null, null),
    Sepia(null, null),
    Tinted(0xFF25292A, 0xFFECECEC),
    Black(0xFF000000, 0xFFFEFEFE),
    ;

    companion object {
        /**
         * A picked theme always wins; Dark is the tinted page. "Like the app" gives a white page
         * in the light theme and, in the dark theme, a white page with Paper (the default) or the
         * tinted page with Tinted (design/dark-pages.md).
         */
        fun resolve(theme: ReaderTheme, appDark: Boolean, darkPages: DarkPages): EpubPage = when (theme) {
            ReaderTheme.Light -> Light
            ReaderTheme.Sepia -> Sepia
            ReaderTheme.Dark -> Tinted
            ReaderTheme.Black -> Black
            ReaderTheme.Auto -> if (appDark && darkPages == DarkPages.Tinted) Tinted else Light
        }

        /** Highlight opacity, no blend mode: 0.38, times 0.62 on the tinted page (rule 4). */
        fun highlightAlpha(page: EpubPage): Double = if (page == Tinted) HIGHLIGHT_ALPHA * TINTED_DIM else HIGHLIGHT_ALPHA

        const val HIGHLIGHT_ALPHA = 0.38
        const val TINTED_DIM = 0.62
    }
}

/** The book's own font, or one of the reader's: serif, sans, a font for dyslexia, an Arabic face. */
enum class ReaderFont { Publisher, Serif, Sans, Dyslexia, Arabic }

/**
 * Mixed-direction books (an English paragraph in an Arabic book): every block takes its base
 * direction from its own first strong character, as `dir="auto"` would, so a full stop lands at
 * the end of an English sentence. Only `unicode-bidi` changes; `direction` on the root stays as
 * the book sets it, so the page progression of a right-to-left book is unchanged.
 */
object EpubBidi {
    val blocks = listOf(
        "p", "div", "li", "dd", "dt", "h1", "h2", "h3", "h4", "h5", "h6",
        "blockquote", "figcaption", "caption", "td", "th", "pre", "address", "summary",
    )

    val css: String = blocks.joinToString(", ") + " { unicode-bidi: plaintext; }"
}
