// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.collab

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Checkbox
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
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
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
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
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.StrokeView
import org.inkstead.app.ink.ViewTransform
import org.inkstead.inkdesign.InkCheckbox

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
            color = onPeerColor(peerColor(color)),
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
                if (path != null) drawPath(path, color, alpha = 0.22f)
            }
            val rect = runCatching { l.getCursorRect(map(caret.head)) }.getOrNull() ?: continue
            val w = 2.dp.toPx()
            drawRect(color, Offset(rect.left - w / 2, rect.top), Size(w, rect.height))
            nameLabel(measurer, peer.name, color, Offset(rect.left - w / 2, rect.top))
        }
    }
}

/**
 * The words on a collaborator's own [color]: the ink palette's black or the light theme's page white, whichever
 * contrasts more, so a light person color (yellow, light green) gets dark words and a deep one light words.
 */
internal fun onPeerColor(color: Color): Color {
    val dark = InkTokens.Ink.inkBlack
    val light = InkTokens.Theme.LIGHT.colors.page
    fun ratio(a: Color, b: Color): Float {
        val (hi, lo) = listOf(a.luminance(), b.luminance()).sortedDescending()
        return (hi + 0.05f) / (lo + 0.05f)
    }
    return if (ratio(color, dark) >= ratio(color, light)) dark else light
}

/** A small name tag in [color] whose bottom-left corner is at [at]. */
private fun DrawScope.nameLabel(measurer: TextMeasurer, name: String, color: Color, at: Offset) {
    val text = measurer.measure(name, TextStyle(color = onPeerColor(color), fontSize = 10.sp), maxLines = 1)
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
                    transform.toScreen(xy[0], xy[1]).let { (x, y) -> path.moveTo(x, y) }
                    var i = 2
                    while (i + 1 < xy.size) {
                        transform.toScreen(xy[i], xy[i + 1]).let { (x, y) -> path.lineTo(x, y) }
                        i += 2
                    }
                    drawPath(
                        path,
                        peerColor(stroke.color),
                        alpha = 0.5f,
                        style = Stroke(width = (stroke.width * transform.scale).coerceAtLeast(1.5f), cap = StrokeCap.Round, join = StrokeJoin.Round),
                    )
                }
            }
            peer.pointer?.let { p ->
                val at = transform.toScreen(p.x, p.y).let { (x, y) -> Offset(x, y) }
                drawCircle(onPeerColor(color), radius = 6.dp.toPx(), center = at)
                drawCircle(color, radius = 4.5.dp.toPx(), center = at)
                nameLabel(measurer, peer.name, color, Offset(at.x + 8.dp.toPx(), at.y - 4.dp.toPx()))
            }
        }
    }
}

/** Follow and "Show authors" in the open library, read again after each presence change. */
class CollabViewState(val service: CollabService?) {
    var followTarget by mutableStateOf<FollowTarget?>(null)
    var followers by mutableStateOf(emptyList<Peer>())
    var showAuthors by mutableStateOf(false)

    fun refresh() {
        val svc = service ?: return
        runCatching {
            followTarget = svc.followTarget()
            followers = svc.followers()
            showAuthors = svc.isShared() && svc.showAuthors()
        }
    }

    fun follow(peer: Peer, onError: (String) -> Unit = {}) {
        runCatching { service?.follow(peer.personId) }.onFailure { onError(it.message.orEmpty()) }
        refresh()
    }

    fun unfollow() {
        runCatching { service?.unfollow() }
        refresh()
    }

    fun chooseShowAuthors(show: Boolean) {
        runCatching { service?.setShowAuthors(show) }
        showAuthors = show
    }
}

@Composable
fun rememberCollabViewState(repository: InkRepository, service: CollabService?): CollabViewState {
    val state = remember(service) { CollabViewState(service) }
    LaunchedEffect(service, repository.presenceRevision) { state.refresh() }
    return state
}

private fun ViewTransform.like() = ViewTransformLike(scale, offsetX, offsetY)

/**
 * The people bar of a shared library: the avatars of those who have this item open, and a menu
 * to follow someone and to show the authors; "Following Sara ×" while following, and who
 * follows this person. Nothing in a library that is not shared.
 */
