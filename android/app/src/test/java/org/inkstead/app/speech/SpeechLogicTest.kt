// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset

class SpeechLogicTest {
    private fun w(text: String, at: Long, conf: Float = 0.9f) = TranscriptWord(text, at, conf, conf < 0.5f)

    private val cues = listOf(
        TranscriptCue(0, 0, 1_500, null, null, null, false, true, listOf(w("Goedemorgen", 0), w("allemaal", 800, 0.3f))),
        TranscriptCue(1, 1_600, 2_400, null, null, null, false, false, listOf(w("vandaag", 1_600))),
        TranscriptCue(2, 3_000, 5_000, "S1", "Speaker 1", "ar", false, true, listOf(w("صباح", 3_000), w("الخير", 3_600))),
    )

    @Test
    fun plainTextKeepsParagraphs() {
        assertEquals("Goedemorgen allemaal vandaag\n\nصباح الخير", SpeechLogic.plainText(cues))
    }

    @Test
    fun positionIsTheLastWordStartedSoFar() {
        assertNull(SpeechLogic.position(cues.drop(2), 100))
        assertEquals(0 to 1, SpeechLogic.position(cues, 900))
        assertEquals(1 to 0, SpeechLogic.position(cues, 2_000))
        assertEquals(2 to 1, SpeechLogic.position(cues, 9_000))
    }

    @Test
    fun wordsBetweenALassoStretch() {
        assertEquals(listOf("allemaal", "vandaag", "صباح"), SpeechLogic.wordsBetween(cues, 700, 3_100).map { it.text })
        assertTrue(SpeechLogic.wordsBetween(cues, 6_000, 7_000).isEmpty())
    }

    @Test
    fun saidAtListsThePassagesSpokenWhileTheInkWasWritten() {
        // Ink written from 1.0 to 1.8 s: the first passage (0:00) was being said.
        assertEquals(listOf(0L), SpeechLogic.saidAt(cues, 1_000L..1_800L))
        // From 2.0 to 3.2 s: both passages.
        assertEquals(listOf(0L, 3_000L), SpeechLogic.saidAt(cues, 2_000L..3_200L))
        // Nothing said then: the chip says "Written at" instead.
        assertTrue(SpeechLogic.saidAt(cues, 6_000L..7_000L).isEmpty())
        assertEquals(listOf(1), SpeechLogic.passagesIn(cues, SpeechLogic.paragraphs(cues), 4_000L..4_500L))
    }

    @Test
    fun paragraphsSplitOnNewParagraphCues() {
        assertEquals(listOf(0..1, 2..2), SpeechLogic.paragraphs(cues))
        assertTrue(SpeechLogic.paragraphs(emptyList()).isEmpty())
    }

    @Test
    fun directionFollowsTheFirstStrongCharacter() {
        assertTrue(SpeechLogic.isRtl("صباح الخير, Ali"))
        assertFalse(SpeechLogic.isRtl("12 Goedemorgen صباح"))
        assertFalse(SpeechLogic.isRtl("123"))
    }

    private fun message(id: String, atMs: Long) = VoiceMessage(id, VoiceMessageKind.Text, atMs, "", null, null, 0, "", "", id, TranscriptState.NotStarted, 0, "")

    @Test
    fun messagesAreGroupedByLocalDay() {
        val day = LocalDate.of(2026, 10, 25).atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
        val days = SpeechLogic.days(listOf(message("b", day + 3_600_000), message("c", day + 86_400_000), message("a", day)), ZoneId.of("UTC"))
        assertEquals(2, days.size)
        assertEquals(LocalDate.of(2026, 10, 25), days[0].first)
        assertEquals(listOf("a", "b"), days[0].second.map { it.id })
        assertEquals(listOf("c"), days[1].second.map { it.id })
    }

    @Test
    fun slidingCancelsOrLocks() {
        assertEquals(SpeechLogic.Press.Keep, SpeechLogic.press(-40f, -20f, rtl = false))
        assertEquals(SpeechLogic.Press.Cancel, SpeechLogic.press(-120f, 0f, rtl = false))
        assertEquals(SpeechLogic.Press.Lock, SpeechLogic.press(0f, -80f, rtl = false))
        // In right-to-left the start is on the right: sliding right cancels.
        assertEquals(SpeechLogic.Press.Cancel, SpeechLogic.press(120f, 0f, rtl = true))
        assertEquals(SpeechLogic.Press.Keep, SpeechLogic.press(-120f, 0f, rtl = true))
    }

    private fun model(id: String, recommended: Boolean, installed: Boolean) =
        SpeechModel(id, SpeechModelTier.Standard, "ggml-$id.bin", 190, 700, false, recommended, true, true, installed, 0, null, null, 0, false, "MIT")

    @Test
    fun defaultModelPrefersAnInstalledRecommendedOne() {
        val models = listOf(model("tiny", true, false), model("small", true, true), model("large", false, true))
        assertEquals("small", SpeechLogic.effectiveModel("", models))
        assertEquals("large", SpeechLogic.effectiveModel("large", models))
        assertEquals("tiny", SpeechLogic.effectiveModel("", models.map { it.copy(installed = false) }))
        assertEquals("", SpeechLogic.effectiveModel("", emptyList()))
    }

    @Test
    fun resampleAndDownmix() {
        val stereo = shortArrayOf(100, 300, -100, -300)
        assertEquals(listOf<Short>(200, -200), SpeechLogic.downmix(stereo, 2).toList())
        val second = ShortArray(48_000) { 1000 }
        val out = SpeechLogic.resample(second, 48_000, 16_000)
        assertEquals(16_000, out.size)
        assertTrue(out.all { it.toInt() == 1000 })
        assertEquals(3, SpeechLogic.resample(shortArrayOf(1, 2, 3), 16_000, 16_000).size)
    }

