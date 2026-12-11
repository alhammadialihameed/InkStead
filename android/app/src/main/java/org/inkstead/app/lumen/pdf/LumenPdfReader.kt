// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.pdf

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.lumen.notebook.LumenPagePill
import org.inkstead.app.lumen.notebook.LumenTrayDock
import org.inkstead.app.lumen.notebook.LumenTrayLayout
import org.inkstead.app.reader.BarRule
import org.inkstead.app.reader.ReaderButton
import org.inkstead.inkdesign.TrayDockTokens

/*
 * The Lumen PDF reader (LumenArea.Pdf, board read/pdf.js), the Android side of the iPad's LumenPDFTray: the
 * notebook's pen tray over the pages and a page bar at the bottom. Only what the reader shows changes; the PDF's
 * drawing, its touch handling and the annotation model are the same with the flag on or off.
 */

/** Where the PDF's pages and the bars at its bottom go so a tray docked on an edge never covers the text. */
object LumenPdfLayout {
    /** Room on each of the screen's edges, in dp; left is left in Arabic too, as the tray's docks are. */
    data class Room(val left: Float = 0f, val top: Float = 0f, val right: Float = 0f, val bottom: Float = 0f)

    /**
     * The room a tray docked on an edge takes from the pages: its depth, the margin it keeps from that edge and a
     * [GAP] to the page. A floating or folded tray takes none (the folded tray is a small round button, the PDF stays
     * where it was).
     */
    fun room(dock: LumenTrayDock, tray: Size, margin: Float, folded: Boolean): Room {
        if (folded || tray.width <= 0f || tray.height <= 0f) return Room()
        return when (dock) {
            LumenTrayDock.Top -> Room(top = tray.height + margin + GAP)
            LumenTrayDock.Bottom -> Room(bottom = tray.height + margin + GAP)
            LumenTrayDock.Left -> Room(left = tray.width + margin + GAP)
            LumenTrayDock.Right -> Room(right = tray.width + margin + GAP)
            is LumenTrayDock.Floating -> Room()
        }
    }

    /**
     * How far the bars at the bottom of the pages (the page bar, toasts) rise to stay clear of a floating tray low on
     * the page: to just above its top when it reaches into the [band] they use, else not at all.
     */
    fun lift(dock: LumenTrayDock, area: Size, tray: Size, margin: Float, folded: Boolean, band: Float): Float {
        if (folded || dock !is LumenTrayDock.Floating || tray.height <= 0f || area.height <= 0f) return 0f
        val centre = LumenTrayLayout.centre(dock, area, tray, margin)
        val top = centre.y - tray.height / 2f
        val bottom = centre.y + tray.height / 2f
        return if (bottom > area.height - band) (area.height - top).coerceAtLeast(0f) else 0f
    }

    /** Between a docked tray and the page: the tray's size is kept in whole dp, so the page never touches it. */
    const val GAP: Float = 4f

    /** The page bar's height and the space around it: what [lift] keeps clear. */
    const val BAR_BAND: Float = 48f + 8f * 2 + 18f
}

/**
 * The Lumen page bar over the bottom of the PDF (board read/pdf.js `phbar`, `pdf-pill`): the previous page, the page
 * pill and the next page, then Annotate; on a phone also the contents and pages before them and the bookmark after.
 * The paging group stays left to right in Arabic as the PDF does: the previous page on the left.
 */
@Composable
fun LumenPdfPageBar(
    page: Int,
    count: Int,
    compact: Boolean,
    annotating: Boolean,
    sidebar: Boolean,
    bookmarked: Boolean,
    onPrevious: () -> Unit,
    onNext: () -> Unit,
    onPages: () -> Unit,
    onAnnotate: () -> Unit,
    onSidebar: () -> Unit,
    onBookmark: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val eink = LocalEink.current
    val shape = RoundedCornerShape(50)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(2.dp),
        modifier = modifier
            .shadow(if (eink) 0.dp else 8.dp, shape)
            .clip(shape)
            .background(TrayDockTokens.fill(ink), shape)
            .then(if (eink) Modifier.border(1.5.dp, TrayDockTokens.edge(ink), shape) else Modifier)
            .padding(horizontal = 8.dp, vertical = 4.dp)
            .testTag("lumen.pdfBar"),
    ) {
        if (compact) ReaderButton(R.drawable.ic_sidebar, R.string.reader_sidebar, pressed = sidebar, tag = "pdfSidebarButton", onClick = onSidebar)
        // A PDF is not mirrored in Arabic: its paging keeps the previous page on the left.
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                ReaderButton(R.drawable.ic_chevron_left, R.string.lumen_pdf_previous_page, enabled = page > 0, tag = "pdfPreviousPage", onClick = onPrevious)
                LumenPagePill(index = page, count = count.coerceAtLeast(1), onClick = onPages)
                ReaderButton(R.drawable.ic_chevron_right, R.string.lumen_pdf_next_page, enabled = page < count - 1, tag = "pdfNextPage", onClick = onNext)
            }
        }
        BarRule()
        ReaderButton(R.drawable.ic_kb_pen, R.string.reader_annotate, pressed = annotating, tag = "toolAnnotate", onClick = onAnnotate)
        if (compact) {
            ReaderButton(
                if (bookmarked) R.drawable.ic_bookmark_filled else R.drawable.ic_bookmark,
                if (bookmarked) R.string.reader_remove_bookmark else R.string.reader_bookmark,
                pressed = bookmarked,
                tag = "pdfBookmark",
                onClick = onBookmark,
            )
        }
    }
}
