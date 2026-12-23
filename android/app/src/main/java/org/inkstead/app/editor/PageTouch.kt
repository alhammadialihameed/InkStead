// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.inkstead.app.core.CoreBridge
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min

// The touch model (ADR 0001, #179): the page reports every pen, finger and mouse touch and the
// core says what it is. Words as in GLOSSARY.md (Touch input). Without the core's bindings the
// stub below follows the same rules. Positions and radius in dp on the screen, time in ms on
// the clock of MotionEvent.getEventTime (uptime).

/** What touched the page. */
enum class TouchPointer { Pen, Finger, Mouse }

/** Where a touch is in its life. */
enum class TouchPhase { Down, Move, Up, Cancel }

/** What a touch is. */
enum class TouchMeaning {
    DrawingStroke,
    Scroll,
    Palm,
    HeldFinger,

    /** A quick tap on an object; said when the touch lifts (#193). */
    ObjectTap,

    /** A finger that rested still: the page shows its menu (#194). */
    LongPress,
}

/** What a tap with fingers does. */
enum class PageTapAction {
    Undo,
    Redo,

    /** A double tap in a notebook: page width, or back to the previous zoom. */
    SwitchZoom,

    /** A double tap on a whiteboard: fit everything. */
    FitEverything,
    Nothing,
}

/** Hold to shape (PEN-18): how long a drawing stroke rests at its end before it becomes a shape. */
enum class HoldToShape(val stored: String, val delayMs: Double?) {
    Off("off", null),
    Short("short", 500.0),
    Long("long", 1000.0),
    ;

    companion object {
        fun fromStored(value: String?): HoldToShape = entries.firstOrNull { it.stored == value } ?: Short
    }
}

/** The settings the touch rules read; a change applies to the next touch. */
data class PageTouchRules(
    val fingerDrawing: Boolean = false,
    val palmRadius: Float = 40f,
    val undoTap: Boolean = true,
    val redoTap: Boolean = true,
    /** Read mode: nothing draws, the pen and the mouse scroll like a finger. */
    val readMode: Boolean = false,
    val holdToShape: HoldToShape = HoldToShape.Short,
    /**
     * The writing hand (UI-06): a finger landing in the palm area on that side of the pen while
     * it writes is the resting palm, never the held finger. Null: the palm area is on both sides.
     */
    val writingHand: org.inkstead.app.ui.WritingHand? = null,
)

/** The touch model of one page. */
interface PageTouchModel {
    fun setRules(rules: PageTouchRules)
    fun setWhiteboard(whiteboard: Boolean)

    /** [onObject]: an object is under the touch (read on Down). */
    fun touch(id: Long, pointer: TouchPointer, phase: TouchPhase, x: Float, y: Float, radius: Float?, timeMs: Double, onObject: Boolean): TouchMeaning

    /** Where the held finger landed, while there is one. */
    val heldFinger: Pair<Float, Float>?

    /** Whether finger scrolling and zooming must wait now. */
    fun scrollBlocked(nowMs: Double): Boolean

    /** Whether a finger has rested still long enough to be a long press; it becomes one. */
    fun longPress(nowMs: Double): Boolean

    /** Hold to shape: ms until the drawing stroke has rested long enough; 0 when it has, null when nothing can. */
    fun shapeHoldIn(nowMs: Double): Double?

    /** What a tap with [fingers] fingers, [taps] times, does; only without the pen, a palm or a held finger. */
    fun tap(fingers: Int, taps: Int, startMs: Double, endMs: Double): PageTapAction

    /** How many fingers a double tap takes. */
    val doubleTapFingers: Int

    /** The smallest and largest zoom; in a notebook relative to [pageWidth], down to [wholePage] when given. */
    fun zoomLimits(pageWidth: Float, wholePage: Float?): ClosedFloatingPointRange<Float>

    fun isPalmSized(radius: Float): Boolean

    /** Whether a touch that lands now would draw; asking changes nothing. */
    fun wouldDraw(pointer: TouchPointer, radius: Float?, nowMs: Double): Boolean

