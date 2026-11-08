// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.inktools

import org.inkstead.app.core.CoreBridge
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.InkRect
import java.util.Collections
import java.util.WeakHashMap
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.roundToInt
import kotlin.math.sin

// M10 ink tools without Android imports: finger modifiers (PEN-31), fill within lines (PEN-32)
// and live math on the page (AUD-21). The core decides which tool gets which second behavior,
// paints fills and works out the answers; the app only feeds it touches and draws the results.
// NativeInkTools adapts the bindings; the stub keeps the app usable without them.

/** The synced finger modifier settings (`gestures.fingerModifier` and one key per tool group). */
data class FingerModifiers(
    val enabled: Boolean = true,
    val highlighter: String = FILL,
    val pen: String = STRAIGHT_LINE,
    val eraser: String = OTHER_ERASER,
    val lasso: String = ADD_TO_SELECTION,
    val shapes: String = KEEP_PROPORTIONS,
) {
    fun of(group: String): String = when (group) {
        "highlighter" -> highlighter
        "pen" -> pen
        "eraser" -> eraser
        "lasso" -> lasso
        "shapes" -> shapes
        else -> NOTHING
    }

    fun with(group: String, behavior: String): FingerModifiers = when (group) {
        "highlighter" -> copy(highlighter = behavior)
        "pen" -> copy(pen = behavior)
        "eraser" -> copy(eraser = behavior)
        "lasso" -> copy(lasso = behavior)
        "shapes" -> copy(shapes = behavior)
        else -> this
    }

    companion object {
        const val FILL = "fill"
        const val STRAIGHT_LINE = "straightLine"
        const val OTHER_ERASER = "otherEraser"
        const val ADD_TO_SELECTION = "addToSelection"
        const val REMOVE_FROM_SELECTION = "removeFromSelection"
        const val KEEP_PROPORTIONS = "keepProportions"
        const val FROM_CENTER = "fromCenter"
        const val NOTHING = "nothing"

        /** The settings rows, in order. */
        val GROUPS = listOf("highlighter", "pen", "eraser", "lasso", "shapes")

        /** What each row can do, the default first and Nothing last (the core's list). */
        fun choices(group: String): List<String> = when (group) {
            "highlighter" -> listOf(FILL, STRAIGHT_LINE, NOTHING)
            "pen" -> listOf(STRAIGHT_LINE, NOTHING)
            "eraser" -> listOf(OTHER_ERASER, NOTHING)
            "lasso" -> listOf(ADD_TO_SELECTION, REMOVE_FROM_SELECTION, NOTHING)
            "shapes" -> listOf(KEEP_PROPORTIONS, FROM_CENTER, NOTHING)
            else -> emptyList()
        }

        /** The group of a toolbar tool id, or null for tools without a second behavior. */
        fun groupOf(tool: String): String? = when (tool) {
            "highlighter" -> "highlighter"
            "ballpoint", "fountain", "pencil", "calligraphy", "softpaint", "brush", "pen" -> "pen"
            "eraser" -> "eraser"
            "lasso" -> "lasso"
            "shapes" -> "shapes"
            else -> null
        }

        /** A fill changes the whole stroke when the finger lands mid-stroke; the others only what follows. */
        fun wholeStroke(behavior: String): Boolean = behavior == FILL
    }
}

/** What the app does with a finger touch. */
enum class FingerVerdict { Modifier, Gesture, Ignore, Released }

/** Follows the finger touches of one canvas and says which one is the modifier (pt). */
interface ModifierTracker {
    fun fingerDown(id: Long, x: Float, y: Float, radius: Float?, onPage: Boolean): FingerVerdict
    fun fingerMove(id: Long, x: Float, y: Float): FingerVerdict
    fun fingerUp(id: Long): FingerVerdict
    val isHeld: Boolean

    /** Where the modifier finger touched down, for the chip; null when none is held. */
    fun heldAt(): Pair<Float, Float>?
    fun reset()
}

/** A fill being drawn: rings `x0, y0, x1, y1, ...` separated by one `NaN, NaN` pair, nonzero rule. */
interface FillSession {
    fun addPoints(points: List<InkPoint>): FloatArray
    fun outline(): FloatArray
    val canPaint: Boolean
}