@Composable
fun CollabBar(service: CollabService?, here: List<Peer>, everyone: List<Peer>, state: CollabViewState, modifier: Modifier = Modifier) {
    if (service == null || !runCatching { service.isShared() }.getOrDefault(false)) {
        PeerAvatars(here, modifier)
        return
    }
    val ink = LocalInkColors.current
    var open by remember { mutableStateOf(false) }
    Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Box {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .clickable { open = true }
                    .padding(4.dp)
                    .testTag("collabBar"),
            ) {
                if (here.isEmpty()) {
                    Text(stringResource(R.string.collab_follow_menu), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                } else {
                    PeerAvatars(here)
                }
            }
            InkDropdownMenu(expanded = open, onDismissRequest = { open = false }) {
                val others = here + everyone.filter { p -> here.none { it.personId == p.personId } }
                others.forEach { peer ->
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.collab_follow, peer.name)) },
                        leadingIcon = { PeerAvatar(peer.name, peer.color, size = 22) },
                        enabled = state.followTarget?.personId != peer.personId,
                        onClick = {
                            open = false
                            state.follow(peer)
                        },
                        modifier = Modifier.testTag("follow.${peer.name}"),
                    )
                }
                if (state.followTarget != null) {
                    DropdownMenuItem(text = { Text(stringResource(R.string.collab_stop_following)) }, onClick = {
                        open = false
                        state.unfollow()
                    })
                }
                if (others.isNotEmpty() || state.followTarget != null) HorizontalDivider()
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.collab_show_authors)) },
                    trailingIcon = { InkCheckbox(checked = state.showAuthors, onCheckedChange = null) },
                    onClick = {
                        open = false
                        state.chooseShowAuthors(!state.showAuthors)
                    },
                    modifier = Modifier.testTag("showAuthors"),
                )
            }
        }
        val target = state.followTarget
        if (target != null) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .background(peerColor(target.color), RoundedCornerShape(50))
                    .clickable { state.unfollow() }
                    .padding(horizontal = 10.dp, vertical = 4.dp)
                    .testTag("following"),
            ) {
                Text(stringResource(R.string.collab_following, target.name) + "  ×", color = onPeerColor(peerColor(target.color)), style = MaterialTheme.typography.labelMedium)
            }
        } else if (state.followers.isNotEmpty()) {
            Text(
                stringResource(R.string.collab_followers, CollabText.names(state.followers)),
                style = MaterialTheme.typography.labelMedium,
                color = ink.onSurfaceMuted,
                modifier = Modifier.testTag("followers"),
            )
        }
    }
}

/**
 * Follow on a notebook page: reports the part of the page on screen, turns to the page the
 * person followed has open and shows the part they see, and ends following when this person
 * scrolls or zooms by hand.
 */
class NotebookFollow(private val service: CollabService?) {
    private var applied: ViewTransformLike? = null
    private var appliedAt = 0L

    /** The view's transform changed; [viewW] and [viewH] in pixels. */
    fun transformChanged(t: ViewTransform, viewW: Float, viewH: Float, state: CollabViewState, slackPx: Float) {
        val svc = service ?: return
        CollabText.viewportOf(t.like(), viewW, viewH)?.let { runCatching { svc.presenceViewport(it) } }
        val recent = System.currentTimeMillis() - appliedAt < FOLLOW_SETTLE_MS
        if (state.followTarget != null && !recent && CollabText.movedByHand(applied, t.like(), slackPx)) {
            applied = null
            state.unfollow()
        }
    }

    /** The transform that shows the leader's part of the page, remembered as applied. */
    fun target(rect: PageRect, viewW: Float, viewH: Float): ViewTransform? {
        val t = CollabText.transformFor(rect, viewW, viewH) ?: return null
        applied = t
        appliedAt = System.currentTimeMillis()
        return ViewTransform(t.scale, t.offsetX, t.offsetY)
    }

    fun stopped() {
        applied = null
    }
}

private const val FOLLOW_SETTLE_MS = 600L

/**
 * "Show authors" on a Markdown field: each person's text with a light wash and an underline in
 * their color, under the text. Offsets go through [mapping] like the cursors'.
 */
@Composable
fun Modifier.authorTint(spans: List<AuthorSpan>, textLength: Int, mapping: OffsetMapping, layout: () -> TextLayoutResult?): Modifier {
    if (spans.isEmpty()) return this
    return this.drawWithContent {
        val l = layout()
        if (l != null) {
            val length = l.layoutInput.text.length
            fun map(offset: Int) = runCatching { mapping.originalToTransformed(offset) }.getOrDefault(offset).coerceIn(0, length)
            for (span in CollabText.clampSpans(spans, textLength)) {
                val color = peerColor(span.color)
                val path = runCatching { l.getPathForRange(map(span.start), map(span.end)) }.getOrNull() ?: continue
                drawPath(path, color, alpha = 0.12f)
                // An underline under each line of the run.
                var line = l.getLineForOffset(map(span.start))
                val last = l.getLineForOffset((map(span.end) - 1).coerceAtLeast(map(span.start)))
                while (line <= last) {
                    val left = if (line == l.getLineForOffset(map(span.start))) l.getHorizontalPosition(map(span.start), true) else l.getLineLeft(line)
                    val right = if (line == last) l.getHorizontalPosition(map(span.end), true) else l.getLineRight(line)
                    val y = l.getLineBottom(line) - 1.5.dp.toPx()
                    if (right > left) drawRect(color, Offset(left, y), Size(right - left, 2.dp.toPx()), alpha = 0.85f)
                    line++
                }
            }
        }
        drawContent()
    }
}