    /** The zoom a double tap goes to from [current]. */
    fun switchZoom(current: Float, pageWidth: Float): Float

    /** The held finger lets go (its chip was tapped, the tool changed): a palm until it lifts. True when there was one. */
    fun letGoHeldFinger(timeMs: Double): Boolean

    /** The ids of the touches the model counts as down, to drop any whose end never came. */
    val downIds: List<Long>

    fun reset()
}

/** Gives the page its touch model, and the palm sizes: the core's when its bindings are there. */
interface PageTouchFactory {
    /** A touch model; with [recordTo], it saves every gesture to a file in that folder. */
    fun newModel(recordTo: String? = null): PageTouchModel

    /** Touches at least this wide (major radius, dp) are a palm. */
    fun palmRadius(size: org.inkstead.app.ui.PalmSize): Float

    /** The page flow's layout for pages of these sizes (pt). */
    fun pageFlow(sizes: List<Pair<Float, Float>>, row: Boolean, rightToLeft: Boolean): NotebookPageFlow

    /** The notebook's page flow; null when this notebook is not the core's. */
    fun flowDirection(notebook: org.inkstead.app.ink.InkNotebookHandle): FlowDirection?

    /** Sets it; false when this notebook is not the core's. */
    fun setFlowDirection(notebook: org.inkstead.app.ink.InkNotebookHandle, direction: FlowDirection): Boolean
}

object PageTouches {
    internal const val NATIVE_CLASS = "org.inkstead.app.editor.NativePageTouch"

    internal val factory: PageTouchFactory? by lazy { load() }

    /**
     * Debug builds (`--ez touch.record true`): every gesture on a page is saved to a JSON file
     * in this folder, to play back in the core's tests (docs/perf/touch-recordings.md).
     */
    @Volatile
    var recordTo: String? = null

    fun newModel(): PageTouchModel = factory?.newModel(recordTo) ?: StubPageTouchModel()

    /** Touches at least this wide (major radius, dp) are a palm: the core's size for each setting. */
    fun palmRadius(size: org.inkstead.app.ui.PalmSize): Float = factory?.palmRadius(size) ?: stubPalmRadius(size)

    /** The palm sizes without the core: the core's values. */
    internal fun stubPalmRadius(size: org.inkstead.app.ui.PalmSize): Float = when (size) {
        org.inkstead.app.ui.PalmSize.Small -> 34f
        org.inkstead.app.ui.PalmSize.Medium -> 40f
        org.inkstead.app.ui.PalmSize.Large -> 52f
    }

    internal fun load(className: String = NATIVE_CLASS, coreIsNative: Boolean = CoreBridge.core.isNative): PageTouchFactory? {
        if (!coreIsNative) return null
        return try {
            Class.forName(className).getField("INSTANCE").get(null) as PageTouchFactory
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: ClassCastException) {
            null
        }
    }
}

/** The core's touch rules in Kotlin, for builds without the core. */
class StubPageTouchModel : PageTouchModel {
    private class Down(
        val id: Long,
        val pointer: TouchPointer,
        var meaning: TouchMeaning,
        val startX: Float,
        val startY: Float,
        val startMs: Double,
        val onObject: Boolean,
        var crowded: Boolean,
    ) {
        var travelled = false
        var farthest = 0f
        var restX = startX
        var restY = startY
        var restMs = startMs
        var stillX = startX
        var stillY = startY
        var stillMs = startMs
        var atX = startX
        var atY = startY

        /** Not on its way: it hasn't moved more than [STILL_SLOP] since it landed, or not lately (#247). */
        fun resting(nowMs: Double): Boolean = stillMs == startMs || nowMs - stillMs >= STILL_MS
    }

    private var rules = PageTouchRules()
    private var whiteboard = false
    private var previousZoom: Pair<Float, Float>? = null
    private var palmMs: Double? = null
    private val down = ArrayList<Down>()
    private var pen: Long? = null
    private var penUpMs: Double? = null

