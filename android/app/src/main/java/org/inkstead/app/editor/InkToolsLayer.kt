// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.border
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.inkFadeIn
import org.inkstead.app.design.inkFadeOut
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.EraserMode
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.StrokeInput
import org.inkstead.app.ink.ViewTransform
import org.inkstead.app.inktools.FingerModifiers
import org.inkstead.app.inktools.LiveMathLine
import org.inkstead.app.inktools.LiveMathMode
import org.inkstead.app.inktools.LiveMathPage
import kotlin.math.roundToInt
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkTextField
import org.inkstead.inkdesign.LiveMathAnswerTokens
import org.inkstead.app.math.LiveMathCorrection
import org.inkstead.app.math.MathPrefs
import org.inkstead.app.math.SearchMathBridge

// M10 on the notebook page: the chip next to a held finger (PEN-31, flow 12 chip A1) and live math
// (AUD-21, flow 12: page A1, card A1, errors A1, page-menu switch A2).

/**
 * The behavior a held finger gives, and where the finger is (view px). [eraser] is the eraser's mode
 * now, so the chip names the other one.
 */
data class FingerChip(val behavior: String, val x: Float, val y: Float, val eraser: EraserMode = EraserMode.Precise)

/** A behavior's name, as in the settings. */
@Composable
fun behaviorLabel(behavior: String): String = stringResource(behaviorLabelRes(behavior))

internal fun behaviorLabelRes(behavior: String): Int = when (behavior) {
    FingerModifiers.FILL -> R.string.finger_fill
    FingerModifiers.STRAIGHT_LINE -> R.string.finger_straight_line
    FingerModifiers.OTHER_ERASER -> R.string.finger_other_eraser
    FingerModifiers.ADD_TO_SELECTION -> R.string.finger_add_selection
    FingerModifiers.REMOVE_FROM_SELECTION -> R.string.finger_remove_selection
    FingerModifiers.KEEP_PROPORTIONS -> R.string.finger_keep_proportions
    FingerModifiers.FROM_CENTER -> R.string.finger_from_center
    else -> R.string.finger_nothing
}

/** The chip says what will happen (T2): the eraser's other mode by name, "Whole stroke" or "Precise". */
internal fun chipLabelRes(behavior: String, eraser: EraserMode): Int = when {
    behavior != FingerModifiers.OTHER_ERASER -> behaviorLabelRes(behavior)
    eraser == EraserMode.Precise -> R.string.eraser_whole
    else -> R.string.eraser_precise
}

/**
 * Where the chip goes (view px): centered just above the finger, moved inward so it stays whole
 * near the side edges, and below the finger when there is no room above it.
 */
internal fun chipOffset(fingerX: Float, fingerY: Float, width: Float, chipWidth: Float, above: Float, below: Float, margin: Float): Pair<Float, Float> {
    val x = (fingerX - chipWidth / 2).coerceIn(margin, (width - chipWidth - margin).coerceAtLeast(margin))
    val y = if (fingerY - above >= margin) fingerY - above else fingerY + below
    return x to y
}

private fun behaviorIcon(behavior: String): Int = when (behavior) {
    FingerModifiers.FILL -> R.drawable.ic_highlighter_fill
    FingerModifiers.OTHER_ERASER -> R.drawable.ic_eraser_other
    FingerModifiers.ADD_TO_SELECTION, FingerModifiers.REMOVE_FROM_SELECTION -> R.drawable.ic_lasso_plus
    FingerModifiers.KEEP_PROPORTIONS -> R.drawable.ic_keep_proportions
    FingerModifiers.FROM_CENTER -> R.drawable.ic_from_center
    else -> R.drawable.ic_straight_line
}

/**
 * A pill on the raised surface just above the held finger, with the behavior's icon in the accent
 * color and its name. Shifts inward near the edges; fades when the finger lifts.
 */
