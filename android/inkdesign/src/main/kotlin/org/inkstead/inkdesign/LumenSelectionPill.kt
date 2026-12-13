// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.animation.core.Animatable
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors

/**
 * Whether a selected chip, icon toggle, or pill draws an accent border around its tonal fill.
 * Standard Lumen themes (light, dark, paper) show the filled tonal shape without an outline, as on
 * the boards; high-contrast text, Increase contrast, high-contrast themes, and e-ink keep the edge.
 */
fun needsSelectedEdge(colors: InkTokens.Colors, eink: Boolean, lumen: Boolean = true): Boolean =
    !lumen || eink || !LumenGlowLight.shows(colors)

/**
 * Whether the app shows Lumen anywhere. The classic look keeps its accent edge on every selected control; the app sets
 * false while every Lumen area is off. True by default, so a Lumen screen on its own (a test, the gallery) is as on its board.
 */
val LocalLumenSelection = androidx.compose.runtime.staticCompositionLocalOf { true }

/** The selection pill's measures: the edge carries the 3:1 when high contrast or e-ink is active. */
object LumenPill {
    /** The 1.5 dp accent edge around the fill (selection-pill.json, Edge). */
    val edge: Dp = 1.5.dp

    /** The pill sits this far inside the row. */
    val inset: Dp = 4.dp

    /** A selected row's accent bar at its leading edge (board .m-di.on: filled, no outline around the row). */
    val leadingEdge: Dp = 3.dp

    /** How far the bar sits in from the row's leading edge, so a round end does not clip it. */
    val leadingEdgeInset: Dp = 6.dp

    /** The bar's height as a share of the row's height, centred. */
    const val LEADING_EDGE_SHARE: Float = 0.45f

    /**
     * Where the leading bar goes in a row of [width] by [height] px: left, top, right and bottom. Left-to-right puts it
     * at the start on the left; right-to-left mirrors it to the right.
     */
    fun leadingEdgeBounds(width: Float, height: Float, edge: Float, inset: Float, rtl: Boolean): FloatArray {
        val barHeight = height * LEADING_EDGE_SHARE
        val top = (height - barHeight) / 2
        val left = if (rtl) width - inset - edge else inset
        return floatArrayOf(left, top, left + edge, top + barHeight)
    }
}

/**
 * The selected look of a one-of-many item that lays itself out (a sidebar or drawer row, a settings group, a theme
 * card): the pill's tonal fill (board .m-di.on; no outline around the item). Where [needsSelectedEdge] asks for it (high
 * contrast and e-ink) a short accent bar at the leading edge carries the 3:1 (WCAG 1.4.11), as the 1.5 dp edge does on
 * the selection pill row. The bar mirrors in right-to-left. Nothing when not [selected]; the caller sets the selected
 * semantics.
 */
@Composable
@ReadOnlyComposable
fun Modifier.lumenSelected(selected: Boolean, corner: Dp = 999.dp): Modifier {
    if (!selected) return this
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(corner)
    val fill = background(SelectionPillTokens.fill(ink), shape)
    if (!needsSelectedEdge(ink, LocalEink.current, LocalLumenSelection.current)) return fill
    val edge = SelectionPillTokens.edge(ink)
    return fill.drawBehind {
        val bar = LumenPill.leadingEdge.toPx()
        val (left, top, right, bottom) = LumenPill.leadingEdgeBounds(
            size.width,
            size.height,
            bar,
            LumenPill.leadingEdgeInset.toPx(),
            rtl = layoutDirection == LayoutDirection.Rtl,
        )
        drawRoundRect(edge, Offset(left, top), Size(right - left, bottom - top), CornerRadius(bar / 2))
    }
}

/**
 * Selection pill (group 1, `design/elements/selection-pill.json`): a one-of-many row ([options], two or more) where
 * the selected item sits in a soft blue pill with a 1.5 dp accent edge; when the choice changes the pill slides from
 * the old item to the new one (Motion.standard). Reduce motion: the pill shows at its new place with the reduced
 * crossfade; e-ink: at once. Android ladder step: none, our own selectable group (TalkBack reads each item as a tab,
 * selected or not). [fill] spreads the items over the row; otherwise each takes its label's width.
 */
