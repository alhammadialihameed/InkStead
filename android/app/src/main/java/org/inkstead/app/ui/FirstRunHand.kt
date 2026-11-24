// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.annotation.SuppressLint
import android.content.Context
import android.hardware.input.InputManager
import android.view.InputDevice
import android.view.MotionEvent
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size as GeoSize
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInteropFilter
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Switch
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.heading
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.inkdesign.InkSwitch

/**
 * The first run's hand and pen step (flow 11, Step 2 of 3): which hand writes, a practice strip
 * that is not saved, and whether a pen or a finger writes. A resting palm on the strip suggests
 * the hand (Android tells the size of each touch). Picking a hand sets Settings › Pen and
 * handwriting › Writing hand; "No pen?" sets Draw with finger to Always.
 */
@Composable
internal fun HandStep(onContinue: () -> Unit) {
    val ink = LocalInkColors.current
    val settings = LocalAppSettings.current ?: remember { AppSettings.inMemory() }
    val hand = settings.writingHand
    var guess by rememberSaveable { mutableStateOf<WritingHand?>(null) }
    // "No pen?" remembers what Draw with finger was, for "Use a pen".
    var fingerBefore by rememberSaveable { mutableStateOf<FingerDrawing?>(null) }
    val finger = settings.fingerDrawing == FingerDrawing.Always
    val hint = when {
        hand == WritingHand.Right -> R.string.hand_hint_right
        hand == WritingHand.Left -> R.string.hand_hint_left
        guess == WritingHand.Right -> R.string.hand_guess_right
        guess == WritingHand.Left -> R.string.hand_guess_left
        else -> R.string.hand_hint_palm
    }
    val noPen = {
        fingerBefore = settings.fingerDrawing
        settings.updateFingerDrawing(FingerDrawing.Always)
    }
    val usePen = {
        settings.updateFingerDrawing(fingerBefore?.takeIf { it != FingerDrawing.Always } ?: FingerDrawing.Automatic)
        fingerBefore = null
    }
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        // Flow 11 `hand`: two columns on a tablet; `hand-phone`: one column.
        val width = maxWidth
        val wide = width >= 720.dp && LocalDensity.current.fontScale < 1.5f
        if (wide) {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s8)) {
                Row(horizontalArrangement = Arrangement.spacedBy(40.dp), verticalAlignment = Alignment.Top) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(Spacing.s4)) {
                        HandGlyph()
                        HandHeading(large = true)
                        Text(stringResource(R.string.hand_body), style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted)
                        HandCards(hand, guess, maxWidth = (width - 40.dp) / 2) { settings.updateWritingHand(it) }
                        HandHint(hint)
                    }
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                        PracticeStrip(finger = finger, palmRadiusDp = settings.palm.radius, onPalm = { if (settings.writingHand == null) guess = it })
                        PenStatusRow(finger = finger, onNoPen = noPen, onUsePen = usePen)
                        if (!finger) SideButtonRow()
                    }
                }
                PrimaryButton(R.string.onb_continue, "handContinue", enabled = hand != null, onClick = onContinue)
            }
        } else {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s4)) {
                HandGlyph()
                HandHeading(large = false)
                Text(stringResource(R.string.hand_body_finger), style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted)
                HandCards(hand, guess, maxWidth = width) { settings.updateWritingHand(it) }
                PracticeStrip(finger = true, palmRadiusDp = settings.palm.radius, onPalm = { if (settings.writingHand == null) guess = it })
                FingerSwitchRow(on = settings.fingerDrawing != FingerDrawing.Never) { on ->
                    settings.updateFingerDrawing(if (on) FingerDrawing.Always else FingerDrawing.Never)
                }
                Spacer(Modifier.height(Spacing.s2))
                PrimaryButton(R.string.onb_continue, "handContinue", enabled = hand != null, onClick = onContinue)
            }
        }
    }
}

/** The step's mark: a hand in a tinted circle. */
@Composable
private fun HandGlyph() {
    val ink = LocalInkColors.current
    Box(Modifier.size(48.dp).background(ink.accentContainer, CircleShape), contentAlignment = Alignment.Center) {
        Icon(painterResource(R.drawable.ic_hand), contentDescription = null, tint = ink.onAccentContainer, modifier = Modifier.size(26.dp))
    }
}

