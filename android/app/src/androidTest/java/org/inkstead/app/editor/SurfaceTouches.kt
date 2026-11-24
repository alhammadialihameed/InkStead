// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.AndroidComposeTestRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.test.ext.junit.rules.ActivityScenarioRule
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.ink.ViewTransform

/** Touches on the ink surface for the editor's instrumented tests: fingers, a pen and a palm. */
class SurfaceTouches(private val compose: AndroidComposeTestRule<ActivityScenarioRule<ComponentActivity>, ComponentActivity>) {
    fun surface(): InkSurfaceView {
        fun find(v: View): InkSurfaceView? = v as? InkSurfaceView ?: (v as? ViewGroup)?.let { g -> (0 until g.childCount).firstNotNullOfOrNull { find(g.getChildAt(it)) } }
        return find(compose.activity.window.decorView)!!
    }

    fun transform(): ViewTransform {
        var t: ViewTransform? = null
        compose.runOnUiThread { t = surface().currentTransform }
        return t!!
    }

    /**
     * Where a page [pageHeight] pt tall ends on the ink surface, as a share of its height: below 1
     * on a phone, with grey under the page, where the pen writes nothing; above 1 when the page runs
     * on below the view.
     */
    fun pageBottom(pageHeight: Float): Float {
        val t = transform()
        var h = 1
        compose.runOnUiThread { h = surface().height }
        return (t.offsetY + pageHeight * t.scale) / h
    }

    /** [y] (a share of the surface's height), moved up when needed to stay [margin] above the page's bottom edge. */
    fun onPage(y: Float, pageHeight: Float, margin: Float = 0.08f): Float = minOf(y, pageBottom(pageHeight) - margin)

    /** A point on the ink surface, as fractions of its size, in screen pixels. */
    fun at(fx: Float, fy: Float): Pair<Float, Float> {
        val bounds = compose.onNodeWithTag("inkSurface").fetchSemanticsNode().boundsInWindow
        val origin = IntArray(2).also { compose.activity.window.decorView.getLocationOnScreen(it) }
        return origin[0] + bounds.left + bounds.width * fx to origin[1] + bounds.top + bounds.height * fy
    }

    /**
     * Sends a drag of [points] pointers (all the same tool) from [from] to [to], each pointer
     * [spread] px to the right of the one before; [major] is the contact size in px. [buttons] is
     * the pen's button state (the side button); [end] and [endFlags] are the last event, a lift
     * unless the system takes the touch back (`ACTION_CANCEL`, or a lift with `FLAG_CANCELED`).
     */
    fun drag(
        from: Pair<Float, Float>,
        to: Pair<Float, Float>,
        tool: Int = MotionEvent.TOOL_TYPE_FINGER,
        points: Int = 1,
        spread: Float = 120f,
        major: Float = 12f,
        steps: Int = 20,
        stepMs: Long = 10,
        rest: Boolean = true,
        idle: Boolean = true,
        buttons: Int = 0,
        end: Int = MotionEvent.ACTION_UP,
        endFlags: Int = 0,
    ): Long {
        val props = Array(points) { k -> MotionEvent.PointerProperties().apply { id = k; toolType = tool } }
        val down = SystemClock.uptimeMillis()
        val pen = tool == MotionEvent.TOOL_TYPE_STYLUS || tool == MotionEvent.TOOL_TYPE_ERASER
        val source = if (pen) InputDevice.SOURCE_STYLUS else InputDevice.SOURCE_TOUCHSCREEN
        fun send(action: Int, t: Long, x: Float, y: Float, count: Int, flags: Int = 0) {
            val coords = Array(count) { k ->
                MotionEvent.PointerCoords().apply { this.x = x + k * spread; this.y = y; pressure = 0.6f; touchMajor = major; touchMinor = major }
            }
            val e = MotionEvent.obtain(down, t, action, count, props.copyOf(count).requireNoNulls(), coords, 0, buttons, 1f, 1f, 0, 0, source, flags)
            InstrumentationRegistry.getInstrumentation().sendPointerSync(e)
            e.recycle()
        }
        var t = down
        send(MotionEvent.ACTION_DOWN, t, from.first, from.second, 1)
        for (k in 1 until points) send(MotionEvent.ACTION_POINTER_DOWN or (k shl MotionEvent.ACTION_POINTER_INDEX_SHIFT), t, from.first, from.second, k + 1)
        for (i in 1..steps) {
            t += stepMs
            val f = i / steps.toFloat()
            send(MotionEvent.ACTION_MOVE, t, from.first + (to.first - from.first) * f, from.second + (to.second - from.second) * f, points)
        }
        if (rest) {
            // Rest before lifting, so the page does not glide on.
            t += 120
            send(MotionEvent.ACTION_MOVE, t, to.first, to.second, points)
        }
        for (k in points - 1 downTo 1) send(MotionEvent.ACTION_POINTER_UP or (k shl MotionEvent.ACTION_POINTER_INDEX_SHIFT), t, to.first, to.second, k + 1)
        send(end, t, to.first, to.second, 1, endFlags)
        if (idle) compose.waitForIdle()
        // The events carry their own times, which can run ahead of the clock: callers that wait
        // after a drag wait from this time (#267).
        return t
    }

