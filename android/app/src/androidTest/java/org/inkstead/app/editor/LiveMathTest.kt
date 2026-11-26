// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.os.Handler
import android.os.Looper
import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onAllNodes
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.StrokeInput
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.inkstead.app.inktools.LiveMathLine
import org.inkstead.app.inktools.LiveMathMode
import org.inkstead.app.inktools.LiveMathPage
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * Live math on the page (docs/spec/tools/live-math.md). The page menu's three-way switch, and the
 * message when nothing can read handwriting (T1), and a written sum (T2) need the native core; the
 * second also a handwriting recognizer. The answers, the card, the "?" and the toast (T4–T6) show a
 * reading given to the controller, so they run on the stub without a recognizer.
 */
@RunWith(AndroidJUnit4::class)
class LiveMathTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext
    private lateinit var controller: EditorController
    private var dir: File? = null

    @After
    fun tearDown() {
        dir?.deleteRecursively()
    }

    private fun show() {
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
    }

    private fun openStub() {
        TouchTestSettings.reset(context)
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Live math").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        show()
    }

    private fun openNative() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        TouchTestSettings.reset(context)
        val root = File(context.filesDir, "livemath-test-${System.nanoTime()}").apply { mkdirs() }
        dir = root
        val handler = Handler(Looper.getMainLooper())
        val repository = InkRepository(CoreBridge.core, File(root, "Library").apply { mkdirs() }.path, null, { null }, { handler.post(it) })
        val id = repository.createNotebook("Live math").id
        compose.runOnUiThread { controller = repository.openEditor(id) }
    }

    private fun line(
        n: Int,
        text: String,
        answer: String,
        y: Float,
        status: String = "ok",
        name: String? = null,
        missing: List<String> = emptyList(),
        uses: List<String> = emptyList(),
    ) = LiveMathLine(
        line = n, text = text, bbox = InkRect(80f, y, 160f, 36f), strokes = listOf("s$n"), name = name,
        nameSpan = name?.let { InkRect(80f, y, 20f, 36f) }, showsAnswer = answer.isNotEmpty(), status = status,
        value = answer.toDoubleOrNull(), answer = answer, answerX = 250f, answerY = y, missing = missing,
        loopLines = emptyList(), duplicates = emptyList(), active = true, uses = uses, latex = text.removeSuffix(" ="),
        filled = text, detail = "",
    )

    private fun reading(p: Int, changed: List<String> = emptyList(), updated: List<Int> = emptyList()) = LiveMathPage(
        on = true,
        lines = listOf(
            line(0, "p = $p", "", 120f, name = "p"),
            line(1, "m = p + 4 =", "${p + 4}", 180f, name = "m", uses = listOf("p")),
            line(2, "n = p * 2 =", "${p * 2}", 240f, name = "n", uses = listOf("p")),
            line(3, "m + n =", "${3 * p + 4}", 300f, uses = listOf("m", "n")),
        ),
        changed = changed,
        updated = updated,
    )

    private fun give(page: LiveMathPage) {
        compose.runOnUiThread { controller.showLiveMath(page) }
        compose.waitForIdle()
    }

    private fun waitForTag(tag: String, ms: Long = 5_000) = compose.waitUntil(ms) {
        compose.onAllNodes(hasTestTag(tag)).fetchSemanticsNodes().isNotEmpty()
    }

    /** T1: holding a page shows Live math with Off, This page and Notebook; This page sticks to the page. */
    @Test
    fun thePageMenuHasTheThreeWaySwitch() {
        openNative()
        show()
        compose.onNodeWithTag("togglePanel").performClick()
        compose.waitForIdle()
        compose.onNodeWithTag("pageThumb-0").performTouchInput { longClick() }
        waitForTag("liveMathItem")
        for (mode in listOf("off", "page", "notebook")) compose.onNodeWithTag("liveMath_$mode").assertExists()
        assertEquals(true, compose.onNodeWithTag("liveMath_off").fetchSemanticsNode().config.getOrNull(SemanticsProperties.Selected))
        compose.onNodeWithTag("liveMath_page").performClick()
        compose.waitForIdle()
        assertEquals(true, compose.onNodeWithTag("liveMath_page").fetchSemanticsNode().config.getOrNull(SemanticsProperties.Selected))
        var mode = LiveMathMode.Off
        var canRead = true
        compose.runOnUiThread {
            mode = controller.liveMathMode()
            canRead = controller.canReadLiveMath
        }
        assertEquals(LiveMathMode.Page, mode)
        // A build without a handwriting recognizer says so instead of doing nothing.
        if (!canRead) {
            val message = context.getString(R.string.live_math_no_reader)
            compose.waitUntil(5_000) { compose.onAllNodes(hasText(message)).fetchSemanticsNodes().isNotEmpty() }
        }
    }

    /** T2: `12 + 30 =` written on the page gets 42 after the `=`. */
    @Test
    fun aWrittenSumGetsItsAnswer() {
        openNative()
        show()
        var canRead = false
        compose.runOnUiThread { canRead = controller.canReadLiveMath }
        assumeTrue("no handwriting recognizer in this build", canRead)
        compose.runOnUiThread {
            controller.setLiveMathMode(LiveMathMode.Page)
            for (stroke in sum("12 + 30 =", 80f, 200f, 40f)) controller.commitStroke(stroke)
            controller.refreshLiveMath(recognize = true)
        }
        var lines = emptyList<LiveMathLine>()
        runCatching {
            compose.waitUntil(30_000) {
                compose.runOnUiThread { lines = controller.liveMath.lines }
                lines.any { it.showsAnswer }
            }
        }
        assumeTrue("the recognizer read no math on this device", lines.isNotEmpty())
        val sum = lines.single { it.showsAnswer }
        assertEquals("ok", sum.status)
        assertEquals("42", sum.answer)
    }

    /** T5: tapping an answer rings it and opens the card with Keep as ink, Copy and Hide. */
    @Test
    fun tappingAnAnswerOpensTheCardWithItsThreeButtons() {
        openStub()
        give(reading(7))
        waitForTag("liveMathAnswer-1")
        compose.onNodeWithTag("liveMathAnswer-1").performClick()
        waitForTag("liveMathCard")
        compose.onNodeWithTag("liveMathKeep").assertExists()
        compose.onNodeWithTag("liveMathCopy").assertExists()
        compose.onNodeWithTag("liveMathHide").assertExists()
        // Hide takes the answer away, and the card with it.
        compose.onNodeWithTag("liveMathHide").performClick()
        compose.waitForIdle()
        compose.onNodeWithTag("liveMathCard").assertDoesNotExist()
        compose.onNodeWithTag("liveMathAnswer-1").assertDoesNotExist()
        // Flow 12 (`hidden_*`): "Answer hidden" with Undo, which brings it back.
        compose.waitUntil(5_000) { compose.onAllNodes(hasText(context.getString(R.string.live_math_hidden_toast))).fetchSemanticsNodes().isNotEmpty() }
        compose.onNode(hasText(context.getString(R.string.undo))).performClick()
        waitForTag("liveMathAnswer-1")
    }

    /** T6: a formula using a name that isn't on the page shows "?", and its card names the name. */
    @Test
    fun aMissingNameCardNamesTheVariable() {
        openStub()
        give(
            LiveMathPage(
                on = true,
                lines = listOf(line(0, "q + 1 =", "?", 160f, status = "missing", missing = listOf("q"))),
            ),
        )
        waitForTag("liveMathAnswer-0")
        compose.onNodeWithTag("liveMathAnswer-0").performClick()
        waitForTag("liveMathCard")
        compose.onNode(hasText(context.getString(R.string.live_math_missing_title, "q"))).assertExists()
        compose.onNode(hasText(context.getString(R.string.live_math_missing_body, "q"))).assertExists()
        // An error card has no Keep as ink, and closes with Done.
        compose.onNodeWithTag("liveMathKeep").assertDoesNotExist()
        compose.onNodeWithTag("liveMathDone").assertExists()
    }

    /** T4: rewriting `p = 7` as `p = 11` updates the three answers and says so in a toast. */
    @Test
    fun rewritingAValueShowsTheToastWithTheCount() {
        openStub()
        give(reading(7))
        waitForTag("liveMathAnswer-1")
        give(reading(11, changed = listOf("p"), updated = listOf(1, 2, 3)))
        val expected = context.resources.getQuantityString(R.plurals.live_math_changed, 3, "p", 3)
        compose.waitUntil(5_000) { compose.onAllNodes(hasText(expected)).fetchSemanticsNodes().isNotEmpty() }
        val answer = compose.onNodeWithTag("liveMathAnswer-1").fetchSemanticsNode()
        val label = answer.config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString().orEmpty()
        assertTrue(label, label.endsWith("15"))
    }

    /** "12 + 30 =" as single strokes: the answer hand for digits, a plus and an equals sign. */
    private fun sum(text: String, x: Float, top: Float, height: Float): List<List<InkPoint>> {
        val unit = height / 2f
        var cx = x
        val out = ArrayList<List<InkPoint>>()
        fun seg(x0: Float, y0: Float, x1: Float, y1: Float) {
            out += (0..8).map { k ->
                val t = k / 8f
                InkPoint(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, 0.5f, StrokeInput.UNKNOWN, StrokeInput.UNKNOWN, k * 16)
            }
        }
        for (ch in text) {
            when (ch) {
                '+' -> {
                    seg(cx, top + unit, cx + unit, top + unit)
                    seg(cx + unit / 2, top + unit / 2, cx + unit / 2, top + 1.5f * unit)
                }
                '=' -> {
                    seg(cx, top + 0.8f * unit, cx + unit, top + 0.8f * unit)
                    seg(cx, top + 1.2f * unit, cx + unit, top + 1.2f * unit)
                }
                ' ' -> Unit
                else -> out += AnswerInk.strokes(ch.toString(), cx, top, height)
            }
            cx += unit * if (ch == ' ') 0.6f else 1.35f
        }
        return out
    }
}
