// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.math

import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.ink.Json
import org.inkstead.app.search.SearchSupport

// Formulas and graphs (AUD-18, AUD-19) without Android imports. The parser, solver and graph
// sampler are the core's; NativeSearchMath adapts them. The app only draws.

/** Decimal places, angles and the decimal separator (`.`, `,` or `٫`). */
data class MathSettings(val decimals: Int = 4, val degrees: Boolean = false, val separator: String = ".")

/** Why the core could not evaluate, solve or read a formula; [code] is stable (`undefined`, ...). */
class MathFailure(val code: String, val detail: String) : Exception(detail)

data class MathAnswer(val value: Double, val text: String, val latex: String)

data class MathSolution(val variable: String, val values: List<Double>, val texts: List<String>, val exact: Boolean)

data class MathAbilities(val evaluate: Boolean = false, val solve: Boolean = false, val graph: Boolean = false, val unknowns: List<String> = emptyList())

data class MathCandidate(val latex: String, val conf: Double)

/** [fromText]: the text recognizer read the strokes, because no math engine is installed. */
data class MathRecognition(val candidates: List<MathCandidate>, val engine: String, val fromText: Boolean)

/** A point in graph coordinates. */
data class GraphPoint(val x: Double, val y: Double)

/** Each segment is a polyline as x, y pairs; lines break at jumps. */
class GraphCurve(
    val segments: List<DoubleArray>,
    val points: DoubleArray,
    val color: String,
    /** `solid`, `dashed` or `dotted`. */
    val style: String,
    /** Set when the series could not be read; its input line shows it. */
    val error: String?,
    val label: String,
)

class GraphPlot(
    val xmin: Double,
    val xmax: Double,
    val ymin: Double,
    val ymax: Double,
    val xTicks: List<Double>,
    val yTicks: List<Double>,
    val curves: List<GraphCurve>,
) {
    /** The view x of graph x in a box [width] wide. */
    fun viewX(x: Double, width: Float): Float = ((x - xmin) / (xmax - xmin).coerceAtLeast(1e-12) * width).toFloat()

    fun viewY(y: Double, height: Float): Float = ((ymax - y) / (ymax - ymin).coerceAtLeast(1e-12) * height).toFloat()

    fun graphX(viewX: Float, width: Float): Double = xmin + (if (width > 0f) viewX / width else 0f) * (xmax - xmin)

    fun graphY(viewY: Float, height: Float): Double = ymax - (if (height > 0f) viewY / height else 0f) * (ymax - ymin)
}

enum class FeatureKind { Zero, Minimum, Maximum, Intersection }

data class GraphFeature(val kind: FeatureKind, val x: Double, val y: Double, val series: Int, val other: Int?)

/** The math of the core. It takes no library, so one instance serves the app. */
interface MathSupport {
    val hasMathModel: Boolean
    fun evaluate(formula: String, settings: MathSettings): MathAnswer
    fun solve(formula: String, settings: MathSettings, from: Double, to: Double): MathSolution
    fun latex(formula: String, settings: MathSettings): String
    fun displayText(formula: String, settings: MathSettings): String
    fun abilities(formula: String, settings: MathSettings): MathAbilities
    fun formatNumber(value: Double, settings: MathSettings): String
    fun mathObjectJson(latex: String, x: Float, y: Float, fromStrokes: List<String>): String

    fun plot(objectJson: String, widthPx: Int, heightPx: Int, settings: MathSettings): GraphPlot
    fun features(objectJson: String, settings: MathSettings): List<GraphFeature>
    fun trace(objectJson: String, series: Int, x: Double, y: Double, settings: MathSettings): GraphPoint?
    fun graphObjectJson(exprs: List<String>, x: Float, y: Float, settings: MathSettings): String
    fun parameters(exprs: List<String>, settings: MathSettings): List<String>

