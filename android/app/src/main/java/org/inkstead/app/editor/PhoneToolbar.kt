// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.EditorState
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ink.PenDefaults
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.roundToInt
import kotlin.math.sin
import org.inkstead.inkdesign.mayOpenWindow

/** One place on the pen fan: a tool, the ruler, or More tools. */
sealed interface FanItem {
    data class Tool(val tool: EditorTool) : FanItem
    data object Ruler : FanItem
    data object More : FanItem
}

/** The fan's order (`e2_phone_fan`): six tools and More, on an arc from straight up to the side. */
val FAN_ITEMS: List<FanItem> = listOf(
    FanItem.Tool(EditorTool.Ballpoint),
    FanItem.Tool(EditorTool.Fountain),
    FanItem.Tool(EditorTool.Highlighter),
    FanItem.Tool(EditorTool.Eraser),
    FanItem.Tool(EditorTool.Lasso),
    FanItem.Ruler,
    FanItem.More,
)

/** The fan's radius and the size of each item on it. */
private val FAN_RADIUS = 210.dp
private val FAN_ITEM = 52.dp

/**
 * Where item [i] sits relative to the pen button's centre, in dp: on a quarter arc from straight up (the first) to
 * the trailing side (the last), mirrored in right-to-left.
 */
private fun fanOffset(i: Int, rtl: Boolean): Pair<Float, Float> {
    val angle = Math.toRadians(90.0 - i * 90.0 / (FAN_ITEMS.size - 1))
    val x = (FAN_RADIUS.value * cos(angle)).toFloat()
    val y = -(FAN_RADIUS.value * sin(angle)).toFloat()
    return (if (rtl) -x else x) to y
}

@Composable
private fun fanLabel(item: FanItem): String = when (item) {
    is FanItem.Tool -> stringResource(item.tool.label)
    FanItem.Ruler -> stringResource(R.string.cv_ruler)
    FanItem.More -> stringResource(R.string.more_tools)
}

private fun fanIcon(item: FanItem): Int = when (item) {
    is FanItem.Tool -> toolIcon(item.tool)
    FanItem.Ruler -> R.drawable.ic_cv_ruler
    FanItem.More -> R.drawable.ic_more
}

private fun toolIcon(tool: EditorTool): Int = when (tool) {
    EditorTool.Pencil -> R.drawable.ic_pencil
    EditorTool.Highlighter -> R.drawable.ic_highlighter
    EditorTool.Eraser -> R.drawable.ic_eraser
    EditorTool.Lasso -> R.drawable.ic_lasso
    else -> R.drawable.ic_pen
}

/**
 * The phone's docked toolbar (flow 2, `e2_phone_write`; Ali 2026-11-26, A6): a Material 3 docked toolbar across the
 * bottom with the pen in hand (tap for its pen box, hold to fan out the tools), three colors and More colors, the
 * width, More tools, and Draw with finger. It takes the floating tray's place on phones.
 */