@Composable
fun FingerChipLayer(chip: FingerChip?, showHint: Boolean = true, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    var last by remember { mutableStateOf<FingerChip?>(null) }
    val active = if (showHint) chip else null
    if (active != null) last = active
    BoxWithConstraints(modifier.fillMaxSize()) {
        val density = LocalDensity.current
        val shown = last ?: return@BoxWithConstraints
        val widthPx = with(density) { maxWidth.toPx() }
        val (x, y) = with(density) {
            chipOffset(shown.x, shown.y, widthPx, 180.dp.toPx(), above = 64.dp.toPx(), below = 36.dp.toPx(), margin = 8.dp.toPx())
        }
        // The ring round where the finger rests (finger-chip.json: a 2 pt lasso ring on its halo).
        val ring = 44.dp
        AnimatedVisibility(
            visible = active != null,
            enter = inkFadeIn(Motion.crossfade),
            exit = inkFadeOut(Motion.crossfade),
            modifier = Modifier.absoluteOffset {
                val r = (ring / 2).roundToPx()
                IntOffset(shown.x.roundToInt() - r, shown.y.roundToInt() - r)
            },
        ) {
            Box(
                Modifier
                    .size(ring)
                    .border(4.dp, org.inkstead.inkdesign.FingerChipTokens.halo(ink), CircleShape)
                    .padding(1.dp)
                    .border(2.dp, org.inkstead.inkdesign.FingerChipTokens.ring(ink), CircleShape)
                    .testTag("fingerRing"),
            )
        }
        AnimatedVisibility(
            visible = active != null,
            enter = inkFadeIn(Motion.crossfade),
            exit = inkFadeOut(Motion.crossfade),
            modifier = Modifier.absoluteOffset { IntOffset(x.roundToInt(), y.roundToInt()) }.width(180.dp),
        ) {
            Box(contentAlignment = Alignment.Center) {
                // finger-chip.json: a lasso-colored pill, its label and icon in the page color, on a page-colored halo.
                Surface(
                    color = org.inkstead.inkdesign.FingerChipTokens.pill(ink),
                    shape = RoundedCornerShape(999.dp),
                    border = BorderStroke(2.dp, org.inkstead.inkdesign.FingerChipTokens.halo(ink)),
                    shadowElevation = 6.dp,
                    modifier = Modifier.testTag("fingerChip"),
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 7.dp),
                    ) {
                        val label = org.inkstead.inkdesign.FingerChipTokens.label(ink)
                        Icon(painterResource(behaviorIcon(shown.behavior)), contentDescription = null, tint = label, modifier = Modifier.size(18.dp))
                        Text(stringResource(chipLabelRes(shown.behavior, shown.eraser)), style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.SemiBold, color = label)
                    }
                }
            }
        }
    }
}

/** The "Live math" item in the page menu: Off, This page, Notebook (flow 12, switch A2). */
@Composable
fun LiveMathMenuItem(controller: EditorController, close: () -> Unit) {
    val ink = LocalInkColors.current
    var mode by remember(controller, controller.state.currentPage.id) { mutableStateOf(controller.liveMathMode()) }
    Column(
        verticalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp).widthIn(max = 320.dp).testTag("liveMathItem"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Icon(painterResource(R.drawable.ic_sigma), contentDescription = null, tint = ink.onSurface, modifier = Modifier.size(20.dp))
            Column {
                Text(stringResource(R.string.live_math), style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold, color = ink.onSurface)
                Text(stringResource(R.string.live_math_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
        }
        Row(
            horizontalArrangement = Arrangement.spacedBy(2.dp),
            modifier = Modifier.clip(RoundedCornerShape(10.dp)).background(ink.surfaceSunken).padding(2.dp),
        ) {
            listOf(LiveMathMode.Off to R.string.live_math_off, LiveMathMode.Page to R.string.live_math_page, LiveMathMode.Notebook to R.string.live_math_notebook)
                .forEach { (m, label) ->
                    val on = m == mode
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(8.dp))
                            .background(if (on) ink.surfaceRaised else Color.Transparent)
                            .clickable {
                                controller.setLiveMathMode(m, reportMissingReader = false)
                                mode = controller.liveMathMode()
                            }
                            .semantics { role = Role.RadioButton; selected = on }
                            .padding(vertical = 8.dp)
                            .testTag("liveMath_${m.key}"),
                    ) {
                        Text(stringResource(label), style = MaterialTheme.typography.labelLarge, fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal, color = ink.onSurface)
                    }
                }
        }
        // The compact pages panel replaces the canvas, including its toast host.
        val needsReader = org.inkstead.app.inktools.liveMathNeedsReader(mode, controller.canReadLiveMath)
        Text(
            stringResource(if (needsReader) R.string.live_math_no_reader else R.string.live_math_scope),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
        )
    }
}