    /**
     * A two-finger scroll whose second finger lands [secondAfterMs] after the first, as hands do: the first finger
     * moves a little on its own, then both move [dy] px together and lift.
     */
    fun twoFingers(a: Pair<Float, Float>, b: Pair<Float, Float>, dy: Float, secondAfterMs: Long = 60, steps: Int = 20, stepMs: Long = 10): Long {
        val props = Array(2) { k -> MotionEvent.PointerProperties().apply { id = k; toolType = MotionEvent.TOOL_TYPE_FINGER } }
        val down = SystemClock.uptimeMillis()
        fun send(action: Int, t: Long, count: Int, y: Float, firstLead: Float = 0f) {
            val coords = Array(count) { k ->
                val at = if (k == 0) a else b
                MotionEvent.PointerCoords().apply { x = at.first; this.y = at.second + y + (if (k == 0) firstLead else 0f); pressure = 0.6f; touchMajor = 12f; touchMinor = 12f }
            }
            val e = MotionEvent.obtain(down, t, action, count, props.copyOf(count).requireNoNulls(), coords, 0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_TOUCHSCREEN, 0)
            InstrumentationRegistry.getInstrumentation().sendPointerSync(e)
            e.recycle()
        }
        var t = down
        send(MotionEvent.ACTION_DOWN, t, 1, 0f)
        // The first finger on its own: a few px, as it starts to move before the second lands.
        val alone = (secondAfterMs / stepMs).coerceAtLeast(1)
        for (i in 1..alone) {
            t += stepMs
            send(MotionEvent.ACTION_MOVE, t, 1, 0f, firstLead = -2f * i)
        }
        val lead = -2f * alone
        send(MotionEvent.ACTION_POINTER_DOWN or (1 shl MotionEvent.ACTION_POINTER_INDEX_SHIFT), t, 2, 0f, firstLead = lead)
        for (i in 1..steps) {
            t += stepMs
            send(MotionEvent.ACTION_MOVE, t, 2, dy * i / steps, firstLead = lead)
        }
        t += 120
        send(MotionEvent.ACTION_MOVE, t, 2, dy, firstLead = lead)
        send(MotionEvent.ACTION_POINTER_UP or (1 shl MotionEvent.ACTION_POINTER_INDEX_SHIFT), t, 2, dy, firstLead = lead)
        send(MotionEvent.ACTION_UP, t, 1, dy, firstLead = lead)
        compose.waitForIdle()
        return t
    }

    /**
     * Waits until [ms] after [liftAt], an event time from [drag]: past the palm guard (300 ms), so
     * a finger landing next is a held finger, not a palm. The events can run ahead of the clock,
     * so a plain sleep after a drag is not enough on a fast device.
     */
    fun waitAfter(liftAt: Long, ms: Long = 400) {
        val wait = liftAt + ms - SystemClock.uptimeMillis()
        if (wait > 0) SystemClock.sleep(wait)
    }

