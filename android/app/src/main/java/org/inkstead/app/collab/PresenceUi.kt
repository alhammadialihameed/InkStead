// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.collab

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.input.OffsetMapping
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.ViewTransform

/*
 * Presence in the editors (M8, SYN-26, docs/collaboration.md 6.4): who has the note or notebook
 * open, other people's cursors in Markdown, and their pens on a notebook page.
 */

/** A person's color from the core (ARGB); a color without alpha is taken as opaque. */
fun peerColor(argb: Int): Color = Color(if (argb ushr 24 == 0) argb or (0xFF shl 24) else argb)

/** The collaboration calls for the open library, or null when this build has none. */
@Composable
fun rememberCollabService(repository: InkRepository): CollabService? =
    remember(repository, repository.librarySwitches, repository.ready) {
        if (!repository.ready) null else runCatching { CollabBridge.support?.service(repository.library) }.getOrNull()
    }

/**
 * The other people in the open library, read again after each presence change and every few
 * seconds (someone not heard from for 30 s has left, and nothing announces that).
 */
@Composable
fun rememberPeers(repository: InkRepository, service: CollabService? = rememberCollabService(repository)): List<Peer> {
    var peers by remember(service) { mutableStateOf(emptyList<Peer>()) }
    LaunchedEffect(service, repository.presenceRevision) {
        peers = service?.let { runCatching { it.peers() }.getOrNull() }.orEmpty()
    }
    LaunchedEffect(service) {
        while (service != null) {
            delay(PEERS_REFRESH_MS)
            peers = runCatching { service.peers() }.getOrNull().orEmpty()
        }
    }
    return peers
}

private const val PEERS_REFRESH_MS = 5_000L

/** Tells the core which item (and notebook page) is on screen, and that it closed when it leaves. */
@Composable
fun PresenceView(service: CollabService?, item: String, page: String? = null) {
    LaunchedEffect(service, item, page) { runCatching { service?.presenceView(item, page) } }
    // Only when the item closes; a page turn just reports the new page.
    DisposableEffect(service, item) {
        onDispose { runCatching { service?.presenceView(null, null) } }
    }
}

/** The notebook pen for the core: [InkSurfaceView] calls it for every sample. */
class ServicePenPresence(private val service: CollabService) : PenPresence {
    override fun pointer(x: Float, y: Float, tool: String) = service.presencePointer(PagePoint(x, y), tool)

    override fun pointerGone() = service.presencePointer(null, null)

    override fun strokeBegin(color: Int, width: Float) = service.presenceStrokeBegin(color, width)

    override fun strokePoints(points: FloatArray) = service.presenceStrokePoints(points)

    override fun strokeEnd() = service.presenceStrokeEnd()
}

/** A round avatar: the initials in the person's color. */
@Composable
fun PeerAvatar(name: String, color: Int, modifier: Modifier = Modifier, size: Int = 28) {
    val ink = LocalInkColors.current
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .size(size.dp)
            .background(peerColor(color), CircleShape)
            .border(2.dp, ink.surface, CircleShape)
            .semantics { contentDescription = name },
    ) {
        Text(
            CollabText.initials(name),
            color = Color.White,
            style = MaterialTheme.typography.labelSmall.copy(fontSize = (size * 0.4f).sp),
            maxLines = 1,
        )
    }
}

/** The row of people who have this item open, at the top of an editor. Nothing when alone. */
@Composable
fun PeerAvatars(peers: List<Peer>, modifier: Modifier = Modifier) {
    if (peers.isEmpty()) return
    val shown = peers.take(MAX_AVATARS)
    Row(
        horizontalArrangement = Arrangement.spacedBy((-6).dp),
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier.testTag("peerAvatars"),
    ) {
        shown.forEach { PeerAvatar(it.name, it.color) }
        if (peers.size > shown.size) {
            val ink = LocalInkColors.current
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier.size(28.dp).background(ink.surfaceSunken, CircleShape).border(2.dp, ink.surface, CircleShape),
            ) {
                Text("+${peers.size - shown.size}", style = MaterialTheme.typography.labelSmall, color = ink.onSurface)
            }
        }
    }
}

private const val MAX_AVATARS = 5