/**
 * "Show authors" on a notebook page: each stroke whose author is known is drawn again in that
 * person's color, over the ink. [transform] maps page points to the view's pixels.
 */
@Composable
fun NotebookAuthorsOverlay(strokes: List<StrokeView>, colors: Map<String, Int>, transform: ViewTransform?, modifier: Modifier = Modifier) {
    if (colors.isEmpty() || transform == null) return
    Canvas(modifier.fillMaxSize().testTag("strokeAuthors")) {
        for (stroke in strokes) {
            val argb = colors[stroke.id] ?: continue
            val o = stroke.outline
            if (o.size < 6) continue
            val path = Path()
            transform.toScreen(o[0], o[1]).let { (x, y) -> path.moveTo(x, y) }
            var i = 2
            while (i + 1 < o.size) {
                transform.toScreen(o[i], o[i + 1]).let { (x, y) -> path.lineTo(x, y) }
                i += 2
            }
            path.close()
            drawPath(path, peerColor(argb))
        }
    }
}

/**
 * The shared items shown in [folder] of the open library (mounts), read again when the library
 * changes. Tapping one opens its library, then the item in it.
 */
@Composable
fun MountRows(repository: InkRepository, folder: String, onOpenItem: (org.inkstead.app.library.LibraryItem) -> Unit, onFolder: (String) -> Unit, onMessage: (String) -> Unit) {
    val service = rememberCollabService(repository)
    var mounts by remember { mutableStateOf(emptyList<Mount>()) }
    var here by remember { mutableStateOf(emptyMap<String, String>()) }
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val elsewhere = androidx.compose.ui.platform.LocalContext.current
    LaunchedEffect(service, folder, repository.revision, repository.librarySwitches) {
        mounts = service?.let { svc -> kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { runCatching { svc.mountsIn(folder) }.getOrDefault(emptyList()) } }.orEmpty()
        val dir = repository.sharedLibrariesDir
        here = if (dir == null || mounts.isEmpty()) {
            emptyMap()
        } else {
            kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                CollabBridge.support?.librariesIn(dir.absolutePath).orEmpty().associate { it.id to it.path }
            }
        }
    }
    if (mounts.isEmpty()) return
    val ink = LocalInkColors.current
    androidx.compose.foundation.layout.Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        mounts.forEach { mount ->
            val path = here[mount.libraryId]
            var menu by remember(mount.id) { mutableStateOf(false) }
            Box {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    modifier = Modifier
                        .background(ink.surfaceSunken, RoundedCornerShape(10.dp))
                        .androidxCombinedClickable(
                            onClick = {
                                if (path == null) {
                                    onMessage(elsewhere.getString(R.string.collab_mount_elsewhere, mount.name))
                                } else {
                                    scope.launch {
                                        runCatching { repository.openExisting(path) }
                                        if (mount.item.isNotEmpty()) {
                                            when (mount.kind) {
                                                MountKind.Folder -> onFolder(mount.item)
                                                MountKind.Note, MountKind.Notebook -> runCatching { repository.io { item(mount.item) } }.getOrNull()?.let(onOpenItem)
                                                MountKind.Library -> {}
                                            }
                                        }
                                    }
                                }
                            },
                            onLongClick = { menu = true },
                        )
                        .padding(horizontal = 12.dp, vertical = 10.dp)
                        .testTag("mount-${mount.name}"),
                ) {
                    androidx.compose.material3.Icon(
                        androidx.compose.ui.res.painterResource(R.drawable.ic_share),
                        contentDescription = null,
                        tint = ink.accent,
                    )
                    androidx.compose.foundation.layout.Column(Modifier.weight(1f)) {
                        Text(mount.name, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, maxLines = 1)
                        Text(
                            stringResource(if (path != null) R.string.collab_mount_shared else R.string.collab_mount_not_here),
                            style = MaterialTheme.typography.labelSmall,
                            color = ink.onSurfaceMuted,
                        )
                    }
                }
                InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    DropdownMenuItem(text = { Text(stringResource(R.string.collab_mount_remove)) }, onClick = {
                        menu = false
                        runCatching { service?.removeMount(mount.id) }
                        mounts = mounts.filter { it.id != mount.id }
                    })
                }
            }
        }
    }
}

private fun Modifier.androidxCombinedClickable(onClick: () -> Unit, onLongClick: () -> Unit): Modifier =
    this.combinedClickable(onClick = onClick, onLongClick = onLongClick)
