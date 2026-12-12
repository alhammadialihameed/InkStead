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

class LumenVoiceScreenTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val args = InstrumentationRegistry.getArguments()
    private val arabic = args.getString("voiceLanguage") == "ar"
    private val title = if (arabic) "اجتماع المختبر" else "Lab meeting"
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
                LocalConfiguration provides config,
                LocalResources provides resources,
                LocalLayoutDirection provides if (arabic) LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                InksteadTheme(darkTheme = args.getString("voiceTheme") == "dark") {
                    LumenCanvas(Modifier.fillMaxSize().systemBarsPadding()) { content() }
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

    private fun notes(enabled: Boolean) {
        val repository = library.repository
        val speech = requireNotNull(SpeechBridge.support?.library(repository.library))
        val inbox = speech.voiceInbox()
        speech.createVoiceConversation(title)
        speech.createVoiceConversation(if (arabic) "مشروع التخرج" else "Thesis")
        speech.addVoiceText(inbox, if (arabic) "مراجعة نتائج التجربة يوم الخميس." else "Review the results on Thursday.")
        // The same ADTS fixture as the core speech tests. No microphone or model required.
        val start = speech.startVoiceNote(inbox)
        instrumentation.context.assets.open("voice/tone.aac").use { input ->
            File(start.chunkPath).outputStream().use { input.copyTo(it) }
        }
        checkNotNull(speech.finishVoiceNote())
        show(enabled) { VoiceNotesScreen(repository) {} }
        compose.waitForTag("voicePlay")
        compose.onNodeWithTag("voiceMic").assertIsDisplayed()
        compose.onNodeWithTag("voiceSearchField").assertIsDisplayed()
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
        compose.onNodeWithText(title).performClick()
        compose.waitUntil(5000) { VoicePlayer.state.value == null }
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