/** What live math shows on the page on screen, shared by the layer and the page's tap handler. */
@Stable
class LiveMathUi {
    var rawPage by mutableStateOf(LiveMathPage())
    var page by mutableStateOf(LiveMathPage())
    /** User corrections to recognized variable values (e.g. `"t" -> "1.5"`). */
    var corrections by mutableStateOf<Map<String, String>>(emptyMap())
    /** The answer whose card is open. */
    var card by mutableStateOf<LiveMathLine?>(null)
    /** Answers hidden with "Hide", by their strokes, while the notebook is open. */
    var hidden by mutableStateOf(setOf<String>())
    /** Answers kept as ink: the ink stands in their place, so the live answer is not drawn over it. */
    var kept by mutableStateOf(setOf<String>())
    /** The flash after a change: lines and names, and when it started. */
    var flashLines by mutableStateOf(setOf<Int>())
    var flashNames by mutableStateOf(setOf<String>())
    var flashSerial by mutableStateOf(0)

    fun applyRawPage(
        raw: LiveMathPage,
        evaluate: (String) -> String? = ::defaultEvaluate,
        displayText: (String) -> String? = ::defaultDisplayText,
    ): LiveMathPage {
        rawPage = raw
        val resolved = if (corrections.isEmpty()) raw else LiveMathCorrection.apply(corrections, raw, evaluate, displayText)
        page = resolved
        card = card?.let { open -> resolved.line(open.line) }
        return resolved
    }

    fun setCorrection(
        symbol: String,
        value: String,
        evaluate: (String) -> String? = ::defaultEvaluate,
        displayText: (String) -> String? = ::defaultDisplayText,
    ): LiveMathPage {
        val trimmed = value.trim()
        corrections = if (trimmed.isEmpty()) corrections - symbol else corrections + (symbol to trimmed)
        val resolved = if (corrections.isEmpty()) rawPage else LiveMathCorrection.apply(corrections, rawPage, evaluate, displayText)
        page = resolved
        card = card?.let { open -> resolved.line(open.line) }
        if (resolved.updated.isNotEmpty()) {
            flashLines = resolved.updated.toSet()
            flashNames = resolved.changed.toSet()
            flashSerial++
        }
        return resolved
    }

    fun clearCorrection(
        symbol: String,
        evaluate: (String) -> String? = ::defaultEvaluate,
        displayText: (String) -> String? = ::defaultDisplayText,
    ): LiveMathPage = setCorrection(symbol, "", evaluate, displayText)

    private fun defaultEvaluate(expr: String): String? =
        runCatching { SearchMathBridge.math?.evaluate(expr, MathPrefs.settings)?.text }.getOrNull()

    private fun defaultDisplayText(expr: String): String? =
        runCatching { SearchMathBridge.math?.displayText(expr, MathPrefs.settings) }.getOrNull()

    fun key(l: LiveMathLine): String = l.strokes.joinToString(",").ifEmpty { "text:${l.text}" }

    fun visible(l: LiveMathLine): Boolean = l.answer.isNotEmpty() && key(l) !in hidden && key(l) !in kept

    /** Where an answer sits on the page, in page points, with a little room around it: for taps and TalkBack. */
    fun answerRect(l: LiveMathLine): InkRect {
        val h = l.bbox.height.coerceAtLeast(12f)
        val w = (l.answer.length * h * 0.55f).coerceAtLeast(h)
        return InkRect(l.answerX - 4f, l.answerY - 4f, w + 8f, h + 8f)
    }

    /** The answer at page point ([x], [y]), for a tap: up to 40 page units beside it count (`f12_math`). */
    fun answerAt(x: Float, y: Float): LiveMathLine? = page.lines.firstOrNull { l ->
        if (!visible(l)) return@firstOrNull false
        val r = answerRect(l)
        x >= r.x - TAP_ROOM && x <= r.right + TAP_ROOM && y >= r.y && y <= r.bottom
    }

    /** Opens the card of [l], or closes it when it is open. */
    fun toggleCard(l: LiveMathLine) {
        card = if (card?.line == l.line) null else l
    }
}

/** How far beside an answer a tap still opens it, in page units (live-math-answer.json). */
private const val TAP_ROOM = 40f

/** What a problem says on the page, in the app's language: Loop, Undefined, or ? (errors A1). */
private fun problemWord(context: Context, l: LiveMathLine): String = when (l.status) {
    "loop" -> context.getString(R.string.live_math_problem_loop)
    "undefined" -> context.getString(R.string.live_math_undefined_title)
    else -> l.answer
}

/** A tap on the page: opens or closes an answer's card. True when it was used. */
fun liveMathTap(ui: LiveMathUi, x: Float, y: Float): Boolean {
    val hit = ui.answerAt(x, y)
    if (hit == null) {
        if (ui.card != null) { ui.card = null; return true }
        return false
    }
    ui.toggleCard(hit)
    return true
}