@Composable
private fun HandHeading(large: Boolean) {
    Text(
        stringResource(R.string.hand_title),
        style = if (large) {
            MaterialTheme.typography.headlineLarge.copy(fontFamily = ReadingFont, fontWeight = FontWeight.SemiBold)
        } else {
            MaterialTheme.typography.headlineSmall.copy(fontFamily = ReadingFont, fontWeight = FontWeight.SemiBold)
        },
        color = LocalInkColors.current.onSurface,
        modifier = Modifier.semantics { heading() },
    )
}

@Composable
private fun HandHint(@androidx.annotation.StringRes hint: Int) {
    val ink = LocalInkColors.current
    Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        Icon(painterResource(R.drawable.ic_hand), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.padding(top = 2.dp).size(16.dp))
        Text(stringResource(hint), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.testTag("handHint"))
    }
}

/**
 * Left and Right hand side by side, left on the left in every language; under each other when a
 * card would be too narrow for its name, so a name never breaks inside a word (#254).
 */
@Composable
private fun HandCards(hand: WritingHand?, guess: WritingHand?, maxWidth: androidx.compose.ui.unit.Dp, onPick: (WritingHand) -> Unit) {
    val direction = LocalLayoutDirection.current
    val sideBySide = (maxWidth - Spacing.s3) / 2 >= 150.dp && LocalDensity.current.fontScale < 1.5f
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        val cards: @Composable (Modifier) -> Unit = { m ->
            WritingHand.entries.forEach { h ->
                CompositionLocalProvider(LocalLayoutDirection provides direction) {
                    HandCard(h, selected = hand == h, suggested = hand == null && guess == h, modifier = m) { onPick(h) }
                }
            }
        }
        if (sideBySide) {
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.fillMaxWidth().height(IntrinsicSize.Max).selectableGroup()) {
                cards(Modifier.weight(1f).fillMaxHeight())
            }
        } else {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.fillMaxWidth().selectableGroup()) {
                cards(Modifier.fillMaxWidth())
            }
        }
    }
}

/** A hand card: the hand, its name and where menus open; the chosen one is tinted. */
@Composable
private fun HandCard(hand: WritingHand, selected: Boolean, suggested: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(Radius.l)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = modifier
            .heightIn(min = 72.dp)
            .clip(shape)
            .background(if (selected) ink.accentContainer else ink.surfaceRaised)
            .border(if (selected) 2.dp else if (suggested) 1.5.dp else 1.dp, if (selected || suggested) ink.accent else ink.outline, shape)
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .testTag("hand-${hand.name}"),
    ) {
        Icon(
            painterResource(R.drawable.ic_hand),
            contentDescription = null,
            tint = if (selected) ink.onAccentContainer else ink.onSurface,
            // The left hand is the right one mirrored.
            modifier = Modifier.size(28.dp).graphicsLayer { scaleX = if (hand == WritingHand.Left) -1f else 1f },
        )
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                Text(
                    stringResource(if (hand == WritingHand.Left) R.string.hand_left else R.string.hand_right),
                    style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
                    color = if (selected) ink.onAccentContainer else ink.onSurface,
                    maxLines = 1,
                    softWrap = false,
                )
                if (suggested) {
                    Text(
                        stringResource(R.string.hand_suggested),
                        style = MaterialTheme.typography.labelMedium,
                        color = ink.accent,
                        modifier = Modifier
                            .background(ink.accentContainer, RoundedCornerShape(13.dp))
                            .padding(horizontal = 10.dp, vertical = 3.dp)
                            .testTag("handSuggested"),
                    )
                }
            }
            Text(
                stringResource(if (hand == WritingHand.Left) R.string.hand_left_menus else R.string.hand_right_menus),
                style = MaterialTheme.typography.bodySmall,
                color = if (selected) ink.onAccentContainer else ink.onSurfaceMuted,
            )
        }
    }
}

