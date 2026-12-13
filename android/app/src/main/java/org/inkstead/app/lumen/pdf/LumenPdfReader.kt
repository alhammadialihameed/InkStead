// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.pdf

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.MoreToolsButton
import org.inkstead.app.editor.label
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.lumen.notebook.LumenTrayDock
import org.inkstead.app.lumen.notebook.LumenTrayLayout
import org.inkstead.app.lumen.reader.ReaderButtonGroup
import org.inkstead.app.reader.BarRule
import org.inkstead.app.reader.ReaderButton
import org.inkstead.app.ui.isolate
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.LumenTones

internal fun pdfSubtitle(page: String, parent: String): String {
    val folder = parent.substringAfterLast('/')
    return if (folder.isBlank()) page else "$page · ${isolate(folder)}"
}

@Composable
private fun PdfPosition(page: Int, count: Int, onPages: () -> Unit) {
    val spoken = stringResource(R.string.editor_context, page + 1, count)
    val locale = LocalConfiguration.current.locales[0]
    Box(
        Modifier.sizeIn(minWidth = 56.dp, minHeight = 48.dp)
            .testTag("lumen.pagePill").semantics { contentDescription = spoken }
            .clickable(role = Role.Button, onClick = onPages),
        contentAlignment = Alignment.Center,
    ) {
        Text(String.format(locale, "%d / %d", page + 1, count),
            style = MaterialTheme.typography.labelLarge, color = LocalInkColors.current.onSurface)
    }
}

@Composable
private fun PdfModes(writing: Boolean, toggle: () -> Unit) {
    ReaderButtonGroup(
        listOf(stringResource(R.string.canvas_read), stringResource(R.string.canvas_write)), if (writing) 1 else 0,
        listOf("pdf.mode.read", "pdf.mode.write"), small = true,
    ) { if ((it == 1) != writing) toggle() }
}

@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
internal fun PdfPagesSheet(title: String, onClose: () -> Unit, content: @Composable () -> Unit) {
    org.inkstead.app.design.InkBottomSheet(
        onDismissRequest = onClose,
        sheetState = androidx.compose.material3.rememberModalBottomSheetState(skipPartiallyExpanded = true),
    ) {
        Row(
            Modifier.fillMaxWidth().padding(start = 20.dp, end = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                title, Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis,
                style = MaterialTheme.typography.titleLarge, color = LocalInkColors.current.onSurface,
            )
            ReaderButton(R.drawable.ic_close, R.string.close, tag = "pdfPanelClose", onClick = onClose)
        }
        Box(Modifier.fillMaxHeight(0.58f)) { content() }
    }
}

/** While writing, the tray takes the pager's place. The mode controls stay clear of the docked pens. */
@Composable
internal fun PdfWritingBar(onDone: () -> Unit, modifier: Modifier) {
    Row(
        modifier.horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        PdfModes(writing = true, toggle = onDone)
        InkButton(stringResource(R.string.done), onDone, Modifier.testTag("toolAnnotate"))
    }
}