    /**
     * True when [recognize] can read handwriting: with the downloaded math model, or a handwriting
     * recognizer (none until the core engine comes, AUD-12). Without either, "Math" on a selection
     * stays hidden.
     */
    val canRecognize: Boolean

    /**
     * Reads the strokes [ids] of [page] as a formula; null when this build has no text
     * recognizer to read them with. Throws when the recognizer fails (no model, no network
     * for the first download). Off the main thread; may block while a model downloads.
     */
    fun recognize(page: InkPageHandle, ids: List<String>, settings: MathSettings): MathRecognition?
}

/** What reading a selection gave the math sheet. */
sealed interface MathReading {
    /** This build has no handwriting recognizer: the formula is typed. */
    data object NoReader : MathReading

    /** The recognizer failed or read nothing: "Type it instead". */
    data object Failed : MathReading

    /** [formula] is the best reading, in the formula field to check. */
    data class Read(val recognition: MathRecognition, val formula: String) : MathReading
}

/** Reads the strokes [ids] for the math sheet, like the iPad: no reading counts as failed. Off the main thread. */
fun readSelection(math: MathSupport, page: InkPageHandle, ids: List<String>, settings: MathSettings): MathReading {
    val read = try {
        math.recognize(page, ids, settings) ?: return MathReading.NoReader
    } catch (e: Exception) {
        return MathReading.Failed
    }
    val best = read.candidates.firstOrNull() ?: return MathReading.Failed
    return MathReading.Read(read, best.latex)
}

/** Loads the native search and math, like AudioBridge: null without the M5 bindings. */
object SearchMathBridge {
    internal const val NATIVE_SEARCH_CLASS = "org.inkstead.app.core.NativeSourceSearch"
    internal const val NATIVE_MATH_CLASS = "org.inkstead.app.core.NativeMath"

    val search: SearchSupport? by lazy { load(NATIVE_SEARCH_CLASS) as? SearchSupport }
    val math: MathSupport? by lazy { load(NATIVE_MATH_CLASS) as? MathSupport }

    internal fun load(className: String): Any? =
        try {
            Class.forName(className).getField("INSTANCE").get(null)
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }
}

/** What the math sheet opens on. */
sealed interface MathRequest {
    /** Typed from the insert menu. */
    data object Typed : MathRequest

    /** A lasso selection of strokes, with their bounds for placing the formula. */
    data class Strokes(val ids: List<String>, val x: Float, val bottom: Float) : MathRequest

    /** A formula object to edit. */
    data class Formula(val id: String) : MathRequest

    /** A graph object to edit; a [new] one goes away again when its sheet closes without Save. */
    data class Graph(val id: String, val new: Boolean = false) : MathRequest
}