    override fun setRules(rules: PageTouchRules) {
        this.rules = rules
    }

    override fun setWhiteboard(whiteboard: Boolean) {
        this.whiteboard = whiteboard
    }

    override fun touch(id: Long, pointer: TouchPointer, phase: TouchPhase, x: Float, y: Float, radius: Float?, timeMs: Double, onObject: Boolean): TouchMeaning {
        val meaning = meaning(id, pointer, phase, x, y, radius, timeMs, onObject)
        if (meaning == TouchMeaning.Palm || meaning == TouchMeaning.HeldFinger) palmMs = timeMs
        return meaning
    }

    private fun meaning(id: Long, pointer: TouchPointer, phase: TouchPhase, x: Float, y: Float, radius: Float?, timeMs: Double, onObject: Boolean): TouchMeaning {
        val d = down.firstOrNull { it.id == id }
        return when (phase) {
            TouchPhase.Down -> {
                val meaning = landed(pointer, radius, timeMs, id, x, y)
                // Two fingers at once are a gesture, not a tap on an object.
                var crowded = false
                if (pointer == TouchPointer.Finger && meaning != TouchMeaning.Palm) {
                    for (o in down) if (o.pointer == TouchPointer.Finger && o.meaning != TouchMeaning.Palm) {
                        o.crowded = true
                        crowded = true
                    }
                }
                down += Down(id, pointer, meaning, x, y, timeMs, onObject, crowded)
                meaning
            }
            TouchPhase.Move -> {
                d ?: return TouchMeaning.Palm
                moved(d, pointer, x, y, radius, timeMs)
                d.meaning
            }
            TouchPhase.Up, TouchPhase.Cancel -> {
                // The last position counts as a move first, as in the core.
                if (d != null) moved(d, pointer, x, y, radius, timeMs)
                var meaning = d?.meaning ?: TouchMeaning.Palm
                if (phase == TouchPhase.Up && d != null) {
                    // A quick tap on an object without moving is an object tap.
                    val distance = max(d.farthest, hypot(x - d.startX, y - d.startY))
                    val finger = d.pointer == TouchPointer.Finger
                    val slop = if (finger) MOVE_LIMIT else 4f
                    val time = if (finger) 500.0 else 350.0
                    if (d.onObject && !d.crowded && (d.meaning == TouchMeaning.Scroll || d.meaning == TouchMeaning.DrawingStroke) &&
                        distance <= slop && timeMs - d.startMs <= time
                    ) {
                        meaning = TouchMeaning.ObjectTap
                    }
                }
                down.removeAll { it.id == id }
                if (pen == id) {
                    pen = null
                    penUpMs = timeMs
                }
                meaning
            }
        }
    }

    /** A touch moved: how far it went, where it rests, and whether it became a palm. */
    private fun moved(d: Down, pointer: TouchPointer, x: Float, y: Float, radius: Float?, timeMs: Double) {
        d.atX = x
        d.atY = y
        val distance = hypot(x - d.startX, y - d.startY)
        d.farthest = max(d.farthest, distance)
        if (hypot(x - d.restX, y - d.restY) > 3f) {
            d.restX = x
            d.restY = y
            d.restMs = timeMs
        }
        if (hypot(x - d.stillX, y - d.stillY) > STILL_SLOP) {
            d.stillX = x
            d.stillY = y
            d.stillMs = timeMs
        }
        if (distance > MOVE_LIMIT) d.travelled = true
        val current = d.meaning
        if ((current == TouchMeaning.Scroll || current == TouchMeaning.HeldFinger) &&
            ((pointer == TouchPointer.Finger && isPalmSized(radius ?: 0f)) || (current == TouchMeaning.HeldFinger && d.travelled))
        ) {
            d.meaning = TouchMeaning.Palm
        }
    }

