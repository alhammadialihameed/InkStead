// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.StrokeView
import org.inkstead.app.ink.ViewTransform

/**
 * Replay strokes (flow 2 `e2-replay`): the page's strokes in the order they were written, at 1× a
 * steady writing speed with pauses of at most [LONGEST_PAUSE] s. Ink not reached yet is hidden
 * through the canvas's replay frame (AUD-03), so the pen and the renderer stay as they are.
 */
class StrokeReplayTimeline(strokes: List<StrokeView>) {
    class Item(val id: String, val start: Double, val end: Double, val path: List<Offset>)

    val items: List<Item>
    val total: Double get() = items.lastOrNull()?.end ?: 0.0

    init {
        val ordered = strokes.withIndex().sortedWith(
            compareBy<IndexedValue<StrokeView>> { writtenMs(it.value.id) ?: Long.MAX_VALUE }.thenBy { it.index },
        ).map { it.value }
        val out = ArrayList<Item>()
        var clock = 0.0
        var last: Long? = null
        for (stroke in ordered) {
            val path = centreLine(stroke.outline)
            val ms = writtenMs(stroke.id)
            if (last != null && ms != null && ms > last) clock += minOf((ms - last) / 1000.0, LONGEST_PAUSE)
            else if (out.isNotEmpty()) clock += 0.15
            var length = 0.0
            for (i in 1 until path.size) length += (path[i] - path[i - 1]).getDistance()
            val duration = maxOf(SHORTEST_STROKE, length / SPEED)
            out += Item(stroke.id, clock, clock + duration, path)
            clock += duration
            last = ms ?: last
        }
        items = out
    }

    fun shown(t: Double): Set<String> = items.filter { it.start <= t }.mapTo(HashSet()) { it.id }

    fun dot(t: Double): Offset? {
        val item = items.lastOrNull { it.start <= t } ?: return null
        if (item.path.isEmpty()) return null
        val f = if (item.end > item.start) ((t - item.start) / (item.end - item.start)).coerceIn(0.0, 1.0) else 1.0
        return item.path[((item.path.size - 1) * f).toInt().coerceIn(0, item.path.size - 1)]
    }

    companion object {
        const val SPEED = 220.0
        const val LONGEST_PAUSE = 0.6
        const val SHORTEST_STROKE = 0.12
        private const val CROCKFORD = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"

        /** The time in a ULID id (`s-01J…`), in milliseconds; null for other ids. */
        fun writtenMs(id: String): Long? {
            val ulid = id.substringAfter('-', "")
            if (ulid.length != 26) return null
            var value = 0L
            for (c in ulid.take(10).uppercase()) {
                val digit = CROCKFORD.indexOf(c)
                if (digit < 0) return null
                value = value * 32 + digit
            }
            return value
        }

        /** One side of the outline (it goes along one edge and back), for the dot. */
        fun centreLine(outline: FloatArray): List<Offset> {
            val points = (0 until outline.size / 2).map { Offset(outline[it * 2], outline[it * 2 + 1]) }
            return if (points.size > 3) points.take(points.size / 2) else points
        }
    }
}

/** Where a replay is. */
data class StrokeReplayState(
    val timeline: StrokeReplayTimeline,
    val time: Double = 0.0,
    val playing: Boolean = true,
    val speed: Int = 1,
) {
    val atEnd: Boolean get() = time >= timeline.total
}

/** The replay frame for the canvas: strokes not reached yet are hidden. */
fun StrokeReplayState.frame(accent: Int): ReplayFrame {
    val shown = timeline.shown(time)
    return ReplayFrame(
        items = timeline.items.associate { it.id to org.inkstead.app.audio.ItemReplay(it.id, visible = it.id in shown) },
        accent = accent,
    )
}

/**
 * Over the page while replaying: takes the touches (tools are off while it plays) and draws the dot
 * where the pen is.
 */
