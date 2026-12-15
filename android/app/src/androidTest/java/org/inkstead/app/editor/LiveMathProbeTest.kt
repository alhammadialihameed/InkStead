// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.StrokeInput
import org.inkstead.app.inktools.LiveMathMode
import org.inkstead.app.recognize.HandwritingReaders
import org.inkstead.app.recognize.TracePoint
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * Live math probe (Ali's beta "live rekenen werkt niet", 2026-11-27): "12 + 30 =" read three ways, each logged under
 * the tag LiveMathProbe, so the step that drops the sum shows: (1) the platform reader directly, with strokes one after
 * another in time, (2) the page's own recognition (recognizePage, the path live math takes), (3) live math itself.
 * Needs the native core and a handwriting recognizer; it waits for the recognizer's model first, so a download race
 * is not what it measures. Red until the reading reaches live math.
 */
@RunWith(AndroidJUnit4::class)
class LiveMathProbeTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext
    private lateinit var controller: EditorController
    private var dir: File? = null

    @After
    fun tearDown() {
        dir?.deleteRecursively()
    }

    @Test
    fun aWrittenSumIsReadOnEveryStepOfTheWay() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        val reader = HandwritingReaders.platform
        assumeTrue("no handwriting recognizer in this build", reader != null)
        val langs = HandwritingReaders.preferredLanguages()
        // The model first: a read before the download ends is a different failure (hypothesis 1).
        val deadline = System.currentTimeMillis() + 120_000
        while (!reader!!.hasModel(langs) && System.currentTimeMillis() < deadline) {
            runCatching { reader.read(listOf(listOf(TracePoint(0f, 0f, 0), TracePoint(10f, 10f, 16))), langs, null) }
            Thread.sleep(1_000)
        }
        log("model ready=${reader.hasModel(langs)} langs=$langs")

        val root = File(context.filesDir, "livemath-probe-${System.nanoTime()}").apply { mkdirs() }
        dir = root
        val handler = Handler(Looper.getMainLooper())
        val repository = InkRepository(CoreBridge.core, File(root, "Library").apply { mkdirs() }.path, null, { null }, { handler.post(it) })
        val id = repository.createNotebook("Probe").id
        compose.runOnUiThread { controller = repository.openEditor(id) }
        compose.setContent { LumenTestTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()

        // Strokes one after another in time, as a hand writes them (LiveMathTest restarts every stroke at 0 ms).
        val strokes = sum("12 + 30 =", 80f, 200f, 40f)
        var start = 0
        val timed = strokes.map { s ->
            val shifted = s.map { p -> p.copy(tMs = start + p.tMs) }
            start = (shifted.lastOrNull()?.tMs ?: start) + 120
            shifted
        }
        var ids = emptyList<String>()
        compose.runOnUiThread {
            controller.setLiveMathMode(LiveMathMode.Page)
            ids = timed.mapNotNull { controller.commitStroke(it)?.id }
        }
        log("committed ${ids.size} strokes, canReadLiveMath=${controller.canReadLiveMath}")

        // (1) The platform reader on its own.
        val direct = runCatching {
            reader.read(timed.map { s -> s.map { TracePoint(it.x, it.y, it.tMs.toLong()) } }, langs, null).joinToString(" ") { it.text }
        }
        log("direct=$direct")

        // (2) The page's recognition, the step refreshLiveMath runs before live math.
        var handle: org.inkstead.app.ink.InkPageHandle? = null
        compose.runOnUiThread { handle = controller.pageHandle }
        val page = runCatching { handle!!.save(); handle!!.recognizePage() }
        log("recognizePage=$page")
        val strokesRead = runCatching { handle!!.readStrokes(ids) }
        log("readStrokes=$strokesRead")

        // (3) Live math.
        compose.runOnUiThread { controller.refreshLiveMath(recognize = true) }
        var lines = emptyList<org.inkstead.app.inktools.LiveMathLine>()
        runCatching {
            compose.waitUntil(30_000) {
                compose.runOnUiThread { lines = controller.liveMath.lines }
                lines.any { it.showsAnswer }
            }
        }
        log("liveMath lines=${lines.map { "${it.text}=${it.answer} (${it.status})" }}")

        assertTrue("the page read nothing: direct=$direct recognizePage=$page", page.getOrNull().orEmpty().isNotBlank())
        assertTrue("live math got no answer: ${lines.map { it.text }}", lines.any { it.showsAnswer && it.answer == "42" })
    }

    private fun log(text: String) {
        Log.i("LiveMathProbe", text)
    }

    /** As LiveMathTest.sum: the answer hand for digits, a plus and an equals sign. */
    private fun sum(text: String, x: Float, top: Float, height: Float): List<List<InkPoint>> {
        val unit = height / 2f
        var cx = x
        val out = ArrayList<List<InkPoint>>()
        fun seg(x0: Float, y0: Float, x1: Float, y1: Float) {
            out += (0..8).map { k ->
                val f = k / 8f
                InkPoint(x0 + (x1 - x0) * f, y0 + (y1 - y0) * f, 0.5f, StrokeInput.UNKNOWN, StrokeInput.UNKNOWN, k * 16)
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