/**
 * Other people's cursors over a Markdown field: a 2 dp caret in their color with their name
 * above it, and a light highlight for a selection. [layout] is the field's last text layout and
 * [mapping] the field's offset mapping (inline formulas shift offsets).
 */
@Composable
fun Modifier.peerCursors(peers: List<Peer>, textLength: Int, mapping: OffsetMapping, layout: () -> TextLayoutResult?): Modifier {
    val withCursor = peers.filter { it.cursor != null }
    if (withCursor.isEmpty()) return this
    val measurer = rememberTextMeasurer()
    return this.drawWithContent {
        drawContent()
        val l = layout() ?: return@drawWithContent
        val length = l.layoutInput.text.length
        for (peer in withCursor) {
            val caret = CollabText.caretOf(peer.cursor, textLength) ?: continue
            val color = peerColor(peer.color)
            fun map(offset: Int) = runCatching { mapping.originalToTransformed(offset) }.getOrDefault(offset).coerceIn(0, length)
            if (caret.hasSelection) {
                val path = runCatching { l.getPathForRange(map(caret.start), map(caret.end)) }.getOrNull()
                if (path != null) drawPath(path, color.copy(alpha = 0.22f))
            }
            val rect = runCatching { l.getCursorRect(map(caret.head)) }.getOrNull() ?: continue
            val w = 2.dp.toPx()
            drawRect(color, Offset(rect.left - w / 2, rect.top), Size(w, rect.height))
            nameLabel(measurer, peer.name, color, Offset(rect.left - w / 2, rect.top))
        }
    }
}

/** A small name tag in [color] whose bottom-left corner is at [at]. */
private fun DrawScope.nameLabel(measurer: TextMeasurer, name: String, color: Color, at: Offset) {
    val text = measurer.measure(name, TextStyle(color = Color.White, fontSize = 10.sp), maxLines = 1)
    val padX = 4.dp.toPx()
    val padY = 1.dp.toPx()
    val w = text.size.width + padX * 2
    val h = text.size.height + padY * 2
    val x = at.x.coerceIn(0f, (size.width - w).coerceAtLeast(0f))
    val y = (at.y - h).coerceAtLeast(0f)
    drawRoundRect(color, Offset(x, y), Size(w, h), CornerRadius(3.dp.toPx()))
    drawText(text, topLeft = Offset(x + padX, y + padY))
}

/**
 * Other people's pens on the notebook page on screen: their stroke in progress as a
 * semi-transparent line in their color, and a dot with their name where the pen is. Drawn over
 * the ink surface; [transform] maps page points to the view's pixels.
 */
@Composable
fun NotebookPeersOverlay(peers: List<Peer>, transform: ViewTransform?, modifier: Modifier = Modifier) {
    if (peers.isEmpty() || transform == null) return
    val measurer = rememberTextMeasurer()
    Canvas(modifier.fillMaxSize().testTag("peerPens")) {
        for (peer in peers) {
            val color = peerColor(peer.color)
            peer.stroke?.let { stroke ->
                val xy = CollabText.strokeXY(stroke.points)
                if (xy.size >= 4) {
                    val path = Path()
                    path.moveTo(transform.toScreenX(xy[0]), transform.toScreenY(xy[1]))
                    var i = 2
                    while (i + 1 < xy.size) {
                        path.lineTo(transform.toScreenX(xy[i]), transform.toScreenY(xy[i + 1]))
                        i += 2
                    }
                    drawPath(
                        path,
                        peerColor(stroke.color).copy(alpha = 0.5f),
                        style = Stroke(width = (stroke.width * transform.scale).coerceAtLeast(1.5f), cap = StrokeCap.Round, join = StrokeJoin.Round),
                    )
                }
            }
            peer.pointer?.let { p ->
                val at = Offset(transform.toScreenX(p.x), transform.toScreenY(p.y))
                drawCircle(Color.White, radius = 6.dp.toPx(), center = at)
                drawCircle(color, radius = 4.5.dp.toPx(), center = at)
                nameLabel(measurer, peer.name, color, Offset(at.x + 8.dp.toPx(), at.y - 4.dp.toPx()))
            }
        }
    }
}