    private fun landed(pointer: TouchPointer, radius: Float?, timeMs: Double, id: Long, x: Float, y: Float): TouchMeaning {
        if (rules.readMode) {
            // Nothing draws: the pen and the mouse scroll like a finger.
            if (pointer == TouchPointer.Finger && radius != null && isPalmSized(radius)) return TouchMeaning.Palm
            return TouchMeaning.Scroll
        }
        return when (pointer) {
            TouchPointer.Pen -> {
                pen = id
                // A finger resting in the palm area next to the pen is the writing hand's palm
                // (UI-06); one that scrolls stays a scroll (#182).
                for (o in down) {
                    if (o.pointer == TouchPointer.Finger && o.meaning == TouchMeaning.Scroll && !o.travelled && o.resting(timeMs) &&
                        inPalmArea(o.atX, o.atY, x, y)
                    ) {
                        o.meaning = TouchMeaning.Palm
                    }
                }
                // A finger resting still when the pen lands is the held finger now; one on its
                // way stays a scroll (#247).
                if (heldFinger == null) {
                    down.firstOrNull { it.meaning == TouchMeaning.Scroll && !it.travelled && it.resting(timeMs) }?.meaning = TouchMeaning.HeldFinger
                }
                TouchMeaning.DrawingStroke
            }
            TouchPointer.Mouse -> TouchMeaning.DrawingStroke
            TouchPointer.Finger -> when {
                radius != null && isPalmSized(radius) -> TouchMeaning.Palm
                penAt()?.let { inPalmArea(x, y, it.first, it.second) } == true -> TouchMeaning.Palm
                pen != null -> if (heldFinger == null) TouchMeaning.HeldFinger else TouchMeaning.Palm
                justLifted(timeMs) -> TouchMeaning.Palm
                fingerMayDraw() -> TouchMeaning.DrawingStroke
                else -> TouchMeaning.Scroll
            }
        }
    }

    private fun penAt(): Pair<Float, Float>? = pen?.let { p -> down.firstOrNull { it.id == p }?.let { it.atX to it.atY } }

    /**
     * The core's palm area (PEN-31): within [PALM_AREA] of the pen, at most [PALM_ABOVE] above it,
     * on the writing hand's side with [PALM_SIDE_SLACK] across the pen's x; with no hand
     * within [PALM_AREA_NO_HAND] on either side, from [PALM_BELOW] below the pen.
     */
    private fun inPalmArea(x: Float, y: Float, penX: Float, penY: Float): Boolean {
        val dx = x - penX
        val dy = y - penY
        if (hypot(dx, dy) > PALM_AREA || dy < -PALM_ABOVE) return false
        return when (rules.writingHand) {
            org.inkstead.app.ui.WritingHand.Right -> dx >= -PALM_SIDE_SLACK
            org.inkstead.app.ui.WritingHand.Left -> dx <= PALM_SIDE_SLACK
            null -> dy >= PALM_BELOW && hypot(dx, dy) <= PALM_AREA_NO_HAND
        }
    }

    override fun letGoHeldFinger(timeMs: Double): Boolean {
        val d = down.firstOrNull { it.meaning == TouchMeaning.HeldFinger } ?: return false
        d.meaning = TouchMeaning.Palm
        palmMs = timeMs
        return true
    }

    override val downIds: List<Long> get() = down.map { it.id }

    /** One finger draws while finger drawing is on and no other finger draws. */
    private fun fingerMayDraw(): Boolean = rules.fingerDrawing && down.none { it.meaning == TouchMeaning.DrawingStroke && it.id != pen }

    private fun justLifted(timeMs: Double): Boolean = penUpMs?.let { timeMs - it < GUARD_MS } ?: false

    override val heldFinger: Pair<Float, Float>?
        get() = down.firstOrNull { it.meaning == TouchMeaning.HeldFinger }?.let { it.startX to it.startY }

    override fun scrollBlocked(nowMs: Double): Boolean =
        pen != null || justLifted(nowMs) ||
            down.any { it.meaning == TouchMeaning.Palm || it.meaning == TouchMeaning.HeldFinger || it.meaning == TouchMeaning.LongPress }

