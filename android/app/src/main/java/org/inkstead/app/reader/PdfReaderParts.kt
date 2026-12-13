// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import java.io.File
import kotlin.math.roundToInt

/**
 * The page scrubber on the trailing edge (Nav A1): a handle on a thin track that follows the page
 * on screen. Dragging it shows "Page 112 · 4.2 The simple pendulum" beside it and goes there when
 * the finger lifts.
 */
@Composable
internal fun PageScrubber(session: PdfSession, modifier: Modifier = Modifier, lumen: Boolean = false) {
    val ink = LocalInkColors.current
    val count = session.pageCount
    if (count < 3) return
    var dragging by remember { mutableStateOf<Int?>(null) }
    val shown = dragging ?: session.currentPage
    val name = stringResource(R.string.reader_scrubber)
    val section = session.sectionOf(shown)?.title
    val label = if (section != null) stringResource(R.string.reader_scrubber_label, shown + 1, section) else stringResource(R.string.doc_page_heading, shown + 1)
    BoxWithConstraints(
        modifier
            .fillMaxHeight()
            .padding(vertical = Spacing.s6)
            .width(if (lumen) 48.dp else 28.dp)
            .semantics {
                contentDescription = name
                stateDescription = label
                progressBarRangeInfo = ProgressBarRangeInfo((session.currentPage + 1).toFloat(), 1f..count.toFloat(), count - 2)
                setProgress { v ->
                    session.jumpTo(v.roundToInt() - 1)
                    true
                }
            }
            .testTag("pageScrubber"),
    ) {
        val density = LocalDensity.current
        val handle = 44.dp
        val travel = with(density) { (maxHeight - handle).toPx() }
        fun pageAt(y: Float): Int = ((y / travel).coerceIn(0f, 1f) * (count - 1)).roundToInt()
        val at = with(density) { (travel * shown / (count - 1)).toDp() }
        Box(
            Modifier
                .align(Alignment.TopEnd)
                .offset(y = at)
                .then(
                    if (lumen) Modifier.size(width = 48.dp, height = handle).softGrip(dragging != null, Alignment.CenterEnd)
                    else Modifier
                        .size(width = 12.dp, height = handle)
                        .clip(RoundedCornerShape(6.dp))
                        .background(ink.surfaceRaised)
                        .border(BorderStroke(1.dp, if (dragging != null) ink.accent else ink.outlineStrong), RoundedCornerShape(6.dp)),
                )
                .pointerInput(count, travel) {
                    var y = 0f
                    detectVerticalDragGestures(
                        onDragStart = { y = travel * session.currentPage / (count - 1); dragging = session.currentPage },
                        onVerticalDrag = { change, dy ->
                            change.consume()
                            y = (y + dy).coerceIn(0f, travel)
                            dragging = pageAt(y)
                        },
                        onDragEnd = {
                            dragging?.let(session::jumpTo)
                            dragging = null
                        },
                        onDragCancel = { dragging = null },
                    )
                },
        )
        if (dragging != null) {
            Surface(
                color = ink.onSurface,
                contentColor = ink.surface,
                shape = RoundedCornerShape(10.dp),
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .offset { IntOffset(-with(density) { 24.dp.roundToPx() }, with(density) { at.roundToPx() }) }
                    .widthIn(max = 320.dp),
            ) {
                Text(label, style = MaterialTheme.typography.labelLarge, modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp))
            }
        }
    }
}

/** Lumen's grip on an edge: a soft bar in the middle of its target, or at its [at] side. A shadowless solid bar in e-ink. */
@Composable
internal fun Modifier.softGrip(held: Boolean, at: Alignment = Alignment.Center): Modifier {
    val ink = LocalInkColors.current
    val color = when {
        held -> ink.accent
        org.inkstead.app.design.LocalEink.current -> ink.onSurface
        else -> androidx.compose.ui.graphics.lerp(ink.page, ink.onSurfaceMuted, 0.55f)
    }
    return drawBehind {
        val bar = Size((if (held) 8.dp else 6.dp).toPx(), minOf(40.dp.toPx(), size.height))
        val inset = 4.dp.toPx()
        val place = at.align(IntSize.Zero, IntSize((size.width - bar.width).roundToInt(), (size.height - bar.height).roundToInt()), layoutDirection)
        val x = when (place.x) {
            0 -> if (at == Alignment.Center) 0f else inset
            (size.width - bar.width).roundToInt() -> place.x - inset
            else -> place.x.toFloat()
        }
        drawRoundRect(color, Offset(x, place.y.toFloat()), bar, CornerRadius(bar.width / 2))
    }
}

/** "Back to page 112" after a jump (Nav A4). */
@Composable
internal fun BackToPagePill(page: Int, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Surface(
        color = ink.surfaceRaised,
        contentColor = ink.onSurface,
        shape = RoundedCornerShape(999.dp),
        border = BorderStroke(1.dp, ink.outline),
        shadowElevation = 6.dp,
        modifier = Modifier.testTag("backToPage"),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.heightIn(min = 44.dp).clickable(onClick = onClick).padding(horizontal = 16.dp),
        ) {
            Icon(painterResource(R.drawable.ic_back), contentDescription = null, tint = ink.accent, modifier = Modifier.size(18.dp))
            Text(
                stringResource(R.string.reader_back_to_page, page),
                style = MaterialTheme.typography.labelLarge,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.padding(start = 8.dp),
            )
        }
    }
}

/** "Press and drag to select text" (Mark A1). */
@Composable
internal fun SelectHint(modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Surface(
        color = ink.surfaceRaised,
        contentColor = ink.onSurface,
        shape = RoundedCornerShape(14.dp),
        border = BorderStroke(1.dp, ink.outline),
        shadowElevation = 4.dp,
        modifier = modifier.testTag("selectHint"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp)) {
            Icon(painterResource(R.drawable.ic_highlighter), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
            Text(stringResource(R.string.reader_select_hint), style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(start = 10.dp))
        }
    }
}

/** A PDF page as a PNG with its ink, to copy or share (Nav A2 page menu). */
internal object PageImages {
    /** Blocking: run it on the document thread. */
    fun write(context: Context, session: PdfSession, item: LibraryItem, page: Int): File {
        val size = session.notebook.pageSize(page)
        val area = org.inkstead.app.document.DocRect(0f, 0f, size.width, size.height)
        val strokes = runCatching { session.doc.openInkPage(page).strokes() }.getOrDefault(emptyList())
        val png = Excerpts.png(session.doc, page, area, strokes)
        val dir = File(context.cacheDir, "export/${System.nanoTime()}").apply { mkdirs() }
        val name = "${LibraryPaths.stem(item.path)} p${page + 1}.png"
        return File(dir, name).apply { writeBytes(png) }
    }

    private fun uri(context: Context, file: File) = FileProvider.getUriForFile(context, context.packageName + ".files", file)

    fun copy(context: Context, file: File) {
        val cm = context.getSystemService(ClipboardManager::class.java) ?: return
        cm.setPrimaryClip(ClipData.newUri(context.contentResolver, file.name, uri(context, file)))
    }

    fun share(context: Context, file: File) {
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "image/png"
            putExtra(Intent.EXTRA_STREAM, uri(context, file))
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        val chooser = Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        org.inkstead.app.encryption.AppLockController.of(context).runOrDeferWhileLocked {
            runCatching { context.startActivity(chooser) }
        }
    }
}
