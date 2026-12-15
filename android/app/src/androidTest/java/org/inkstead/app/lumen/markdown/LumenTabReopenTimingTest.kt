// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import android.os.SystemClock
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.unit.Dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.knowledge.KnowledgeNav
import org.inkstead.app.lumen.defaultLumenSettings
import org.inkstead.app.lumen.reader.ReaderOrientation
import org.inkstead.app.lumen.shell.LumenShell
import org.inkstead.app.ui.AppFrame
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.SystemBarIcons
import org.inkstead.app.ui.TestWindow
import org.inkstead.app.ui.WidthClass
import org.inkstead.app.ui.waitForTag
import org.inkstead.app.ui.waitOrSay
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.ClassRule
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.util.Locale

/**
 * Isolated monotonic timing test for Lumen default document tab close and reopen on the native core.
 * Separates the first iteration from warmed repetitions, verifies each edit persists across close and
 * reopen, uses no capture sleeps, and logs timing values only (never note content or paths).
 */
@RunWith(AndroidJUnit4::class)
class LumenTabReopenTimingTest {
    companion object {
        private const val TAG = "LumenTabReopenTiming"
        private const val WARMED_REPETITIONS = 5
        private const val NANOS_PER_MS = 1_000_000.0

        @ClassRule
        @JvmField
        val orientation = ReaderOrientation()
    }

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val library = FlowLibrary("lumen-tab-reopen-timing")

    @After
    fun cleanUp() = library.delete()

    private fun note(name: String, text: String): String {
        library.root.resolve(name).writeText(text)
        return name
    }

    private fun shownText(): String =
        compose.onNodeWithTag("noteText").fetchSemanticsNode().config[SemanticsProperties.EditableText].text

    private fun onDisk(name: String): String = library.root.resolve(name).readText()

    private fun median(values: List<Double>): Double {
        val sorted = values.sorted()
        val mid = sorted.size / 2
        return if (sorted.size % 2 == 1) sorted[mid] else (sorted[mid - 1] + sorted[mid]) / 2.0
    }

    @Test
    fun closeAndReopenPersistsEditAndLogsMonotonicTiming() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        assumeTrue("Lumen document tabs require width >= 600 dp", TestWindow.widthDp >= 600)

        val anchorPath = note("Thesis outline.md", ThesisSample.text)
        val targetPath = note("Field notes.md", "# Field notes\nBaseline entry.\n")
        val settings = defaultLumenSettings()
        val window = compose.activity.window

        compose.setContent {
            CompositionLocalProvider(
                LocalInkRepository provides library.repository,
                LocalAppSettings provides settings,
            ) {
                val layout = LumenShell.appLayout(WidthClass.of(Dp(TestWindow.widthDp.toFloat())))
                InksteadTheme {
                    SystemBarIcons(window)
                    AppFrame(layout) { CoreBridge.Version("9.9.9", isNative = true) }
                }
            }
        }

        compose.waitForIdle()
        compose.runOnIdle { KnowledgeNav.openPath(anchorPath, null) }
        compose.waitForTag("noteText")
        compose.waitForTag("lumenDocTabs")
        compose.waitOrSay("anchor tab visible") {
            runCatching { shownText().contains("Chapters") }.getOrDefault(false)
        }

        compose.runOnIdle { KnowledgeNav.openPath(targetPath, null) }
        compose.waitOrSay("target tab visible") {
            compose.onAllNodesWithTag("lumenDocTab").fetchSemanticsNodes().size == 2 &&
                runCatching { shownText().contains("Baseline entry") }.getOrDefault(false)
        }

        var firstCloseMs = -1.0
        var firstReopenMs = -1.0
        val warmedCloseMs = ArrayList<Double>(WARMED_REPETITIONS)
        val warmedReopenMs = ArrayList<Double>(WARMED_REPETITIONS)

