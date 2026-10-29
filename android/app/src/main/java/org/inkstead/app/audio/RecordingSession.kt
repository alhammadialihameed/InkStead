// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

/**
 * The microphone and encoder side of a recording, as the session sees it. The Android one is
 * [MicEncoder]; tests use a fake.
 */
interface Microphone {
    /** Starts writing ADTS frames to [chunkPath]; asks [nextChunk] for a new file after [chunkMs]. */
    fun start(chunkPath: String, chunkMs: Long, bitrate: Int, nextChunk: () -> String)
    /** Stops encoding and closes the microphone (the user paused). */
    fun pause()

    /**
     * Stops encoding but keeps the microphone open, so the app hears when it gets the
     * microphone back after a call or another app (AUD-04).
     */
    fun hold()
    fun resume()

    /** Drains the encoder and closes the chunk file. */
    fun stop()
}

/** A mark made while recording, for the "Timeline so far" list. */
data class LiveMark(val atMs: Long, val label: String)

/** What the recording bar shows. */
data class LiveRecording(
    val id: String,
    val notebookId: String,
    val title: String,
    /** Elapsed recording time when [sinceMs] was taken; add the time since while not paused. */
    val elapsedMs: Long,
    val sinceMs: Long,
    val paused: Boolean,
    /** Paused by a call or another app (AUD-04), not by the user. */
    val interrupted: Boolean = false,
    val marks: List<LiveMark> = emptyList(),
    val route: String = "built-in",
    val bitrate: Int = AudioQuality.Standard.bitrate,
) {
    fun elapsedAt(nowMs: Long): Long = if (paused) elapsedMs else elapsedMs + (nowMs - sinceMs).coerceAtLeast(0)
}

/**
 * One recording from start to stop: keeps the core's clock and the microphone in step and
 * tells [onChange] what the bar should show. Not thread-safe; the app calls it on the main
 * thread, except [stop], which may run on a background thread once nothing else does.
 */
class RecordingSession(
    private val lib: AudioLibrary,
    private val mic: Microphone,
    private val clock: () -> Long,
    private val onChange: (LiveRecording?) -> Unit = {},
) {
    var live: LiveRecording? = null
        private set(value) {
            field = value
            onChange(value)
        }

    val isRecording: Boolean get() = live != null

    /** Starts recording into a notebook. Throws when the core or the microphone fails. */
    fun start(notebookId: String, title: String, bitrate: Int, pageId: String?): LiveRecording {
        check(live == null) { "Already recording" }
        val start = lib.startRecording(notebookId, title, bitrate, pageId)
        try {
            mic.start(start.chunkPath, start.chunkMs, bitrate) { lib.nextRecordingChunk() }
        } catch (e: Exception) {
            runCatching { lib.cancelRecording() }
            throw e
        }
        val status = lib.recordingStatus()
        return LiveRecording(
            id = start.id,
            notebookId = notebookId,
            title = status?.title ?: title,
            elapsedMs = status?.elapsedMs ?: 0,
            sinceMs = clock(),
            paused = false,
            bitrate = bitrate,
        ).also { live = it }
    }

    fun pause() {
        val l = live ?: return
        if (l.paused) return
        mic.pause()
        val s = lib.pauseRecording()
        live = l.copy(elapsedMs = s.elapsedMs, sinceMs = clock(), paused = true, interrupted = false)
    }

    fun resume() {
        val l = live ?: return
        if (!l.paused) return
        val s = lib.resumeRecording()
        mic.resume()
        live = l.copy(elapsedMs = s.elapsedMs, sinceMs = clock(), paused = false, interrupted = false)
    }

    /** "Mark moment" (AUD-01). Returns its time, or null when not recording. */
    fun mark(label: String = ""): Long? {
        val l = live ?: return null
        val at = lib.markRecording(label)
        live = l.copy(marks = l.marks + LiveMark(at, label))
        return at
    }

    /** Names a mark of the running recording (long press on Mark). */
    fun nameMark(atMs: Long, label: String) {
        val l = live ?: return
        lib.labelRecordingMark(atMs, label)
        live = l.copy(marks = l.marks.map { if (it.atMs == atMs) it.copy(label = label) else it })
    }

    /** A page came on screen in [notebookId]; only turns in the recorded notebook count. */
    fun pageShown(notebookId: String, pageId: String) {
        val l = live ?: return
        if (l.notebookId != notebookId) return
        runCatching { lib.recordingPage(pageId) }
    }

    /** A call or another app took the microphone (AUD-04). */
    fun interrupted(reason: String) {
        val l = live ?: return
        if (l.paused) return
        mic.hold()
        val s = lib.interruptRecording(reason)
        live = l.copy(elapsedMs = s.elapsedMs, sinceMs = clock(), paused = true, interrupted = true)
    }

    /** The microphone is ours again; resumes when the setting says so. */
    fun interruptionEnded(autoResume: Boolean) {
        val l = live ?: return
        if (l.interrupted && autoResume) resume()
    }

    fun routeChanged(to: String) {
        val l = live ?: return
        if (l.route == to) return
        runCatching { lib.recordingRouteChange(to) }
        live = l.copy(route = to)
    }

    /** Closes the chunk and finishes the file. Runs for a moment on long recordings. */
    fun stop(): Recording {
        check(live != null) { "Not recording" }
        try {
            mic.stop()
        } finally {
            live = null
        }
        return lib.stopRecording()
    }

    /** Stops and throws the audio away (the microphone failed before any audio). */
    fun cancel() {
        if (live == null) return
        runCatching { mic.stop() }
        live = null
        runCatching { lib.cancelRecording() }
    }
}