/** The warm flash after a change (AUD-21): the highlighter's yellow, the same in every theme. */
private val FLASH = InkTokens.Ink.hlYellow

/**
 * The answers after `=`, the soft highlight on declared names, the warm flash after a change, the
 * card under a tapped answer, and the toast. Answers are drawn, never written into the page.
 */
@Composable
fun LiveMathLayer(controller: EditorController, ui: LiveMathUi, transform: ViewTransform?, onToast: (String) -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    DisposableEffect(controller) {
        val l: (LiveMathPage) -> Unit = { p ->
            val resolved = ui.applyRawPage(p)
            if (resolved.changed.isNotEmpty() && resolved.updated.isNotEmpty()) {
                ui.flashLines = resolved.updated.toSet()
                ui.flashNames = resolved.changed.toSet()
                ui.flashSerial++
                onToast(
                    context.resources.getQuantityString(
                        R.plurals.live_math_changed,
                        resolved.updated.size,
                        resolved.changed.joinToString(", "),
                        resolved.updated.size,
                    ),
                )
            }
        }
        ui.applyRawPage(controller.liveMath)
        controller.addLiveMathListener(l)
        // The page on screen when the notebook opens.
        controller.refreshLiveMath(recognize = true)
        onDispose { controller.removeLiveMathListener(l) }
    }
    val t = transform ?: return
    val page = ui.page
    if (!page.on || page.lines.isEmpty()) return
    val flash = remember { Animatable(0f) }
    LaunchedEffect(ui.flashSerial) {
        if (ui.flashSerial == 0) return@LaunchedEffect
        flash.snapTo(1f)
        // Flashes once in a warm tint (AUD-21).
        flash.animateTo(0f, Motion.reminder.spec())
    }
    // Live math (live-math-answer.json): the name mark, the answer and its ring, problems in warning.
    val nameMark = LiveMathAnswerTokens.nameMark(ink)
    // Ink blue, or the pen's color when Math settings say so (A1).
    val answerColor = if (org.inkstead.app.math.MathPrefs.answerPenColor) {
        Color(org.inkstead.app.ink.InkColor.toArgb(controller.state.styles.getValue(controller.state.lastPen).color))
    } else {
        LiveMathAnswerTokens.answer(ink)
    }
    val warning = ink.warning
    val problemPlate = LiveMathAnswerTokens.problemPlate(ink)
    Canvas(Modifier.fillMaxSize().testTag("liveMathLayer")) {
        // In the UI font, drawn solid, so an answer never reads as the person's own ink (Ali 2026-11-26).
        val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
            typeface = android.graphics.Typeface.DEFAULT
        }
        for (l in page.lines) {
            val nameRect = l.nameSpan
            if (nameRect != null && l.active) {
                val pad = 3f * t.scale
                val tl = Offset(t.toScreenX(nameRect.x) - pad, t.toScreenY(nameRect.y) - pad / 2)
                val size = Size(nameRect.width * t.scale + 2 * pad, nameRect.height * t.scale + pad)
                val f = if (l.name in ui.flashNames) flash.value else 0f
                drawRoundRect(nameMark, tl, size, CornerRadius(4f * t.scale), alpha = 0.35f)
                if (f > 0f) drawRoundRect(FLASH, tl, size, CornerRadius(4f * t.scale), alpha = 0.55f * f)
            }
            if (!ui.visible(l)) continue
            val h = l.bbox.height.coerceAtLeast(12f) * t.scale
            val textSize = h * 0.8f
            val x = t.toScreenX(l.answerX)
            val baseline = t.toScreenY(l.answerY) + h * 0.8f
            paint.textSize = textSize
            paint.isFakeBoldText = l.isError
            val color = if (l.isError) warning else answerColor
            paint.color = android.graphics.Color.argb(255, (color.red * 255).toInt(), (color.green * 255).toInt(), (color.blue * 255).toInt())
            val shown = if (l.isError) problemWord(context, l) else l.answer
            val w = paint.measureText(shown)
            // A problem stands on a warm plate, so it reads on the page in every theme (`problem-plate`).
            if (l.isError) drawRoundRect(problemPlate, Offset(x - 4f, baseline - textSize - 2f), Size(w + 8f, textSize * 1.35f), CornerRadius(6f))
            val f = if (l.line in ui.flashLines) flash.value else 0f
            if (f > 0f) drawRoundRect(FLASH, Offset(x - 4f, baseline - textSize), Size(w + 8f, textSize * 1.3f), CornerRadius(6f), alpha = 0.35f * f)
            if (ui.card?.line == l.line) {
                drawRoundRect(LiveMathAnswerTokens.ring(ink), Offset(x - 6f, baseline - textSize - 2f), Size(w + 12f, textSize * 1.35f), CornerRadius(6f), alpha = 0.10f)
                drawRoundRect(LiveMathAnswerTokens.ring(ink), Offset(x - 6f, baseline - textSize - 2f), Size(w + 12f, textSize * 1.35f), CornerRadius(6f), style = Stroke(2.dp.toPx()))
            }
            drawContext.canvas.nativeCanvas.drawText(shown, x, baseline, paint)
            if (l.isError) {
                // Errors A1: a dotted underline in the warning color.
                drawLine(warning, Offset(x, baseline + 4f), Offset(x + w, baseline + 4f), strokeWidth = 2.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(3f, 4f)))
            }
        }
    }
    LiveMathAnswerNodes(ui, t)
}

