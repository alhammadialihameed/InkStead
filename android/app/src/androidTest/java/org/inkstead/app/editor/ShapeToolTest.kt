// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.canvas.CanvasBridge
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.Json
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import kotlin.math.cos
import kotlin.math.sin

/**
 * Hold to shape on the page (docs/spec/tools/shapes.md): a held round stroke becomes a circle (T1),
 * each of the five basic shapes drawn from recorded points becomes its shape with the real core (T2),
 * and a scroll that pauses never becomes one (T3). Synthetic stylus and finger events go through
 * the ink surface.
 */
@RunWith(AndroidJUnit4::class)
class ShapeToolTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController
    private var base: File? = null
    private val touches by lazy { SurfaceTouches(compose) }
    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext

    @Before
    fun setUp() {
        context.getSharedPreferences("inkstead", 0).edit().putBoolean("penSeen", true).commit()
    }

    @After
    fun tearDown() {
        base?.deleteRecursively()
    }

    /** The editor on the stub core, or on the real one with [native]. */
    private fun open(native: Boolean = false) {
        if (native) {
            val core = CoreBridge.core
            assumeTrue("needs the native core", core.isNative)
            val dir = File(context.cacheDir, "shapes-${System.nanoTime()}").also { base = it }
            val root = File(dir, "lib").apply { mkdirs() }
            val data = File(dir, "data").apply { mkdirs() }
            val lib = core.openLibraryWith(root.path, data.path, core.newDeviceId())
            val nb = lib.openNotebook(lib.createNotebook("Shapes").id)
            compose.runOnUiThread {
                controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = CanvasBridge.support)
            }
        } else {
            val core = StubCore()
            val lib = core.openLibrary("test", null)
            val nb = lib.openNotebook(lib.createNotebook("Shapes").id)
            compose.runOnUiThread {
                controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
            }
        }
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
    }

    /** The kinds of the shapes on the page. */
    private fun shapeKinds(): List<String> {
        var kinds = emptyList<String>()
        compose.runOnUiThread {
            kinds = controller.scene.strokes().mapNotNull { s -> s.shape?.let { Json.obj(it)["type"] as? String } }
        }
        return kinds
    }

    private fun strokeCount(): Int {
        var n = 0
        compose.runOnUiThread { n = controller.scene.strokes().size }
        return n
    }

    /** A recorded shape in page-relative fractions, drawn on the surface as screen pixels. */
    private fun onSurface(points: List<Pair<Float, Float>>) = points.map { (fx, fy) -> touches.at(fx, fy) }

    @Test
    fun aHeldRoundStrokeBecomesACircle() {
        open()
        val before = shapeKinds().size
        val r = 0.12f
        val origin = touches.at(0f, 0f)
        val width = touches.at(1f, 0f).first - origin.first
        val height = touches.at(0f, 1f).second - origin.second
        // Round on screen: the vertical radius, in fractions of the height, as long as the horizontal one.
        val ry = r * width / height
        val circle = (0..60).map { k ->
            val a = 2 * Math.PI * k / 60
            (0.5f + r * cos(a).toFloat()) to (0.45f + ry * sin(a).toFloat())
        }
        touches.trace(onSurface(circle), holdMs = 900)
        val kinds = shapeKinds()
        assertEquals("the held stroke did not become a shape: $kinds", before + 1, kinds.size)
        assertTrue("not a circle: ${kinds.last()}", kinds.last() in setOf("circle", "ellipse"))
    }

    @Test
    fun eachOfTheFiveBecomesItsShapeWithTheCore() {
        open(native = true)
        for ((name, path) in FiveShapes.paths) {
            val before = shapeKinds().size
            touches.trace(onSurface(path), holdMs = 900)
            val kinds = shapeKinds()
            assertEquals("$name did not become a shape: $kinds", before + 1, kinds.size)
            assertTrue("$name became ${kinds.last()}", kinds.last() in FiveShapes.kinds.getValue(name))
            // Past the palm guard before the next stroke.
            Thread.sleep(400)
        }
    }

    @Test
    fun aScrollThatPausesLeavesNoShape() {
        open()
        val strokes = strokeCount()
        val shapes = shapeKinds().size
        // A finger scrolls down, rests a second, and lifts.
        val path = (0..20).map { 0.5f to 0.7f - 0.02f * it }
        touches.trace(onSurface(path), tool = MotionEvent.TOOL_TYPE_FINGER, holdMs = 1000)
        assertEquals("the scroll drew", strokes, strokeCount())
        assertEquals("the paused scroll became a shape", shapes, shapeKinds().size)
    }
}

/** The five basic shapes as recorded points, in fractions of the ink surface (#179), and the kinds each may become. */
object FiveShapes {
    private fun polyline(corners: List<Pair<Float, Float>>, perSide: Int): List<Pair<Float, Float>> =
        corners.zipWithNext().flatMap { (a, b) ->
            (0 until perSide).map { k -> (a.first + (b.first - a.first) * k / perSide) to (a.second + (b.second - a.second) * k / perSide) }
        } + corners.last()

    val paths: List<Pair<String, List<Pair<Float, Float>>>> = listOf(
        "line" to polyline(listOf(0.25f to 0.3f, 0.7f to 0.32f), 40),
        "circle" to (0..60).map { k ->
            val a = 2 * Math.PI * k / 60
            (0.5f + 0.15f * cos(a).toFloat()) to (0.45f + 0.1f * sin(a).toFloat())
        },
        "rectangle" to polyline(listOf(0.3f to 0.55f, 0.7f to 0.55f, 0.7f to 0.7f, 0.3f to 0.7f, 0.3f to 0.55f), 20),
        "triangle" to polyline(listOf(0.5f to 0.6f, 0.7f to 0.8f, 0.3f to 0.8f, 0.5f to 0.6f), 25),
        "arrow" to polyline(listOf(0.25f to 0.22f, 0.7f to 0.22f, 0.66f to 0.205f), 40),
    )

    val kinds: Map<String, Set<String>> = mapOf(
        "line" to setOf("line"),
        "circle" to setOf("circle", "ellipse"),
        "rectangle" to setOf("rectangle", "square"),
        "triangle" to setOf("polygon", "triangle"),
        "arrow" to setOf("arrow"),
    )
}
