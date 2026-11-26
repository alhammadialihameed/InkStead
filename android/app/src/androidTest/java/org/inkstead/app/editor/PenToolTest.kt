// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.longClick
import android.graphics.Bitmap
import android.os.Build
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The pen on the page (docs/spec/tools/pen.md): a pointer the system takes back leaves no stroke
 * (T4), the side button held and the eraser end erase (T5), the phone tray shows the drawn pens
 * (T8), and the pen writes nothing on the grey around the page. Synthetic stylus events go
 * through the ink surface.
 */
@RunWith(AndroidJUnit4::class)
class PenToolTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController
    private val touches by lazy { SurfaceTouches(compose) }

    @Before
    fun setUp() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        TouchTestSettings.reset(context)
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Pen").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
    }

    private fun strokes(): Int {
        var n = 0
        compose.runOnUiThread { n = controller.scene.size }
        return n
    }

    private fun write(tool: Int = MotionEvent.TOOL_TYPE_STYLUS, buttons: Int = 0, from: Float = 0.3f, to: Float = 0.7f) =
        touches.drag(touches.at(from, 0.4f), touches.at(to, 0.4f), tool = tool, buttons = buttons)

    @Test
    fun aPenTouchTheSystemTakesBackLeavesNoStroke() {
        val ink = strokes()
        touches.drag(touches.at(0.3f, 0.4f), touches.at(0.7f, 0.4f), tool = MotionEvent.TOOL_TYPE_STYLUS, end = MotionEvent.ACTION_CANCEL)
        assertEquals("ACTION_CANCEL kept the stroke", ink, strokes())
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            touches.drag(
                touches.at(0.3f, 0.5f), touches.at(0.7f, 0.5f), tool = MotionEvent.TOOL_TYPE_STYLUS,
                end = MotionEvent.ACTION_UP, endFlags = MotionEvent.FLAG_CANCELED,
            )
            assertEquals("a lift with FLAG_CANCELED kept the stroke", ink, strokes())
        }
        // The next pen stroke is kept as usual.
        write()
        assertEquals(ink + 1, strokes())
    }

    @Test
    fun thePenWritesNothingOnTheGreyBelowThePage() {
        var pageHeight = 0f
        compose.runOnUiThread { pageHeight = controller.scene.summary!!.height }
        val y = touches.pageBottom(pageHeight) + 0.05f
        // A phone shows grey below the page; a tablet in landscape shows only its top.
        assumeTrue("no grey below the page in view", y < 0.85f)
        val ink = strokes()
        touches.drag(touches.at(0.3f, y), touches.at(0.7f, y), tool = MotionEvent.TOOL_TYPE_STYLUS)
        assertEquals("the pen wrote on the grey below the page", ink, strokes())
        // On the page it writes as usual.
        write()
        assertEquals(ink + 1, strokes())
    }

    @Test
    fun theSideButtonHeldErases() {
        val ink = strokes()
        // Left of the stub's sample rectangle (360 pt across): a precise cut through it would leave a piece.
        write(to = 0.5f)
        assertEquals(ink + 1, strokes())
        // Along the same line and past its ends, with the side button held.
        write(buttons = MotionEvent.BUTTON_STYLUS_PRIMARY, from = 0.25f, to = 0.55f)
        assertEquals("the side button did not erase", ink, strokes())
    }

    @Test
    fun theEraserEndErases() {
        val ink = strokes()
        write(to = 0.5f)
        assertEquals(ink + 1, strokes())
        write(tool = MotionEvent.TOOL_TYPE_ERASER, from = 0.25f, to = 0.55f)
        assertEquals("the eraser end did not erase", ink, strokes())
    }

    @Test
    fun aPhoneTrayShowsTheDrawnPens() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        assumeTrue("the phone tray", context.resources.configuration.screenWidthDp < 600)
        // Phones dock the tools and fan the pens out (A6, aPhoneFansOutTheTools); this is the floating tray's look.
        assumeTrue("the floating tray", !compose.hasPhoneToolbar())
        val density = compose.activity.resources.displayMetrics.density
        val pictures = ArrayList<Bitmap>()
        for (tool in listOf("Ballpoint", "Fountain", "Pencil", "Highlighter")) {
            val node = compose.onNodeWithTag("tool-$tool")
            // The design's drawn object, 34 dp wide, not a 48 dp icon button.
            assertEquals("$tool is not the drawn pen", 34f * density, node.fetchSemanticsNode().size.width.toFloat(), 1.5f)
            val picture = node.captureToImage().asAndroidBitmap()
            assertTrue("$tool draws nothing", hasInk(picture))
            assertFalse("$tool looks like another tool", pictures.any { it.sameAs(picture) })
            pictures += picture
        }
    }

    private fun hasInk(b: Bitmap): Boolean {
        val corner = b.getPixel(0, b.height - 1)
        for (y in 0 until b.height step 2) for (x in 0 until b.width step 2) if (b.getPixel(x, y) != corner) return true
        return false
    }

    /** A6 (Ali 2026-11-26): a phone docks the tools; holding the pen fans them out, and a tap on one picks it. */
    @Test
    fun aPhoneFansOutTheTools() {
        assumeTrue("the docked phone toolbar", compose.hasPhoneToolbar())
        compose.onNodeWithTag("phonePen").performTouchInput { longClick() }
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("penFan").fetchSemanticsNodes().isNotEmpty() }
        for (tool in listOf("Ballpoint", "Fountain", "Highlighter", "Eraser", "Lasso")) {
            compose.onNodeWithTag("fan-$tool").assertExists()
        }
        compose.onNodeWithTag("fan-Highlighter").performClick()
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("penFan").fetchSemanticsNodes().isEmpty() }
        var tool: org.inkstead.app.ink.EditorTool? = null
        compose.runOnUiThread { tool = controller.state.tool }
        assertEquals(org.inkstead.app.ink.EditorTool.Highlighter, tool)
    }
}