/** One math line of a page, ready to draw (see the core's `LiveLine`). */
data class LiveMathLine(
    val line: Int,
    val text: String,
    val bbox: InkRect,
    val strokes: List<String>,
    val name: String?,
    val nameSpan: InkRect?,
    val showsAnswer: Boolean,
    /** `ok`, `missing`, `loop`, `undefined` or `syntax`. */
    val status: String,
    val value: Double?,
    /** What to write after the `=`; empty for a declaration that worked. */
    val answer: String,
    val answerX: Float,
    val answerY: Float,
    val missing: List<String>,
    val loopLines: List<Int>,
    val duplicates: List<Int>,
    val active: Boolean,
    val uses: List<String>,
    val latex: String,
    val filled: String,
    val detail: String,
) {
    val isError: Boolean get() = status != "ok"
}

data class LiveMathPage(
    val on: Boolean = false,
    val lines: List<LiveMathLine> = emptyList(),
    /** Names written anew since the last reading ("p changed"). */
    val changed: List<String> = emptyList(),
    /** Lines whose answer changed with them ("3 answers updated"). */
    val updated: List<Int> = emptyList(),
) {
    fun line(index: Int): LiveMathLine? = lines.firstOrNull { it.line == index }
}

/** The page menu's "Live math" switch (flow 12, A2). */
enum class LiveMathMode(val key: String) {
    Off("off"), Page("page"), Notebook("notebook");

    companion object {
        fun of(key: String?): LiveMathMode = entries.firstOrNull { it.key == key } ?: Off
    }
}

/** AUD-18's settings, which live math answers follow. */
data class LiveMathSettings(val decimals: Int = 4, val degrees: Boolean = false, val separator: String = ".")

interface InkToolsApi {
    /** True when the core does the work; the stub has no fill and no live math. */
    val isNative: Boolean

    fun fingerModifiers(): FingerModifiers
    fun setFingerModifiers(value: FingerModifiers)

    /** Gap closing for fill within lines, mm (0 to 5, 2 until set). */
    fun fillGapMm(): Float
    fun setFillGapMm(mm: Float)

    fun newTracker(): ModifierTracker

    /** The second behavior a held finger gives [tool] now (`nothing` when off). */
    fun behaviorFor(settings: FingerModifiers, tool: String, fingerDrawing: Boolean, readMode: Boolean): String

    /** The end of a straight line from (x0, y0) toward (x1, y1), snapped to 15° steps, length kept. */
    fun snap(x0: Float, y0: Float, x1: Float, y1: Float): Pair<Float, Float>

    /** Starts a fill at the pen's first point; null when the core can't paint fills. */
    fun beginFill(page: InkPageHandle, x: Float, y: Float, view: InkRect, widthMm: Float, gapMm: Float): FillSession?

    /** Keeps the fill as one object under the ink; false when nothing was painted. One undo step. */
    fun commitFill(page: InkPageHandle, fill: FillSession, color: String, opacity: Float): Boolean

    fun liveMathMode(notebook: InkNotebookHandle, pageId: String): LiveMathMode
    fun setLiveMathMode(notebook: InkNotebookHandle, pageId: String, mode: LiveMathMode)

    /** Reads the page's live math; call after recognition, a correction or a change of the switch. */
    fun liveMath(page: InkPageHandle, settings: LiveMathSettings): LiveMathPage
}

interface InkToolsFactory {
    fun forLibrary(library: InkLibraryHandle): InkToolsApi?
}

object InkToolsBridge {
    internal const val NATIVE_CLASS = "org.inkstead.app.inktools.NativeInkTools"

    private val factory: InkToolsFactory? by lazy { load() }
    private val libraries: MutableMap<InkLibraryHandle, InkToolsApi> = Collections.synchronizedMap(WeakHashMap())

    fun of(library: InkLibraryHandle): InkToolsApi =
        libraries.getOrPut(library) { factory?.forLibrary(library) ?: StubInkTools() }

    internal fun load(className: String = NATIVE_CLASS, coreIsNative: Boolean = CoreBridge.core.isNative): InkToolsFactory? {
        if (!coreIsNative) return null
        return try {
            Class.forName(className).getField("INSTANCE").get(null) as InkToolsFactory
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: ClassCastException) {
            null
        }
    }
}

/** The core's tracker rules in Kotlin: the first finger on the page is the modifier until it moves 10 pt. */
class StubModifierTracker : ModifierTracker {
    private var held: Triple<Long, Float, Float>? = null
    private val gestures = HashSet<Long>()

