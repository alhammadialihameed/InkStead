// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.voice

import android.content.res.Configuration
import android.os.SystemClock
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.audio.*
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.ReadingShot
import org.inkstead.app.design.InWindowTextScale
import org.inkstead.app.design.LocalTextScale
import org.inkstead.app.speech.*
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.waitForTag
import org.inkstead.inkdesign.LumenCanvas
import org.inkstead.inkdesign.LumenCard
import org.junit.After
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import java.io.File
import java.util.Locale

class LumenVoiceScreenTest : org.inkstead.app.lumen.knowledge.OrganiseOrientation() {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val args = InstrumentationRegistry.getArguments()
    private var shot = when {
        args.getString("voiceLanguage") == "ar" -> ReadingShot.Arabic
        args.getString("voiceTheme") == "dark" -> ReadingShot.Dark
        else -> ReadingShot.Light
    }
    private var scale = 100
    private val arabic get() = shot == ReadingShot.Arabic
    private val title get() = if (arabic) "اجتماع المختبر" else "Lab meeting"
    private val library = FlowLibrary("lumen-voice")

    @After fun cleanUp() = library.delete()

    private fun show(enabled: Boolean = true, content: @Composable () -> Unit) {
        val settings = AppSettings.inMemory().also { it.lumen.set(LumenArea.Voice, enabled) }
        val context = instrumentation.targetContext
        val config = Configuration(context.resources.configuration).apply { setLocale(if (arabic) Locale("ar") else Locale.ENGLISH) }
        val resources = context.createConfigurationContext(config).resources
        compose.setContent {
            CompositionLocalProvider(
                LocalAppSettings provides settings,
                LocalTextScale provides scale,
                LocalConfiguration provides config,
                LocalResources provides resources,
                LocalLayoutDirection provides if (arabic) LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                InksteadTheme(darkTheme = shot == ReadingShot.Dark) {
                    InWindowTextScale { LumenCanvas(Modifier.fillMaxSize().systemBarsPadding()) { content() } }
                }
            }
        }
    }

    /** Optional pause for a device screenshot. Ordinary test runs never wait here. */
    private fun review() {
        if (args.getString("voiceReview") == "true") {
            instrumentation.sendStatus(2, android.os.Bundle().apply { putString("voice", "ready") })
            SystemClock.sleep(8000)
        }
    }

    private fun addRecording(speech: SpeechLibrary, inbox: String) {
        // The same ADTS fixture as the core speech tests. No microphone or model required.
        val start = speech.startVoiceNote(inbox)
        instrumentation.context.assets.open("voice/tone.aac").use { input ->
            File(start.chunkPath).outputStream().use { input.copyTo(it) }
        }
        checkNotNull(speech.finishVoiceNote())
    }

