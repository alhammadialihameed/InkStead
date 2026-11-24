// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * A label and the control that goes with it: side by side, the control at the trailing end, while the label's
 * longest word still fits beside it; otherwise the control goes under the label (large text, narrow windows). The
 * label is the first child, the control the second.
 */
@Composable
internal fun SideOrUnder(modifier: Modifier = Modifier, gap: Dp = 16.dp, content: @Composable () -> Unit) {
    Layout(content, modifier) { measurables, constraints ->
        require(measurables.size == 2)
        val (label, control) = measurables
        val space = gap.roundToPx()
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val c = control.measure(loose)
        val labelMin = label.minIntrinsicWidth(constraints.maxHeight)
        // Without a bound (asked for its intrinsic size, as a FlowRow does) it takes its natural width side by side.
        val width = if (constraints.hasBoundedWidth) constraints.maxWidth else labelMin + space + c.width
        if (labelMin + space + c.width <= width) {
            val l = label.measure(loose.copy(maxWidth = width - space - c.width))
            val height = maxOf(l.height, c.height)
            layout(width, height) {
                l.placeRelative(0, (height - l.height) / 2)
                c.placeRelative(width - c.width, (height - c.height) / 2)
            }
        } else {
            val l = label.measure(loose)
            layout(width.coerceAtLeast(maxOf(l.width, c.width)), l.height + space / 2 + c.height) {
                l.placeRelative(0, 0)
                c.placeRelative(0, l.height + space / 2)
            }
        }
    }
}
