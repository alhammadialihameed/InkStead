// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.math

import org.inkstead.inkdesign.InkSlider
import org.inkstead.inkdesign.InkFilterChip
import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.sheetSurface
import org.inkstead.app.editor.CanvasScreenState
import org.inkstead.app.editor.GraphDrawing
import org.inkstead.app.editor.copyToClipboard
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ink.Json
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.Selection
import org.inkstead.app.lumen.math.FormulaSymbols
import org.inkstead.app.lumen.math.insertSymbol
import org.inkstead.app.lumen.math.LumenFormula
import org.inkstead.app.lumen.math.LumenResult
import org.inkstead.app.lumen.math.isolatedFormula
import org.inkstead.app.lumen.math.lumenMathOn
import org.inkstead.app.lumen.math.mathPlot
import java.text.DecimalFormatSymbols
import java.util.Locale
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkSwitch
import org.inkstead.inkdesign.InkTextField

/** The math settings of this device (AUD-18). The separator follows the app's language. */
object MathPrefs {
    private const val FILE = "math"

    @Volatile
    var settings = MathSettings()
        private set

    /** Live math answers in the pen's color instead of ink blue (A1). */
    @Volatile
    var answerPenColor = false
        private set

    fun load(context: Context, locale: Locale) {
        val p = context.getSharedPreferences(FILE, Context.MODE_PRIVATE)
        settings = MathSettings(p.getInt("decimals", 4).coerceIn(0, 10), p.getBoolean("degrees", false), separatorFor(locale))
        answerPenColor = p.getBoolean("answerPenColor", false)
    }

    fun saveAnswerPenColor(context: Context, on: Boolean) {
        context.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit().putBoolean("answerPenColor", on).apply()
        answerPenColor = on
    }

    fun save(context: Context, value: MathSettings) {
        context.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit()
            .putInt("decimals", value.decimals)
            .putBoolean("degrees", value.degrees)
            .apply()
        settings = value
    }

    fun separatorFor(locale: Locale): String = DecimalFormatSymbols.getInstance(locale).decimalSeparator.toString()
}

/** What the editor's menus do with formulas and graphs. */
object MathActions {
    /**
     * "Math" on a selection of strokes; null without the M5 core, or without strokes. Lumen also allows
     * manual transcription next to the original ink when no recognizer is installed.
     */
    fun mathForSelection(screen: CanvasScreenState, sel: Selection, allowTranscription: Boolean = false): (() -> Unit)? {
        if (!offersMath(SearchMathBridge.math, sel.ids, allowTranscription)) return null
        return { screen.math = MathRequest.Strokes(sel.ids, sel.bounds.x, sel.bounds.bottom) }
    }

    /** True when "Math" reads [strokeIds]: there are strokes and [math] can read handwriting. */
    fun offersMath(math: MathSupport?, strokeIds: List<String>, allowTranscription: Boolean = false): Boolean =
        math != null && (allowTranscription || math.canRecognize) && strokeIds.isNotEmpty()

    /** Edit formula or Edit graph for one selected formula or graph object. */
    fun editForSelection(screen: CanvasScreenState, sel: Selection): Pair<Int, () -> Unit>? {
        if (SearchMathBridge.math == null || sel.ids.isNotEmpty()) return null
        val id = sel.objects.singleOrNull() ?: return null
        val o = screen.canvas.editor.scene.objectOf(id) ?: return null
        if (o.kind != ObjectKind.Unknown) return null
        return when (Json.obj(o.json)["type"]) {
            "math" -> R.string.math_edit_formula to { screen.math = MathRequest.Formula(id) }
            "graph" -> R.string.math_edit_graph to { screen.math = MathRequest.Graph(id) }
            else -> null
        }
    }

    /** "Back to handwriting" for one selected formula read from strokes still on the page (Formula T6). */
    fun backToInkForSelection(screen: CanvasScreenState, sel: Selection): (() -> Unit)? {
        if (sel.ids.isNotEmpty()) return null
        val id = sel.objects.singleOrNull() ?: return null
        if (screen.canvas.formulaStrokes(id).isEmpty()) return null
        return { screen.canvas.formulaBackToInk(id) }
    }

