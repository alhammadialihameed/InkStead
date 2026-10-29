// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/** A recording clock like the core's: pauses left out, events in a list. */
private class FakeLibrary(private val clock: () -> Long) : AudioLibrary {
    var running: String? = null
    var notebook = ""
    var title = ""
    var paused = false
    var elapsedBase = 0L
    var since = 0L
    var chunk = 0
    val events = ArrayList<RecordingEvent>()
    var cancelled = false
    var stopped = 0

    private fun elapsed() = if (paused) elapsedBase else elapsedBase + (clock() - since)
    private fun status() = RecordingStatus(running!!, notebook, title, elapsed(), paused, chunk, "/a/${running}.%03d.aac.part".format(chunk))

    override fun startRecording(notebookId: String, title: String, bitrate: Int, pageId: String?): RecordingStart {
        check(running == null)
        running = "r_TEST"
        notebook = notebookId
        this.title = title
        since = clock()
        pageId?.let { events += RecordingEvent(0, RecordingEvent.KIND_PAGE, it) }
        return RecordingStart("r_TEST", "/a/r_TEST.000.aac.part", 1_800_000)
    }

    override fun pauseRecording(): RecordingStatus {
        elapsedBase = elapsed(); paused = true; return status()
    }

    override fun resumeRecording(): RecordingStatus {
        paused = false; since = clock(); return status()
    }

    override fun recordingStatus(): RecordingStatus? = running?.let { status() }
    override fun markRecording(label: String): Long = elapsed().also { events += RecordingEvent(it, RecordingEvent.KIND_MARKER, label) }
    override fun labelRecordingMark(atMs: Long, label: String) {
        val i = events.indexOfFirst { it.isMark && it.atMs == atMs }
        events[i] = events[i].copy(detail = label)
    }

    override fun recordingPage(pageId: String): Long = elapsed().also { events += RecordingEvent(it, RecordingEvent.KIND_PAGE, pageId) }
    override fun interruptRecording(reason: String): RecordingStatus {
        events += RecordingEvent(elapsed(), RecordingEvent.KIND_INTERRUPTED, reason)
        return pauseRecording()
    }

    override fun recordingRouteChange(to: String): Long = elapsed().also { events += RecordingEvent(it, RecordingEvent.KIND_ROUTE, to) }
    override fun nextRecordingChunk(): String = "/a/r_TEST.%03d.aac.part".format(++chunk)
    override fun stopRecording(): Recording {
        val id = running ?: error("Not recording")
        stopped++
        val d = elapsed()
        running = null
        return Recording(id, title, "$id.m4a", started = "2026-10-29T21:14:00.000Z", durationMs = d, events = events.toList())
    }

    override fun cancelRecording() {
        cancelled = true
        running = null
    }

    override fun repairRecordings(): List<RepairedRecording> = emptyList()
    override fun audioStamp(notebookId: String, durationMs: Long): AudioStamp? =
        if (running != null && !paused && notebookId == notebook) AudioStamp(running!!, elapsed()) else null

    override fun startWriteAlong(notebookId: String, rec: String, positionMs: Long) = Unit
    override fun updateWriteAlong(positionMs: Long, playing: Boolean, rate: Float) = Unit
    override fun stopWriteAlong() = Unit
    override fun deleteRecording(notebookId: String, rec: String, removeTimestamps: Boolean): String = "a-1"
    override fun restoreTrash(entryId: String) = Unit
    override fun importRecording(notebookId: String, path: String, title: String): Recording = error("not used")
    override fun audioUsage(): List<AudioUsage> = emptyList()
    override fun playbackPosition(rec: String): Long? = null
    override fun setPlaybackPosition(rec: String, atMs: Long) = Unit
}

private class FakeMic : Microphone {
    val calls = ArrayList<String>()
    var failStart = false
    var next: () -> String = { "" }

    override fun start(chunkPath: String, chunkMs: Long, bitrate: Int, nextChunk: () -> String) {
        if (failStart) throw IllegalStateException("busy")
        next = nextChunk
        calls += "start $chunkPath $chunkMs $bitrate"
    }

    override fun pause() { calls += "pause" }
    override fun hold() { calls += "hold" }
    override fun resume() { calls += "resume" }
    override fun stop() { calls += "stop" }
}

class RecordingSessionTest {
    private var now = 1_000L
    private val lib = FakeLibrary { now }
    private val mic = FakeMic()
    private val seen = ArrayList<LiveRecording?>()
    private val session = RecordingSession(lib, mic, { now }) { seen += it }

