// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import android.os.Build
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.VectorConverter
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.a11y.Announcer
import org.inkstead.app.canvas.SegmentHaptic
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.inkAnimates
import org.inkstead.app.design.lumenGrowIn
import org.inkstead.app.design.lumenGrowOut
import org.inkstead.app.display.ToolbarPlacement
import org.inkstead.app.ink.EditorState
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.inkdesign.LumenMotionMode
import org.inkstead.inkdesign.TrayDockTokens
import org.inkstead.inkdesign.LumenTrayColors
import org.inkstead.inkdesign.lumenMotionMode
import kotlin.math.roundToInt

// The Lumen pen tray over the page (board pen.js `tray`, `trayMini`, `zones`, `card`; kit shell.js trayDock), behind
// LumenArea.Notebook.
//
// Pen latency and the touch arbiter (ADR 0001) stay as they are: this layer has no touch handling of its own, only the
// tray's surface takes touches, and a drag starts only on the grip, so every pen and finger touch elsewhere still goes
// straight to the ink surface under it.

/** How the tray's motion runs: the standard spring in full; Reduce motion, "Remove animations" and e-ink jump. */
internal fun trayAnimates(mode: LumenMotionMode, animatorOn: Boolean): Boolean = mode == LumenMotionMode.Full && animatorOn

/**
 * The layer over the page area with the pen tray at its dock, the four drop zones while it is dragged, and the pen card
 * growing out of it. Positions are the screen's (left is left in Arabic too); what is inside the tray and the card keeps
 * the app's direction.
 *
 * [tray] draws the tray itself for a row (side null) or a side rail, with the [grip] it is given first. [penCard] is the
 * pen box beside the tray while it is open (tablets). [leftInset] and [rightInset] keep the tray clear of a panel over
 * that side of the page (the inspector): a layout offset only, the stored place does not change.
 */