    /** A graph with [exprs] in the middle of the view, then the graph sheet on it. */
    fun insertGraph(screen: CanvasScreenState, exprs: List<String>) {
        val math = SearchMathBridge.math ?: return
        val (x, y) = screen.viewCentre()
        val o = screen.canvas.addObjectJson(math.graphObjectJson(exprs, x - 220f, y - 180f, MathPrefs.settings)) ?: return
        screen.math = MathRequest.Graph(o.id, new = true)
    }
}

/** The math and graph sheets of the editor, by [CanvasScreenState.math]. */
@Composable
fun MathSheets(screen: CanvasScreenState, show: (String) -> Unit) {
    val context = LocalContext.current
    val locale = LocalConfiguration.current.locales[0]
    LaunchedEffect(locale) { MathPrefs.load(context, locale) }
    val math = SearchMathBridge.math ?: return
    when (val request = screen.math) {
        null -> Unit
        is MathRequest.Graph -> GraphSheet(screen, math, request.id, onClose = { saved ->
            // Cancel on a graph made for this sheet: no empty graph stays on the page.
            if (request.new && !saved) screen.canvas.removeObject(request.id)
            screen.math = null
        })
        else -> MathSheet(screen, math, request, show, onClose = { screen.math = null })
    }
}

internal fun parserDetail(detail: String, language: String, lumen: Boolean): String? =
    detail.takeIf { it.isNotBlank() && (!lumen || language == "en") }

@Composable
internal fun failureText(code: String, detail: String): String = when (code) {
    "undefined" -> stringResource(R.string.math_undefined)
    "no-solution" -> stringResource(R.string.math_no_solution)
    "always-true" -> stringResource(R.string.math_always_true)
    "unknowns" -> stringResource(R.string.math_has_unknowns)
    "too-many-unknowns" -> stringResource(R.string.math_one_unknown)
    "no-unknown" -> stringResource(R.string.math_nothing_to_solve)
    "unsupported" -> stringResource(R.string.math_unsupported)
    // The parser's detail names the place in the formula; it is English.
    else -> parserDetail(detail, LocalConfiguration.current.locales[0].language, lumenMathOn())
        ?.let { stringResource(R.string.math_check_formula_detail, it) }
        ?: stringResource(R.string.math_check_formula)
}

/** Formulas are read left to right in every language (AUD-18). */
@Composable
private fun LeftToRight(content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr, content = content)
}

@Composable
private fun SheetFrame(tag: String, onClose: () -> Unit, handwriting: Boolean = false, content: @Composable ColumnScope.() -> Unit) {
    val ink = LocalInkColors.current
    val lumen = lumenMathOn()
    if (handwriting) {
        org.inkstead.app.lumen.notebook.CanvasSheet(stringResource(R.string.math_math), tag, onClose, 560.dp, content)
        return
    }
    InkDialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            color = if (lumen) ink.sheetSurface else ink.surfaceRaised,
            shape = if (lumen) MaterialTheme.shapes.extraLarge else MaterialTheme.shapes.large,
            shadowElevation = if (lumen) 0.dp else 8.dp,
            modifier = Modifier
                .widthIn(max = 640.dp)
                .fillMaxWidth()
                .padding(Spacing.s4)
                .testTag(tag),
        ) {
            Column(
                verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                modifier = Modifier
                    .verticalScroll(rememberScrollState())
                    .padding(Spacing.s4),
            ) { content() }
        }
    }
}

/**
 * The math sheet (AUD-18): the formula read from a selection, typed, or of a formula object,
 * with its display text and LaTeX, Evaluate, Solve, Graph, Copy LaTeX and Insert as formula.
 */
