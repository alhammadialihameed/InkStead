// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.pressKey
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.canvas.TableLayout
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.CanvasObject
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Tables on the page with a finger alone (docs/spec/tools/table.md, #173): a tap opens a cell and
 * Add row keeps typing in the new row (T2), a drag that starts on a table scrolls the page (T3),
 * Tab moves to the next cell (T4). Run on the tablet and the phone.
 */
@RunWith(AndroidJUnit4::class)
class TableToolTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController
    private val touches by lazy { SurfaceTouches(compose) }
    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext

    @Before
    fun setUp() {
        // As on a device where a pen was already used: one finger scrolls, the pen writes.
        context.getSharedPreferences("inkstead", 0).edit().putBoolean("penSeen", true).commit()
        org.inkstead.app.ui.AppSettings.prefs(context).edit().remove(org.inkstead.app.ui.AppSettings.KEY_FINGER).commit()
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Table").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
    }

    /** A 3 × 3 table from the long press menu, low on the page where there is only paper. */
    private fun insertTable(): CanvasObject {
        touches.press(touches.at(0.4f, 0.7f), 900)
        compose.onNodeWithTag("longPress-table").performClick()
        compose.onNodeWithText(context.getString(R.string.cv_insert)).performClick()
        compose.waitForIdle()
        var table: CanvasObject? = null
        compose.runOnUiThread { table = controller.scene.objects().lastOrNull { it.kind == ObjectKind.Table } }
        return table!!
    }

    private fun layout(id: String): TableLayout {
        var t: TableLayout? = null
        compose.runOnUiThread { t = TableLayout.of(controller.scene.objectOf(id)!!) }
        return t!!
    }

    /** The middle of a cell, in screen pixels. */
    private fun cell(id: String, row: Int, col: Int): Pair<Float, Float> {
        val t = layout(id)
        val r = t.cellRect(row, col)
        val v = touches.transform()
        val (ox, oy) = touches.at(0f, 0f)
        return ox + v.toScreenX(r.x + r.width / 2) to oy + v.toScreenY(r.y + r.height / 2)
    }

    private fun fingerTap(p: Pair<Float, Float>) {
        // Once the keyboard has gone, so the tap reaches the page.
        SystemClock.sleep(400)
        touches.drag(p, p, steps = 1, stepMs = 10, rest = false)
    }

    private fun strokes(): Int {
        var n = 0
        compose.runOnUiThread { n = controller.scene.size }
        return n
    }

    @Test
    fun aFingerTapOpensACellAndAddRowKeepsTypingInTheNewRow() {
        val table = insertTable()
        val ink = strokes()
        fingerTap(cell(table.id, 1, 1))
        compose.onNodeWithTag("textBoxEditor").assertExists()
        compose.onNodeWithTag("textBoxField").performTextInput("Hi")
        compose.onNodeWithTag("table.actions").performClick()
        compose.onNodeWithTag("table.addRow").performClick()
        compose.waitForIdle()
        // Still typing, now in the new, empty row below.
        compose.onNodeWithTag("textBoxEditor").assertExists()
        assertEquals(4, layout(table.id).rows.size)
        compose.onNodeWithTag("textBoxField").performTextInput("Next")
        compose.waitForIdle()
        val t = layout(table.id)
        assertEquals("Hi", t.text(1, 1))
        assertEquals("the typing did not go to the new row", "Next", t.text(2, 1))
        // And a column after it, still typing.
        compose.onNodeWithTag("table.actions").performClick()
        compose.onNodeWithTag("table.addColumn").performClick()
        compose.onNodeWithTag("textBoxEditor").assertExists()
        assertEquals(4, layout(table.id).cols.size)
        assertEquals("a finger drew", ink, strokes())
    }

    @Test
    fun thePlusButtonsAddARowAndAColumnAtTheEndAndKeepTyping() {
        // T5: while a cell is open, a plus at the right edge and one under the table.
        val table = insertTable()
        fingerTap(cell(table.id, 0, 1))
        compose.onNodeWithTag("textBoxEditor").assertExists()
        compose.onNodeWithTag("table.plusRow").performClick()
        compose.waitForIdle()
        assertEquals(4, layout(table.id).rows.size)
        compose.onNodeWithTag("textBoxField").performTextInput("Row")
        compose.onNodeWithTag("table.plusColumn").performClick()
        compose.waitForIdle()
        assertEquals(4, layout(table.id).cols.size)
        compose.onNodeWithTag("textBoxField").performTextInput("Col")
        compose.waitForIdle()
        val t = layout(table.id)
        assertEquals("Row", t.text(3, 1))
        assertEquals("Col", t.text(3, 3))
        // 48 dp buttons.
        val density = compose.activity.resources.displayMetrics.density
        val bounds = compose.onNodeWithTag("table.plusRow").fetchSemanticsNode().boundsInWindow
        assertTrue("the plus is smaller than 48 dp: $bounds", bounds.height >= 48f * density - 1f)
    }

    @Test
    fun aDragThatStartsOnATableScrollsAndOpensNoCell() {
        val table = insertTable()
        // Zoomed in, so the page can scroll both ways (Ctrl and the wheel, as in TouchRulesTest).
        val (zx, zy) = cell(table.id, 1, 1)
        val now = SystemClock.uptimeMillis()
        val props = arrayOf(MotionEvent.PointerProperties().apply { id = 0; toolType = MotionEvent.TOOL_TYPE_MOUSE })
        val coords = arrayOf(MotionEvent.PointerCoords().apply { this.x = zx; this.y = zy; setAxisValue(MotionEvent.AXIS_VSCROLL, 10f) })
        val wheel = MotionEvent.obtain(now, now, MotionEvent.ACTION_SCROLL, 1, props, coords, android.view.KeyEvent.META_CTRL_ON, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_MOUSE, 0)
        compose.runOnUiThread { touches.surface().dispatchGenericMotionEvent(wheel) }
        wheel.recycle()
        compose.waitForIdle()
        val ink = strokes()
        val before = touches.transform()
        val from = cell(table.id, 1, 1)
        val up = before.offsetY > 0f
        val to = from.first to from.second + (if (up) -1 else 1) * 300f
        touches.drag(from, to)
        val after = touches.transform()
        assertTrue("the page did not scroll: $before → $after", kotlin.math.abs(after.offsetY - before.offsetY) > 50f)
        compose.onNodeWithTag("textBoxEditor").assertDoesNotExist()
        assertEquals("the drag drew", ink, strokes())
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun tabMovesToTheNextCell() {
        val table = insertTable()
        fingerTap(cell(table.id, 0, 0))
        compose.onNodeWithTag("textBoxField").performTextInput("A")
        compose.onNodeWithTag("textBoxField").performKeyInput { pressKey(Key.Tab) }
        compose.waitForIdle()
        compose.onNodeWithTag("textBoxField").performTextInput("B")
        compose.waitForIdle()
        val t = layout(table.id)
        assertEquals("A", t.text(0, 0))
        assertEquals("Tab did not move to the next cell", "B", t.text(0, 1))
    }
}
