// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.os.SystemClock
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.canvas.CanvasPrefsStore
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.EraserMode
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The held finger (docs/spec/tools/held-finger.md): the chip names what will happen while the finger
 * is held, goes when it lifts, and stays whole near the edge (T2); the eraser switches to its other
 * mode and the lasso adds to the selection (T3). The pen's straight line is StraightLineFingerTest.
 * Pen and finger are one multi-pointer stream, as on a tablet with a pen; each held finger waits
 * 400 ms after the last pen lift, past the core's 300 ms pen guard.
 */
@RunWith(AndroidJUnit4::class)
class HeldFingerTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController
    private val touches by lazy { SurfaceTouches(compose) }
    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext

    @Before
    fun setUp() {
        context.getSharedPreferences("inkstead", 0).edit().putBoolean("penSeen", true).commit()
        // Draw with finger: Automatic, so a held finger is the second behavior (another test may have left it on).
        org.inkstead.app.ui.AppSettings.prefs(context).edit().remove(org.inkstead.app.ui.AppSettings.KEY_FINGER).commit()
        // The rectangle lasso: a straight pen drag selects.
        val store = CanvasPrefsStore(context)
        store.save(store.load().copy(lassoRect = true))
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Held finger").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
        compose.runOnUiThread { seeded = controller.scene.strokes().map { it.id }.toSet() }
    }

    @After
    fun tearDown() {
        val store = CanvasPrefsStore(context)
        store.save(store.load().copy(lassoRect = false))
    }

    /** The strokes on the page before the test (the stub's sample shape): not the test's. */
    private var seeded = emptySet<String>()

    /** The test's strokes, top to bottom. */
    private fun strokeIds(): List<String> {
        var ids = emptyList<String>()
        compose.runOnUiThread { ids = controller.scene.strokes().filter { it.id !in seeded }.sortedBy { it.bbox.y }.map { it.id } }
        return ids
    }

    private fun selected(): Set<String> {
        var ids: List<String>? = null
        compose.runOnUiThread { ids = controller.state.selection?.ids }
        return ids.orEmpty().toSet()
    }

    private fun write(y: Float) = touches.drag(touches.at(0.3f, y), touches.at(0.7f, y), tool = MotionEvent.TOOL_TYPE_STYLUS)

    /** The chip's nodes showing [label]. */
    private fun chipWith(label: String) =
        compose.onAllNodes(hasText(label).and(hasAnyAncestor(hasTestTag("fingerChip"))), useUnmergedTree = true).fetchSemanticsNodes()

    private fun chipGone() = compose.waitUntil(3_000) { compose.onAllNodes(hasTestTag("fingerChip")).fetchSemanticsNodes().isEmpty() }

    /** T2: with the pen, the chip says "Straight line" while the finger is held, and fades when it lifts. */
    @Test
    fun theChipNamesTheBehaviorWhileHeldAndGoesAfterLifting() {
        val label = context.getString(R.string.finger_straight_line)
        var shown = 0
        touches.penWithHeldFinger(touches.at(0.8f, 0.55f), touches.line(touches.at(0.2f, 0.3f), touches.at(0.6f, 0.36f))) {
            shown = chipWith(label).size
        }
        assertTrue("no \"$label\" chip while the finger was held", shown > 0)
        chipGone()
        assertEquals("a straight line was not drawn", 1, strokeIds().size)
    }

    /** T2: a finger near the edge of the page keeps the whole chip on screen. */
    @Test
    fun nearTheEdgeTheChipStaysWhole() {
        val surface = compose.onNodeWithTag("inkSurface").fetchSemanticsNode().boundsInWindow
        var chip: androidx.compose.ui.geometry.Rect? = null
        touches.penWithHeldFinger(touches.at(0.99f, 0.45f), touches.line(touches.at(0.2f, 0.3f), touches.at(0.5f, 0.3f))) {
            chip = compose.onAllNodes(hasTestTag("fingerChip")).fetchSemanticsNodes().firstOrNull()?.boundsInWindow
        }
        val box = chip ?: error("no chip while the finger was held")
        assertTrue("the chip is cut off at the right: $box in $surface", box.right <= surface.right + 1f)
        assertTrue("the chip is cut off at the left: $box in $surface", box.left >= surface.left - 1f)
        assertTrue("the chip is above the page: $box in $surface", box.top >= surface.top - 1f)
    }

    /** T3: with the precise eraser, a held finger erases whole strokes; the chip says "Whole stroke". */
    @Test
    fun theEraserSwitchesToItsOtherModeWhileHeld() {
        var lift = 0L
        for (y in listOf(0.40f, 0.45f, 0.50f)) lift = write(y)
        assertEquals(3, strokeIds().size)
        compose.onNodeWithTag("tool-Eraser").performClick()
        compose.waitForIdle()
        var mode: EraserMode? = null
        compose.runOnUiThread { mode = controller.state.eraserMode }
        assertEquals(EraserMode.Precise, mode)
        touches.waitAfter(lift)
        var shown = 0
        val label = context.getString(R.string.eraser_whole)
        touches.penWithHeldFinger(touches.at(0.85f, 0.65f), touches.line(touches.at(0.5f, 0.36f), touches.at(0.5f, 0.54f))) {
            shown = chipWith(label).size
        }
        assertTrue("no \"$label\" chip while the finger was held", shown > 0)
        // Precise would have cut each stroke in two; whole stroke takes all three.
        assertEquals("the strokes were not erased whole", 0, strokeIds().size)
        compose.runOnUiThread { mode = controller.state.eraserMode }
        assertEquals("the eraser goes back to precise", EraserMode.Precise, mode)
    }

    /** T3: with the lasso, a held finger adds what the new rectangle holds to the selection. */
    @Test
    fun theLassoAddsToTheSelectionWhileHeld() {
        write(0.35f)
        write(0.50f)
        val (first, second) = strokeIds()
        compose.onNodeWithTag("tool-Lasso").performClick()
        compose.waitForIdle()
        val lift = touches.drag(touches.at(0.25f, 0.31f), touches.at(0.75f, 0.39f), tool = MotionEvent.TOOL_TYPE_STYLUS)
        assertEquals(setOf(first), selected())
        touches.waitAfter(lift)
        var shown = 0
        val label = context.getString(R.string.finger_add_selection)
        // The finger rests left of the page's middle: the selection bar sits on the right after the first lasso.
        // The new rectangle starts at its bottom right, clear of the selection's box: a pen landing in
        // the box moves the selection.
        touches.penWithHeldFinger(touches.at(0.08f, 0.62f), touches.line(touches.at(0.75f, 0.56f), touches.at(0.25f, 0.46f))) {
            shown = chipWith(label).size
        }
        assertTrue("no \"$label\" chip while the finger was held", shown > 0)
        assertEquals("the second stroke was not added", setOf(first, second), selected())
    }
}