/** Tablets with a stylus: what holding its side button does, with Change (the pen's own button). */
@Composable
private fun SideButtonRow() {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val store = remember(context) { org.inkstead.app.canvas.CanvasPrefsStore(context) }
    var prefs by remember { mutableStateOf(store.load()) }
    var menu by remember { mutableStateOf(false) }
    val choices = listOf(
        "eraser" to stringResource(R.string.tool_eraser),
        "lasso" to stringResource(R.string.tool_lasso),
        "highlighter" to stringResource(R.string.tool_highlighter),
        "nothing" to stringResource(R.string.cv_nothing),
    )
    val current = choices.firstOrNull { it.first == prefs.sideButtonHold }?.second ?: choices.first().second
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Radius.m))
            .background(ink.surfaceRaised)
            .padding(start = Spacing.s3, end = Spacing.s1)
            .heightIn(min = Size.hitTarget + 4.dp)
            .testTag("handSideButton"),
    ) {
        Icon(painterResource(R.drawable.ic_kb_pen), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(20.dp))
        Text(
            buildAnnotatedString {
                append(stringResource(R.string.hand_side_button))
                append(" ")
                withStyle(SpanStyle(fontWeight = FontWeight.SemiBold)) { append(current) }
            },
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurface,
            modifier = Modifier.weight(1f).padding(horizontal = Spacing.s2),
        )
        Box {
            StepLink(stringResource(R.string.hand_change), Modifier.testTag("handSideButtonChange")) { menu = true }
            org.inkstead.app.design.InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                choices.forEach { (value, label) ->
                    DropdownMenuItem(
                        text = { Text(label) },
                        trailingIcon = if (value == prefs.sideButtonHold) {
                            { Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.accent) }
                        } else {
                            null
                        },
                        onClick = {
                            menu = false
                            prefs = prefs.copy(sideButtonHold = value)
                            store.save(prefs)
                        },
                    )
                }
            }
        }
    }
}

/** Phones: whether one finger writes (on: one finger writes, two scroll; off: one finger scrolls). */
@Composable
private fun FingerSwitchRow(on: Boolean, onChange: (Boolean) -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Radius.m))
            .background(ink.surfaceRaised)
            .toggleable(value = on, role = Role.Switch, onValueChange = onChange)
            .padding(horizontal = Spacing.s3, vertical = Spacing.s3)
            .testTag("handFingerSwitch"),
    ) {
        Box(Modifier.size(32.dp).background(ink.accentContainer, CircleShape), contentAlignment = Alignment.Center) {
            Icon(painterResource(R.drawable.ic_hand), contentDescription = null, tint = ink.onAccentContainer, modifier = Modifier.size(18.dp))
        }
        Column(Modifier.weight(1f)) {
            Text(stringResource(R.string.hand_finger_switch), style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.SemiBold), color = ink.onSurface)
            Text(stringResource(R.string.hand_finger_switch_detail), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        InkSwitch(checked = on, onCheckedChange = null)
    }
}