@Composable
internal fun StrokeReplayOverlay(state: StrokeReplayState, transform: ViewTransform?) {
    val accent = LocalInkColors.current.accent
    // The pen's dot sits on the page's own color as a halo.
    val halo = LocalInkColors.current.page
    Box(
        Modifier
            .fillMaxSize()
            .pointerInput(Unit) {
                awaitPointerEventScope {
                    while (true) awaitPointerEvent().changes.forEach { it.consume() }
                }
            }
            .testTag("replayOverlay"),
    ) {
        val dot = if (state.time > 0) state.timeline.dot(state.time) else null
        if (dot != null && transform != null) {
            Canvas(Modifier.fillMaxSize()) {
                val at = transform.toScreen(dot.x, dot.y).let { (x, y) -> Offset(x, y) }
                drawCircle(halo, radius = 7.dp.toPx(), center = at)
                drawCircle(accent, radius = 5.dp.toPx(), center = at)
            }
        }
    }
}

/**
 * The replay bar in the tray's place (`e2-replay`, `e2-phone-replay`): pause or play, the times (not
 * on a phone), the timeline (drag to scrub), the speed (tap for 1×, 2×, 4×, 8×) and close.
 */
@Composable
internal fun StrokeReplayBar(
    state: StrokeReplayState,
    compact: Boolean,
    onPlayPause: () -> Unit,
    onSeek: (Double) -> Unit,
    onSpeed: () -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(30.dp),
        shadowElevation = 6.dp,
        modifier = modifier.then(if (compact) Modifier.fillMaxWidth() else Modifier.widthIn(max = 640.dp)).testTag("replayBar"),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            modifier = Modifier.padding(horizontal = 12.dp),
        ) {
            val playLabel = stringResource(if (state.playing) R.string.replay_pause else R.string.replay_play)
            BarIcon(if (state.playing) R.drawable.ic_pause else R.drawable.ic_play, playLabel, "replayPlay", onPlayPause)
            val timeline = stringResource(R.string.replay_timeline)
            // Phase 5 (Ali 2026-11-27): the replay timeline, with its start and end times, runs left to right in every language.
            androidx.compose.runtime.CompositionLocalProvider(androidx.compose.ui.platform.LocalLayoutDirection provides androidx.compose.ui.unit.LayoutDirection.Ltr) {
                if (!compact) Text(clock(state.time), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                Slider(
                    value = state.time.toFloat(),
                    onValueChange = { onSeek(it.toDouble()) },
                    valueRange = 0f..maxOf(state.timeline.total.toFloat(), 0.01f),
                    colors = SliderDefaults.colors(thumbColor = ink.accent, activeTrackColor = ink.accent),
                    modifier = Modifier
                        .weight(1f)
                        .semantics {
                            contentDescription = timeline
                            stateDescription = "${clock(state.time)} / ${clock(state.timeline.total)}"
                        }
                        .testTag("replayTimeline"),
                )
                if (!compact) Text(clock(state.timeline.total), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
            }
            val speedLabel = stringResource(R.string.replay_speed)
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(48.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .clickable(onClick = onSpeed)
                    .semantics {
                        contentDescription = speedLabel
                        stateDescription = "${state.speed}×"
                        role = Role.Button
                    }
                    .testTag("replaySpeed"),
            ) {
                Text("${state.speed}×", style = MaterialTheme.typography.labelLarge, color = ink.onSurface)
            }
            BarIcon(R.drawable.ic_close, stringResource(R.string.close), "replayClose", onClose)
        }
    }
}

@Composable
private fun BarIcon(icon: Int, label: String, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(48.dp)
            .clip(RoundedCornerShape(12.dp))
            .clickable(onClick = onClick)
            .semantics {
                contentDescription = label
                role = Role.Button
            }
            .heightIn(min = 48.dp)
            .testTag(tag),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = ink.onSurface)
    }
}

private fun clock(seconds: Double): String {
    val s = seconds.toInt()
    return "%d:%02d".format(s / 60, s % 60)
}