@Composable
fun LumenTrayLayer(
    state: LumenTrayState,
    editor: EditorState,
    compact: Boolean,
    tray: @Composable (side: ToolbarPlacement?, grip: @Composable () -> Unit, shadow: Dp) -> Unit,
    modifier: Modifier = Modifier,
    excerptSelected: Boolean = false,
    penCardOpen: Boolean = false,
    penCard: (@Composable () -> Unit)? = null,
    leftInset: Dp = 0.dp,
    rightInset: Dp = 0.dp,
) {
    val appDirection = LocalLayoutDirection.current
    val density = LocalDensity.current
    val eink = LocalEink.current || LocalAppSettings.current?.display?.eink == true
    val animates = trayAnimates(lumenMotionMode(), inkAnimates()) && !eink
    val margin = LumenTrayLayout.margin(compact)
    var area by remember { mutableStateOf(Size.Zero) }
    var areaCoords by remember { mutableStateOf<LayoutCoordinates?>(null) }
    var cardSize by remember { mutableStateOf(IntSize.Zero) }
    // What is left of a landing: the tray's place moved by this much, springing to zero.
    val settle = remember { Animatable(Offset.Zero, Offset.VectorConverter) }
    val scope = rememberCoroutineScope()
    val view = LocalView.current
    val resources = androidx.compose.ui.platform.LocalResources.current
    val left = with(density) { leftInset.toPx() } / density.density
    val right = with(density) { rightInset.toPx() } / density.density

    /** The tray's centre now, in dp in the area: its dock's place, the drag and what is left of the landing. */
    fun centreDp(): Offset = state.centre(area, margin, left, right) + settle.value / density.density

    fun announce(dock: LumenTrayDock) = Announcer.say(view, resources.getString(dock.landedText))

    fun land(finger: Offset, velocity: Offset) {
        val from = centreDp()
        val turns = state.landing(finger, area).vertical != state.dock.vertical
        val landing = state.drop(finger, area)
        val to = LumenTrayLayout.centre(landing, area, state.traySize, margin, left, right)
        // A tray that turns (a row becoming a side rail, or back) changes shape at once, as on the iPad.
        if (animates && !turns) {
            val start = (from - to) * density.density
            val speed = LumenTrayMotion.startVelocity(velocity, from * density.density, to * density.density)
            scope.launch {
                settle.snapTo(start)
                // The standard token is a spring (0.9, 700), as on board DS-Motion-PenTray.
                settle.animateTo(Offset.Zero, Motion.standard.named.spec(), initialVelocity = speed)
            }
        } else {
            scope.launch { settle.snapTo(Offset.Zero) }
        }
        // The selection tick when the tray docks, in every motion mode.
        if (!landing.floating) view.performHapticFeedback(SegmentHaptic.constant(Build.VERSION.SDK_INT))
        announce(landing)
    }

    fun place(dock: LumenTrayDock) {
        scope.launch { settle.snapTo(Offset.Zero) }
        state.place(dock)
        view.performHapticFeedback(SegmentHaptic.constant(Build.VERSION.SDK_INT))
        announce(dock)
    }

    // The screen's left and right (UI-06): positions don't mirror; the tray's own contents do.
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        Box(
            modifier
                .fillMaxSize()
                .onGloballyPositioned { c ->
                    areaCoords = c
                    area = Size(c.size.width / density.density, c.size.height / density.density)
                },
        ) {
            if (state.dragging) DropZones(state.hotDock, margin.dp, animates)
            val dock = state.dock
            val side = when (dock) {
                LumenTrayDock.Left -> ToolbarPlacement.Left
                LumenTrayDock.Right -> ToolbarPlacement.Right
                else -> null
            }
            val lift by animateFloatAsState(if (state.dragging && animates) 1.03f else 1f, Motion.quick.named.spec(), label = "trayLift")
            val trayLabel = stringResource(R.string.lumen_nb_tray)
            val where = stringResource(dock.landedText)
            Box(
                Modifier
                    .sizeIn(maxWidth = (area.width - left - right - 2 * margin).coerceAtLeast(68f).dp, maxHeight = (area.height - 2 * margin).coerceAtLeast(68f).dp)
                    .onSizeChanged { s -> state.measured(Size(s.width / density.density, s.height / density.density)) }
                    .offset {
                        val c = centreDp() * density.density
                        val half = Offset(state.traySize.width, state.traySize.height) * density.density / 2f
                        // Whole on the area, whatever a flick asked of the spring.
                        val x = (c.x - half.x).coerceIn(0f, (area.width * density.density - half.x * 2).coerceAtLeast(0f))
                        val y = (c.y - half.y).coerceIn(0f, (area.height * density.density - half.y * 2).coerceAtLeast(0f))
                        IntOffset(x.roundToInt(), y.roundToInt())
                    }
                    // Where it rests, after the offset: what sits on the page keeps clear of it.
                    .onGloballyPositioned { c ->
                        val a = areaCoords
                        if (a != null && a.isAttached) {
                            val r = a.localBoundingBoxOf(c)
                            val d = density.density
                            state.laidOut(androidx.compose.ui.geometry.Rect(r.left / d, r.top / d, r.right / d, r.bottom / d), area)
                        }
                    }
                    .graphicsLayer {
                        scaleX = lift
                        scaleY = lift
                    }
                    .semantics {
                        contentDescription = trayLabel
                        stateDescription = where
                    }
                    .testTag("lumen.tray"),
            ) {
                CompositionLocalProvider(LocalLayoutDirection provides appDirection) {
                    if (state.folded) {
                        LumenTrayMini(editor, eink, excerptSelected) { state.folded = false }
                    } else {
                        val grip: @Composable () -> Unit = {
                            LumenTrayGrip(
                                state = state,
                                vertical = dock.vertical,
                                compact = compact,
                                areaCoords = { areaCoords },
                                area = { area },
                                onLand = ::land,
                                onPlace = ::place,
                            )
                        }
                        tray(side, grip, if (state.dragging) 16.dp else 8.dp)
                    }
                }
            }
            if (penCard != null) {
                PenCard(penCardOpen && !state.folded, state, area, margin, left, right, cardSize, { cardSize = it }, settle.value, appDirection, penCard)
            }
        }
    }
}

/** The four edges a dragged tray can dock to; the one it would land in now in the tint (board pen.js `zones`). */
@Composable
private fun DropZones(hot: LumenTrayDock?, margin: Dp, animates: Boolean) {
    val ink = LocalInkColors.current
    fun hotness(dock: LumenTrayDock): Float = if (hot == dock) 1f else 0f
    val top by animateFloatAsState(hotness(LumenTrayDock.Top), if (animates) Motion.quick.named.spec() else snap(), label = "zoneTop")
    val bottom by animateFloatAsState(hotness(LumenTrayDock.Bottom), if (animates) Motion.quick.named.spec() else snap(), label = "zoneBottom")
    val leftHot by animateFloatAsState(hotness(LumenTrayDock.Left), if (animates) Motion.quick.named.spec() else snap(), label = "zoneLeft")
    val rightHot by animateFloatAsState(hotness(LumenTrayDock.Right), if (animates) Motion.quick.named.spec() else snap(), label = "zoneRight")
    val soft = ink.tintSoft
    val target = TrayDockTokens.target(ink)
    Canvas(Modifier.fillMaxSize().testTag("lumen.tray.zones")) {
        val thick = 6.dp.toPx()
        val inset = margin.toPx() / 2
        val along = 0.4f
        fun zone(hotness: Float, x: Float, y: Float, w: Float, h: Float) {
            // Grows from 90 % to full as it lights up.
            val s = 0.9f + 0.1f * hotness
            val cw = w * s
            val ch = h * s
            drawRoundRect(
                color = androidx.compose.ui.graphics.lerp(soft, target, hotness),
                topLeft = Offset(x + (w - cw) / 2, y + (h - ch) / 2),
                size = Size(cw, ch),
                cornerRadius = CornerRadius(thick / 2),
            )
        }
        val w = size.width
        val h = size.height
        zone(top, w * (1 - along) / 2, inset, w * along, thick)
        zone(bottom, w * (1 - along) / 2, h - inset - thick, w * along, thick)
        zone(leftHot, inset, h * (1 - along) / 2, thick, h * along)
        zone(rightHot, w - inset - thick, h * (1 - along) / 2, thick, h * along)
    }
}