    @Test
    fun exportNamesAndTaskText() {
        assertEquals("Lecture 3 - cells.vtt", SpeechLogic.exportName("Lecture 3 - cells", TranscriptFormat.WebVtt))
        assertEquals("a b.md", SpeechLogic.exportName("a/b", TranscriptFormat.Markdown))
        assertEquals("Transcript.txt", SpeechLogic.exportName("  ", TranscriptFormat.Text))
        assertEquals("Buy milk tomorrow", SpeechLogic.taskText(message("Buy milk\ntomorrow ", 0)))
    }

    @Test
    fun settingsMakeJobOptions() {
        val s = SpeechSettings(language = "nl", model = "small-q5_1", translate = true)
        val o = s.jobOptions(again = true)
        assertEquals("nl", o.lang)
        assertEquals("small-q5_1", o.model)
        assertTrue(o.translate && o.again)
        assertEquals("ar", s.jobOptions(lang = "ar").lang)
        assertEquals(2_000L, SpeechSettings().pauseMs)
    }

    @Test
    fun missingAdapterMeansNoSpeech() {
        assertNull(SpeechBridge.load("org.inkstead.app.core.NoSuchSpeech"))
        assertNull(SpeechBridge.load("java.lang.String"))
    }

    @Test
    fun notebookRecordingPaths() {
        val rec = org.inkstead.app.audio.Recording(id = "r_1", title = "Lecture", file = "r_1.m4a", started = "", durationMs = 1)
        assertEquals("Courses/Biology.ink/audio/r_1.m4a", audioLibraryPath("Courses/Biology.ink", rec))
        assertEquals("audio/r_1.m4a", audioLibraryPath("", rec))
    }

    @Test
    fun jobOptionsCarrySpeakerLabels() {
        val off = SpeechSettings().jobOptions()
        assertFalse(off.speakers)
        assertFalse(off.speakersOnly)
        assertTrue(SpeechSettings(speakers = true).jobOptions().speakers)
        // "Identify speakers" on a transcript that is there labels it only.
        val only = SpeechSettings().jobOptions(speakersOnly = true)
        assertTrue(only.speakers)
        assertTrue(only.speakersOnly)
        assertFalse(SpeechSettings().liveTranscript)
    }

    @Test
    fun pcm16BecomesSamples() {
        val pcm = byteArrayOf(0, 0, 0xff.toByte(), 0x7f, 0, 0x80.toByte(), 0xff.toByte(), 0xff.toByte(), 9)
        val out = pcm16ToFloat(pcm, 8)
        assertEquals(4, out.size)
        assertEquals(0f, out[0], 0f)
        assertEquals(32767f / 32768f, out[1], 1e-6f)
        assertEquals(-1f, out[2], 0f)
        assertEquals(-1f / 32768f, out[3], 1e-6f)
    }

    @Test
    fun afterStopAsksByDefaultAndChargingBelongsToAlways() {
        // R2: Ask is the default and transcribes nothing by itself; Never leaves it; Always may wait for the charger.
        assertEquals(AfterStop.Ask, SpeechSettings().afterStop)
        assertFalse(SpeechSettings().afterRecording)
        assertEquals(TranscribeWhen.Now, SpeechSettings().whenToRun)
        assertTrue(SpeechSettings(afterStop = AfterStop.Always).afterRecording)
        assertEquals(TranscribeWhen.Charging, SpeechSettings(afterStop = AfterStop.Always, whileCharging = true).whenToRun)
        assertEquals(TranscribeWhen.Now, SpeechSettings(afterStop = AfterStop.Ask, whileCharging = true).whenToRun)
        assertEquals(TranscribeWhen.Manual, SpeechSettings(afterStop = AfterStop.Never).whenToRun)
        assertNull(AfterStop.of("later"))
    }

    @Test
    fun openingVoiceWithoutFolderDoesNotCreateOne() {
        val root = java.nio.file.Files.createTempDirectory("voice-empty").toFile()
        try {
            var touchedCore = false
            val lib = java.lang.reflect.Proxy.newProxyInstance(
                SpeechLibrary::class.java.classLoader,
                arrayOf(SpeechLibrary::class.java),
            ) { _, method, _ ->
                touchedCore = true
                error("Unexpected call to ${method.name}")
            } as SpeechLibrary
            val (conversations, path, messages) = loadVoiceConversations(lib, root, VoiceConversation.INBOX)
            assertFalse(touchedCore)
            assertFalse(java.io.File(root, VOICE_FOLDER).exists())
            assertEquals(VoiceConversation.INBOX, path)
            assertEquals(1, conversations.size)
            assertTrue(conversations.single().isInbox)
            assertTrue(messages.isEmpty())
            assertEquals("Voice notes", VOICE_FOLDER)
        } finally {
            root.deleteRecursively()
        }
    }

    @Test
    fun ensureConversationCallsInboxOnlyForInbox() {
        var inboxCalls = 0
        val lib = java.lang.reflect.Proxy.newProxyInstance(
            SpeechLibrary::class.java.classLoader,
            arrayOf(SpeechLibrary::class.java),
        ) { _, method, _ ->
            if (method.name == "voiceInbox") {
                inboxCalls++
                VoiceConversation.INBOX
            } else {
                error("Unexpected call to ${method.name}")
            }
        } as SpeechLibrary
        assertEquals("Voice notes/Lecture.md", lib.ensureConversation("Voice notes/Lecture.md"))
        assertEquals(0, inboxCalls)
        assertEquals(VoiceConversation.INBOX, lib.ensureConversation(VoiceConversation.INBOX))
        assertEquals(1, inboxCalls)
    }
}