@Composable
private fun MathSheet(screen: CanvasScreenState, math: MathSupport, request: MathRequest, show: (String) -> Unit, onClose: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    var settings by remember { mutableStateOf(MathPrefs.settings) }
    var formula by remember(request) {
        mutableStateOf(
            (request as? MathRequest.Formula)?.let { r -> screen.canvas.editor.scene.objectOf(r.id)?.let { Json.obj(it.json)["latex"] as? String } }.orEmpty(),
        )
    }
    var reading by remember(request) { mutableStateOf(request is MathRequest.Strokes) }
    var recognition by remember(request) { mutableStateOf<MathRecognition?>(null) }
    var noReader by remember(request) { mutableStateOf(false) }
    var readFailed by remember(request) { mutableStateOf(false) }
    var outcome by remember(request) { mutableStateOf<MathOutcome?>(null) }

    LaunchedEffect(request) {
        if (request !is MathRequest.Strokes) return@LaunchedEffect
        val page = screen.canvas.editor.pageHandle
        val read = withContext(Dispatchers.IO) { readSelection(math, page, request.ids, settings) }
        reading = false
        when (read) {
            MathReading.NoReader -> noReader = true
            MathReading.Failed -> readFailed = true
            is MathReading.Read -> {
                recognition = read.recognition
                formula = read.formula
            }
        }
    }

    val trimmed = formula.trim()
    val latex = if (trimmed.isEmpty()) null else runCatching { math.latex(trimmed, settings) }.getOrNull()
    val parseFailure = if (trimmed.isEmpty() || latex != null) null else runCatching { math.latex(trimmed, settings) }.exceptionOrNull() as? MathFailure
    val can = if (trimmed.isEmpty()) MathAbilities() else runCatching { math.abilities(trimmed, settings) }.getOrDefault(MathAbilities())

    val handwriting = lumenMathOn() && request is MathRequest.Strokes
    fun compute(block: () -> MathOutcome) {
        outcome = try {
            block()
        } catch (e: MathFailure) {
            MathOutcome.Failed(e.code, e.detail)
        }
    }

    SheetFrame("mathSheet", onClose, handwriting) {
        val focus = androidx.compose.ui.platform.LocalFocusManager.current
        var symbols by remember(request) { mutableStateOf(false) }
        if (!handwriting) Text(stringResource(R.string.math_formula), style = MaterialTheme.typography.titleLarge, color = ink.onSurface)
        val source: @Composable ColumnScope.() -> Unit = {
            // The handwriting it is read from, in the theme's ink on the sheet (T3, #171).
            val strokes = remember(request) {
                val scene = screen.canvas.editor.scene
                when (request) {
                    is MathRequest.Strokes -> request.ids.mapNotNull { scene[it] }
                    is MathRequest.Formula -> screen.canvas.formulaStrokes(request.id).mapNotNull { scene[it] }
                    else -> emptyList()
                }
            }
            MathHandwriting.size(MathHandwriting.bounds(strokes), 320f)?.let { (w, h) ->
                val inkArgb = ink.onSurface.toArgb()
                val description = stringResource(R.string.math_handwriting_preview)
                Canvas(
                    Modifier
                        .align(Alignment.CenterHorizontally)
                        .size(w.dp, h.dp)
                        .testTag("mathHandwriting")
                        .semantics { contentDescription = description },
                ) {
                    drawIntoCanvas { MathHandwriting.draw(it.nativeCanvas, strokes, size.width, size.height, 4.dp.toPx(), inkArgb, null) }
                }
            }
        }
        if (handwriting) {
            Column(Modifier.fillMaxWidth().background(ink.surface, MaterialTheme.shapes.large).padding(12.dp)) {
                Text(stringResource(R.string.lumen_math_ink), style = MaterialTheme.typography.labelLarge)
                source()
            }
        }
        if (reading) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp)
                Text(stringResource(R.string.math_reading), color = ink.onSurfaceMuted)
            }
        }
        if (noReader && (!handwriting || formula.isBlank())) Text(stringResource(R.string.math_no_reader), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
        if (recognition?.fromText == true) Text(stringResource(R.string.math_from_text), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        if (readFailed) Text(stringResource(R.string.math_not_read), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
        if (lumenMathOn()) {
            var field by remember(request) { mutableStateOf(TextFieldValue(formula, TextRange(formula.length))) }
            val current = if (field.text == formula) field else TextFieldValue(formula, TextRange(formula.length))
            fun edit(value: TextFieldValue) {
                field = value
                if (formula != value.text) {
                    formula = value.text
                    outcome = null
                }
            }
            LeftToRight {
                InkTextField(
                    current, ::edit, stringResource(R.string.math_type_formula),
                    modifier = Modifier.fillMaxWidth().testTag("mathFormula"),
                    textStyle = MaterialTheme.typography.bodyLarge.copy(fontFamily = FontFamily.Monospace),
                    keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, capitalization = KeyboardCapitalization.None),
                )
            }
            if (!reading && (!handwriting || symbols)) FormulaSymbols { edit(current.insertSymbol(it)) }
        } else LeftToRight {
            InkTextField(formula, { formula = it; outcome = null }, stringResource(R.string.math_type_formula), modifier = Modifier.fillMaxWidth().testTag("mathFormula"), lines = 2, textStyle = MaterialTheme.typography.bodyLarge.copy(fontFamily = FontFamily.Monospace), keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, capitalization = KeyboardCapitalization.None))
        }
        LeftToRight {
            Column(Modifier.fillMaxWidth()) {
                if (latex != null) {
                    val display = runCatching { math.displayText(trimmed, settings) }.getOrDefault(latex)
                    if (lumenMathOn()) {
                        LumenFormula(display, latex)
                    } else {
                        Text(display, style = MaterialTheme.typography.headlineSmall.copy(fontFamily = FontFamily.Serif), color = ink.onSurface)
                        Text(latex, style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace), color = ink.onSurfaceMuted)
                    }
                } else if (parseFailure != null) {
                    Text(failureText(parseFailure.code, parseFailure.detail), style = MaterialTheme.typography.bodySmall, color = ink.danger)
                }
            }
        }
        if (!handwriting) source()
        val others = recognition?.candidates.orEmpty().filter { it.latex != formula }.take(2)
        if (others.isNotEmpty()) {
            Text(stringResource(R.string.math_other_readings), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
            LeftToRight {
                Row(if (handwriting) Modifier.horizontalScroll(rememberScrollState()) else Modifier, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    others.forEach { c ->
                        InkButton(runCatching { math.displayText(c.latex, settings) }.getOrDefault(c.latex), { formula = c.latex; outcome = null }, style = InkButtonStyle.Secondary)
                    }
                }
            }
        }
        @Composable fun action(label: String, icon: Int, tag: String, enabled: Boolean = true, run: () -> Unit) {
            if (handwriting) {
                org.inkstead.app.lumen.math.FormulaAction(label, icon, tag, enabled) {
                    if (tag == "mathEvaluate" || tag == "mathSolve") focus.clearFocus()
                    run()
                }
            } else {
                InkButton(label, run, style = InkButtonStyle.Secondary, enabled = enabled, modifier = if (tag == "mathCopy") Modifier else Modifier.testTag(tag))
            }
        }
        val actions: @Composable () -> Unit = {
            if (can.evaluate) {
                action(stringResource(R.string.math_evaluate), R.drawable.ic_kb_math, "mathEvaluate") { compute { MathOutcome.Answer(math.evaluate(trimmed, settings).text) } }
            }
            val unknown = can.unknowns.firstOrNull()
            if (can.solve && unknown != null) {
                action(stringResource(R.string.math_solve_for, if (lumenMathOn()) isolatedFormula(unknown) else unknown), R.drawable.ic_sigma, "mathSolve") {
                    compute {
                        val s = math.solve(trimmed, settings, SOLVE_FROM, SOLVE_TO)
                        MathOutcome.Solutions(s.variable, s.texts, s.exact)
                    }
                }
            }
            if (can.graph) {
                action(stringResource(R.string.math_graph), R.drawable.ic_graph, "mathGraph") { MathActions.insertGraph(screen, listOf(trimmed)) }
            }
            action(stringResource(R.string.math_copy_latex), R.drawable.ic_copy, "mathCopy", latex != null) {
                latex?.let {
                    copyToClipboard(context, it, "latex")
                    show(uiResources.getString(R.string.math_latex_copied))
                }
            }
        }
        if (handwriting) {
            FlowRow(
                Modifier.fillMaxWidth().testTag("mathActions"),
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                actions()
                action(stringResource(R.string.lumen_math_symbols), R.drawable.ic_kb_keyboard, "mathSymbols") { symbols = !symbols }
            }
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.horizontalScroll(rememberScrollState())) { actions() }
        }
        outcome?.let { o ->
            OutcomeView(
                outcome = o,
                settings = settings,
                onInsertResult = { variable, texts ->
                    val resultText = SolveResultInsert.formatResult(variable, texts) ?: return@OutcomeView
                    val resultLatex = runCatching { math.latex(resultText, settings) }.getOrDefault(resultText)
                    val penColor = screen.canvas.editor.state.styles[screen.canvas.editor.state.lastPen]?.color
                    val colorHex = SolveResultInsert.resolveAnswerColorHex(penColor, MathPrefs.answerPenColor)
                    val (x, y) = when (request) {
                        is MathRequest.Strokes -> request.x to (request.bottom + 12f)
                        else -> screen.viewCentre().let { (cx, cy) -> (cx - 80f) to (cy - 20f) }
                    }
                    val rawJson = math.mathObjectJson(resultLatex, x, y, emptyList())
                    screen.canvas.addObjectJson(SolveResultInsert.withAnswerColorJson(rawJson, colorHex))
                    onClose()
                },
            )
        }
        // Decimals and angles live in Math settings (Ali 2026-11-26, A1), linked from here.
        var mathSettings by remember { mutableStateOf(false) }
        InkButton(stringResource(R.string.math_settings_menu), { mathSettings = true }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("formulaMathSettings"))
        if (mathSettings) {
            MathSettingsSheet(onDone = {
                mathSettings = false
                settings = MathPrefs.settings
                outcome = null
            })
        }
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.align(Alignment.End)) {
            InkButton(stringResource(R.string.cancel), onClose, style = InkButtonStyle.Quiet)
            InkButton(stringResource(if (request is MathRequest.Formula) R.string.math_save_formula else R.string.math_insert_as_formula), {
                    val l = latex ?: return@InkButton
                    when (request) {
                        is MathRequest.Formula -> screen.canvas.updateObject(request.id, "latex" to l)
                        is MathRequest.Strokes -> screen.canvas.addObjectJson(math.mathObjectJson(l, request.x, request.bottom + 8f, request.ids))
                        else -> screen.viewCentre().let { (x, y) -> screen.canvas.addObjectJson(math.mathObjectJson(l, x - 80f, y - 20f, emptyList())) }
                    }
                    onClose()
                }, enabled = latex != null, modifier = Modifier.testTag("mathInsert"))
        }
    }
}