/**
 * The tray's handle (board pen.js `pen-grip`): the only place a drag moves the tray, so a pen or finger on the page or
 * on a tool never does. Drag to dock or float it; tap to fold it into its active tool. TalkBack gets an action per edge.
 */
@Composable
private fun LumenTrayGrip(
    state: LumenTrayState,
    vertical: Boolean,
    compact: Boolean,
    areaCoords: () -> LayoutCoordinates?,
    area: () -> Size,
    onLand: (finger: Offset, velocity: Offset) -> Unit,
    onPlace: (LumenTrayDock) -> Unit,
) {
    val ink = LocalInkColors.current
    val density = LocalDensity.current
    val label = stringResource(R.string.lumen_nb_tray_handle)
    val foldLabel = stringResource(R.string.lumen_nb_fold)
    val actions = listOf(
        stringResource(R.string.lumen_nb_dock_bottom) to LumenTrayDock.Bottom,
        stringResource(R.string.lumen_nb_dock_top) to LumenTrayDock.Top,
        stringResource(R.string.lumen_nb_dock_left) to LumenTrayDock.Left,
        stringResource(R.string.lumen_nb_dock_right) to LumenTrayDock.Right,
    )
    val place by rememberUpdatedState(onPlace)
    val land by rememberUpdatedState(onLand)
    var gripCoords by remember { mutableStateOf<LayoutCoordinates?>(null) }
    val hit = InkTokens.Size.hitTarget
    val gripWidth = when {
        vertical -> hit
        compact -> 22.dp
        else -> hit
    }
    val gripHeight = when {
        vertical -> hit
        compact -> 68.dp
        else -> hit
    }
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            // Keep the touch target at least 48 dp high on phone horizontal trays while matching the board's 22-24 dp grip width.
            .size(width = gripWidth, height = gripHeight)
            .onGloballyPositioned { gripCoords = it }
            // A fast drag on the grip by the screen's edge (a bottom tray's grip in Arabic is near the right edge) moves
            // the tray instead of starting the system's Back. The grip is far under Android's 200 dp per edge.
            .systemGestureExclusion()
            .pointerInput(Unit) {
                val tracker = VelocityTracker()
                var finger = Offset.Zero
                var moved = Offset.Zero
                fun dp(o: Offset) = o / density.density
                detectDragGestures(
                    onDragStart = { at ->
                        val a = areaCoords()
                        val g = gripCoords
                        finger = if (a != null && g != null && a.isAttached && g.isAttached) a.localPositionOf(g, at) else at
                        moved = Offset.Zero
                        tracker.resetTracking()
                    },
                    onDragEnd = {
                        val v = tracker.calculateVelocity()
                        land(dp(finger), Offset(v.x, v.y))
                    },
                    onDragCancel = { state.cancelDrag() },
                    onDrag = { change, amount ->
                        change.consume()
                        finger += amount
                        moved += amount
                        tracker.addPosition(change.uptimeMillis, finger)
                        state.dragged(dp(moved), dp(finger), area())
                    },
                )
            }
            .clickable(
                // No press highlight: a drag ends with the finger lifted on the grip, which left it shown.
                interactionSource = null,
                indication = null,
                onClickLabel = foldLabel,
                role = Role.Button,
            ) { state.folded = true }
            .semantics {
                contentDescription = label
                role = Role.Button
                customActions = actions.map { (name, dock) -> CustomAccessibilityAction(name) { place(dock); true } }
            }
            .testTag("lumen.tray.grip"),
    ) {
        Box(
            Modifier
                .size(width = if (vertical) 24.dp else 4.dp, height = if (vertical) 4.dp else 24.dp)
                .background(LumenTrayColors.grip(ink), RoundedCornerShape(2.dp)),
        )
    }
}

