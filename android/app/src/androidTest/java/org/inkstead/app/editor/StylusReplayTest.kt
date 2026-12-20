// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.os.Build
import android.os.SystemClock
import android.util.Log
import android.view.InputDevice
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StrokeView
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.ui.AppSettings
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.sin

/**
 * Synthetic stylus replay on InkSurfaceView + NativeCore (issue #1240):
 * verifies fast loops, zigzags, and short word-like curves across Ballpoint and Fountain,
 * distinguishes prediction ON vs OFF through AppSettings/PenPrefs, and checks committed fidelity.
 */
@RunWith(AndroidJUnit4::class)
class StylusReplayTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val touches by lazy { SurfaceTouches(compose) }

    private data class Sample(val x: Float, val y: Float, val tMs: Long)

    private data class ReplayCase(
        val name: String,
        val durationMs: Long,
        val intervalMs: Long,
        val curve: (Float) -> Pair<Float, Float>,
    )

    private var replayDirectory: File? = null
    private var replayController: EditorController? = null
    private var replayScheduler: ExecutorSaveScheduler? = null
    private val showEditor = mutableStateOf(true)

    @After
    fun cleanup() {
        try {
            replayController?.let { controller ->
                // Remove the lifecycle observer before shutting down its save scheduler.
                compose.runOnIdle { showEditor.value = false }
                compose.waitForIdle()
                compose.runOnUiThread { controller.close() }
            }
        } finally {
            replayScheduler?.shutdown()
            TouchTestSettings.reset(InstrumentationRegistry.getInstrumentation().targetContext)
            replayDirectory?.deleteRecursively()
        }
    }

    private fun outlineDeltaPx(wet: FloatArray, committed: FloatArray, scale: Float): Float {
        if (wet.size != committed.size || wet.isEmpty()) return Float.POSITIVE_INFINITY
        return wet.indices.step(2).maxOf { index ->
            hypot(wet[index] - committed[index], wet[index + 1] - committed[index + 1]) * scale
        }
    }

    private fun sampleCurve(durationMs: Long, dtMs: Long, curve: (Float) -> Pair<Float, Float>): List<Sample> {
        val steps = (durationMs / dtMs).toInt().coerceAtLeast(2)
        return (0..steps).map { i ->
            val u = i.toFloat() / steps
            val (x, y) = curve(u)
            Sample(x, y, i * dtMs)
        }
    }

    private fun loopsCurve(baseX: Float, baseY: Float): (Float) -> Pair<Float, Float> = { u ->
        val theta = u * 4f * (2f * PI.toFloat())
        (baseX + u * 60f - 5f * sin(theta)) to (baseY - 7f * cos(theta))
    }

    private fun zigzagCurve(baseX: Float, baseY: Float): (Float) -> Pair<Float, Float> = { u ->
        val segs = 8f
        val s = u * segs
        val idx = s.toInt().coerceAtMost(7)
        val frac = s - idx
        val x = baseX + u * 48f
        val y = if (idx % 2 == 0) baseY + 12f * frac else baseY + 12f * (1f - frac)
        x to y
    }

    private fun wordCurve(baseX: Float, baseY: Float): (Float) -> Pair<Float, Float> = { u ->
        val t = u * 6f * PI.toFloat()
        (baseX + u * 70f + 3f * sin(2f * t)) to (baseY + 6f * sin(t) + 3f * cos(3f * t))
    }

    private fun pointInPolyNonZero(px: Float, py: Float, outline: FloatArray): Boolean {
        val n = outline.size / 2
        if (n < 3) return false
        var winding = 0
        for (i in 0 until n) {
            val x1 = outline[2 * i]
            val y1 = outline[2 * i + 1]
            val j = (i + 1) % n
            val x2 = outline[2 * j]
            val y2 = outline[2 * j + 1]
            if (y1 <= py) {
                if (y2 > py && (x2 - x1) * (py - y1) - (px - x1) * (y2 - y1) > 0f) winding++
            } else if (y2 <= py && (x2 - x1) * (py - y1) - (px - x1) * (y2 - y1) < 0f) {
                winding--
            }
        }
        return winding != 0
    }

    private fun distToSeg(px: Float, py: Float, ax: Float, ay: Float, bx: Float, by: Float): Float {
        val dx = bx - ax
        val dy = by - ay
        val len2 = dx * dx + dy * dy
        if (len2 < 1e-9f) return hypot(px - ax, py - ay)
        val t = (((px - ax) * dx + (py - ay) * dy) / len2).coerceIn(0f, 1f)
        return hypot(px - (ax + t * dx), py - (ay + t * dy))
    }

    private fun maxSampleMiss(samples: List<Sample>, outline: FloatArray): Float {
        val n = outline.size / 2
        if (n < 2) return Float.POSITIVE_INFINITY
        var maxMiss = 0f
        for (s in samples) {
            if (!pointInPolyNonZero(s.x, s.y, outline)) {
                var best = Float.POSITIVE_INFINITY
                for (i in 0 until n) {
                    val j = (i + 1) % n
                    best = minOf(best, distToSeg(s.x, s.y, outline[2 * i], outline[2 * i + 1], outline[2 * j], outline[2 * j + 1]))
                }
                maxMiss = maxOf(maxMiss, best)
            }
        }
        return maxMiss
    }

    @Test
    fun fastStylusReplayPreservesShapeAcrossPredictionSetting() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        TouchTestSettings.reset(context)
        val core = CoreBridge.core
        assertTrue("Expected NativeCore on emulator, got ${core.version}", core.isNative)

        val penPrefs = PenPrefs(context) {}
        assertTrue("PEN-02 stroke prediction must default to true", penPrefs.strokePrediction)
        AppSettings.prefs(context).edit().putString(AppSettings.KEY_STROKE_PREDICTION, "false").commit()
        assertFalse("PenPrefs must reflect stroke prediction off", penPrefs.strokePrediction)
        AppSettings.prefs(context).edit().putString(AppSettings.KEY_STROKE_PREDICTION, "true").commit()
        assertTrue("PenPrefs must reflect stroke prediction on", penPrefs.strokePrediction)

        val dir = kotlin.io.path.createTempDirectory(context.cacheDir.toPath(), "stylus-replay-").toFile()
        replayDirectory = dir
        val lib = core.openLibrary(dir.absolutePath, null)
        val nb = lib.openNotebook(lib.createNotebook("StylusReplay").id)
        lateinit var controller: EditorController
        compose.runOnUiThread {
            val scheduler = ExecutorSaveScheduler()
            replayScheduler = scheduler
            controller = EditorController(core, lib, nb, scheduler, { compose.activity.runOnUiThread(it) })
            replayController = controller
        }
        compose.setContent {
            if (showEditor.value) LumenTestTheme { NotebookEditorScreen(controller, onBack = {}) }
        }
        compose.waitForIdle()

        val tools = listOf(EditorTool.Ballpoint, EditorTool.Fountain)
        val curves = listOf(
            ReplayCase("loops_fast_120hz", 200L, 8L, loopsCurve(80f, 120f)),
            ReplayCase("loops_fast_60hz", 200L, 16L, loopsCurve(80f, 170f)),
            ReplayCase("zigzag_fast_120hz", 200L, 8L, zigzagCurve(80f, 220f)),
            ReplayCase("word_fast_120hz", 200L, 8L, wordCurve(80f, 270f)),
            ReplayCase("loops_slow_120hz", 800L, 8L, loopsCurve(80f, 320f)),
        )

        val unpredictedFrames = mutableMapOf<Pair<EditorTool, String>, List<FloatArray>>()
        val unpredictedOutlines = mutableMapOf<Pair<EditorTool, String>, FloatArray>()
        for (predictionOn in listOf(false, true)) {
            AppSettings.prefs(context).edit().putString(AppSettings.KEY_STROKE_PREDICTION, predictionOn.toString()).commit()
            assertEquals(predictionOn, penPrefs.strokePrediction)

            for (tool in tools) {
                compose.runOnUiThread { controller.selectTool(tool) }
                compose.waitForIdle()
                for ((name, dur, dt, curve) in curves) {
                    val samples = sampleCurve(dur, dt, curve)
                    var committed: StrokeView? = null
                    var totalEventNs = 0L
                    var moveEvents = 0
                    var scale = 1f
                    val wetFrames = mutableListOf<FloatArray>()

                    compose.runOnUiThread {
                        val surface = touches.surface()
                        val t = surface.currentTransform
                        scale = t.scale
                        surface.onWetOutline = { wetFrames.add(it) }
                        val down = SystemClock.uptimeMillis()
                        val props = arrayOf(MotionEvent.PointerProperties().apply {
                            id = 0
                            toolType = MotionEvent.TOOL_TYPE_STYLUS
                        })
                        fun coords(s: Sample): Array<MotionEvent.PointerCoords> {
                            val (sx, sy) = t.toScreen(s.x, s.y)
                            return arrayOf(MotionEvent.PointerCoords().apply {
                                x = sx
                                y = sy
                                pressure = 0.5f
                                touchMajor = 4f
                                touchMinor = 4f
                            })
                        }
                        val before = controller.scene.size
                        val e0 = MotionEvent.obtain(down, down + samples[0].tMs, MotionEvent.ACTION_DOWN, 1, props, coords(samples[0]), 0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_STYLUS, 0)
                        surface.onTouchEvent(e0)
                        e0.recycle()

                        val batchSize = if (dt <= 8L) 2 else 1
                        var idx = 1
                        while (idx < samples.size) {
                            val end = (idx + batchSize).coerceAtMost(samples.size)
                            val ev = MotionEvent.obtain(down, down + samples[idx].tMs, MotionEvent.ACTION_MOVE, 1, props, coords(samples[idx]), 0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_STYLUS, 0)
                            for (k in (idx + 1) until end) {
                                ev.addBatch(down + samples[k].tMs, coords(samples[k]), 0)
                            }
                            val t0 = System.nanoTime()
                            surface.onTouchEvent(ev)
                            totalEventNs += System.nanoTime() - t0
                            moveEvents++
                            ev.recycle()
                            idx = end
                        }

                        val last = samples.last()
                        val up = MotionEvent.obtain(down, down + last.tMs, MotionEvent.ACTION_UP, 1, props, coords(last), 0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_STYLUS, 0)
                        surface.onTouchEvent(up)
                        up.recycle()

                        assertEquals("Stroke did not commit for $tool/$name", before + 1, controller.scene.size)
                        committed = controller.scene.strokes().last()
                        surface.onWetOutline = null
                    }
                    compose.waitForIdle()
                    val stroke = committed!!
                    val key = tool to name
                    assertTrue("No wet frames for $tool/$name", wetFrames.size > 2)
                    if (predictionOn) {
                        assertTrue("Prediction changed committed ink for $tool/$name",
                            stroke.outline.contentEquals(unpredictedOutlines.getValue(key)))
                        val baseline = unpredictedFrames.getValue(key)
                        assertEquals(baseline.size, wetFrames.size)
                        if (name != "loops_slow_120hz") {
                            assertTrue("Prediction did not change wet ink for $tool/$name",
                                baseline.zip(wetFrames).any { (before, after) -> !before.contentEquals(after) })
                        }
                    } else {
                        unpredictedFrames[key] = wetFrames
                        unpredictedOutlines[key] = stroke.outline
                        val deltaPx = outlineDeltaPx(wetFrames.last(), stroke.outline, scale)
                        assertTrue("Wet outline differs from committed by $deltaPx px for $tool/$name", deltaPx <= 0.5f)
                    }
                    val miss = maxSampleMiss(samples, stroke.outline)
                    val avgMoveMs = if (moveEvents > 0) (totalEventNs / moveEvents) / 1e6 else 0.0
                    Log.i(
                        "StylusReplay",
                        "device=${Build.MODEL} api=${Build.VERSION.SDK_INT} pred=$predictionOn tool=${tool.name} case=$name pts=${samples.size} maxMiss=${"%.2f".format(miss)}pt avgMove=${"%.2f".format(avgMoveMs)}ms",
                    )
                    assertTrue(
                        "Committed outline missed recorded samples by ${"%.2f".format(miss)}pt (pred=$predictionOn, $tool/$name)",
                        miss <= 0.5f,
                    )
                }
            }
        }
    }
}