/** A page with a line of writing, the pen coming from the hand's side and the palm below it. */
@Composable
internal fun HandPicture(hand: WritingHand, modifier: Modifier) {
    val ink = LocalInkColors.current
    Canvas(modifier) {
        val w = size.width
        val h = size.height
        fun x(v: Float) = if (hand == WritingHand.Left) w - v * w else v * w
        drawRoundRect(ink.surfaceSunken, topLeft = Offset(w * 0.12f, h * 0.06f), size = GeoSize(w * 0.76f, h * 0.88f), cornerRadius = CornerRadius(6.dp.toPx()))
        drawRoundRect(ink.outline, topLeft = Offset(w * 0.12f, h * 0.06f), size = GeoSize(w * 0.76f, h * 0.88f), cornerRadius = CornerRadius(6.dp.toPx()), style = Stroke(1.dp.toPx()))
        val line = Path().apply {
            moveTo(x(0.24f), h * 0.58f)
            cubicTo(x(0.32f), h * 0.44f, x(0.38f), h * 0.66f, x(0.46f), h * 0.54f)
            cubicTo(x(0.52f), h * 0.46f, x(0.56f), h * 0.6f, x(0.6f), h * 0.52f)
        }
        drawPath(line, ink.onSurface, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        // The pen, from the hand's side up to the end of the line.
        drawLine(ink.accent, Offset(x(0.6f), h * 0.52f), Offset(x(0.86f), h * 0.18f), strokeWidth = 4.dp.toPx(), cap = StrokeCap.Round)
        // The resting palm.
        drawOval(ink.outlineStrong.copy(alpha = 0.55f), topLeft = Offset(x(if (hand == WritingHand.Left) 0.98f else 0.62f), h * 0.66f), size = GeoSize(w * 0.36f, h * 0.24f))
    }
}

/**
 * The practice strip: ink that is not saved. Touches the size of a palm are ignored, as on the
 * page, and tell which side of the pen the hand rests on.
 */
@OptIn(ExperimentalComposeUiApi::class)
@SuppressLint("ClickableViewAccessibility")
@Composable
private fun PracticeStrip(finger: Boolean, palmRadiusDp: Float, onPalm: (WritingHand) -> Unit) {
    val ink = LocalInkColors.current
    val density = LocalDensity.current.density
    val strokes = remember { mutableStateListOf<List<Offset>>() }
    var current by remember { mutableStateOf<List<Offset>?>(null) }
    var drawing by remember { mutableStateOf(-1) }
    var palmId by remember { mutableStateOf(-1) }
    val shape = RoundedCornerShape(Radius.l)
    val a11y = stringResource(R.string.hand_strip_a11y)
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(150.dp)
            .clip(shape)
            .background(ink.surfaceRaised)
            .border(1.dp, ink.outline, shape)
            .semantics { contentDescription = a11y }
            .testTag("practiceStrip"),
    ) {
        Canvas(
            Modifier
                .fillMaxSize()
                .pointerInteropFilter { e ->
                    fun big(i: Int) = e.getToolType(i) == MotionEvent.TOOL_TYPE_FINGER && e.getTouchMajor(i) / 2f >= palmRadiusDp * density
                    fun index(id: Int) = e.findPointerIndex(id)
                    fun guess() {
                        val pen = index(drawing)
                        val palm = index(palmId)
                        if (pen >= 0 && palm >= 0) onPalm(PalmGuess.hand(e.getX(pen), e.getX(palm)))
                    }
                    when (e.actionMasked) {
                        MotionEvent.ACTION_DOWN -> {
                            // A lone touch writes, whatever its size: a finger can be broad.
                            drawing = e.getPointerId(0)
                            palmId = -1
                            current = listOf(Offset(e.getX(0), e.getY(0)))
                        }
                        MotionEvent.ACTION_POINTER_DOWN -> {
                            val i = e.actionIndex
                            val d = index(drawing)
                            if (big(i)) {
                                palmId = e.getPointerId(i)
                                guess()
                            } else if (d >= 0 && big(d) && palmId == -1) {
                                // The first touch was the palm, resting before the pen came down.
                                palmId = drawing
                                drawing = e.getPointerId(i)
                                current = listOf(Offset(e.getX(i), e.getY(i)))
                                guess()
                            }
                        }
                        MotionEvent.ACTION_MOVE -> {
                            val d = index(drawing)
                            if (d >= 0) {
                                val pts = current.orEmpty().toMutableList()
                                for (h in 0 until e.historySize) pts += Offset(e.getHistoricalX(d, h), e.getHistoricalY(d, h))
                                pts += Offset(e.getX(d), e.getY(d))
                                current = pts
                            }
                            if (palmId != -1) guess()
                        }
                        MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP, MotionEvent.ACTION_CANCEL -> {
                            val id = e.getPointerId(e.actionIndex)
                            if (id == drawing || e.actionMasked != MotionEvent.ACTION_POINTER_UP) {
                                current?.let { strokes += it }
                                current = null
                                drawing = -1
                            }
                            if (id == palmId || e.actionMasked != MotionEvent.ACTION_POINTER_UP) palmId = -1
                        }
                    }
                    true
                },
        ) {
            val step = 22.dp.toPx()
            var y = step / 2
            while (y < size.height) {
                var x = step / 2
                while (x < size.width) {
                    drawCircle(ink.outline, radius = 1.2.dp.toPx(), center = Offset(x, y))
                    x += step
                }
                y += step
            }
            (strokes + listOfNotNull(current)).forEach { pts ->
                if (pts.isEmpty()) return@forEach
                val path = Path().apply {
                    moveTo(pts[0].x, pts[0].y)
                    if (pts.size == 1) lineTo(pts[0].x + 0.1f, pts[0].y)
                    for (k in 1 until pts.size) lineTo(pts[k].x, pts[k].y)
                }
                drawPath(path, ink.onSurface, style = Stroke(3.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
            }
        }
        Text(
            stringResource(R.string.hand_strip_label),
            style = MaterialTheme.typography.labelSmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier.align(Alignment.TopStart).padding(start = Spacing.s3, top = Spacing.s2),
        )
        if (strokes.isEmpty() && current == null) {
            Text(
                stringResource(if (finger) R.string.hand_strip_finger else R.string.hand_strip_pen),
                style = MaterialTheme.typography.headlineSmall.copy(fontFamily = ReadingFont, fontStyle = FontStyle.Italic),
                color = ink.onSurfaceMuted.copy(alpha = 0.7f),
                modifier = Modifier.align(Alignment.CenterStart).padding(start = Spacing.s6),
            )
        } else {
            StepLink(stringResource(R.string.hand_clear), Modifier.align(Alignment.TopEnd).testTag("practiceClear")) {
                strokes.clear()
                current = null
            }
        }
    }
}

/** What the system reports about a pen: none, one with pressure, or one with tilt too. */
private enum class PenKind { None, Pressure, Tilt }

/** The pen the system reports, and its name when the system gives one a person would know. */
private data class PenFound(val kind: PenKind, val name: String?)

private fun penKind(context: Context): PenFound {
    val input = context.getSystemService(InputManager::class.java) ?: return PenFound(PenKind.None, null)
    var kind = PenKind.None
    var name: String? = null
    for (id in input.inputDeviceIds) {
        val device: InputDevice = input.getInputDevice(id) ?: continue
        if (!device.supportsSource(InputDevice.SOURCE_STYLUS)) continue
        kind = if (device.getMotionRange(MotionEvent.AXIS_TILT) != null) PenKind.Tilt else maxOf(kind, PenKind.Pressure)
        val external = android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.Q && device.isExternal
        name = name ?: PenNames.shown(device.name, external)
    }
    return PenFound(kind, name)
}

/** "Your pen · pressure and tilt work" with "No pen?", or "Writing with your finger" with "Use a pen". */
@Composable
private fun PenStatusRow(finger: Boolean, onNoPen: () -> Unit, onUsePen: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val found = remember { penKind(context) }
    val kind = found.kind
    // Flow 11: the pen's own name where the system gives one ("Your pen" otherwise).
    // Flow 11 `hand`: "Stylus detected · pressure and tilt work", or waiting for one.
    val title = when {
        finger -> stringResource(R.string.hand_finger)
        kind == PenKind.None -> stringResource(R.string.hand_pen_waiting)
        found.name != null -> "⁨${found.name}⁩"
        else -> stringResource(R.string.hand_pen)
    }
    val detail = when {
        finger -> stringResource(R.string.hand_finger_detail)
        kind == PenKind.Tilt -> stringResource(R.string.hand_pen_pressure_tilt)
        kind == PenKind.Pressure -> stringResource(R.string.hand_pen_pressure)
        else -> stringResource(R.string.hand_pen_waiting_detail)
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Radius.m))
            .background(ink.surfaceRaised)
            .padding(start = Spacing.s3, end = Spacing.s1)
            .heightIn(min = Size.hitTarget + 4.dp)
            .testTag("penStatus"),
    ) {
        val known = finger || kind != PenKind.None
        Icon(
            painterResource(if (known) R.drawable.ic_check else R.drawable.ic_kb_pen),
            contentDescription = null,
            tint = if (known) ink.accent else ink.onSurfaceMuted,
            modifier = Modifier.size(20.dp).background(if (known) ink.accentContainer else androidx.compose.ui.graphics.Color.Transparent, CircleShape).padding(3.dp),
        )
        Text(
            buildAnnotatedString {
                withStyle(SpanStyle(fontWeight = FontWeight.SemiBold)) { append(title) }
                if (detail != null) withStyle(SpanStyle(color = ink.onSurfaceMuted)) {
                    append(" · ")
                    append(detail)
                }
            },
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurface,
            modifier = Modifier.weight(1f).padding(horizontal = Spacing.s2),
        )
        StepLink(
            stringResource(if (finger) R.string.hand_use_pen else R.string.hand_no_pen),
            Modifier.testTag(if (finger) "handUsePen" else "handNoPen"),
            onClick = if (finger) onUsePen else onNoPen,
        )
    }
}

/** The step's text links (Clear, No pen?, Use a pen, Change): accent text at least the hit target tall. */
@Composable
private fun StepLink(label: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    TextButton(onClick = onClick, modifier = modifier.heightIn(min = Size.hitTarget)) {
        Text(label, style = MaterialTheme.typography.labelLarge, color = LocalInkColors.current.accent)
    }
}