/**
 * Each answer for TalkBack, over where it is drawn: read when it appears or changes (a polite live
 * region, Material 3 accessibility), and activating it opens its card. Touches go through to the page.
 */
@Composable
private fun LiveMathAnswerNodes(ui: LiveMathUi, t: ViewTransform) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val density = LocalDensity.current
    Box(Modifier.fillMaxSize()) {
        for (l in ui.page.lines) {
            if (!ui.visible(l)) continue
            val r = ui.answerRect(l)
            // A problem is read as what is wrong ("V isn't on this page"), not "Answer ?".
            val label = if (l.isError) problemTitle(context, l) else uiResources.getString(R.string.live_math_answer, l.answer)
            Box(
                Modifier
                    .absoluteOffset { t.toScreenRect(r).let { s -> IntOffset(s.x.roundToInt(), s.y.roundToInt()) } }
                    // At least 48 dp for TalkBack and touch (Material 3).
                    .size(
                        maxOf(with(density) { (r.width * t.scale).toDp() }, 48.dp),
                        maxOf(with(density) { (r.height * t.scale).toDp() }, 48.dp),
                    )
                    .semantics {
                        contentDescription = label
                        liveRegion = LiveRegionMode.Polite
                        role = Role.Button
                        onClick { ui.toggleCard(l); true }
                    }
                    .testTag("liveMathAnswer-${l.line}"),
            )
        }
    }
}

/** The card of a tapped answer, drawn above the tool tray (call it after the tray). */
@Composable
fun LiveMathCardLayer(
    controller: EditorController,
    ui: LiveMathUi,
    transform: ViewTransform?,
    onToast: (String, Pair<String, () -> Unit>?) -> Unit = { _, _ -> },
) {
    val t = transform ?: return
    val open = ui.card ?: return
    if (!ui.page.on) return
    LiveMathCard(controller, ui, open, t, onToast)
}