@Composable
fun LumenSelectionPillRow(
    options: List<String>,
    selected: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    fill: Boolean = true,
    /** A test tag for each item, where screens and their tests name them. */
    tags: List<String>? = null,
) {
    require(options.size >= 2) { "a one-of-many row has two choices or more" }
    val ink = LocalInkColors.current
    val mode = lumenMotionMode()
    val places = remember(options.size) { mutableStateListOf<Pair<Float, Float>?>().apply { repeat(options.size) { add(null) } } }
    val start = remember { Animatable(0f) }
    val width = remember { Animatable(0f) }
    val shown = remember { Animatable(0f) }
    val target = places.getOrNull(selected)
    LaunchedEffect(target, mode) {
        val (x, w) = target ?: return@LaunchedEffect
        val first = width.value == 0f
        val move = Motion.standard.inMode(mode)
        when {
            first || move == null -> {
                start.snapTo(x)
                width.snapTo(w)
                shown.snapTo(1f)
            }
            mode == LumenMotionMode.Full -> {
                launch { start.animateTo(x, move.spec()) }
                width.animateTo(w, move.spec())
            }
            else -> {
                // Reduced: no slide; the pill fades in at its new place.
                start.snapTo(x)
                width.snapTo(w)
                shown.snapTo(0f)
                shown.animateTo(1f, move.spec())
            }
        }
    }
    val fillColor = SelectionPillTokens.fill(ink)
    val needsEdge = needsSelectedEdge(ink, LocalEink.current, LocalLumenSelection.current)
    val edgeColor = if (enabled) SelectionPillTokens.edge(ink) else SelectionPillTokens.disabled(ink)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .selectableGroup()
            .drawBehind {
                if (width.value <= 0f) return@drawBehind
                val inset = LumenPill.inset.toPx()
                val stroke = LumenPill.edge.toPx()
                val top = inset
                val height = size.height - inset * 2
                val corner = CornerRadius(height / 2)
                val topLeft = Offset(start.value, top)
                val box = Size(width.value, height)
                drawRoundRect(fillColor, topLeft, box, corner, alpha = shown.value)
                if (needsEdge) {
                    drawRoundRect(
                        edgeColor,
                        Offset(topLeft.x + stroke / 2, topLeft.y + stroke / 2),
                        Size(box.width - stroke, box.height - stroke),
                        CornerRadius(corner.x - stroke / 2),
                        style = Stroke(stroke),
                        alpha = shown.value,
                    )
                }
            },
    ) {
        options.forEachIndexed { i, option ->
            val on = i == selected
            val interactions = remember { MutableInteractionSource() }
            val color = when {
                !enabled -> SelectionPillTokens.disabled(ink)
                on -> SelectionPillTokens.labelSelected(ink)
                else -> SelectionPillTokens.label(ink)
            }
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .then(if (fill) Modifier.weight(1f) else Modifier)
                    .heightIn(min = 48.dp)
                    .onPlaced { places[i] = it.positionInParent().x to it.size.width.toFloat() }
                    .inkFocusRing(interactions, SelectionPillTokens.focus(ink), corner = 24.dp)
                    .selectable(
                        selected = on,
                        enabled = enabled,
                        role = Role.Tab,
                        interactionSource = interactions,
                        indication = ripple(bounded = false),
                        onClick = { onSelect(i) },
                    )
                    .padding(horizontal = 16.dp)
                    .then(if (tags != null) Modifier.testTag(tags[i]) else Modifier),
            ) {
                Text(
                    option,
                    style = MaterialTheme.typography.labelLarge,
                    fontWeight = if (on) FontWeight.SemiBold else null,
                    color = color,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    textAlign = TextAlign.Center,
                )
            }
        }
    }
}