/** The pen box as a card beside the tray: above a bottom or floating tray, under a top one, beside a side one. */
@Composable
private fun PenCard(
    open: Boolean,
    state: LumenTrayState,
    area: Size,
    margin: Float,
    leftInset: Float,
    rightInset: Float,
    cardSize: IntSize,
    onCardSize: (IntSize) -> Unit,
    settle: Offset,
    appDirection: LayoutDirection,
    content: @Composable () -> Unit,
) {
    val density = LocalDensity.current
    val dock = state.dock
    // Where the card grows from: the tray's side of it.
    val origin = when (dock) {
        LumenTrayDock.Top -> TransformOrigin(0.5f, 0f)
        LumenTrayDock.Left -> TransformOrigin(0f, 0.5f)
        LumenTrayDock.Right -> TransformOrigin(1f, 0.5f)
        else -> TransformOrigin(0.5f, 1f)
    }
    // Whole on the page area beside the tray, a phone's included: the pen box scrolls inside what is left.
    val gapDp = InkTokens.Spacing.s3.value
    val room = LumenTrayLayout.cardRoom(dock.vertical, area, state.traySize, margin, gapDp)
    val maxWidth = minOf(380f, room.width - leftInset - rightInset).coerceAtLeast(0f).dp
    val maxHeight = room.height.coerceAtLeast(0f).dp
    AnimatedVisibility(
        visible = open,
        enter = lumenGrowIn(origin),
        exit = lumenGrowOut(origin),
        modifier = Modifier
            .onSizeChanged(onCardSize)
            .offset {
                val d = density.density
                val c = state.centre(area, margin, leftInset, rightInset) * d + settle
                val tray = Offset(state.traySize.width, state.traySize.height) * d
                val card = if (cardSize == IntSize.Zero) Offset(360.dp.toPx(), 300.dp.toPx()) else Offset(cardSize.width.toFloat(), cardSize.height.toFloat())
                val gap = InkTokens.Spacing.s3.toPx()
                val m = margin * d
                val centre = when (dock) {
                    LumenTrayDock.Top -> Offset(c.x, c.y + tray.y / 2 + gap + card.y / 2)
                    LumenTrayDock.Left -> Offset(c.x + tray.x / 2 + gap + card.x / 2, c.y)
                    LumenTrayDock.Right -> Offset(c.x - tray.x / 2 - gap - card.x / 2, c.y)
                    else -> Offset(c.x, c.y - tray.y / 2 - gap - card.y / 2)
                }
                val w = area.width * d
                val h = area.height * d
                val x = (centre.x - card.x / 2).coerceIn(m, (w - m - card.x).coerceAtLeast(m))
                val y = (centre.y - card.y / 2).coerceIn(m, (h - m - card.y).coerceAtLeast(m))
                IntOffset(x.roundToInt(), y.roundToInt())
            }
            .sizeIn(maxWidth = maxWidth, maxHeight = maxHeight)
            .testTag("lumen.penCard"),
    ) {
        CompositionLocalProvider(LocalLayoutDirection provides appDirection) { content() }
    }
}

/**
 * The folded tray (board pen.js `trayMini`): the active tool alone with its color, at the same dock. A tap brings the
 * tray back.
 */
@Composable
private fun LumenTrayMini(editor: EditorState, eink: Boolean, excerpt: Boolean, onExpand: () -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(20.dp)
    val tool = if (excerpt) org.inkstead.app.ink.EditorTool.Highlighter else editor.tool
    val color = if (excerpt) ink.accent else tool.pen?.let { Color(InkColor.toArgb(editor.styles.getValue(it).color)) } ?: ink.accent
    val label = stringResource(R.string.lumen_nb_show_tray)
    val surface = LumenTrayColors.surface(ink)
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(64.dp)
            .shadow(if (eink) 0.dp else 8.dp, shape)
            .clip(shape)
            .background(surface, shape)
            .then(if (eink) Modifier.border(1.5.dp, TrayDockTokens.edge(ink), shape) else Modifier)
            .clickable(onClickLabel = label, role = Role.Button, onClick = onExpand)
            .semantics { contentDescription = label }
            .testTag("lumen.tray.mini"),
    ) {
        LumenToolArt(tool, color, Modifier.requiredSize(22.dp, 52.dp).rotate(35f).offset(y = 6.dp), excerpt)
        Box(
            Modifier
                .align(Alignment.BottomEnd)
                .offset(x = (-10).dp, y = (-10).dp)
                .size(14.dp)
                .border(2.dp, surface, CircleShape)
                .background(color, CircleShape),
        )
    }
}