    /**
     * A pen stroke through [path] (screen pixels), one move per point, [stepMs] apart: a lasso loop.
     * With [holdMs] the pen then rests still at the end for that long before it lifts (hold to shape).
     */
    fun trace(path: List<Pair<Float, Float>>, tool: Int = MotionEvent.TOOL_TYPE_STYLUS, stepMs: Long = 10, holdMs: Long = 0) {
        val props = arrayOf(MotionEvent.PointerProperties().apply { id = 0; toolType = tool })
        val down = SystemClock.uptimeMillis()
        val source = if (tool == MotionEvent.TOOL_TYPE_FINGER) InputDevice.SOURCE_TOUCHSCREEN else InputDevice.SOURCE_STYLUS
        fun send(action: Int, t: Long, p: Pair<Float, Float>) {
            val coords = arrayOf(MotionEvent.PointerCoords().apply { x = p.first; y = p.second; pressure = 0.6f; touchMajor = 12f; touchMinor = 12f })
            val e = MotionEvent.obtain(down, t, action, 1, props, coords, 0, 0, 1f, 1f, 0, 0, source, 0)
            InstrumentationRegistry.getInstrumentation().sendPointerSync(e)
            e.recycle()
        }
        var t = down
        send(MotionEvent.ACTION_DOWN, t, path.first())
        for (p in path.drop(1)) {
            t += stepMs
            send(MotionEvent.ACTION_MOVE, t, p)
        }
        if (holdMs > 0) {
            // The hold is timed on the clock: wait it out, then one still move at the end.
            SystemClock.sleep(maxOf(0L, t - SystemClock.uptimeMillis()) + holdMs)
            t = SystemClock.uptimeMillis()
            send(MotionEvent.ACTION_MOVE, t, path.last())
        }
        send(MotionEvent.ACTION_UP, t, path.last())
        compose.waitForIdle()
    }

    /** One finger resting still at [p] for [ms]. */
    fun press(p: Pair<Float, Float>, ms: Long) {
        val props = arrayOf(MotionEvent.PointerProperties().apply { id = 0; toolType = MotionEvent.TOOL_TYPE_FINGER })
        val down = SystemClock.uptimeMillis()
        fun send(action: Int, t: Long) {
            val coords = arrayOf(MotionEvent.PointerCoords().apply { x = p.first; y = p.second; touchMajor = 12f; touchMinor = 12f })
            val e = MotionEvent.obtain(down, t, action, 1, props, coords, 0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_TOUCHSCREEN, 0)
            InstrumentationRegistry.getInstrumentation().sendPointerSync(e)
            e.recycle()
        }
        send(MotionEvent.ACTION_DOWN, down)
        SystemClock.sleep(ms)
        send(MotionEvent.ACTION_MOVE, SystemClock.uptimeMillis())
        send(MotionEvent.ACTION_UP, SystemClock.uptimeMillis())
        compose.waitForIdle()
    }