    @Test fun anOpenBrowserPicksUpANewRecording() {
        val repo = library.repository
        val speech = checkNotNull(SpeechBridge.support?.library(repo.library))
        val inbox = speech.voiceInbox()
        show { VoiceNotesScreen(repo) {} }
        val empty = instrumentation.targetContext.getString(org.inkstead.app.R.string.recording_empty)
        compose.waitUntil(15_000) { compose.onAllNodesWithText(empty).fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithText(empty).assertIsDisplayed()
        // Finish a real recording after the initial empty query. Only the normal core
        // notifications can refresh this still-mounted screen.
        addRecording(speech, inbox)
        compose.waitForTag("voiceRecording", 15_000)
        compose.onNodeWithTag("voiceRecording").assertIsDisplayed()
        compose.onNodeWithText(empty).assertDoesNotExist()
        compose.onNodeWithTag("voiceRecording").performClick()
        compose.waitForTag("voicePlay")
    }

    private fun notes(enabled: Boolean) {
        val repository = library.repository
        val speech = requireNotNull(SpeechBridge.support?.library(repository.library))
        val inbox = speech.voiceInbox()
        val meeting = speech.createVoiceConversation(title)
        speech.addVoiceText(meeting.path, if (arabic) "أحضر دفتر المختبر." else "Bring the lab notebook.")
        speech.createVoiceConversation(if (arabic) "مشروع التخرج" else "Thesis")
        speech.addVoiceText(inbox, if (arabic) "مراجعة نتائج التجربة يوم الخميس." else "Review the results on Thursday.")
        addRecording(speech, inbox)
        show(enabled) { VoiceNotesScreen(repository) {} }
        if (enabled) {
            compose.waitForTag("voiceBrowser")
            compose.waitForTag("voiceConversation")
            // The recording overview loads separately from the conversation list.
            // A large font can put the first recording outside the composed viewport.
            compose.waitUntil(15_000) {
                try {
                    compose.onNodeWithTag("voiceBrowser").performScrollToNode(hasTestTag("voiceRecording"))
                    true
                } catch (_: AssertionError) {
                    false
                }
            }
            compose.onNodeWithTag("voiceRecording").assertIsDisplayed()
            compose.onNodeWithTag("voiceBrowser").performScrollToIndex(0)
            compose.onNodeWithTag("voiceSearchField").assertIsDisplayed()
            capture("browser")
            if (compose.onAllNodesWithTag("voiceThread").fetchSemanticsNodes().isEmpty()) {
                val inboxRow = hasTestTag("voiceConversation") and hasText(if (arabic) "الوارد" else "Inbox")
                compose.onNodeWithTag("voiceBrowser").performScrollToNode(inboxRow)
                compose.onNode(inboxRow).performClick()
            }
        }
        compose.waitForTag("voicePlay")
        val control = compose.onNodeWithTag("voiceMic").fetchSemanticsNode().config
        org.junit.Assert.assertEquals(androidx.compose.ui.semantics.Role.Button, control[androidx.compose.ui.semantics.SemanticsProperties.Role])
        org.junit.Assert.assertTrue(control[androidx.compose.ui.semantics.SemanticsProperties.ContentDescription].isNotEmpty())
        compose.onNodeWithTag("voiceMic").assertIsDisplayed()
        if (enabled) capture("thread") else compose.onNodeWithTag("voiceSearchField").assertIsDisplayed()
    }

    private fun capture(name: String) {
        if (args.getString("lumenShots") == "true") {
            compose.onRoot().captureToImage()
            shot.save("places-voice", if (scale == 200) "$name-200" else name)
        }
    }

    @Test fun darkBrowser() { shot = ReadingShot.Dark; notes(true) }
    @Test fun arabicBrowser() { shot = ReadingShot.Arabic; notes(true) }
    @Test fun largeBrowser() { scale = 200; notes(true) }

    // A 1.6 s stereo 440 Hz sine with a linear fade-in, encoded as AAC in an M4A container.
    @Test fun risingToneWindowsAndConversation() {
        val repo = library.repository
        val speech = checkNotNull(SpeechBridge.support?.library(repo.library))
        val owner = speech.createVoiceConversation(title).path
        val file = File(repo.libraryRoot, "Voice notes/audio/rising.m4a")
        file.parentFile!!.mkdirs()
        instrumentation.context.assets.open("voice/rising.m4a").use { input ->
            file.outputStream().use { input.copyTo(it) }
        }
        val windows = recordingWindows(file.path, 32u)
        assertEquals(32, windows.size)
        assertTrue(windows.all { it.size in 1..2048 && it.all { sample -> sample in -1f..1f } })
        assertTrue(windows.last().maxOf { kotlin.math.abs(it) } > windows.first().maxOf { kotlin.math.abs(it) })
        assertTrue(recordingWindows(file.path + ".missing", 32u).isEmpty())
        repo.library.openNote(owner).apply {
            setText("<!-- inkstead:voice id=v_1 at=2026-10-25T09:14:02.120Z dur=1.6 -->\n### Morning\n![[audio/rising.m4a]]\n")
            save()
        }
        repeat(16) { speech.addVoiceText(owner, "Follow-up $it") }
        val row = speech.recordingsOverview(0, 1).rows.single()
        assertEquals(32, row.waveform?.size)
        show { VoiceNotesScreen(repo) {} }
        compose.waitUntil(15_000) {
            compose.onAllNodesWithTag("showRecordings").fetchSemanticsNodes().isNotEmpty() ||
                compose.onAllNodesWithTag("voiceRecording").fetchSemanticsNodes().isNotEmpty()
        }
        if (compose.onAllNodesWithTag("showRecordings").fetchSemanticsNodes().isNotEmpty()) {
            compose.onNodeWithTag("showRecordings").performClick()
        }
        compose.waitForTag("voiceRecording")
        compose.onNodeWithTag("recordingWave", useUnmergedTree = true).assertIsDisplayed()
        org.inkstead.app.lumen.ReadingShot.Light.save("voice", "recordings-overview")
        compose.onNodeWithTag("voiceRecording").performClick()
        compose.waitForTag("voicePlay")
        compose.onNodeWithTag("voicePlay").assertIsDisplayed()
    }

    @Test fun classicConversation() {
        notes(false)
        compose.onNodeWithTag("lumenVoice").assertDoesNotExist()
    }

    @Test fun conversations() {
        notes(true)
        compose.onNodeWithTag("lumenVoice").assertIsDisplayed()
        compose.onNodeWithTag("voicePlay").assertIsEnabled()
        review()
        compose.onNodeWithTag("voicePlay").performClick()
        compose.waitUntil(5000) { VoicePlayer.state.value != null }
        if (compose.onAllNodesWithTag("voiceBack").fetchSemanticsNodes().isNotEmpty()) {
            compose.onNodeWithTag("voiceBack").performClick()
        }
        compose.onNodeWithText(title).performClick()
        compose.waitUntil(5000) { VoicePlayer.state.value == null }
    }

    @Test fun searchOpensMatchingTextAndKeepsDraftWithItsConversation() {
        val repo = library.repository
        val speech = checkNotNull(SpeechBridge.support?.library(repo.library))
        val inbox = speech.voiceInbox()
        val lab = speech.createVoiceConversation("Lab")
        speech.addVoiceText(lab.path, "Check the spectrum")
        speech.addVoiceText(lab.path, "Review the slides")
        speech.addVoiceText(inbox, "Lunch")
        show { VoiceNotesScreen(repo) {} }
        compose.waitForTag("voiceConversation")
        compose.onNodeWithTag("voiceSearchField").performTextInput("spectrum")
        compose.waitUntil(10_000) {
            compose.onAllNodes(hasTestTag("voiceConversation") and hasText("Lab")).fetchSemanticsNodes().isNotEmpty()
        }
        compose.onNode(hasTestTag("voiceConversation") and hasText("Lab")).performClick()
        compose.waitUntil(10_000) {
            compose.onAllNodesWithText("Check the spectrum", substring = true).fetchSemanticsNodes().isNotEmpty()
        }
        compose.onNodeWithTag("voiceThreadSearch").assertTextContains("spectrum")
        compose.onNodeWithTag("voiceText").performTextInput("Follow up")
        if (compose.onAllNodesWithTag("voiceBack").fetchSemanticsNodes().isNotEmpty()) {
            compose.onNodeWithTag("voiceBack").performClick()
        }
        compose.onNodeWithTag("voiceSearchField").performTextClearance()
        compose.onNode(hasTestTag("voiceConversation") and hasText("Inbox")).performClick()
        compose.onNodeWithText("Follow up").assertDoesNotExist()
        if (compose.onAllNodesWithTag("voiceBack").fetchSemanticsNodes().isNotEmpty()) {
            compose.onNodeWithTag("voiceBack").performClick()
        }
        compose.onNode(hasTestTag("voiceConversation") and hasText("Lab")).performClick()
        compose.onNodeWithTag("voiceText").assertTextContains("Follow up")
    }

    @Test fun recording() {
        val live = LiveRecording("r", "n", title, 62000L, SystemClock.elapsedRealtime(), paused = false)
        var paused = false
        var stopped = false
        show {
            Box(Modifier.fillMaxSize().padding(16.dp), contentAlignment = Alignment.Center) {
                RecordingCard(live, live.route, { AudioTime.format(it) }, {}, {}, { paused = true }, { stopped = true }, {}, false)
            }
        }
        compose.onNodeWithTag("recMark").assertIsEnabled()
        review()
        compose.onNodeWithTag("recPause").performClick()
        compose.onNodeWithTag("recStop").performClick()
        assertTrue(paused && stopped)
    }

    @Test fun playback() {
        val recording = Recording("r", title, "tone.aac", started = "2026-12-03T10:00:00Z", durationMs = 90000L,
            events = listOf(RecordingEvent(32000, "marker", "")))
        val state = AudioPlayer.State("n", title, recording, true, 34000, recording.durationMs, 1f)
        val lines = if (arabic) listOf("لنراجع القياسات معًا.", "ارتفعت درجة الحرارة في المختبر.", "سنعيد التجربة يوم الخميس.")
            else listOf("Let’s look at the measurements.", "The temperature rose in the lab.", "We’ll repeat the experiment on Thursday.")
        val cues = lines.mapIndexed { i, line ->
            val start = i * 30000L
            TranscriptCue(i, start, start + 30000, null, null, null, false, true,
                line.split(' ').mapIndexed { j, word -> TranscriptWord(word, start + j * 2000, 1f, false) })
        }
        var seek = -1L
        var toggled = false
        show {
            Column(Modifier.fillMaxSize().padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                LumenCard(Modifier.widthIn(max = 680.dp).fillMaxWidth()) {
                    Box(Modifier.padding(12.dp)) { TranscriptWords(cues, state.positionMs) { seek = it } }
                }
                Spacer(Modifier.weight(1f))
                PlayerCapsule(recording, state, 1f, 10, { AudioTime.format(it) }, false, LocalConfiguration.current.screenWidthDp < 600,
                    {}, { toggled = true }, {}, {}, { seek = (it * recording.durationMs).toLong() }, {}, {}, {})
            }
        }
        compose.onNodeWithTag("timeline").assertIsDisplayed()
        review()
        compose.onNodeWithText(cues.last().words.first().text, useUnmergedTree = true).performClick()
        assertEquals(60000L, seek)
        compose.onNodeWithTag("timeline").performTouchInput { click(androidx.compose.ui.geometry.Offset(center.x / 2, center.y)) }
        assertTrue(seek in 21000L..24000L)
        compose.onNodeWithTag("playPause").performClick()
        assertTrue(toggled)
    }
}