    override fun shapeHoldIn(nowMs: Double): Double? {
        val delay = rules.holdToShape.delayMs ?: return null
        val d = down.firstOrNull { it.meaning == TouchMeaning.DrawingStroke } ?: return null
        if (!d.travelled) return delay
        return max(0.0, d.restMs + delay - nowMs)
    }

    override fun longPress(nowMs: Double): Boolean {
        if (rules.readMode || pen != null || justLifted(nowMs)) return false
        val fingers = down.filter { it.pointer == TouchPointer.Finger && it.meaning != TouchMeaning.Palm }
        val d = fingers.singleOrNull() ?: return false
        if (d.crowded || d.travelled || d.farthest > MOVE_LIMIT || !d.resting(nowMs)) return false
        if (d.meaning != TouchMeaning.Scroll && d.meaning != TouchMeaning.DrawingStroke) return false
        if (nowMs - d.startMs < 500) return false
        d.meaning = TouchMeaning.LongPress
        return true
    }

    override fun tap(fingers: Int, taps: Int, startMs: Double, endMs: Double): PageTapAction {
        val penDuring = pen != null || penUpMs?.let { it + GUARD_MS > startMs && it <= endMs } == true
        val palmDuring = down.any { it.meaning == TouchMeaning.Palm || it.meaning == TouchMeaning.HeldFinger } ||
            palmMs?.let { it in startMs..endMs } == true
        if (penDuring || palmDuring) return PageTapAction.Nothing
        return when {
            fingers == 2 && taps == 1 && rules.undoTap -> PageTapAction.Undo
            fingers == 3 && taps == 1 && rules.redoTap -> PageTapAction.Redo
            fingers == doubleTapFingers && taps == 2 -> if (whiteboard) PageTapAction.FitEverything else PageTapAction.SwitchZoom
            else -> PageTapAction.Nothing
        }
    }

    override val doubleTapFingers: Int get() = if (rules.fingerDrawing) 2 else 1

    override fun zoomLimits(pageWidth: Float, wholePage: Float?): ClosedFloatingPointRange<Float> =
        if (whiteboard) 0.1f..8f else min(0.5f * pageWidth, wholePage ?: Float.MAX_VALUE)..(4f * pageWidth)

    override fun isPalmSized(radius: Float): Boolean = radius >= rules.palmRadius

    override fun wouldDraw(pointer: TouchPointer, radius: Float?, nowMs: Double): Boolean {
        if (rules.readMode) return false
        return when (pointer) {
            TouchPointer.Pen, TouchPointer.Mouse -> true
            TouchPointer.Finger -> when {
                radius != null && isPalmSized(radius) -> false
                pen != null || justLifted(nowMs) -> false
                else -> fingerMayDraw()
            }
        }
    }

    override fun switchZoom(current: Float, pageWidth: Float): Float {
        if (abs(current / pageWidth - 1f) >= PAGE_WIDTH_TOLERANCE) {
            previousZoom = current to pageWidth
            return pageWidth
        }
        val previous = previousZoom ?: return pageWidth
        if (abs(previous.second / pageWidth - 1f) >= PAGE_WIDTH_TOLERANCE) return pageWidth
        return previous.first
    }

    override fun reset() {
        down.clear()
        pen = null
    }

    private companion object {
        const val PALM_AREA = 250f
        const val PALM_SIDE_SLACK = 35f
        const val PALM_ABOVE = 120f
        const val PALM_BELOW = 20f
        const val PALM_AREA_NO_HAND = 180f
        const val GUARD_MS = 300.0
        const val MOVE_LIMIT = 10f
        /** A finger is resting while its end moves less than this (dp) (#247). */
        const val STILL_SLOP = 2f
        /** A finger that moved within this time (ms) is on its way: no long press, not held. */
        const val STILL_MS = 150.0
        const val PAGE_WIDTH_TOLERANCE = 0.02f
    }
}