    /**
     * A finger resting still at [finger] while the pen traces [pen] (screen px), one multi-pointer
     * stream as on a tablet with a pen: the finger lands, then the pen. [whileHeld] runs with both
     * still down, before the pen lifts; the finger lifts last. Wait 400 ms after any earlier pen lift
     * first: a finger landing within the core's 300 ms pen guard is a palm.
     */
    fun penWithHeldFinger(finger: Pair<Float, Float>, pen: List<Pair<Float, Float>>, whileHeld: () -> Unit = {}) {
        val down = SystemClock.uptimeMillis()
        val hand = MotionEvent.PointerProperties().apply { id = 1; toolType = MotionEvent.TOOL_TYPE_FINGER }
        val nib = MotionEvent.PointerProperties().apply { id = 0; toolType = MotionEvent.TOOL_TYPE_STYLUS }
        fun coords(p: Pair<Float, Float>, size: Float) = MotionEvent.PointerCoords().apply {
            x = p.first; y = p.second; pressure = 0.6f; this.size = size; touchMajor = 8f; touchMinor = 8f
        }
        fun send(action: Int, t: Long, props: Array<MotionEvent.PointerProperties>, c: Array<MotionEvent.PointerCoords>) {
            val e = MotionEvent.obtain(down, t, action, props.size, props, c, 0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_TOUCHSCREEN or InputDevice.SOURCE_STYLUS, 0)
            InstrumentationRegistry.getInstrumentation().sendPointerSync(e)
            e.recycle()
        }
        val rest = coords(finger, 0.02f)
        send(MotionEvent.ACTION_DOWN, down, arrayOf(hand), arrayOf(rest))
        send(MotionEvent.ACTION_MOVE, down + 40, arrayOf(hand), arrayOf(rest))
        val both = arrayOf(hand, nib)
        val second = 1 shl MotionEvent.ACTION_POINTER_INDEX_SHIFT
        var t = down + 80
        send(MotionEvent.ACTION_POINTER_DOWN or second, t, both, arrayOf(rest, coords(pen.first(), 0.01f)))
        for (p in pen.drop(1)) {
            t += 8
            send(MotionEvent.ACTION_MOVE, t, both, arrayOf(rest, coords(p, 0.01f)))
        }
        compose.waitForIdle()
        whileHeld()
        // The clock went on while the test looked: the next events carry the time now.
        t = maxOf(t + 8, SystemClock.uptimeMillis())
        send(MotionEvent.ACTION_MOVE, t, both, arrayOf(rest, coords(pen.last(), 0.01f)))
        send(MotionEvent.ACTION_POINTER_UP or second, t + 8, both, arrayOf(rest, coords(pen.last(), 0.01f)))
        send(MotionEvent.ACTION_UP, t + 40, arrayOf(hand), arrayOf(rest))
        compose.waitForIdle()
    }

    /**
     * Two fingers around [center], [from] px apart, moving to [to] px apart along a horizontal line (apart: zoom in),
     * then resting before they lift so nothing glides.
     */
    fun pinch(center: Pair<Float, Float>, from: Float, to: Float, steps: Int = 24, stepMs: Long = 12) {
        val props = Array(2) { k -> MotionEvent.PointerProperties().apply { id = k; toolType = MotionEvent.TOOL_TYPE_FINGER } }
        val down = SystemClock.uptimeMillis()
        fun send(action: Int, t: Long, gap: Float, count: Int) {
            val coords = Array(count) { k ->
                MotionEvent.PointerCoords().apply {
                    x = center.first + (if (k == 0) -gap / 2 else gap / 2); y = center.second
                    pressure = 0.6f; touchMajor = 12f; touchMinor = 12f
                }
            }
            val e = MotionEvent.obtain(down, t, action, count, props.copyOf(count).requireNoNulls(), coords, 0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_TOUCHSCREEN, 0)
            InstrumentationRegistry.getInstrumentation().sendPointerSync(e)
            e.recycle()
        }
        var t = down
        send(MotionEvent.ACTION_DOWN, t, from, 1)
        send(MotionEvent.ACTION_POINTER_DOWN or (1 shl MotionEvent.ACTION_POINTER_INDEX_SHIFT), t, from, 2)
        for (i in 1..steps) {
            t += stepMs
            send(MotionEvent.ACTION_MOVE, t, from + (to - from) * i / steps, 2)
        }
        t += 120
        send(MotionEvent.ACTION_MOVE, t, to, 2)
        send(MotionEvent.ACTION_POINTER_UP or (1 shl MotionEvent.ACTION_POINTER_INDEX_SHIFT), t, to, 2)
        send(MotionEvent.ACTION_UP, t, to, 1)
        compose.waitForIdle()
    }

    /** A straight path from [from] to [to] in [steps] steps. */
    fun line(from: Pair<Float, Float>, to: Pair<Float, Float>, steps: Int = 24): List<Pair<Float, Float>> =
        (0..steps).map { k -> (from.first + (to.first - from.first) * k / steps) to (from.second + (to.second - from.second) * k / steps) }
}
