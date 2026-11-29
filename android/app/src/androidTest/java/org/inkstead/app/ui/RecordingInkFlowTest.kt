// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.Manifest
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsProperties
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
 * Apple's testFlow12PenEraserAndUndo: the ballpoint writes, the precise eraser cuts through it, Undo and Redo. On the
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
        val app = instrumentation.targetContext.packageName
        instrumentation.uiAutomation.grantRuntimePermission(app, Manifest.permission.RECORD_AUDIO)
        // The recording's notification asks for this on Android 13 and later; a system dialog would cover the app.
        if (android.os.Build.VERSION.SDK_INT >= 33) instrumentation.uiAutomation.grantRuntimePermission(app, Manifest.permission.POST_NOTIFICATIONS)
    }

    @After
    fun tearDown() {
        if (::library.isInitialized) library.delete()
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    /** Recording: the bar under the title bar on a phone, the red capsule in the title bar beside the sidebar. */
    private fun recording() = exists("recordingBar") || exists("recordingCapsule")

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

    /** Waits until [tag] (Undo or Redo) is on or off. */
    private fun undoRedo(tag: String, on: Boolean) = compose.waitOrSay("$tag ${if (on) "on" else "off"}") {
        val node = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().firstOrNull()
        node != null && (SemanticsProperties.Disabled !in node.config) == on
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
        // The first recording in a notebook asks first (AUD-05): Start recording.
        compose.waitOrSay("recording or noticeStart") { recording() || exists("noticeStart") }
        if (exists("noticeStart")) compose.onNodeWithTag("noticeStart").performClick()
        compose.waitOrSay("recordingBar or recordingCapsule") { recording() }
        write(0.4f)
        Thread.sleep(1_500)
        // Stop is in the bar on a phone; beside the sidebar the title bar's capsule opens the card that has it.
        if (!exists("recStop")) compose.onNodeWithTag("recordingCapsule").performClick()
        compose.waitForTag("recStop")
        compose.onNodeWithTag("recStop").performClick()

        // The recording plays from the player: folded under its button on a phone, the title bar's capsule beside the sidebar.
        compose.waitOrSay("audioPlayer, showPlayer or playbackCapsule", 20_000) {
            exists("audioPlayer") || exists("showPlayer") || exists("playbackCapsule")
        }
        if (exists("showPlayer") && !exists("audioPlayer")) {
            compose.onNodeWithTag("showPlayer").performClick()
            compose.waitForTag("audioPlayer")
        }
        assumeTrue("this build has no transcript", exists("transcriptButton"))
        compose.onNodeWithTag("transcriptButton").performClick()
        compose.waitUntil(30_000) { exists("transcriptPanel") || exists("transcriptSheet") || exists("transcriptNoSpeech") }
    }

    @Test
    fun flow12PenEraserUndoAndRedo() {
        newNotebook()
        compose.onNodeWithTag("undo").assertIsNotEnabled()
        // A new notebook writes with the ballpoint (choosing it again opens its pen box).
        write(0.45f)
        // The core keeps the stroke off the main thread; Undo turns on when it has.
        undoRedo("undo", on = true)

        // The precise eraser, down through the middle of the line.
        compose.tapTool("Eraser")
        touches.drag(touches.at(0.5f, 0.38f), touches.at(0.5f, 0.52f), tool = MotionEvent.TOOL_TYPE_STYLUS)
        compose.waitForIdle()

        compose.onNodeWithTag("undo").performClick()
        undoRedo("redo", on = true)
        compose.onNodeWithTag("redo").performClick()
        undoRedo("redo", on = false)
        compose.onNodeWithTag("undo").assertIsEnabled()
    }
}
