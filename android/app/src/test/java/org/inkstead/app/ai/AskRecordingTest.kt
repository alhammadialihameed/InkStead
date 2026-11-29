// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

/** AUD-25: Ask during a recording, as Apple's AskRecordingTests (#870) and HarmonyOS's AskRecording.test (#886). */
class AskRecordingTest {
    @get:Rule
    val tmp = TemporaryFolder()

    @Before
    fun setUp() {
        PendingRecordingQuestions.folder = tmp.root
    }

    @After
    fun tearDown() {
        PendingRecordingQuestions.all().forEach { PendingRecordingQuestions.remove(it.recordingId) }
        PendingRecordingQuestions.folder = null
    }

    private val q1 = RecordingQuestion("What is the period?", "About 2 s.", 492_000)
    private val q2 = RecordingQuestion("And the length?", "1 m.", null)

    @Test
    fun theCoreSaysWhenTheLiveTranscriptIsOff() {
        assertTrue(AskRecordingText.needsLiveTranscript("The live transcript is off. Turn it on to ask."))
        assertFalse(AskRecordingText.needsLiveTranscript("network: timed out"))
    }

    @Test
    fun theTranscriptSitsNextToTheAudio() {
        assertEquals("Lab.ink/audio/r_1.vtt", PendingRecordingQuestions.transcriptPath("Lab.ink/audio/r_1.m4a"))
        val p = PendingRecordingQuestions.Pending("Lab.ink", "r_1", "r_1.m4a", emptyList(), false)
        assertTrue(PendingRecordingQuestions.matches(p, "Lab.ink/audio/r_1.m4a"))
        assertTrue(PendingRecordingQuestions.matches(p, "/data/lib/Lab.ink/audio/r_1.m4a"))
        assertFalse(PendingRecordingQuestions.matches(p, "Lab.ink/audio/r_2.m4a"))
        assertFalse(PendingRecordingQuestions.matches(p.copy(file = null), "Lab.ink/audio/r_1.m4a"))
    }

    @Test
    fun questionsWaitThenGoIntoTheTranscriptAndNoFileRemains() {
        PendingRecordingQuestions.record("r_1", "Lab.ink", listOf(q1))
        PendingRecordingQuestions.record("r_1", "Lab.ink", listOf(q1, q2))
        PendingRecordingQuestions.recordingSaved("r_1", "r_1.m4a")
        assertEquals(1, tmp.root.listFiles()!!.size)
        val saved = HashMap<String, List<RecordingQuestion>>()
        saved["Lab.ink/audio/r_1.vtt"] = listOf(q1)
        PendingRecordingQuestions.write(PendingRecordingQuestions.load("r_1")!!, { saved[it].orEmpty() }) { path, qs -> saved[path] = qs }
        assertEquals("kept questions stay first, none twice", listOf(q1, q2), saved["Lab.ink/audio/r_1.vtt"])
        assertNull(PendingRecordingQuestions.load("r_1"))
        assertTrue("no plain file remains after the flush", tmp.root.listFiles()!!.isEmpty())
    }

    @Test
    fun anEncryptedNotebooksQuestionsNeverReachTheDisk() {
        PendingRecordingQuestions.record("r_2", "Secret.ink", listOf(q1), private = true)
        PendingRecordingQuestions.recordingSaved("r_2", "r_2.m4a")
        assertTrue(tmp.root.listFiles()!!.isEmpty())
        assertEquals(listOf(q1), PendingRecordingQuestions.load("r_2")!!.questions)
        // A notebook that became private during the recording: its file goes.
        PendingRecordingQuestions.record("r_3", "Lab.ink", listOf(q1))
        PendingRecordingQuestions.record("r_3", "Lab.ink", listOf(q1, q2), private = true)
        assertTrue(tmp.root.listFiles()!!.isEmpty())
    }

    @Test
    fun aFailedSaveKeepsTheQuestionsForTheNextTry() {
        PendingRecordingQuestions.record("r_4", "Lab.ink", listOf(q1))
        PendingRecordingQuestions.recordingSaved("r_4", "r_4.m4a")
        PendingRecordingQuestions.write(PendingRecordingQuestions.load("r_4")!!, { emptyList() }) { _, _ -> error("disk full") }
        assertEquals(listOf(q1), PendingRecordingQuestions.load("r_4")!!.questions)
    }

    @Test
    fun theLaunchCatchesUpOnlyWhereTheTranscriptExists() {
        PendingRecordingQuestions.record("r_5", "Lab.ink", listOf(q1))
        PendingRecordingQuestions.recordingSaved("r_5", "r_5.m4a")
        PendingRecordingQuestions.record("r_6", "Lab.ink", listOf(q2))
        val saved = HashMap<String, List<RecordingQuestion>>()
        val service = object : AiAskService {
            override fun prepareAskSelection(chat: AiChat, path: String, text: String, picture: ByteArray?, question: String, key: String?): AiPlan = error("unused")
            override fun prepareAskRecording(chat: AiChat, notePath: String, recording: String, lines: List<TranscriptLine>, question: String, key: String?): AiPlan = error("unused")
            override fun prepareAskLive(chat: AiChat, notePath: String, recording: String, question: String, key: String?): AiPlan = error("unused")
            override fun answerTime(plan: AiPlan): Long? = null
            override fun saveRecordingQuestions(transcriptPath: String, questions: List<RecordingQuestion>) {
                saved[transcriptPath] = questions
            }
            override fun recordingQuestions(transcriptPath: String): List<RecordingQuestion> = emptyList()
        }
        PendingRecordingQuestions.flush(service) { it == "Lab.ink/audio/r_5.vtt" }
        assertEquals(listOf(q1), saved["Lab.ink/audio/r_5.vtt"])
        assertNull(PendingRecordingQuestions.load("r_5"))
        assertEquals("not saved yet: no audio file", listOf(q2), PendingRecordingQuestions.load("r_6")!!.questions)
    }
}