/** The card under a tapped answer (card A1), or what is wrong with it (errors A1). */
@Composable
private fun LiveMathCard(
    controller: EditorController,
    ui: LiveMathUi,
    line: LiveMathLine,
    t: ViewTransform,
    onToast: (String, Pair<String, () -> Unit>?) -> Unit,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val density = LocalDensity.current
    val answerX = t.toScreenX(line.answerX)
    val lineTop = t.toScreenY(line.bbox.y)
    val lineBottom = t.toScreenY(line.bbox.y) + line.bbox.height * t.scale
    // Under the answer (card A1); above the line when the tray or the edge leaves no room below.
    val gap = with(density) { 8.dp.toPx() }
    val trayRoom = with(density) { 120.dp.toPx() }
    androidx.compose.ui.layout.Layout(
        content = {
        Surface(
            color = ink.surfaceRaised,
            shape = RoundedCornerShape(14.dp),
            // The lasso edge keeps the card apart from the page in every theme (`card-edge`).
            border = BorderStroke(1.dp, LiveMathAnswerTokens.cardEdge(ink)),
            shadowElevation = 8.dp,
            modifier = Modifier
                .widthIn(max = 360.dp)
                .semantics { paneTitle = uiResources.getString(if (line.isError) R.string.live_math_problem else R.string.live_math_answer_title) }
                .testTag("liveMathCard"),
        ) {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                // Previous / Next answer and where this one is ("2 / 8"), in line order (card A1).
                val answers = ui.page.lines.filter { it.isError || ui.visible(it) }.sortedBy { it.line }
                val at = answers.indexOfFirst { it.line == line.line }
                if (answers.size > 1 && at >= 0) {
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                        Text(
                            stringResource(R.string.live_math_step, at + 1, answers.size),
                            style = MaterialTheme.typography.labelMedium,
                            color = LiveMathAnswerTokens.step(ink),
                            modifier = Modifier.weight(1f).testTag("liveMathStep"),
                        )
                        org.inkstead.inkdesign.InkIconButton(
                            painterResource(R.drawable.ic_chevron_up), stringResource(R.string.live_math_previous), { ui.card = answers[at - 1] },
                            enabled = at > 0, modifier = Modifier.testTag("liveMathPrevious"),
                        )
                        org.inkstead.inkdesign.InkIconButton(
                            painterResource(R.drawable.ic_chevron_down), stringResource(R.string.live_math_next), { ui.card = answers[at + 1] },
                            enabled = at < answers.size - 1, modifier = Modifier.testTag("liveMathNext"),
                        )
                    }
                }
                if (line.isError) {
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.Top) {
                        Icon(painterResource(R.drawable.ic_help_circle), contentDescription = null, tint = ink.warning, modifier = Modifier.size(22.dp))
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(errorTitle(line), style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
                            Text(errorBody(line), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                        }
                    }
                    // Every problem card closes with Done (errors A1).
                    InkButton(stringResource(R.string.done), { ui.card = null }, style = InkButtonStyle.Secondary, modifier = Modifier.align(Alignment.End).testTag("liveMathDone"))
                } else {
                    // The result first, big ("T ≈ 1.79"), then the working with the values filled in (card A1).
                    line.name?.let { name ->
                        Text("$name ≈ ${line.answer}", style = MaterialTheme.typography.titleLarge.copy(textDirection = TextDirection.Ltr), color = LiveMathAnswerTokens.result(ink), modifier = Modifier.testTag("liveMathResult"))
                    }
                    val filled = line.filled.removeSuffix(" =") + " = " + line.answer
                    Text(filled, style = MaterialTheme.typography.bodyMedium.copy(textDirection = TextDirection.Ltr), color = LiveMathAnswerTokens.working(ink))
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(stringResource(R.string.live_math_read_as), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                        Text(line.latex, style = MaterialTheme.typography.bodySmall.copy(textDirection = TextDirection.Ltr, fontSize = 13.sp), color = ink.onSurface)
                    }
                    if (line.uses.isNotEmpty()) {
                        Text(stringResource(R.string.live_math_uses, joinNames(context, line.uses)), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    }
                    val editable = remember(line, ui.page.lines, ui.corrections) {
                        LiveMathCorrection.editableValues(line, ui.page.lines, ui.corrections)
                    }
                    var editingSymbol by remember(line.line) { mutableStateOf<String?>(null) }
                    var draftValue by remember(line.line, editingSymbol) {
                        mutableStateOf(editable.firstOrNull { it.symbol == editingSymbol }?.currentValue.orEmpty())
                    }
                    if (editable.isNotEmpty()) {
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            editable.forEach { item ->
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                    modifier = Modifier.fillMaxWidth(),
                                ) {
                                    Text(
                                        stringResource(R.string.live_math_value_of, item.symbol),
                                        style = MaterialTheme.typography.labelMedium,
                                        color = ink.onSurfaceMuted,
                                        modifier = Modifier.weight(1f),
                                    )
                                    InkButton(
                                        item.currentValue,
                                        {
                                            editingSymbol = if (editingSymbol == item.symbol) null else item.symbol
                                            draftValue = item.currentValue
                                        },
                                        style = if (item.isCorrected) InkButtonStyle.Primary else InkButtonStyle.Secondary,
                                        modifier = Modifier.testTag("liveMathCorrect-${item.symbol}"),
                                    )
                                }
                            }
                            editingSymbol?.let { sym ->
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                                    modifier = Modifier.fillMaxWidth(),
                                ) {
                                    InkTextField(
                                        value = draftValue,
                                        onValueChange = { draftValue = it },
                                        label = stringResource(R.string.live_math_value_of, sym),
                                        modifier = Modifier.weight(1f).testTag("liveMathCorrectField"),
                                        showLabel = false,
                                    )
                                    InkButton(
                                        stringResource(R.string.live_math_apply_value),
                                        {
                                            ui.setCorrection(sym, draftValue)
                                            editingSymbol = null
                                        },
                                        enabled = draftValue.isNotBlank(),
                                        modifier = Modifier.testTag("liveMathCorrectApply"),
                                    )
                                    if (sym in ui.corrections) {
                                        InkButton(
                                            stringResource(R.string.live_math_reset_value),
                                            {
                                                ui.clearCorrection(sym)
                                                editingSymbol = null
                                            },
                                            style = InkButtonStyle.Quiet,
                                            modifier = Modifier.testTag("liveMathCorrectReset"),
                                        )
                                    }
                                }
                            }
                        }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        val undo = stringResource(R.string.undo)
                        // Keep as ink is the card's main action; each says what it did, with Undo where it changed the page.
                        InkButton(stringResource(R.string.live_math_keep), {
                            val key = ui.key(line)
                            val strokes = keepAsInk(controller, line)
                            ui.kept = ui.kept + key
                            ui.card = null
                            onToast(uiResources.getString(R.string.live_math_kept_toast), undo to {
                                repeat(strokes) { controller.undo() }
                                ui.kept = ui.kept - key
                            })
                        }, style = InkButtonStyle.Primary, modifier = Modifier.testTag("liveMathKeep"))
                        InkButton(stringResource(R.string.live_math_copy), {
                            copy(context, line.answer)
                            ui.card = null
                            onToast(uiResources.getString(R.string.live_math_copied_toast), null)
                        }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("liveMathCopy"))
                        InkButton(stringResource(R.string.live_math_hide), {
                            val key = ui.key(line)
                            ui.hidden = ui.hidden + key
                            ui.card = null
                            onToast(uiResources.getString(R.string.live_math_hidden_toast), undo to { ui.hidden = ui.hidden - key })
                        }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("liveMathHide"))
                    }
                }
            }
        }
        },
        modifier = Modifier.fillMaxSize(),
    ) { measurables, constraints ->
        val card = measurables.first().measure(constraints.copy(minWidth = 0, minHeight = 0))
        val x = answerX.roundToInt().coerceIn(8, (constraints.maxWidth - card.width - 8).coerceAtLeast(8))
        val below = lineBottom + gap
        val y = if (below + card.height > constraints.maxHeight - trayRoom) {
            (lineTop - gap - card.height).coerceAtLeast(gap)
        } else {
            below
        }
        layout(constraints.maxWidth, constraints.maxHeight) { card.place(x, y.roundToInt()) }
    }
}

