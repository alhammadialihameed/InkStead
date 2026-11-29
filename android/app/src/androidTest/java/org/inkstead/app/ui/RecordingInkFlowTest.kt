// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.Manifest
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.editor.SurfaceTouches
import org.inkstead.app.editor.tapTool
import org.junit.After
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Phase 4, flows 5 (Recording) and 12 (Ink tools), their prototypes' main paths in a new notebook, on the phone, the
 * tablet and the foldable. Flow 5 as Apple's Flow5E2E walks it: Record → write while it records → Stop → the player →
 * the transcript. The emulator's microphone records silence, so the transcript's words are not checked. Flow 12 as
 * Apple's testFlow12PenEraserAndUndo: the pen writes, the precise eraser cuts through it, Undo and Redo. On the
 * native core, in an empty library of its own.
 */
@RunWith(AndroidJUnit4::class)
class RecordingInkFlowTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var library: FlowLibrary
    private val touches by lazy { SurfaceTouches(compose) }

    @Before
    fun setUp() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        library = FlowLibrary("recording-ink-flow")
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        instrumentation.uiAutomation.grantRuntimePermission(instrumentation.targetContext.packageName, Manifest.permission.RECORD_AUDIO)
    }

    @After
    fun tearDown() {
        if (::library.isInitialized) library.delete()
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    /** All notes → New › Notebook → the editor (the first notebook on a device opens at once, flow 11). */
    private fun newNotebook() {
        compose.startApp(library)
        compose.openAllNotes()
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-Notebook").performClick()
        compose.waitUntil(10_000) { exists("nameField") || exists("inkSurface") }
        if (exists("nameField")) {
            compose.onNodeWithTag("nameField").performTextReplacement("Lecture")
            compose.onNodeWithTag("nameConfirm").performClick()
        }
        compose.waitForTag("inkSurface", 20_000)
        compose.waitForIdle()
    }

    private fun write(y: Float) {
        touches.drag(touches.at(0.3f, y), touches.at(0.7f, y), tool = MotionEvent.TOOL_TYPE_STYLUS)
    }

    @Test
    fun flow5RecordWriteStopThenTheTranscript() {
        newNotebook()
        // Record is in the bar's Insert group, in More on a phone.
        if (exists("record")) {
            compose.onNodeWithTag("record").performClick()
        } else {
            compose.onNodeWithTag("more").performClick()
            compose.waitForTag("recordFromMore")
            compose.onNodeWithTag("recordFromMore").performClick()
        }
        compose.waitForTag("recordingBar")
        write(0.4f)
        Thread.sleep(1_500)
        compose.onNodeWithTag("recStop").performClick()

        compose.waitForTag("audioPlayer", 20_000)
        assumeTrue("this build has no transcript", exists("transcriptButton"))
        compose.onNodeWithTag("transcriptButton").performClick()
        compose.waitUntil(30_000) { exists("transcriptPanel") || exists("transcriptSheet") || exists("transcriptNoSpeech") }
    }

    @Test
    fun flow12PenEraserUndoAndRedo() {
        newNotebook()
        compose.onNodeWithTag("undo").assertIsNotEnabled()
        compose.tapTool("Pen")
        write(0.45f)
        compose.waitForIdle()
        compose.onNodeWithTag("undo").assertIsEnabled()

        // The precise eraser, down through the middle of the line.
        compose.tapTool("Eraser")
        touches.drag(touches.at(0.5f, 0.38f), touches.at(0.5f, 0.52f), tool = MotionEvent.TOOL_TYPE_STYLUS)
        compose.waitForIdle()

        compose.onNodeWithTag("undo").performClick()
        compose.waitForIdle()
        compose.onNodeWithTag("redo").assertIsEnabled().performClick()
        compose.waitForIdle()
        compose.onNodeWithTag("redo").assertIsNotEnabled()
        compose.onNodeWithTag("undo").assertIsEnabled()
    }
}
