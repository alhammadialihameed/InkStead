// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.epub

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.document.ReaderFont
import org.inkstead.app.document.ReaderSettings
import org.inkstead.app.document.ReaderTheme
import org.inkstead.app.lumen.reader.ReaderChip
import org.inkstead.app.lumen.reader.ReaderChips
import org.inkstead.app.lumen.reader.ReaderChoiceRow
import org.inkstead.app.lumen.reader.ReaderRows
import org.inkstead.app.lumen.reader.ReaderSheet
import org.inkstead.app.lumen.reader.ReaderSwitchRow
import org.inkstead.inkdesign.InkToolbarButton

/**
 * Text and display (board read/epub.js, `aa`): the page themes, the text size, the fonts and the rest as rows. It has
 * every choice the classic panel has; the book behind it follows each one at once.
 */
@Composable
internal fun LumenTextDisplay(settings: ReaderSettings, onChange: (ReaderSettings) -> Unit, onClose: () -> Unit) {
    val ink = LocalInkColors.current
    ReaderSheet(stringResource(R.string.doc_typography), "typographySheet", onClose) {
        Row(
            Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).selectableGroup().padding(3.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            ReaderTheme.entries.forEach { theme -> ThemeTile(theme, settings.theme == theme) { onChange(settings.copy(theme = theme)) } }
        }
        Row(Modifier.fillMaxWidth().padding(top = 10.dp, bottom = 2.dp).heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(
                stringResource(R.string.doc_font_size), Modifier.weight(1f), color = ink.onSurface,
                style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
            )
            InkToolbarButton(
                painterResource(R.drawable.ic_lumen_sym_text_decrease), stringResource(R.string.lumen_epub_smaller),
                { onChange(settings.withFontStep(-1)) }, Modifier.testTag("fontSmaller"),
                enabled = settings.fontScale > ReaderSettings.MIN_TENTHS / 10f,
            )
            Text(
                stringResource(R.string.reader_percent, settings.fontPercent),
                Modifier.widthIn(min = 56.dp).testTag("fontPercent").semantics { liveRegion = LiveRegionMode.Polite },
                color = ink.onSurface, textAlign = TextAlign.Center,
                style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
            )
            InkToolbarButton(
                painterResource(R.drawable.ic_lumen_sym_text_increase), stringResource(R.string.lumen_epub_larger),
                { onChange(settings.withFontStep(1)) }, Modifier.testTag("fontLarger"),
                enabled = settings.fontScale < ReaderSettings.MAX_TENTHS / 10f,
            )
        }
        ReaderChips {
            ReaderFont.entries.forEach { font ->
                val name = stringResource(fontName(font))
                ReaderChip(
                    name, settings.font == font, Modifier.testTag("font-$font"),
                    text = {
                        // Each name in its own letters, as on the board.
                        Text(name, color = it, maxLines = 1, style = MaterialTheme.typography.labelLarge.copy(fontFamily = family(font), fontWeight = FontWeight.SemiBold))
                    },
                ) { onChange(settings.copy(font = font)) }
            }
        }
        ReaderRows(Modifier.padding(top = 4.dp)) {
            ReaderChoiceRow(
                stringResource(R.string.reader_line_spacing),
                listOf(stringResource(R.string.reader_spacing_tight), stringResource(R.string.reader_spacing_normal), stringResource(R.string.reader_spacing_loose)),
                // Until one is chosen the book's own spacing applies, which none of the three names.
                ReaderSettings.lineHeights.indexOf(settings.lineHeight), "lineSpacing",
                none = stringResource(R.string.doc_font_publisher),
            ) { onChange(settings.copy(lineHeight = ReaderSettings.lineHeights[it])) }
            ReaderChoiceRow(
                stringResource(R.string.reader_margins),
                listOf(stringResource(R.string.reader_margins_narrow), stringResource(R.string.reader_spacing_normal), stringResource(R.string.reader_margins_wide)),
                settings.margins, "pageMargins",
            ) { onChange(settings.copy(margins = it)) }
            ReaderSwitchRow(stringResource(R.string.reader_justify), settings.justify, "justify") { onChange(settings.copy(justify = it)) }
            ReaderSwitchRow(stringResource(R.string.reader_hyphenation), settings.hyphenate, "hyphenate") { onChange(settings.copy(hyphenate = it)) }
            ReaderSwitchRow(stringResource(R.string.reader_two_columns), settings.twoColumns, "twoColumns") { onChange(settings.copy(twoColumns = it)) }
            ReaderSwitchRow(stringResource(R.string.reader_scroll), settings.scroll, "scrollPages") { onChange(settings.copy(scroll = it)) }
        }
    }
}

/** The page's own colors, so the choice shows itself; the ring is the only mark a white or black tile can carry. */
@Composable
private fun ThemeTile(theme: ReaderTheme, on: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val name = stringResource(themeName(theme))
    // ink-content-begin: the ePub reading themes show the page's own colors, as the reader draws them
    val (page, text) = when (theme) {
        ReaderTheme.Auto -> ink.surface to ink.onSurface
        ReaderTheme.Light -> Color.White to Color(0xFF152022)
        ReaderTheme.Sepia -> Color(0xFFF4ECD8) to Color(0xFF5B4636)
        ReaderTheme.Dark -> Color(0xFF25292A) to Color(0xFFECECEC)
        ReaderTheme.Black -> Color.Black to Color(0xFFFEFEFE)
    }
    // ink-content-end
    val shape = RoundedCornerShape(16.dp)
    Column(
        Modifier.widthIn(min = 52.dp, max = 76.dp).selectable(on, role = Role.RadioButton, onClick = onClick)
            .semantics { contentDescription = name }.testTag("theme-$theme"),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Box(
            Modifier.size(52.dp).clip(shape).background(page)
                .border(if (on) 3.dp else 1.dp, if (on) ink.accent else ink.outline, shape),
            contentAlignment = Alignment.Center,
        ) {
            Text("Aa", Modifier.clearAndSetSemantics {}, color = text,
                style = MaterialTheme.typography.titleMedium.copy(fontFamily = ReadingFont, fontSize = 17.sp, fontWeight = FontWeight.SemiBold))
        }
        Text(name, Modifier.clearAndSetSemantics {}, color = ink.onSurface, textAlign = TextAlign.Center, maxLines = 2, style = MaterialTheme.typography.labelSmall)
    }
}

private fun themeName(theme: ReaderTheme): Int = when (theme) {
    ReaderTheme.Auto -> R.string.doc_theme_auto
    ReaderTheme.Light -> R.string.doc_theme_light
    ReaderTheme.Sepia -> R.string.doc_theme_sepia
    ReaderTheme.Dark -> R.string.doc_theme_dark
    ReaderTheme.Black -> R.string.doc_theme_black
}

private fun fontName(font: ReaderFont): Int = when (font) {
    ReaderFont.Publisher -> R.string.doc_font_publisher
    ReaderFont.Serif -> R.string.doc_font_serif
    ReaderFont.Sans -> R.string.doc_font_sans
    ReaderFont.Dyslexia -> R.string.reader_font_dyslexia
    ReaderFont.Arabic -> R.string.reader_font_arabic
}

private fun family(font: ReaderFont): FontFamily = when (font) {
    ReaderFont.Publisher -> ReadingFont
    ReaderFont.Serif, ReaderFont.Arabic -> FontFamily.Serif
    ReaderFont.Sans, ReaderFont.Dyslexia -> FontFamily.SansSerif
}