@Composable
fun PhoneDockedToolbar(
    state: EditorState,
    onTool: (EditorTool) -> Unit,
    onColor: (String) -> Unit,
    onWidth: (Float) -> Unit,
    onOpenPenBox: () -> Unit,
    onRuler: (() -> Unit)?,
    onMoreTools: (() -> Unit)?,
    fingerDrawing: Pair<Boolean, () -> Unit>?,
    modifier: Modifier = Modifier,
    moreTools: (@Composable () -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    val pen = state.lastPen
    val current = state.styles.getValue(pen).color
    // "toolTray" as the floating tray: the place the tools are, for the tests and the audits; "phoneToolbar" its form.
    Box(modifier.testTag("toolTray")) {
    BoxWithConstraints(Modifier.fillMaxWidth()) {
    // Every control keeps its 48 dp (M3 sizes): where the width is short (a small phone, large text), the quick colors
    // leave from the end (3, 2, 1); More colors has them all. The 411 dp reference phone keeps three.
    // The pen, More colors, the width and More tools at 48 dp, two separators, Draw with finger with its separator,
    // the 10 dp ends, and 2 dp so pixel rounding never takes a control under 48 dp.
    val fixed = 10.dp * 2 + 48.dp * 4 + 1.dp * 2 + (if (fingerDrawing != null) 48.dp + 1.dp else 0.dp) + 2.dp
    val quick = ((maxWidth - fixed) / 48.dp).toInt().coerceIn(0, 3)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
        modifier = Modifier
            .fillMaxWidth()
            .background(ink.surfaceRaised)
            .navigationBarsPadding()
            .heightIn(min = 64.dp)
            .padding(horizontal = 10.dp, vertical = 8.dp)
            .testTag("phoneToolbar"),
    ) {
        PenFanButton(state, onTool, onOpenPenBox, onRuler, onMoreTools)
        Separator()
        // The 48 dp swatches carry their own gap (M3 sizes, 4.1).
        Row(horizontalArrangement = Arrangement.spacedBy(0.dp), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.selectableGroup()) {
            PenDefaults.trayColors(pen).take(quick).forEach { c ->
                ColorSwatch(color = c, selected = state.tool.pen != null && c.equals(current, ignoreCase = true), onClick = { onColor(c) })
            }
            MoreColorsButton(onClick = onOpenPenBox)
        }
        Separator()
        WidthButton(state, onWidth)
        if (moreTools != null) moreTools() else if (onMoreTools != null) {
            BarButton(R.drawable.ic_more, R.string.more_tools, tag = "phoneMoreTools", onClick = onMoreTools)
        }
        fingerDrawing?.let { (on, toggle) ->
            Separator()
            BarButton(R.drawable.ic_hand, R.string.settings_draw_finger, pressed = on, tag = "editor.fingerDrawing", onClick = toggle)
        }
    }
    }
    }
}

@Composable
private fun Separator() {
    Box(Modifier.size(width = 1.dp, height = 28.dp).background(LocalInkColors.current.outline))
}

/** The width in hand as a dot; a tap moves to the pen's next width of three (width-picker.json). */
@Composable
private fun WidthButton(state: EditorState, onWidth: (Float) -> Unit) {
    val ink = LocalInkColors.current
    val pen = state.lastPen
    val widths = PenDefaults.widthOptions(pen)
    val width = state.styles.getValue(pen).width
    val index = widths.indexOfFirst { abs(it - width) < 0.05f }.coerceAtLeast(0)
    val label = stringResource(R.string.phone_width, ptLabel(widths[index]))
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(48.dp)
            .clip(CircleShape)
            .clickable { onWidth(widths[(index + 1) % widths.size]) }
            .semantics { contentDescription = label; role = Role.Button }
            .testTag("phoneWidth"),
    ) {
        Box(Modifier.size(listOf(6.dp, 10.dp, 16.dp)[index]).clip(CircleShape).background(ink.onSurface))
    }
}

/**
 * The pen in hand: a tap opens its pen box (or picks it back up after another tool); holding it fans out the tools.
 * Slide to one and lift to take it; lift without sliding and the fan stays for a tap. The fan's items come from
 * [FAN_ITEMS]; the caption names the one under the finger.
 */