    @Test
    fun startsTheClockAndTheMicrophoneTogether() {
        val live = session.start("nb-1", "Recording Oct 29, 2026, 21:14", 64_000, "p-1")
        assertEquals("r_TEST", live.id)
        assertEquals("nb-1", live.notebookId)
        assertEquals("Recording Oct 29, 2026, 21:14", live.title)
        assertEquals(listOf("start /a/r_TEST.000.aac.part 1800000 64000"), mic.calls)
        assertEquals(RecordingEvent(0, "page", "p-1"), lib.events.single())
        assertTrue(session.isRecording)
        // The encoder asks the core for the next chunk itself.
        assertEquals("/a/r_TEST.001.aac.part", mic.next())
    }

    @Test
    fun aFailingMicrophoneCancelsTheRecording() {
        mic.failStart = true
        try {
            session.start("nb-1", "t", 64_000, null)
            fail("start should throw")
        } catch (e: IllegalStateException) {
            assertTrue(lib.cancelled)
            assertFalse(session.isRecording)
        }
    }

    @Test
    fun pausesAreLeftOutOfTheTime() {
        session.start("nb-1", "t", 64_000, null)
        now += 5_000
        assertEquals(5_000, session.live!!.elapsedAt(now))
        session.pause()
        now += 60_000
        assertEquals(5_000, session.live!!.elapsedAt(now))
        assertTrue(session.live!!.paused)
        // Ink written now gets no stamp.
        assertNull(lib.audioStamp("nb-1", 0))
        session.resume()
        now += 2_000
        assertEquals(7_000, session.live!!.elapsedAt(now))
        assertEquals(AudioStamp("r_TEST", 7_000), lib.audioStamp("nb-1", 0))
        assertEquals(listOf("pause", "resume"), mic.calls.drop(1))
        // A second pause or resume does nothing.
        session.resume()
        assertEquals(listOf("pause", "resume"), mic.calls.drop(1))
    }

    @Test
    fun marksArePutOnTheTimelineAndCanBeNamed() {
        session.start("nb-1", "t", 64_000, null)
        now += 12_000
        val at = session.mark()!!
        assertEquals(12_000, at)
        session.nameMark(at, "Exam material")
        assertEquals(listOf(LiveMark(12_000, "Exam material")), session.live!!.marks)
        assertEquals("Exam material", lib.events.single { it.isMark }.detail)
    }

    @Test
    fun onlyPageTurnsInTheRecordedNotebookCount() {
        session.start("nb-1", "t", 64_000, "p-1")
        now += 3_000
        session.pageShown("nb-2", "p-9")
        session.pageShown("nb-1", "p-2")
        assertEquals(listOf("p-1", "p-2"), lib.events.filter { it.isPage }.map { it.detail })
        assertEquals(3_000, lib.events.last().atMs)
    }

    @Test
    fun aCallHoldsTheMicrophoneAndResumesWhenAllowed() {
        session.start("nb-1", "t", 64_000, null)
        now += 4_000
        session.interrupted("call")
        assertTrue(session.live!!.interrupted)
        assertTrue(session.live!!.paused)
        assertEquals("hold", mic.calls.last())
        assertEquals(RecordingEvent(4_000, "interrupted", "call"), lib.events.last())
        session.interruptionEnded(autoResume = false)
        assertTrue(session.live!!.paused)
        session.interruptionEnded(autoResume = true)
        assertFalse(session.live!!.paused)
        assertFalse(session.live!!.interrupted)
        assertEquals("resume", mic.calls.last())
    }

    @Test
    fun aUserPauseIsNotResumedAfterACall() {
        session.start("nb-1", "t", 64_000, null)
        session.pause()
        session.interrupted("call")
        session.interruptionEnded(autoResume = true)
        assertTrue(session.live!!.paused)
        assertTrue(lib.events.none { it.kind == RecordingEvent.KIND_INTERRUPTED })
    }

    @Test
    fun routeChangesAreLoggedOnce() {
        session.start("nb-1", "t", 64_000, null)
        session.routeChanged("built-in")
        session.routeChanged("bluetooth")
        session.routeChanged("bluetooth")
        assertEquals(listOf("bluetooth"), lib.events.filter { it.kind == RecordingEvent.KIND_ROUTE }.map { it.detail })
        assertEquals("bluetooth", session.live!!.route)
    }

    @Test
    fun stopClosesTheChunkBeforeTheCoreJoinsIt() {
        session.start("nb-1", "t", 64_000, "p-1")
        now += 20_000
        session.mark()
        val rec = session.stop()
        assertEquals("stop", mic.calls.last())
        assertEquals(1, lib.stopped)
        assertEquals(20_000, rec.durationMs)
        assertEquals(1, rec.marks.size)
        assertFalse(session.isRecording)
        assertNull(seen.last())
        // Calls after stop do nothing.
        assertNull(session.mark())
        session.pause()
        assertEquals("stop", mic.calls.last())
    }
}
