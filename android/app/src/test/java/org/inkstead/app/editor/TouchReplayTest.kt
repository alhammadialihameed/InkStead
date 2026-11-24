// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * The touches recorded on devices (Phase 0, docs/perf/touch-recordings.md), played through this
 * app's touch model the way the page plays them, must give what the core gives: the same
 * meaning for every touch (so the same strokes, scrolls and taps) and the same answers to the
 * page's questions (long press, scroll waits, hold to shape: no shapes). The core writes what it
 * gives to `core/crates/inkstead-core/tests/fixtures/touch/replayed/` and keeps it current.
 */
class TouchReplayTest {
    /** The replays, from the core's fixtures (Gradle runs the tests in android/app). */
    private fun replays(): List<File> {
        val dir = generateSequence(File("").absoluteFile) { it.parentFile }
            .map { File(it, "core/crates/inkstead-core/tests/fixtures/touch/replayed") }
            .first { it.isDirectory }
        return dir.listFiles { f -> f.extension == "json" }!!.sortedBy { it.name }
    }

    private fun rules(s: JSONObject) = PageTouchRules(
        fingerDrawing = s.getBoolean("finger_drawing"),
        palmRadius = s.getDouble("palm_radius_pt").toFloat(),
        undoTap = s.getBoolean("undo_tap"),
        redoTap = s.getBoolean("redo_tap"),
        readMode = s.getBoolean("read_mode"),
        holdToShape = HoldToShape.fromStored(s.getString("hold_to_shape")),
    )

    private fun meaningName(m: TouchMeaning) = when (m) {
        TouchMeaning.DrawingStroke -> "drawing_stroke"
        TouchMeaning.Scroll -> "scroll"
        TouchMeaning.Palm -> "palm"
        TouchMeaning.HeldFinger -> "held_finger"
        TouchMeaning.ObjectTap -> "object_tap"
        TouchMeaning.LongPress -> "long_press"
    }

    /** Plays one replay through [model]; returns the differences from the core, by touch. */
    private fun differences(model: PageTouchModel, replay: JSONObject): List<String> {
        val settings = replay.getJSONObject("settings")
        model.setRules(rules(settings))
        model.setWhiteboard(settings.getBoolean("whiteboard"))
        val touches = replay.getJSONArray("touches")
        val steps = replay.getJSONArray("steps")
        assertEquals(touches.length(), steps.length())
        val out = ArrayList<String>()
        for (n in 0 until touches.length()) {
            val t: JSONArray = touches.getJSONArray(n)
            val pointer = TouchPointer.valueOf(t.getString(1).replaceFirstChar { it.uppercase() })
            val phase = TouchPhase.valueOf(t.getString(2).replaceFirstChar { it.uppercase() })
            val time = t.getDouble(6)
            val radius = if (t.isNull(5)) null else t.getDouble(5).toFloat()
            val onObject = t.length() > 7 && t.getBoolean(7)
            val meaning = model.touch(t.getLong(0), pointer, phase, t.getDouble(3).toFloat(), t.getDouble(4).toFloat(), radius, time, onObject)
            val want = steps.getJSONObject(n)
            fun differ(what: String, got: Any?, expected: Any?) {
                if (got != expected) out += "touch $n ($pointer $phase at $time ms): $what $got, the core $expected"
            }
            differ("means", meaningName(meaning), want.getString("meaning"))
            if (pointer == TouchPointer.Finger && phase == TouchPhase.Move) {
                differ("long press", model.longPress(time), want.optBoolean("long_press"))
                differ("scroll waits", model.scrollBlocked(time), want.optBoolean("scroll_blocked"))
            }
            if (meaning == TouchMeaning.DrawingStroke && phase == TouchPhase.Move) {
                val hold = model.shapeHoldIn(time)?.let { Math.round(it * 1000.0) / 1000.0 }
                val core = if (want.isNull("shape_hold_in")) null else want.getDouble("shape_hold_in")
                differ("shape in", hold, core)
            }
        }
        return out
    }

    /**
     * The adapter the app uses (NativePageTouch on the core's touch model, through the bindings),
     * found by name as the app finds it. Without the core's bindings in this build there is none.
     */
    private fun nativeFactory(): PageTouchFactory? = runCatching {
        Class.forName(PageTouches.NATIVE_CLASS).getField("INSTANCE").get(null) as PageTouchFactory
    }.getOrNull()

    @Test
    fun everyRecordedTouchMeansWhatItMeansInTheCoreThroughTheAppsAdapter() {
        val factory = nativeFactory()
        org.junit.Assume.assumeTrue("this build has no core bindings", factory != null)
        val host = System.getProperty("inkstead.hostCore")
        val failures = replays().flatMap { f ->
            val model = runCatching { factory!!.newModel(null) }.getOrElse {
                throw AssertionError("the core for this computer did not load from $host: $it", it)
            }
            differences(model, JSONObject(f.readText())).take(3).map { "${f.nameWithoutExtension}: $it" }
        }
        assertTrue(failures.joinToString("\n"), failures.isEmpty())
    }

    /** The stub, which builds without the core use, follows the same rules. */
    @Test
    fun everyRecordedTouchMeansOnAndroidWhatItMeansInTheCore() {
        val files = replays()
        assertTrue("no replays found", files.size >= 10)
        val failures = files.flatMap { f ->
            differences(StubPageTouchModel(), JSONObject(f.readText())).take(3).map { "${f.nameWithoutExtension}: $it" }
        }
        assertTrue(failures.joinToString("\n"), failures.isEmpty())
    }
}
