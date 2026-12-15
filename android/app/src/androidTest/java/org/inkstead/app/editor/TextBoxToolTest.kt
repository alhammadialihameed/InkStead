// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.os.SystemClock
import android.text.Layout
import android.view.MotionEvent
import android.view.WindowInsets
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.SdkSuppress
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.ink.CanvasObject
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The text box on the page (docs/spec/tools/text.md): a drag with the text tool makes a fixed
 * width box (T1), a pen tap opens a box (T2), the field takes stylus handwriting (T4), an Arabic
 * paragraph runs right to left (T6), and at the largest font size Done stays in view (T8).
 */
@RunWith(AndroidJUnit4::class)
class TextBoxToolTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController
    private val touches by lazy { SurfaceTouches(compose) }

    /** The editor on a stub notebook, as on a device where a pen was used; [fontScale] as the system's font size. */
    private fun open(fontScale: Float? = null) {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        TouchTestSettings.reset(context)
        org.inkstead.app.ui.AppSettings.prefs(context).edit().remove(org.inkstead.app.ui.AppSettings.KEY_FINGER).commit()
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Text").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent {
            val density = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(density.density, fontScale ?: density.fontScale)) {
                LumenTestTheme { NotebookEditorScreen(controller, onBack = {}) }
            }
        }
        compose.waitForIdle()
    }

    private fun texts(): List<CanvasObject> {
        var list = emptyList<CanvasObject>()
        compose.runOnUiThread { list = controller.scene.objects().filter { it.kind == ObjectKind.Text } }
        return list
    }

    private fun strokes(): Int {
        var n = 0
        compose.runOnUiThread { n = controller.scene.size }
        return n
    }

    /** A page point in screen pixels. */
    private fun onScreen(x: Float, y: Float): Pair<Float, Float> {
        val t = touches.transform()
        val (ox, oy) = touches.at(0f, 0f)
        return ox + t.toScreenX(x) to oy + t.toScreenY(y)
    }

    /** A quick pen tap at [p]. */
    private fun penTap(p: Pair<Float, Float>) {
        touches.drag(p, p, tool = MotionEvent.TOOL_TYPE_STYLUS, steps = 1, stepMs = 10, rest = false)
    }

    @Test
    fun aPenDragWithTheTextToolMakesAFixedWidthBox() {
        open()
        compose.runOnUiThread { controller.selectTool(EditorTool.Text) }
        val before = texts().map { it.id }.toSet()
        // Below the stub's text box and rectangle, and in view on a tablet in landscape, which shows
        // only the top of the page.
        val from = onScreen(120f, 240f)
        val to = onScreen(420f, 260f)
        touches.drag(from, to, tool = MotionEvent.TOOL_TYPE_STYLUS)
        val box = texts().single { it.id !in before }
        assertEquals("the box is not as wide as the drag", 300f, box.w, 4f)
        assertEquals(120f, box.x, 4f)
        compose.onNodeWithTag("textBoxEditor").assertExists()
    }

    @Test
    fun aPenTapOnATextBoxOpensItWithThePen() {
        open()
        // The ballpoint is on: a pen tap on the stub's text box opens it and draws no dot.
        val box = texts().first()
        val ink = strokes()
        penTap(onScreen(box.x + 30f, box.y + 8f))
        compose.onNodeWithTag("textBoxEditor").assertExists()
        assertEquals("the pen tap drew a dot", ink, strokes())
    }

    @Test
    @SdkSuppress(minSdkVersion = 34)
    fun theEditorFieldTakesStylusHandwriting() {
        open()
        val box = texts().first()
        penTap(onScreen(box.x + 30f, box.y + 8f))
        val field = compose.onNodeWithTag("textBoxField")
        // An editable field that is not a password: Compose hands the stylus to the system's
        // handwriting there from Android 14 on.
        field.assert(SemanticsMatcher.keyIsDefined(SemanticsProperties.EditableText))
        field.assert(SemanticsMatcher.keyNotDefined(SemanticsProperties.Password))
        // The on-screen keyboard can cover the field and receive the injected down event.
        // Hide it while keeping the input field focused for stylus handwriting.
        val window = compose.activity.window
        val ime = WindowInsets.Type.ime()
        compose.runOnUiThread { checkNotNull(window.insetsController).hide(ime) }
        compose.waitUntil(5_000) {
            compose.runOnUiThread { window.decorView.rootWindowInsets?.isVisible(ime) == false }
        }
        field.assertIsFocused()
        // Writing over the field with the pen leaves the page alone.
        val ink = strokes()
        val bounds = field.fetchSemanticsNode().boundsInWindow
        val origin = IntArray(2).also { compose.activity.window.decorView.getLocationOnScreen(it) }
        val y = origin[1] + bounds.top + bounds.height / 2
        touches.drag(origin[0] + bounds.left + bounds.width * 0.2f to y, origin[0] + bounds.left + bounds.width * 0.6f to y, tool = MotionEvent.TOOL_TYPE_STYLUS)
        SystemClock.sleep(300)
        compose.waitForIdle()
        assertEquals("writing in the field drew on the page", ink, strokes())
        compose.onNodeWithTag("textBoxEditor").assertExists()
    }

    @Test
    fun anArabicParagraphIsLaidOutRightToLeft() {
        val layout = org.inkstead.app.editor.CanvasPainter.textLayout("Call the plumber\nاتصل بأحمد", 240f, 14f, 0xFF1A1A1A.toInt())
        assertEquals(2, layout.lineCount)
        assertEquals(Layout.DIR_LEFT_TO_RIGHT, layout.getParagraphDirection(0))
        assertEquals(Layout.DIR_RIGHT_TO_LEFT, layout.getParagraphDirection(1))
        // The Arabic line ends at the right edge of the box.
        assertEquals(240f, layout.getLineRight(1), 1f)
        assertTrue(layout.getLineLeft(1) > 20f)
        // Bullets sit on the right of an Arabic list item.
        val list = org.inkstead.app.editor.CanvasPainter.textLayout("- شراء الحليب", 240f, 14f, 0xFF1A1A1A.toInt())
        assertEquals(Layout.DIR_RIGHT_TO_LEFT, list.getParagraphDirection(0))
        assertTrue("the bullet is not on the right", list.getPrimaryHorizontal(0) > 200f)
    }

    @Test
    fun atTheLargestFontSizeDoneStaysInView() {
        // Android's largest font size is 200 %.
        open(fontScale = 2f)
        val box = texts().first()
        penTap(onScreen(box.x + 30f, box.y + 8f))
        val done = compose.onNodeWithTag("textDone")
        done.assertIsDisplayed()
        val editor = compose.onNodeWithTag("textBoxEditor").fetchSemanticsNode().boundsInWindow
        val bounds = done.fetchSemanticsNode().boundsInWindow
        assertTrue("Done runs past the editor: $bounds in $editor", bounds.right <= editor.right + 1f && bounds.left >= editor.left - 1f)
        val width = compose.activity.window.decorView.width
        assertTrue("Done runs off the screen: $bounds, width $width", bounds.right <= width)
        // 48 dp at least (Material 3).
        val density = compose.activity.resources.displayMetrics.density
        assertTrue("Done is smaller than 48 dp: $bounds", bounds.height >= 48f * density - 1f)
    }
}