@Composable
private fun errorTitle(l: LiveMathLine): String {
    val context = LocalContext.current
    return when (l.status) {
        "missing" -> stringResource(R.string.live_math_missing_title, joinNames(context, l.missing))
        "loop" -> stringResource(R.string.live_math_loop_title)
        "undefined" -> stringResource(R.string.live_math_undefined_title)
        else -> stringResource(R.string.live_math_syntax_title)
    }
}

@Composable
private fun errorBody(l: LiveMathLine): String {
    val context = LocalContext.current
    return when (l.status) {
        "missing" -> stringResource(R.string.live_math_missing_body, l.missing.firstOrNull().orEmpty())
        "loop" -> stringResource(R.string.live_math_loop_body, joinNames(context, l.loopLines.map { (it + 1).toString() }))
        "undefined" -> stringResource(R.string.live_math_undefined_body)
        // Always the app's own words: the core's detail is English only.
        else -> stringResource(R.string.live_math_syntax_body)
    }
}

/** "a", "a and b", "a, b and c" in the app's language. */
private fun joinNames(context: Context, names: List<String>): String = when (names.size) {
    0 -> ""
    1 -> names[0]
    else -> context.getString(R.string.live_math_and, names.dropLast(1).joinToString(", "), names.last())
}

private fun copy(context: Context, text: String) {
    val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager ?: return
    cm.setPrimaryClip(ClipData.newPlainText("answer", text))
}

/** "Keep as ink": the answer becomes normal strokes in the current pen, after the `=` (AUD-21). Returns how many. */
private fun keepAsInk(controller: EditorController, l: LiveMathLine): Int {
    val h = l.bbox.height.coerceAtLeast(12f) * 0.7f
    val top = l.answerY + l.bbox.height * 0.15f
    val strokes = AnswerInk.strokes(l.answer, l.answerX, top, h)
    for (stroke in strokes) controller.commitStroke(stroke)
    return strokes.size
}