    override fun fingerDown(id: Long, x: Float, y: Float, radius: Float?, onPage: Boolean): FingerVerdict {
        if (radius != null && radius >= PALM_RADIUS_PT) return FingerVerdict.Ignore
        if (!onPage || held != null) {
            gestures += id
            return FingerVerdict.Gesture
        }
        held = Triple(id, x, y)
        return FingerVerdict.Modifier
    }

    override fun fingerMove(id: Long, x: Float, y: Float): FingerVerdict {
        val h = held
        return when {
            h != null && h.first == id ->
                if (hypot(x - h.second, y - h.third) > MOVE_LIMIT_PT) {
                    held = null
                    gestures += id
                    FingerVerdict.Gesture
                } else {
                    FingerVerdict.Modifier
                }
            id in gestures -> FingerVerdict.Gesture
            else -> FingerVerdict.Ignore
        }
    }

    override fun fingerUp(id: Long): FingerVerdict {
        if (held?.first == id) {
            held = null
            return FingerVerdict.Released
        }
        return if (gestures.remove(id)) FingerVerdict.Gesture else FingerVerdict.Ignore
    }

    override val isHeld: Boolean get() = held != null

    override fun heldAt(): Pair<Float, Float>? = held?.let { it.second to it.third }

    override fun reset() {
        held = null
        gestures.clear()
    }

    companion object {
        const val MOVE_LIMIT_PT = 10f
        const val PALM_RADIUS_PT = 30f
    }
}

/** Straight lines in 15° steps, as the core snaps them. */
fun snapStraight(x0: Float, y0: Float, x1: Float, y1: Float): Pair<Float, Float> {
    val len = hypot(x1 - x0, y1 - y0)
    if (len == 0f) return x1 to y1
    val step = Math.toRadians(15.0)
    val a = (atan2((y1 - y0).toDouble(), (x1 - x0).toDouble()) / step).roundToInt() * step
    return (x0 + len * cos(a)).toFloat() to (y0 + len * sin(a)).toFloat()
}

/** Without the core: settings kept in memory, straight lines and the eraser/lasso modifiers, no fill or live math. */
class StubInkTools : InkToolsApi {
    private var modifiers = FingerModifiers()
    private var gap = 2f
    private val modes = HashMap<String, LiveMathMode>()

    override val isNative: Boolean get() = false
    override fun fingerModifiers(): FingerModifiers = modifiers
    override fun setFingerModifiers(value: FingerModifiers) { modifiers = value }
    override fun fillGapMm(): Float = gap
    override fun setFillGapMm(mm: Float) { gap = mm.coerceIn(0f, 5f) }
    override fun newTracker(): ModifierTracker = StubModifierTracker()

    override fun behaviorFor(settings: FingerModifiers, tool: String, fingerDrawing: Boolean, readMode: Boolean): String {
        if (!settings.enabled || fingerDrawing || readMode) return FingerModifiers.NOTHING
        val group = FingerModifiers.groupOf(tool) ?: return FingerModifiers.NOTHING
        // Fill needs the core; without it the highlighter draws straight lines instead.
        val b = settings.of(group)
        return if (b == FingerModifiers.FILL) FingerModifiers.STRAIGHT_LINE else b
    }

    override fun snap(x0: Float, y0: Float, x1: Float, y1: Float): Pair<Float, Float> = snapStraight(x0, y0, x1, y1)
    override fun beginFill(page: InkPageHandle, x: Float, y: Float, view: InkRect, widthMm: Float, gapMm: Float): FillSession? = null
    override fun commitFill(page: InkPageHandle, fill: FillSession, color: String, opacity: Float): Boolean = false
    override fun liveMathMode(notebook: InkNotebookHandle, pageId: String): LiveMathMode = modes[pageId] ?: LiveMathMode.Off
    override fun setLiveMathMode(notebook: InkNotebookHandle, pageId: String, mode: LiveMathMode) { modes[pageId] = mode }
    override fun liveMath(page: InkPageHandle, settings: LiveMathSettings): LiveMathPage =
        LiveMathPage(on = false)
}

/** Splits a flat outline (`NaN, NaN` between rings) into rings. */
fun outlineRings(flat: FloatArray): List<FloatArray> {
    val out = ArrayList<FloatArray>()
    var start = 0
    var i = 0
    while (i + 1 < flat.size) {
        if (flat[i].isNaN()) {
            if (i > start) out += flat.copyOfRange(start, i)
            start = i + 2
        }
        i += 2
    }
    if (start < flat.size) out += flat.copyOfRange(start, flat.size - (flat.size - start) % 2)
    return out.filter { it.size >= 6 }
}
