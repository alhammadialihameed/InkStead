// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.epub

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.reader.ReaderButton
import org.inkstead.inkdesign.TrayDockTokens

internal fun bookSubtitle(chapter: String?, author: String?): String =
    listOfNotNull(chapter, author).filter(String::isNotBlank).joinToString(" · ")

@Composable
internal fun LumenBookTitle(title: String, chapter: String?, author: String?, modifier: Modifier) {
    val ink = LocalInkColors.current
    Column(modifier.testTag("lumen.epubTitle").semantics(mergeDescendants = true) {}) {
        Text(title, style = MaterialTheme.typography.titleMedium, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
        val subtitle = bookSubtitle(chapter, author)
        if (subtitle.isNotBlank()) {
            Text(subtitle, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
internal fun LumenBookProgress(percent: Int, line: String, rtl: Boolean, modifier: Modifier) {
    val ink = LocalInkColors.current
    Column(
        modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp).testTag("epubProgress").semantics(mergeDescendants = true) {},
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        // Only the track follows the book. The description stays in the app language.
        CompositionLocalProvider(LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr) {
            Box(Modifier.fillMaxWidth(0.8f), contentAlignment = Alignment.Center) {
                Box(Modifier.widthIn(max = 520.dp).fillMaxWidth().height(4.dp).clip(RoundedCornerShape(2.dp)).background(ink.outline)) {
                    Box(Modifier.fillMaxWidth(percent / 100f).fillMaxHeight().background(ink.accent))
                }
            }
        }
        Text(line, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, textAlign = TextAlign.Center)
    }
}

@Composable
internal fun LumenBookTools(
    bookmarked: Boolean,
    onContents: () -> Unit,
    onBookmark: () -> Unit,
    onHighlights: () -> Unit,
    modifier: Modifier,
) {
    Row(
        modifier.padding(bottom = 12.dp).bookTray().padding(horizontal = 8.dp, vertical = 2.dp).testTag("lumen.epubTools"),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        ReaderButton(R.drawable.ic_list, R.string.doc_tab_contents, tag = "epubContents", onClick = onContents)
        ReaderButton(
            if (bookmarked) R.drawable.ic_bookmark_filled else R.drawable.ic_bookmark,
            if (bookmarked) R.string.reader_remove_bookmark else R.string.reader_bookmark,
            pressed = bookmarked, tag = "epubBookmark", onClick = onBookmark,
        )
        ReaderButton(R.drawable.ic_highlighter, R.string.reader_tab_highlights, tag = "epubHighlights", onClick = onHighlights)
    }
}

@Composable
internal fun Modifier.bookTray(): Modifier {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(28.dp)
    return clip(shape).background(TrayDockTokens.fill(ink))
        .then(if (LocalEink.current) Modifier.border(2.dp, ink.onSurface, shape) else Modifier)
        .horizontalScroll(rememberScrollState())
}

@Composable
internal fun LumenBookCover(image: ImageBitmap?, title: String, rtl: Boolean) {
    val ink = LocalInkColors.current
    val spine = if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr
    Box(Modifier.size(76.dp, 108.dp).clip(RoundedCornerShape(8.dp)).background(ink.accentContainer)) {
        if (image != null) {
            Image(image, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        } else {
            Text(
                title, Modifier.padding(10.dp), style = MaterialTheme.typography.labelMedium.copy(fontFamily = ReadingFont),
                color = ink.onAccentContainer, maxLines = 5, overflow = TextOverflow.Ellipsis,
            )
        }
        CompositionLocalProvider(LocalLayoutDirection provides spine) {
            Box(Modifier.fillMaxSize()) {
                Box(Modifier.width(6.dp).fillMaxHeight().background(ink.scrim))
            }
        }
    }
}
