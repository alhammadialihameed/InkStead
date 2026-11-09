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
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont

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
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        Heading(R.string.hand_title)
        Text(stringResource(R.string.hand_body), style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted)
    }
    // Left on the left and right on the right, in every language.
    val direction = LocalLayoutDirection.current
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.fillMaxWidth().selectableGroup()) {
            WritingHand.entries.forEach { h ->
                CompositionLocalProvider(LocalLayoutDirection provides direction) {
                    HandCard(h, selected = hand == h, suggested = hand == null && guess == h, modifier = Modifier.weight(1f)) {
                        settings.updateWritingHand(h)
                    }
                }
            }
        }
    }
    val hint = when {
        hand == WritingHand.Right -> R.string.hand_hint_right
        hand == WritingHand.Left -> R.string.hand_hint_left
        guess == WritingHand.Right -> R.string.hand_guess_right
        guess == WritingHand.Left -> R.string.hand_guess_left
        else -> R.string.hand_hint_palm
    }
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
        PracticeStrip(finger = finger, palmRadiusDp = settings.palm.radius, onPalm = { if (settings.writingHand == null) guess = it })
        Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            Icon(painterResource(R.drawable.ic_kb_pen), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.padding(top = 2.dp).size(16.dp))
            Text(stringResource(hint), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.testTag("handHint"))
        }
    }
    PenStatusRow(
        finger = finger,
        onNoPen = {
            fingerBefore = settings.fingerDrawing
            settings.updateFingerDrawing(FingerDrawing.Always)
        },
        onUsePen = {
            settings.updateFingerDrawing(fingerBefore?.takeIf { it != FingerDrawing.Always } ?: FingerDrawing.Automatic)
            fingerBefore = null
        },
    )
    PrimaryButton(R.string.onb_continue, "handContinue", enabled = hand != null, onClick = onContinue)
}

/** A hand card: a small page with the pen and the resting palm, the name, and a radio mark. */
@Composable
private fun HandCard(hand: WritingHand, selected: Boolean, suggested: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(Radius.l)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = modifier
            .heightIn(min = 88.dp)
            .clip(shape)
            .background(if (selected) ink.accentContainer else ink.surfaceRaised)
            .border(if (selected) 2.dp else if (suggested) 1.5.dp else 1.dp, if (selected || suggested) ink.accent else ink.outline, shape)
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .padding(start = Spacing.s2, end = Spacing.s4, top = Spacing.s2, bottom = Spacing.s2)
            .testTag("hand-${hand.name}"),
    ) {
        HandPicture(hand, Modifier.size(width = 64.dp, height = 64.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
            Text(
                stringResource(if (hand == WritingHand.Left) R.string.hand_left else R.string.hand_right),
                style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
                color = if (selected) ink.onAccentContainer else ink.onSurface,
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
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(24.dp)
                .border(2.dp, if (selected) ink.accent else ink.outlineStrong, CircleShape)
                .padding(5.dp),
        ) {
            if (selected) Box(Modifier.fillMaxSize().background(ink.accent, CircleShape))
        }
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
            TextButton(
                onClick = { strokes.clear(); current = null },
                modifier = Modifier.align(Alignment.TopEnd).heightIn(min = Size.hitTarget).testTag("practiceClear"),
            ) {
                Text(stringResource(R.string.hand_clear), style = MaterialTheme.typography.labelLarge, color = ink.accent)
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
    val title = when {
        finger -> stringResource(R.string.hand_finger)
        found.name != null -> "⁨${found.name}⁩"
        else -> stringResource(R.string.hand_pen)
    }
    val detail = when {
        finger -> stringResource(R.string.hand_finger_detail)
        kind == PenKind.Tilt -> stringResource(R.string.hand_pen_pressure_tilt)
        kind == PenKind.Pressure -> stringResource(R.string.hand_pen_pressure)
        else -> null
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
        TextButton(onClick = if (finger) onUsePen else onNoPen, modifier = Modifier.heightIn(min = Size.hitTarget).testTag(if (finger) "handUsePen" else "handNoPen")) {
            Text(stringResource(if (finger) R.string.hand_use_pen else R.string.hand_no_pen), style = MaterialTheme.typography.labelLarge, color = ink.accent)
        }
    }
}