/** Subtle badge in Write mode showing which PDF page the ink layer is bound to (board Phone-PDF / Tablet-PDF). */
@Composable
internal fun PdfBoundBadge(page: Int, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val eink = LocalEink.current
    val locale = LocalConfiguration.current.locales[0]
    val label = stringResource(R.string.lumen_pdf_bound_page, String.format(locale, "%d", page + 1))
    val shape = RoundedCornerShape(50)
    Row(
        modifier = modifier
            .clip(shape)
            .background(LumenTones.searchSurface(ink), shape)
            .then(if (eink) Modifier.border(1.dp, ink.onSurface, shape) else Modifier)
            .padding(horizontal = 10.dp, vertical = 5.dp)
            .testTag("lumen.pdfBoundBadge"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Box(Modifier.size(6.dp).background(ink.accent, CircleShape))
        Text(
            label,
            style = MaterialTheme.typography.labelSmall,
            color = ink.onSurfaceMuted,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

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
        // The depth is the tray's short side in a row and in a rail: for a frame after it turns, [tray] is still the
        // size it had, and its long side would push the page to half its width.
        val depth = minOf(tray.width, tray.height) + margin + GAP
        return when (dock) {
            LumenTrayDock.Top -> Room(top = depth)
            LumenTrayDock.Bottom -> Room(bottom = depth)
            LumenTrayDock.Left -> Room(left = depth)
            LumenTrayDock.Right -> Room(right = depth)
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

    /** The phone's whole page bar; with less room (a rail beside it) it leaves out the contents button. */
    const val PHONE_BAR: Float = 348f

    /**
     * In Lumen PDF, Read mode shows the PageScrubber on the right edge while Write mode hides the scrubber
     * and shows the margin handle, so at most one right-edge handle is visible at a time. The old design is unchanged.
     */
    fun showMarginHandle(lumenPdf: Boolean, annotating: Boolean, tool: org.inkstead.app.reader.ReaderTool): Boolean =
        (tool == org.inkstead.app.reader.ReaderTool.Ink || tool == org.inkstead.app.reader.ReaderTool.Select) &&
            (!lumenPdf || annotating)
}

/**
 * The Lumen page bar over the bottom of the PDF (board read/pdf.js `phbar`, `pdf-pill`): the previous page, the page
 * pill and the next page, then Annotate; on a phone also the contents and pages before them and the bookmark after.
 * The paging group stays left to right in Arabic as the PDF does: the previous page on the left. Beside a side rail
 * on a phone the contents button goes (the page pill opens the same panel), and on a still narrower screen the bar
 * scrolls, so no button is squeezed.
 */
@Composable
fun LumenPdfPageBar(
    page: Int,
    count: Int,
    compact: Boolean,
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
    BoxWithConstraints(modifier) {
        val showModes = !compact && maxWidth >= 396.dp
        val tight = maxWidth < LumenPdfLayout.PHONE_BAR.dp
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(2.dp),
            modifier = Modifier
                .shadow(if (eink) 0.dp else 8.dp, shape)
                .clip(shape)
                .background(LumenTones.searchSurface(ink), shape)
                .then(if (eink) Modifier.border(1.5.dp, ink.onSurface, shape) else Modifier)
                .testTag("lumen.pdfBar")
                .horizontalScroll(rememberScrollState())
                .padding(horizontal = 8.dp, vertical = 4.dp),
        ) {
            if (compact && !tight) ReaderButton(R.drawable.ic_sidebar, R.string.reader_sidebar, pressed = sidebar, tag = "pdfSidebarButton", onClick = onSidebar)
            // A PDF is not mirrored in Arabic: its paging keeps the previous page on the left.
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    ReaderButton(R.drawable.ic_chevron_left, R.string.lumen_pdf_previous_page, enabled = page > 0, tag = "pdfPreviousPage", onClick = onPrevious)
                    PdfPosition(page, count.coerceAtLeast(1), onPages)
                    ReaderButton(R.drawable.ic_chevron_right, R.string.lumen_pdf_next_page, enabled = page < count - 1, tag = "pdfNextPage", onClick = onNext)
                }
            }
            BarRule()
            if (showModes) PdfModes(writing = false, toggle = onAnnotate)
            ReaderButton(R.drawable.ic_kb_pen, R.string.canvas_write, tag = "toolAnnotate", onClick = onAnnotate)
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
}

/**
 * The end of a phone's PDF tray, as in the notebook's: the tools its row has no room for ([overflow]) and the excerpt
 * pen behind the ⋯ button, so the tray keeps its margins and every pen its 48 dp.
 */
@Composable
fun LumenPdfMoreTools(
    current: EditorTool,
    excerpt: Boolean,
    overflow: List<EditorTool>,
    onTool: (EditorTool) -> Unit,
    onExcerpt: () -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    Box {
        MoreToolsButton(selected = excerpt || current in overflow, vertical = false, lumen = true) { open = !open }
        InkDropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            overflow.forEach { tool ->
                DropdownMenuItem(
                    text = { Text(stringResource(tool.label)) },
                    onClick = { open = false; onTool(tool) },
                    modifier = Modifier.testTag("more-${tool.name}"),
                )
            }
            DropdownMenuItem(
                text = { Text(stringResource(R.string.doc_tool_excerpt)) },
                onClick = { open = false; onExcerpt() },
                modifier = Modifier.testTag("more-Excerpt"),
            )
        }
    }
}
