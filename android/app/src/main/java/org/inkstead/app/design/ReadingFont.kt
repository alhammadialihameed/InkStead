// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.design

import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import org.inkstead.app.R

/**
 * Inkstead Text, the bundled reading font (Literata with the Arabic of Markazi Text). Used for
 * document titles, Markdown and the reader; the interface keeps the system font.
 * See design/fonts/README.md.
 */
val ReadingFont = FontFamily(
    Font(R.font.inkstead_text_regular, FontWeight.Normal),
    Font(R.font.inkstead_text_italic, FontWeight.Normal, FontStyle.Italic),
    Font(R.font.inkstead_text_semibold, FontWeight.SemiBold),
    Font(R.font.inkstead_text_bold, FontWeight.Bold),
)

/** The same faces for HTML shown in a WebView with file access. */
const val READING_FONT_CSS = """
@font-face { font-family: "Inkstead Text"; font-weight: 400; src: url("file:///android_res/font/inkstead_text_regular.ttf"); }
@font-face { font-family: "Inkstead Text"; font-weight: 400; font-style: italic; src: url("file:///android_res/font/inkstead_text_italic.ttf"); }
@font-face { font-family: "Inkstead Text"; font-weight: 600; src: url("file:///android_res/font/inkstead_text_semibold.ttf"); }
@font-face { font-family: "Inkstead Text"; font-weight: 700; src: url("file:///android_res/font/inkstead_text_bold.ttf"); }
"""