@Composable
private fun PenFanButton(
    state: EditorState,
    onTool: (EditorTool) -> Unit,
    onOpenPenBox: () -> Unit,
    onRuler: (() -> Unit)?,
    onMoreTools: (() -> Unit)?,
) {
    val ink = LocalInkColors.current
    val density = LocalDensity.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    var fan by remember { mutableStateOf(false) }
    var hovered by remember { mutableStateOf<Int?>(null) }
    // A hold that opened the fan ends with a lift; that lift is not a tap.
    var holdLift by remember { mutableStateOf(false) }
    val tool = state.tool
    val penTool = if (tool.pen != null) tool else EditorTool.entries.firstOrNull { it.pen == state.lastPen } ?: EditorTool.Ballpoint
    val color = Color(InkColor.toArgb(state.styles.getValue(state.lastPen).color))
    val name = stringResource(penTool.label)
    val label = stringResource(R.string.phone_pen_hold, name)
    val items = FAN_ITEMS.filter { it != FanItem.Ruler || onRuler != null }.filter { it != FanItem.More || onMoreTools != null }

    fun pick(item: FanItem) {
        fan = false
        hovered = null
        when (item) {
            is FanItem.Tool -> onTool(item.tool)
            FanItem.Ruler -> onRuler?.invoke()
            FanItem.More -> onMoreTools?.invoke()
        }
    }

    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(48.dp)
            .clip(CircleShape)
            .background(if (tool.pen != null) ink.accentContainer else Color.Transparent)
            .pointerInput(items, rtl) {
                val reach = with(density) { FAN_ITEM.toPx() }
                // The item nearest to where the finger is, in the button's own coordinates; none when far from all.
                fun nearest(at: Offset): Int? {
                    val cx = size.width / 2f
                    val cy = size.height / 2f
                    var best: Int? = null
                    var bestD = Float.MAX_VALUE
                    items.indices.forEach { i ->
                        val (dx, dy) = fanOffset(i, rtl)
                        val d = hypot(at.x - cx - with(density) { dx.dp.toPx() }, at.y - cy - with(density) { dy.dp.toPx() })
                        if (d < bestD) { bestD = d; best = i }
                    }
                    return best.takeIf { bestD <= reach }
                }
                detectDragGesturesAfterLongPress(
                    onDragStart = { fan = true; hovered = null; holdLift = true },
                    onDrag = { change, _ -> holdLift = false; hovered = nearest(change.position) },
                    onDragEnd = { hovered?.let { pick(items[it]) } },
                    onDragCancel = { hovered = null },
                )
            }
            .clickable {
                when {
                    holdLift -> holdLift = false
                    fan -> fan = false
                    tool.pen != null -> onOpenPenBox()
                    else -> onTool(penTool)
                }
            }
            .semantics {
                contentDescription = label
                role = Role.Button
                selected = tool.pen != null
                onClick { if (tool.pen != null) onOpenPenBox() else onTool(penTool); true }
            }
            .testTag("phonePen"),
    ) {
        Icon(painterResource(toolIcon(penTool)), contentDescription = null, tint = color, modifier = Modifier.size(24.dp))
        if (mayOpenWindow(fan)) {
            // The popup is placed so that a point FAN_MARGIN in from its bottom start corner is the button's centre; the
            // items sit on the arc around that point. Start and offsets follow the layout direction.
            val margin = FAN_ITEM
            Popup(
                alignment = Alignment.BottomStart,
                offset = with(density) { IntOffset((24.dp - margin).toPx().roundToInt(), (margin - 24.dp).toPx().roundToInt()) },
                onDismissRequest = { fan = false; hovered = null },
                properties = PopupProperties(focusable = true),
            ) {
                Box(Modifier.size(FAN_RADIUS + margin * 2).testTag("penFan")) {
                    items.forEachIndexed { i, item ->
                        val (dx, dy) = fanOffset(i, rtl = false)
                        val on = hovered == i || (item is FanItem.Tool && item.tool == tool)
                        val itemLabel = fanLabel(item)
                        Box(
                            contentAlignment = Alignment.Center,
                            modifier = Modifier
                                .align(Alignment.BottomStart)
                                .offset(x = margin + dx.dp - FAN_ITEM / 2, y = -margin + dy.dp + FAN_ITEM / 2)
                                .size(FAN_ITEM)
                                .clip(CircleShape)
                                .background(if (on) ink.accentContainer else ink.surfaceRaised)
                                .border(1.dp, if (on) ink.accent else ink.outline, CircleShape)
                                .clickable { pick(item) }
                                .semantics { contentDescription = itemLabel; role = Role.RadioButton; selected = on }
                                .testTag("fan-${fanTag(item)}"),
                        ) {
                            Icon(painterResource(fanIcon(item)), contentDescription = null, tint = if (on) ink.onAccentContainer else ink.onSurface, modifier = Modifier.size(22.dp))
                        }
                    }
                    // The caption names the tool under the finger; before that, how the fan works (`e2_phone_fan`).
                    val caption = hovered?.let { fanLabel(items[it]) } ?: stringResource(R.string.phone_fan_hint)
                    Text(
                        caption,
                        style = MaterialTheme.typography.labelLarge,
                        color = ink.onSurface,
                        modifier = Modifier
                            .align(Alignment.BottomStart)
                            .offset(x = margin + 56.dp, y = -margin - 56.dp)
                            .background(ink.surfaceRaised, CircleShape)
                            .padding(horizontal = 12.dp, vertical = 6.dp)
                            .testTag("penFanCaption"),
                    )
                }
            }
        }
    }
}

private fun fanTag(item: FanItem): String = when (item) {
    is FanItem.Tool -> item.tool.name
    FanItem.Ruler -> "Ruler"
    FanItem.More -> "More"
}