/** Solve looks for solutions in this range when it cannot solve exactly. */
private const val SOLVE_FROM = -100.0
private const val SOLVE_TO = 100.0

@Composable
private fun OutcomeView(
    outcome: MathOutcome,
    settings: MathSettings,
    onInsertResult: (variable: String, texts: List<String>) -> Unit = { _, _ -> },
) {
    val ink = LocalInkColors.current
    if (lumenMathOn()) {
        when (outcome) {
            is MathOutcome.Answer -> return LumenResult(listOf("= ${outcome.text}")) {}
            is MathOutcome.Solutions -> if (outcome.texts.isNotEmpty()) {
                return LumenResult(outcome.texts.map { "${outcome.variable} = $it" }) {
                    SolutionActions(outcome, settings, onInsertResult)
                }
            }
            is MathOutcome.Failed -> Unit
        }
    }
    LeftToRight {
        Column(
            verticalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.fillMaxWidth().background(ink.surfaceSunken, MaterialTheme.shapes.small).padding(Spacing.s3),
        ) {
            when (outcome) {
                is MathOutcome.Answer -> Text("= ${outcome.text}", style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                is MathOutcome.Solutions -> {
                    if (outcome.texts.isEmpty()) Text(stringResource(R.string.math_no_solution), color = ink.onSurface)
                    outcome.texts.forEach { Text("${outcome.variable} = $it", style = MaterialTheme.typography.titleMedium, color = ink.onSurface) }
                    if (outcome.texts.isNotEmpty()) SolutionActions(outcome, settings, onInsertResult)
                }
                is MathOutcome.Failed -> Text(failureText(outcome.code, outcome.detail), color = ink.danger)
            }
        }
    }
}

@Composable
private fun SolutionActions(
    outcome: MathOutcome.Solutions,
    settings: MathSettings,
    onInsertResult: (String, List<String>) -> Unit,
) {
    InkButton(
        stringResource(R.string.math_insert_result),
        { onInsertResult(outcome.variable, outcome.texts) },
        style = InkButtonStyle.Primary,
        modifier = Modifier.testTag("mathInsertResult"),
    )
    if (!outcome.exact) {
        val lumen = lumenMathOn()
        fun bound(value: Double) = tickText(value, settings.separator).let { if (lumen) isolatedFormula(it) else it }
        Text(
            stringResource(R.string.math_found_between, bound(SOLVE_FROM), bound(SOLVE_TO)),
            style = MaterialTheme.typography.bodySmall,
            color = if (lumen) LocalInkColors.current.onAccentContainer else LocalInkColors.current.onSurfaceMuted,
        )
    }
}

/**
 * The graph sheet (AUD-19): the plot (drag to pan, pinch to zoom, tap a curve for its nearest
 * point), one function per line, sliders for parameters, grid, equal scale and marked points.
 * Nothing changes on the page until Save.
 */
@Composable
private fun GraphSheet(screen: CanvasScreenState, math: MathSupport, id: String, onClose: (saved: Boolean) -> Unit) {
    val ink = LocalInkColors.current
    val start = remember(id) { screen.canvas.editor.scene.objectOf(id) }
    if (start == null) {
        LaunchedEffect(id) { onClose(false) }
        return
    }
    val base = remember(id) { Json.obj(start.json).filterKeys { it != "view" && it != "series" && it != "params" } }
    var fields by remember(id) {
        mutableStateOf(GraphFields.of(start.json).let { if (it.series.isEmpty()) it.copy(series = listOf(GraphFields.Series("", GraphFields.COLORS[0], "solid"))) else it })
    }
    var showFeatures by remember(id) { mutableStateOf(false) }
    var traced by remember(id) { mutableStateOf<Pair<GraphPoint, Int>?>(null) }
    val settings = MathPrefs.settings
    val json = fields.json(base)

    val exprs = fields.series.map { it.expr }
    LaunchedEffect(exprs) {
        val names = runCatching { math.parameters(exprs.filter { it.isNotBlank() }, settings) }.getOrDefault(emptyList())
        val next = fields.withParameters(names)
        if (next.params != fields.params) fields = next
    }

    fun coordinates(p: GraphPoint): String {
        val between = if (settings.separator == ".") ", " else "; "
        return "(" + math.formatNumber(p.x, settings) + between + math.formatNumber(p.y, settings) + ")"
    }

    SheetFrame("graphSheet", { onClose(false) }) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.math_graph), style = MaterialTheme.typography.titleLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
            InkButton(stringResource(R.string.cancel), { onClose(false) }, style = InkButtonStyle.Quiet)
            InkButton(stringResource(R.string.math_save_graph), {
                screen.canvas.updateObject(id, *fields.patch().toList().toTypedArray())
                onClose(true)
            }, modifier = Modifier.testTag("graphSave"))
        }
        val features = if (showFeatures) runCatching { math.features(json, settings) }.getOrDefault(emptyList()) else emptyList()
        GraphCanvas(math, json, fields, settings, features, traced, onFields = { fields = it; traced = null }, onTrace = { traced = it }, label = ::coordinates)
        Text(stringResource(R.string.math_graph_help), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)

        Text(stringResource(R.string.math_functions), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
        val small = remember(json) { runCatching { math.plot(json, 64, 64, settings) }.getOrNull() }
        fields.series.forEachIndexed { i, s ->
            LeftToRight {
                Column {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                        Box(Modifier.size(12.dp).background(Color(runCatching { InkColor.toArgb(s.color) }.getOrDefault(0xFF1F6FEB.toInt())), CircleShape))
                        InkTextField(s.expr, { v -> fields = fields.copy(series = fields.series.mapIndexed { j, old -> if (j == i) old.copy(expr = v) else old }) }, stringResource(R.string.math_series_hint), modifier = Modifier.weight(1f).testTag("graphSeries-$i"), showLabel = false, textStyle = MaterialTheme.typography.bodyLarge.copy(fontFamily = FontFamily.Monospace), keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, capitalization = KeyboardCapitalization.None))
                        InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.math_remove_function), { fields = fields.copy(series = fields.series.filterIndexed { j, _ -> j != i }) })
                    }
                    val error = small?.curves?.getOrNull(i)?.error
                    if (error != null && s.expr.isNotBlank()) Text(error, style = MaterialTheme.typography.bodySmall, color = ink.danger)
                }
            }
        }
        InkButton(stringResource(R.string.math_add_function), {
            fields = fields.copy(series = fields.series + GraphFields.Series("", GraphFields.COLORS[fields.series.size % GraphFields.COLORS.size], "solid"))
        }, style = InkButtonStyle.Quiet)

        if (fields.params.isNotEmpty()) {
            Text(stringResource(R.string.math_sliders), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
            fields.params.toSortedMap().forEach { (name, p) ->
                LeftToRight {
                    InkSlider(
                        label = name,
                        value = p.value.toFloat(),
                        onValue = { v -> fields = fields.copy(params = fields.params + (name to p.copy(value = v.toDouble()))); traced = null },
                        valueText = math.formatNumber(p.value, settings),
                        valueRange = p.min.toFloat()..maxOf(p.max, p.min + 1e-6).toFloat(),
                        modifier = Modifier.testTag("graphSlider-$name"),
                    )
                }
            }
        }

        ToggleRow(stringResource(R.string.math_grid), fields.grid) { fields = fields.copy(grid = it) }
        ToggleRow(stringResource(R.string.math_equal_scale), fields.equal) { fields = fields.copy(equal = it) }
        ToggleRow(stringResource(R.string.math_mark_points), showFeatures) { showFeatures = it }
        InkButton(stringResource(R.string.math_reset_view), { fields = fields.copy(xmin = -10.0, xmax = 10.0, ymin = null, ymax = null); traced = null }, style = InkButtonStyle.Quiet)
        if (showFeatures) {
            if (features.isEmpty()) Text(stringResource(R.string.math_nothing_to_mark), color = ink.onSurfaceMuted)
            features.forEach { f ->
                Row(
                    Modifier
                        .fillMaxWidth()
                        .padding(vertical = Spacing.s1),
                ) {
                    Text(stringResource(featureLabel(f.kind)), color = ink.onSurface, modifier = Modifier.weight(1f))
                    LeftToRight { Text(coordinates(GraphPoint(f.x, f.y)), color = ink.onSurfaceMuted) }
                }
            }
        }
    }
}