/** The window, series and sliders of a graph object, as the graph sheet edits them. */
data class GraphFields(
    val xmin: Double = -10.0,
    val xmax: Double = 10.0,
    /** null is automatic. */
    val ymin: Double? = null,
    val ymax: Double? = null,
    val grid: Boolean = true,
    val equal: Boolean = false,
    val series: List<Series> = emptyList(),
    val params: Map<String, Param> = emptyMap(),
) {
    data class Series(val expr: String, val color: String, val style: String)

    data class Param(val value: Double, val min: Double, val max: Double)

    /** The fields as an `update_object` patch. */
    fun patch(): Map<String, Any?> {
        val view = linkedMapOf<String, Any?>(
            "xmin" to xmin, "xmax" to xmax, "ymin" to (ymin ?: "auto"), "ymax" to (ymax ?: "auto"), "grid" to grid,
        )
        if (equal) view["equal"] = true
        return linkedMapOf(
            "view" to view,
            "series" to series.map { linkedMapOf("expr" to it.expr, "color" to it.color, "style" to it.style) },
            "params" to params.toSortedMap().mapValues { (_, p) -> linkedMapOf("value" to p.value, "min" to p.min, "max" to p.max) },
        )
    }

    /** The object's JSON with these fields, for sampling while the sheet is open. */
    fun json(base: Map<String, Any?>): String = Json.write(LinkedHashMap(base).apply { putAll(patch()) })

    /** Panned by a fraction of the view (positive [dx] moves the view right). */
    fun panned(dx: Double, dy: Double, shownYmin: Double, shownYmax: Double): GraphFields {
        val w = xmax - xmin
        val y0 = ymin ?: shownYmin
        val y1 = ymax ?: shownYmax
        val h = y1 - y0
        return copy(xmin = xmin + dx * w, xmax = xmax + dx * w, ymin = y0 + dy * h, ymax = y1 + dy * h)
    }

    /** Zoomed by [factor] (above 1 zooms in) around the middle of the view. */
    fun zoomed(factor: Double, shownYmin: Double, shownYmax: Double): GraphFields {
        if (factor <= 0.0) return this
        val cx = (xmin + xmax) / 2
        val y0 = ymin ?: shownYmin
        val y1 = ymax ?: shownYmax
        val cy = (y0 + y1) / 2
        val hx = (xmax - xmin) / 2 / factor
        val hy = (y1 - y0) / 2 / factor
        if (hx !in 1e-9..1e9 || hy !in 1e-9..1e9) return this
        return copy(xmin = cx - hx, xmax = cx + hx, ymin = cy - hy, ymax = cy + hy)
    }

    /** Sliders for the parameters [names], keeping the values of the ones that stay. */
    fun withParameters(names: List<String>): GraphFields =
        copy(params = names.associateWith { params[it] ?: Param(1.0, -5.0, 5.0) })

    companion object {
        /** Series colors, in the core's order. */
        val COLORS = listOf("#1F6FEB", "#D1453B", "#1E8E3E", "#8A3FFC", "#E37400", "#00687A")

        fun of(objectJson: String): GraphFields = of(Json.obj(objectJson))

        @Suppress("UNCHECKED_CAST")
        fun of(m: Map<String, Any?>): GraphFields {
            val view = m["view"] as? Map<String, Any?> ?: emptyMap()
            fun num(v: Any?): Double? = (v as? Number)?.toDouble()
            val series = (m["series"] as? List<Any?>).orEmpty().mapNotNull { s ->
                val o = s as? Map<String, Any?> ?: return@mapNotNull null
                Series(o["expr"] as? String ?: "", o["color"] as? String ?: COLORS[0], o["style"] as? String ?: "solid")
            }
            val params = (m["params"] as? Map<String, Any?>).orEmpty().mapNotNull { (name, v) ->
                val o = v as? Map<String, Any?> ?: return@mapNotNull null
                name to Param(num(o["value"]) ?: 1.0, num(o["min"]) ?: -5.0, num(o["max"]) ?: 5.0)
            }.toMap()
            return GraphFields(
                xmin = num(view["xmin"]) ?: -10.0,
                xmax = num(view["xmax"]) ?: 10.0,
                ymin = num(view["ymin"]),
                ymax = num(view["ymax"]),
                grid = view["grid"] as? Boolean ?: true,
                equal = view["equal"] as? Boolean ?: false,
                series = series,
                params = params,
            )
        }
    }
}

/** What Evaluate or Solve gave, for the sheet. */
sealed interface MathOutcome {
    data class Answer(val text: String) : MathOutcome
    data class Solutions(val variable: String, val texts: List<String>, val exact: Boolean) : MathOutcome
    data class Failed(val code: String, val detail: String) : MathOutcome
}

/** Tick labels: no trailing zeros, the formula separator, a real minus sign. */
fun tickText(value: Double, separator: String): String {
    var text = "%.6g".format(java.util.Locale.ROOT, value)
    if ('e' !in text && '.' in text) text = text.trimEnd('0').trimEnd('.')
    if (separator != ".") text = text.replace(".", separator)
    return text.replace("-", "−")
}