        for (iteration in 0..WARMED_REPETITIONS) {
            val marker = "rev-$iteration-persisted"
            val updated = "# Field notes\nBaseline entry.\nRevision $marker.\n"

            compose.onNodeWithTag("noteText").performTextReplacement(updated)
            compose.waitOrSay("edited text ready before close") {
                runCatching { shownText().contains(marker) }.getOrDefault(false)
            }
            compose.waitForIdle()

            // Measure tab close from tap to visible completion (anchor tab back in front, 1 tab left).
            val closeStartNs = SystemClock.elapsedRealtimeNanos()
            compose.onAllNodesWithTag("lumenDocTabClose")[1].performClick()
            compose.waitOrSay("closed tab removed and anchor visible", 10_000) {
                compose.onAllNodesWithTag("lumenDocTab").fetchSemanticsNodes().size == 1 &&
                    runCatching { shownText().contains("Chapters") }.getOrDefault(false)
            }
            val closeEndNs = SystemClock.elapsedRealtimeNanos()
            val closeNs = closeEndNs - closeStartNs
            assertTrue("monotonic close duration", closeNs >= 0L)
            val closeMs = closeNs / NANOS_PER_MS

            // Ensure the async close flush finishes writing to disk before reopening from the core.
            compose.waitOrSay("closed tab edit persisted to disk", 5_000) {
                onDisk(targetPath).contains(marker)
            }
            compose.waitForIdle()

            // Measure reopen from openPath dispatch to visible completion with the persisted edit shown.
            val reopenStartNs = SystemClock.elapsedRealtimeNanos()
            compose.runOnIdle { KnowledgeNav.openPath(targetPath, null) }
            compose.waitOrSay("reopened tab visible with persisted edit", 10_000) {
                compose.onAllNodesWithTag("lumenDocTab").fetchSemanticsNodes().size == 2 &&
                    runCatching { shownText().contains(marker) }.getOrDefault(false)
            }
            val reopenEndNs = SystemClock.elapsedRealtimeNanos()
            val reopenNs = reopenEndNs - reopenStartNs
            assertTrue("monotonic reopen duration", reopenNs >= 0L)
            val reopenMs = reopenNs / NANOS_PER_MS

            assertEquals(2, compose.onAllNodesWithTag("lumenDocTab").fetchSemanticsNodes().size)
            assertTrue("persisted edit visible after reopen", shownText().contains(marker))
            assertTrue("persisted edit retained on disk", onDisk(targetPath).contains(marker))

            val phase = if (iteration == 0) "first" else "warmed"
            if (iteration == 0) {
                firstCloseMs = closeMs
                firstReopenMs = reopenMs
            } else {
                warmedCloseMs += closeMs
                warmedReopenMs += reopenMs
            }

            Log.i(
                TAG,
                String.format(
                    Locale.US,
                    "phase=%s iter=%d closeMs=%.2f reopenMs=%.2f",
                    phase,
                    iteration,
                    closeMs,
                    reopenMs,
                ),
            )
        }

        assertEquals(WARMED_REPETITIONS, warmedCloseMs.size)
        assertEquals(WARMED_REPETITIONS, warmedReopenMs.size)

        Log.i(
            TAG,
            String.format(
                Locale.US,
                "summary widthDp=%d heightDp=%d firstCloseMs=%.2f firstReopenMs=%.2f " +
                    "warmedCount=%d warmedCloseMinMs=%.2f warmedCloseMedianMs=%.2f warmedCloseMaxMs=%.2f " +
                    "warmedReopenMinMs=%.2f warmedReopenMedianMs=%.2f warmedReopenMaxMs=%.2f",
                TestWindow.widthDp,
                TestWindow.heightDp,
                firstCloseMs,
                firstReopenMs,
                warmedCloseMs.size,
                warmedCloseMs.min(),
                median(warmedCloseMs),
                warmedCloseMs.max(),
                warmedReopenMs.min(),
                median(warmedReopenMs),
                warmedReopenMs.max(),
            ),
        )
    }
}