private fun featureLabel(kind: FeatureKind): Int = when (kind) {
    FeatureKind.Zero -> R.string.math_zero
    FeatureKind.Minimum -> R.string.math_minimum
    FeatureKind.Maximum -> R.string.math_maximum
    FeatureKind.Intersection -> R.string.math_crossing
}

@Composable
private fun ToggleRow(label: String, on: Boolean, onChange: (Boolean) -> Unit) {
    val ink = LocalInkColors.current
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
        Text(label, color = ink.onSurface, modifier = Modifier.weight(1f))
        InkSwitch(checked = on, onCheckedChange = onChange)
    }
}

/** The plot: the core samples for this size, [GraphDrawing] draws, gestures move the window. */
@Composable
private fun GraphCanvas(
    math: MathSupport,
    json: String,
    fields: GraphFields,
    settings: MathSettings,
    features: List<GraphFeature>,
    traced: Pair<GraphPoint, Int>?,
    onFields: (GraphFields) -> Unit,
    onTrace: (Pair<GraphPoint, Int>?) -> Unit,
    label: (GraphPoint) -> String,
) {
    val ink = LocalInkColors.current
    var size by remember { mutableStateOf(IntSize.Zero) }
    val plot = remember(json, size) { if (size.width > 0 && size.height > 0) runCatching { math.plot(json, size.width, size.height, settings) }.getOrNull() else null }
    val currentFields by rememberUpdatedState(fields)
    val currentPlot by rememberUpdatedState(plot)
    val currentJson by rememberUpdatedState(json)
    LeftToRight {
        Canvas(
            Modifier
                .fillMaxWidth()
                .height(300.dp)
                .mathPlot()
                .onSizeChanged { size = it }
                .pointerInput(Unit) {
                    detectTransformGestures { _, pan, zoom, _ ->
                        val p = currentPlot ?: return@detectTransformGestures
                        val w = size.width.toFloat().coerceAtLeast(1f)
                        val h = size.height.toFloat().coerceAtLeast(1f)
                        var next = currentFields.panned((-pan.x / w).toDouble(), (pan.y / h).toDouble(), p.ymin, p.ymax)
                        if (zoom != 1f) next = next.zoomed(zoom.toDouble(), p.ymin, p.ymax)
                        onFields(next)
                    }
                }
                .pointerInput(Unit) {
                    detectTapGestures { o ->
                        val p = currentPlot ?: return@detectTapGestures
                        val w = size.width.toFloat()
                        val h = size.height.toFloat()
                        val gx = p.graphX(o.x, w)
                        val gy = p.graphY(o.y, h)
                        var best: Pair<GraphPoint, Int>? = null
                        var bestDistance = 32.dp.toPx()
                        for (i in currentFields.series.indices) {
                            val pt = math.trace(currentJson, i, gx, gy, settings) ?: continue
                            val d = Offset(p.viewX(pt.x, w) - o.x, p.viewY(pt.y, h) - o.y).getDistance()
                            if (d < bestDistance) {
                                bestDistance = d
                                best = pt to i
                            }
                        }
                        onTrace(best)
                    }
                }
                .testTag("graphCanvas"),
        ) {
            val p = plot ?: return@Canvas
            val w = this.size.width
            val h = this.size.height
            drawIntoCanvas { c ->
                GraphDrawing.draw(
                    c.nativeCanvas, p, w, h,
                    GraphDrawing.Style(
                        showGrid = fields.grid,
                        grid = ink.outline.toArgb(),
                        axis = ink.onSurfaceMuted.toArgb(),
                        label = ink.onSurfaceMuted.toArgb(),
                        lineWidth = 2.dp.toPx(),
                        textSize = 11.sp.toPx(),
                        hairline = 1f,
                    ),
                    settings.separator,
                )
            }
            for (f in features) {
                drawCircle(ink.onSurface, radius = 5.dp.toPx(), center = Offset(p.viewX(f.x, w), p.viewY(f.y, h)), style = Stroke(2.dp.toPx()))
            }
            traced?.let { (pt, _) ->
                val c = Offset(p.viewX(pt.x, w), p.viewY(pt.y, h))
                drawCircle(ink.accent, radius = 5.dp.toPx(), center = c)
                drawIntoCanvas { canvas ->
                    val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
                        color = ink.onSurface.toArgb()
                        textSize = 12.sp.toPx()
                    }
                    val text = label(pt)
                    val tw = paint.measureText(text)
                    val x = (c.x + 8.dp.toPx()).coerceAtMost(w - tw - 4.dp.toPx()).coerceAtLeast(4.dp.toPx())
                    val y = if (c.y - 8.dp.toPx() - paint.textSize < 0f) c.y + 8.dp.toPx() + paint.textSize else c.y - 8.dp.toPx()
                    val bg = android.graphics.Paint().apply {
                        color = ink.surfaceRaised.toArgb()
                        alpha = 235 // 92 %: the curve shows faintly through the label.
                    }
                    canvas.nativeCanvas.drawRect(x - 4.dp.toPx(), y - paint.textSize - 2.dp.toPx(), x + tw + 4.dp.toPx(), y + 4.dp.toPx(), bg)
                    canvas.nativeCanvas.drawText(text, x, y, paint)
                }
            }
        }
    }
}
