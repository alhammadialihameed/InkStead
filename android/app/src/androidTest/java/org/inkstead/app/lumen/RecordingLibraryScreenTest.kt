// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.material3.SnackbarHostState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.isDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.audio.AudioBridge
import org.inkstead.app.audio.TimeLink
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.lumen.voice.LocalOpenRecording
import org.inkstead.app.speech.VoiceNotesScreen
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ui.LibraryScreen
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.LocalNewAsFab
import org.inkstead.app.ui.waitForTag
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

class RecordingLibraryScreenTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val library = FlowLibrary("recordings-filter")

    @After fun cleanUp() = library.delete()
    @Test fun light() = capture(ReadingShot.Light)
    @Test fun dark() = capture(ReadingShot.Dark)
    @Test fun arabic() = capture(ReadingShot.Arabic)

    private fun capture(shot: ReadingShot) {
        val repo = library.repository
        val book = repo.library.createNotebookIn("", "Physics")
        repo.library.createNotebookIn("", "Thesis")
        repo.library.createNote("", "Lab notes")
        val audio = checkNotNull(AudioBridge.support?.library(repo.library))
        val tone = library.dir.resolve("tone.aac")
        InstrumentationRegistry.getInstrumentation().context.assets.open("voice/tone.aac").use { input ->
            tone.outputStream().use { input.copyTo(it) }
        }
        val rec = audio.importRecording(checkNotNull(book.notebookId), tone.path, "Lab meeting")
        val settings = AppSettings.inMemory().apply {
            lumen.set(LumenArea.Library, true)
            lumen.set(LumenArea.Voice, true)
            updateReadyCard(false)
        }
        val voice = mutableStateOf(false)
        val snackbar = SnackbarHostState()
        var opened: TimeLink? = null
        compose.setContent {
            CompositionLocalProvider(
                LocalAppSettings provides settings,
                LocalInkRepository provides repo,
                LocalOpenRecording provides { opened = it },
                LocalNewAsFab provides true,
            ) {
                shot.Theme {
                    Box(Modifier.systemBarsPadding()) {
                        if (voice.value) VoiceNotesScreen(repo) {}
                        else LibraryScreen(repo, settings, "", snackbar, {}, {})
                    }
                }
            }
        }
        compose.waitForTag("kind-Recordings")
        compose.onNodeWithTag("kind-Recordings").performScrollTo().assertIsDisplayed().performClick()
        compose.waitForIdle()
        shot.save("shell-fixes", "recording-filter")
        compose.runOnIdle { voice.value = true }
        compose.waitUntil(10_000) {
            compose.onAllNodesWithTag("showRecordings").fetchSemanticsNodes().isNotEmpty() ||
                compose.onAllNodesWithTag("voiceRecording").fetchSemanticsNodes().isNotEmpty()
        }
        if (compose.onAllNodesWithTag("showRecordings").fetchSemanticsNodes().isNotEmpty()) {
            compose.onNodeWithTag("showRecordings").performClick()
        }
        // The overview loads separately from the phone sheet opening.
        compose.waitUntil(10_000) { compose.onNodeWithTag("voiceRecording").isDisplayed() }
        compose.onNodeWithTag("voiceRecording").assertIsDisplayed()
        compose.waitForIdle()
        shot.save("shell-fixes", "voice")
        compose.onNodeWithTag("voiceRecording").performClick()
        compose.runOnIdle {
            assertEquals(book.path, opened?.notebook)
            assertEquals(rec.id, opened?.rec)
            assertEquals("aac", opened?.ext)
        }
    }
}
