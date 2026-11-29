// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsDraggedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors
import kotlin.math.roundToInt

/** Where the divider settles after a drag: a third, half, two thirds. */
val InkSplitStops: List<Float> = listOf(1f / 3f, 0.5f, 2f / 3f)

/**
 * Split view (group 2, `design/elements/split-view.json`): two open tabs side by side with a divider to drag between
 * them. [fraction] is the leading pane's share; a drag moves it and it settles at the nearest of [InkSplitStops].
 * Android ladder step: own style: two panes in a Row with our grip (outline-strong, the accent while dragged).
 * TalkBack reads the grip as "[dividerLabel], 50 percent, seek control"; [actions] (Swap sides, Close split view) are
 * its custom actions. [percent] formats the share in the app's language and digits.
 */
@Composable
fun InkSplitView(
    fraction: Float,
    onFraction: (Float) -> Unit,
    dividerLabel: String,
    percent: (Int) -> String,
    leading: @Composable () -> Unit,
    trailing: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    actions: List<CustomAccessibilityAction> = emptyList(),
) {
    val ink = LocalInkColors.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    BoxWithConstraints(modifier.fillMaxSize()) {
        val width = with(LocalDensity.current) { maxWidth.toPx() }
        val interactions = remember { MutableInteractionSource() }
        val dragged by interactions.collectIsDraggedAsState()
        var live = fraction
        Row(Modifier.fillMaxSize()) {
            Box(Modifier.weight(fraction.coerceIn(0.05f, 0.95f)).fillMaxHeight()) { leading() }
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .width(16.dp)
                    .fillMaxHeight()
                    .background(SplitViewTokens.divider(ink))
                    .draggable(
                        state = rememberDraggableState { delta ->
                            live = (live + (if (rtl) -delta else delta) / width).coerceIn(0.2f, 0.8f)
                            onFraction(live)
                        },
                        orientation = Orientation.Horizontal,
                        interactionSource = interactions,
                        onDragStopped = { onFraction(InkSplitStops.minBy { kotlin.math.abs(it - live) }) },
                    )
                    .semantics {
                        contentDescription = dividerLabel
                        stateDescription = percent((fraction * 100).roundToInt())
                        progressBarRangeInfo = ProgressBarRangeInfo(fraction, 0f..1f)
                        setProgress { target ->
                            onFraction(InkSplitStops.minBy { kotlin.math.abs(it - target) })
                            true
                        }
                        if (actions.isNotEmpty()) customActions = actions
                    },
            ) {
                Box(
                    Modifier
                        .size(width = 4.dp, height = 48.dp)
                        .background(if (dragged) SplitViewTokens.gripActive(ink) else SplitViewTokens.grip(ink), RoundedCornerShape(2.dp)),
                )
            }
            Box(Modifier.weight((1f - fraction).coerceIn(0.05f, 0.95f)).fillMaxHeight()) { trailing() }
        }
    }
}