/** What is wrong with a line, as its card's title says it; for TalkBack on the page. */
private fun problemTitle(context: Context, l: LiveMathLine): String = when (l.status) {
    "missing" -> context.getString(R.string.live_math_missing_title, joinNames(context, l.missing))
    "loop" -> context.getString(R.string.live_math_loop_title)
    "undefined" -> context.getString(R.string.live_math_undefined_title)
    else -> context.getString(R.string.live_math_syntax_title)
}

/**
 * A simple single-stroke hand for answers kept as ink: digits, the separators and a minus sign,
 * each glyph a few polylines in a box one unit wide and two high.
 */
object AnswerInk {
    private val glyphs: Map<Char, List<FloatArray>> = mapOf(
        '0' to listOf(floatArrayOf(0.5f, 0f, 0.1f, 0.3f, 0f, 1f, 0.1f, 1.7f, 0.5f, 2f, 0.9f, 1.7f, 1f, 1f, 0.9f, 0.3f, 0.5f, 0f)),
        '1' to listOf(floatArrayOf(0.2f, 0.4f, 0.6f, 0f, 0.6f, 2f)),
        '2' to listOf(floatArrayOf(0.05f, 0.45f, 0.4f, 0f, 0.9f, 0.3f, 0.85f, 0.8f, 0f, 2f, 1f, 2f)),
        '3' to listOf(floatArrayOf(0.05f, 0.2f, 0.5f, 0f, 0.9f, 0.4f, 0.4f, 0.95f, 0.95f, 1.4f, 0.55f, 2f, 0.05f, 1.8f)),
        '4' to listOf(floatArrayOf(0.75f, 2f, 0.75f, 0f, 0f, 1.4f, 1f, 1.4f)),
        '5' to listOf(floatArrayOf(0.95f, 0f, 0.15f, 0f, 0.1f, 0.9f, 0.6f, 0.8f, 0.95f, 1.35f, 0.55f, 2f, 0.05f, 1.8f)),
        '6' to listOf(floatArrayOf(0.85f, 0.1f, 0.35f, 0.3f, 0.05f, 1.3f, 0.4f, 2f, 0.9f, 1.6f, 0.6f, 1f, 0.1f, 1.2f)),
        '7' to listOf(floatArrayOf(0f, 0f, 1f, 0f, 0.35f, 2f)),
        '8' to listOf(floatArrayOf(0.5f, 1f, 0.1f, 0.5f, 0.5f, 0f, 0.9f, 0.5f, 0.5f, 1f, 0.05f, 1.5f, 0.5f, 2f, 0.95f, 1.5f, 0.5f, 1f)),
        '9' to listOf(floatArrayOf(0.9f, 0.8f, 0.4f, 1f, 0.1f, 0.5f, 0.5f, 0f, 0.9f, 0.5f, 0.75f, 2f)),
        '-' to listOf(floatArrayOf(0.1f, 1.1f, 0.9f, 1.1f)),
        '.' to listOf(floatArrayOf(0.4f, 1.9f, 0.45f, 2f)),
        ',' to listOf(floatArrayOf(0.5f, 1.85f, 0.3f, 2.3f)),
        '٫' to listOf(floatArrayOf(0.55f, 1.6f, 0.35f, 2.1f)),
        '?' to listOf(floatArrayOf(0.1f, 0.4f, 0.5f, 0f, 0.9f, 0.4f, 0.5f, 1f, 0.5f, 1.4f), floatArrayOf(0.5f, 1.9f, 0.52f, 2f)),
        'e' to listOf(floatArrayOf(0.1f, 1.4f, 0.9f, 1.4f, 0.6f, 1f, 0.1f, 1.3f, 0.3f, 2f, 0.9f, 1.85f)),
    )

    /** The strokes of [text], starting at ([x], [top]) with glyphs [height] high. */
    fun strokes(text: String, x: Float, top: Float, height: Float): List<List<InkPoint>> {
        val unit = height / 2f
        var cx = x
        var t = 0
        val out = ArrayList<List<InkPoint>>()
        for (ch in text) {
            val glyph = glyphs[ch]
            if (glyph != null) {
                for (line in glyph) {
                    val pts = ArrayList<InkPoint>()
                    var k = 0
                    while (k + 1 < line.size) {
                        pts += InkPoint(cx + line[k] * unit, top + line[k + 1] * unit, 0.5f, StrokeInput.UNKNOWN, StrokeInput.UNKNOWN, t)
                        t += 16
                        k += 2
                    }
                    out += pts
                }
            }
            cx += unit * if (ch == '.' || ch == ',' || ch == '٫') 0.7f else 1.35f
        }
        return out
    }
}
