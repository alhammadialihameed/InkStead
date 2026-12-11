// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.activity.BackEventCompat
import androidx.activity.compose.PredictiveBackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import org.inkstead.app.design.InkTokens.Motion

/** What the detail pane looks like at one point of a predictive back gesture. */
class LumenBackFrame(val scale: Float, val shift: Dp, val corner: Dp, val alpha: Float)

/**
 * Predictive back for a list-detail pane (review/motion/HANDOFF.md, Navigation; DS-Motion-PredictiveBack): while the
 * back gesture is held the detail shrinks toward 90 %, moves up to 24 dp the way the finger goes and rounds its
 * corners, so the list behind shows where back leads. Reduce motion: nothing follows the finger, back is the 160 ms
 * crossfade after release; e-ink: nothing changes until the finger lifts, then back happens at once.
 */
object LumenPredictiveBack {
    const val MIN_SCALE: Float = 0.9f
    val maxShift: Dp = 24.dp
    val maxCorner: Dp = 28.dp

    /** Whether the pane follows the finger: only with full motion. */
    fun follows(mode: LumenMotionMode): Boolean = mode == LumenMotionMode.Full

    /** The frame at [progress] (0 to 1) of a gesture that started at the left edge ([fromLeft]) or the right. */
    fun frame(progress: Float, fromLeft: Boolean, mode: LumenMotionMode): LumenBackFrame {
        if (!follows(mode)) return LumenBackFrame(1f, 0.dp, 0.dp, 1f)
        val p = progress.coerceIn(0f, 1f)
        return LumenBackFrame(
            scale = 1f - (1f - MIN_SCALE) * p,
            shift = maxShift * p * (if (fromLeft) 1f else -1f),
            corner = maxCorner * p,
            alpha = 1f,
        )
    }
}

/**
 * The detail pane of a list-detail place, or a whole place, with predictive back. While [enabled] the system back
 * gesture drives the [LumenPredictiveBack] frame; when the gesture completes [onBack] runs (the place then shows where
 * back leads, with its own transition, which carries the shrunk pane out); when it is cancelled the pane springs back
 * (Motion.standard). Back from a key or a button calls [onBack] straight away, as a BackHandler does.
 *
 * Every gesture starts from a whole pane, and so does the pane when [enabled] turns on or [key] changes: a pane that
 * stays on screen after back, or shows another detail, never keeps the last gesture's frame.
 */
@Composable
fun LumenPredictiveBackPane(
    enabled: Boolean,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    key: Any? = null,
    content: @Composable () -> Unit,
) {
    val mode = lumenMotionMode()
    val follows = LumenPredictiveBack.follows(mode)
    val progress = remember { Animatable(0f) }
    var fromLeft by remember { mutableStateOf(true) }
    val scope = rememberCoroutineScope()
    val back by rememberUpdatedState(onBack)
    LaunchedEffect(enabled, key) { progress.snapTo(0f) }
    PredictiveBackHandler(enabled) { events ->
        progress.snapTo(0f)
        try {
            events.collect { event ->
                fromLeft = event.swipeEdge == BackEventCompat.EDGE_LEFT
                if (follows) progress.snapTo(event.progress)
            }
            back()
        } catch (cancelled: CancellationException) {
            scope.launch {
                val spring = Motion.standard.inMode(mode).takeIf { follows }
                if (spring == null) progress.snapTo(0f) else progress.animateTo(0f, spring.spec())
            }
            throw cancelled
        }
    }
    Box(
        modifier.graphicsLayer {
            val p = progress.value
            // At rest the pane draws as it is, without a clipped layer.
            if (p <= 0f) return@graphicsLayer
            val frame = LumenPredictiveBack.frame(p, fromLeft, LumenMotionMode.Full)
            scaleX = frame.scale
            scaleY = frame.scale
            translationX = frame.shift.toPx()
            shape = RoundedCornerShape(frame.corner)
            clip = true
        },
    ) { content() }
}
