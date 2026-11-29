// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.graphics.Path
import android.os.Handler
import android.os.Looper
import android.text.format.DateFormat
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.inkstead.app.R
import org.inkstead.app.editor.ReplayFrame
import org.inkstead.app.editor.SceneRenderer
import org.inkstead.app.editor.TapMarksFrame
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.InkRect
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors

/** The long-press menu on stamped ink (AUD-02), at a page point. */
data class StrokeMenu(val hit: AudioHit, val x: Float, val y: Float)

/**
 * The audio side of one open notebook (AUD-01 to AUD-06): its recordings, the player panel,
 * taps on stamped ink, the replay frame for the canvas and Follow page. Lives as long as the
 * editor; the recording and the player themselves belong to the process ([AudioRecorder],
 * [AudioPlayer]). Main thread.
 */
class NotebookAudio(
    private val context: Context,
    val controller: EditorController,
    val lib: AudioLibrary,
    val notebook: AudioNotebook,
    private val support: AudioSupport,
    private val showAction: (String, Pair<String, () -> Unit>?) -> Unit,
) {
    /** Set by the overlays, which own the permission and notice flow (the microphone button). */
    var onMic: () -> Unit = {}

    /** Set by the overlays, which own the file picker (Import audio). */
    var onImport: () -> Unit = {}

    /** AUD-25: set by the editor while Ask during a recording can be shown; the recording card offers it. */
    var onAsk by androidx.compose.runtime.mutableStateOf<(() -> Unit)?>(null)

    private val prefs = AudioPrefs(context)
    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor { r -> Thread(r, "inkstead-audio-io").apply { isDaemon = true } }

    var settings by mutableStateOf(prefs.load())
        private set
    var recordings by mutableStateOf<List<Recording>>(emptyList())
        private set
    var sizes by mutableStateOf<Map<String, RecordingSize>>(emptyMap())
        private set
    var replaySettings by mutableStateOf(ReplaySettings())
        private set

    /** The player capsule is open (taps on stamped ink play); otherwise the small pill shows. */
    var panelOpen by mutableStateOf(true)
    var optionsOpen by mutableStateOf(false)

    /** M5: the transcript sheet of the selected recording (AUD-11). */
    var transcriptOpen by mutableStateOf(false)

    /** The speech side of the library; null without the native speech API. */
    val speech: org.inkstead.app.speech.SpeechLibrary? by lazy {
        runCatching { org.inkstead.app.speech.SpeechBridge.support?.library(controller.library) }.getOrNull()
    }
    var listOpen by mutableStateOf(false)
    var recCardOpen by mutableStateOf(false)
    var menu by mutableStateOf<StrokeMenu?>(null)

    /** The imported recording new ink is stamped with, while writing along (AUD-06). */
    var writeAlong by mutableStateOf<String?>(null)
        private set
    var busy by mutableStateOf(false)
        private set

    /** The recording shown in the player when nothing is loaded yet: the newest. */
    var selectedId by mutableStateOf<String?>(null)

    private val settingsListener: (AudioSettings) -> Unit = { s -> main.post { settings = s } }

    /** A short message on screen, with one action such as Transcribe (Material 3 Snackbar). */
    fun show(text: String, action: Pair<String, () -> Unit>? = null) = showAction(text, action)

    val arabicDigits: Boolean get() = AudioTime.wantsArabicDigits(Locale.getDefault())

    fun time(ms: Long): String = AudioTime.format(ms, arabicDigits)

    fun dispose() {
        AudioPrefs.removeListener(settingsListener)
        stopWriteAlong()
        io.shutdown()
    }

    fun reload() {
        val list = runCatching { notebook.recordings() }.getOrDefault(emptyList())
        recordings = list
        sizes = runCatching { notebook.recordingSizes() }.getOrDefault(emptyList()).associateBy { it.recording.id }
        replaySettings = runCatching { notebook.replaySettings() }.getOrDefault(ReplaySettings())
        val loaded = AudioPlayer.state.value?.takeIf { it.notebookId == controller.notebookId }?.recording?.id
        if (selectedId == null || list.none { it.id == selectedId }) selectedId = loaded ?: list.lastOrNull()?.id
        stampCache = null
        momentCache.clear()
    }

    val selected: Recording? get() = recordings.firstOrNull { it.id == selectedId }

    /** The player state when it plays a recording of this notebook. */
    fun ownPlayer(s: AudioPlayer.State?): AudioPlayer.State? = s?.takeIf { it.notebookId == controller.notebookId }

    fun recordingOf(id: String): Recording? = recordings.firstOrNull { it.id == id }

    // Recording

    /** "Recording Oct 25, 2026, 09:14" in the UI language and the device's time zone. */
    fun defaultTitle(now: Date = Date()): String {
        val locale = context.resources.configuration.locales[0]
        val skeleton = if (DateFormat.is24HourFormat(context)) "yMMMdHHmm" else "yMMMdhmma"
        val pattern = DateFormat.getBestDateTimePattern(locale, skeleton)
        // java.text, not android.text.format.DateFormat.format, which writes "y" as a two-digit year.
        return context.getString(R.string.audio_default_title, java.text.SimpleDateFormat(pattern, locale).format(now))
    }

    fun startRecording(): Boolean {
        AudioPlayer.pause()
        val err = AudioRecorder.start(context, lib, controller.notebookId, controller.state.currentPage.id, defaultTitle(), settings)
        if (err != null) {
            show(context.getString(R.string.audio_start_failed))
            return false
        }
        panelOpen = false
        optionsOpen = false
        menu = null
        return true
    }

    /** The recording that just ended in this notebook: reload, say so and show it in the player. */
    fun stopped(s: AudioRecorder.Stopped) {
        reload()
        val rec = s.recording
        if (rec != null) selectedId = rec.id
        // M5: transcribe it on this device when the settings say so (AUD-08).
        val speechPrefs = org.inkstead.app.speech.SpeechPrefs(context).load()
        val lib = speech
        val transcribing = rec != null && lib != null && speechPrefs.afterRecording
        if (transcribing && rec != null && lib != null) {
            org.inkstead.app.speech.SpeechQueue.attach(context, lib)
            org.inkstead.app.speech.SpeechQueue.queue(org.inkstead.app.speech.audioLibraryPath(controller.notebookPath, rec), speechPrefs.jobOptions(), user = false)
        }
        // R2: under Ask (the default) the snackbar offers Transcribe; it runs at once, as a job the person asked for.
        val offer = if (rec != null && lib != null && speechPrefs.afterStop == org.inkstead.app.speech.AfterStop.Ask) {
            context.getString(R.string.transcript_transcribe) to {
                org.inkstead.app.speech.SpeechQueue.attach(context, lib)
                org.inkstead.app.speech.SpeechQueue.queue(org.inkstead.app.speech.audioLibraryPath(controller.notebookPath, rec), speechPrefs.jobOptions(), user = true)
                show(context.getString(R.string.audio_transcribing_now))
            }
        } else {
            null
        }
        when {
            rec != null && s.ended == AudioRecorder.Ended.LowStorage -> show(context.getString(R.string.audio_stopped_low_storage, time(rec.durationMs)), offer)
            rec != null && transcribing -> show(context.getString(R.string.audio_saved_transcribing, time(rec.durationMs)))
            rec != null -> show(context.getString(R.string.audio_saved, time(rec.durationMs)), offer)
            else -> show(context.getString(R.string.audio_stop_failed))
        }
    }

    // Playback

    fun load(rec: Recording, startMs: Long?, play: Boolean) {
        selectedId = rec.id
        if (writeAlong != null && writeAlong != rec.id) stopWriteAlong()
        val path = runCatching { notebook.audioPath(rec.id) }.getOrNull() ?: return
        AudioPlayer.setSkipSilence(settings.skipSilence)
        AudioPlayer.load(context, lib, controller.notebookId, controller.state.notebookTitle, rec, path, startMs, play, settings.defaultSpeed, controller.notebookPath)
        if (AudioPlayer.state.value?.missing == true) show(context.getString(R.string.audio_not_on_device))
    }

    fun playPause() {
        val s = ownPlayer(AudioPlayer.state.value)
        if (s == null) selected?.let { load(it, null, play = true) } else AudioPlayer.playPause()
    }

    fun skip(back: Boolean) {
        if (ownPlayer(AudioPlayer.state.value) == null) selected?.let { load(it, null, play = false) }
        AudioPlayer.skip(if (back) -settings.skipS * 1000L else settings.skipS * 1000L)
    }

    fun seek(fraction: Float) {
        val rec = selected ?: return
        if (ownPlayer(AudioPlayer.state.value) == null) load(rec, null, play = false)
        val d = AudioPlayer.state.value?.durationMs?.takeIf { it > 0 } ?: rec.durationMs
        AudioPlayer.seekTo((fraction.coerceIn(0f, 1f) * d).toLong())
    }

    fun cycleSpeed() {
        val s = ownPlayer(AudioPlayer.state.value)
        val next = PlaybackSpeeds.next(s?.speed ?: settings.defaultSpeed)
        if (s == null) {
            val p = settings.copy(defaultSpeed = next)
            prefs.save(p)
            settings = p
        } else {
            AudioPlayer.setSpeed(next)
        }
    }

    fun setMode(mode: ReplayMode) = setReplay(replaySettings.copy(mode = mode))

    fun setReplay(next: ReplaySettings) {
        replaySettings = next
        runCatching { notebook.setReplaySettings(next) }
        lastFrameKey = null
    }

    fun setSkipSilence(on: Boolean) {
        val p = settings.copy(skipSilence = on)
        prefs.save(p)
        settings = p
        AudioPlayer.setSkipSilence(on)
    }

    fun setLeadIn(seconds: Int) {
        val p = settings.copy(leadInS = seconds)
        prefs.save(p)
        settings = p
    }

    // Taps on stamped ink (AUD-02)

    private fun page(): AudioPage? = runCatching { support.page(controller.pageHandle) }.getOrNull()

    /** A finger tap at a page point; true when it was for the audio. */
    fun tap(x: Float, y: Float): Boolean {
        menu = null
        if (AudioRecorder.isRecording) {
            if (page()?.hit(x, y, 0) == null) return false
            show(context.getString(R.string.audio_tap_while_recording))
            return true
        }
        if (!panelOpen || recordings.isEmpty()) return false
        val hit = page()?.hit(x, y, settings.leadInS * 1000L) ?: return false
        if (recordingOf(hit.rec) == null) return false
        play(hit)
        if (!prefs.tapTipShown) {
            prefs.tapTipShown = true
            show(context.getString(R.string.audio_tap_tip, time(hit.playFromMs), settings.leadInS))
        }
        return true
    }

    fun longPress(x: Float, y: Float): Boolean {
        if (!panelOpen || AudioRecorder.isRecording || recordings.isEmpty()) return false
        val hit = page()?.hit(x, y, settings.leadInS * 1000L) ?: return false
        if (recordingOf(hit.rec) == null) return false
        menu = StrokeMenu(hit, x, y)
        return true
    }

    fun play(hit: AudioHit) {
        menu = null
        val rec = recordingOf(hit.rec) ?: return
        load(rec, hit.playFromMs, play = true)
    }

    /** "Show in transcript" (flow 5): plays from the ink's moment with the transcript open. */
    fun showInTranscript(hit: AudioHit) {
        transcriptOpen = true
        play(hit)
    }

    /** "Select strokes" (flow 5): the ink under the finger becomes the selection, as with the lasso. */
    fun selectStrokes(hit: AudioHit): Boolean {
        menu = null
        val sel = if (controller.scene[hit.id] != null) {
            org.inkstead.app.ink.CanvasSelection(listOf(hit.id), emptyList())
        } else {
            org.inkstead.app.ink.CanvasSelection(emptyList(), listOf(hit.id))
        }
        return controller.select(sel)
    }

    /** Set by the editor when the notebook makes cards: a card from the selection (flow 5, Make flashcard). */
    var makeCard: (() -> Unit)? = null

    /** The earliest moment of the selected ink in a recording of this notebook, or null. */
    fun selectionMoment(ids: Collection<String>): StampedItem? {
        if (ids.isEmpty()) return null
        val set = ids.toSet()
        return stamped().filter { it.id in set }.minByOrNull { it.atMs }
    }

    /**
     * When the transcript's passages spoken while [ids] were written start ("Said at 0:12, 0:37"),
     * or empty without a transcript or passages there. Reads files: not on the main thread.
     */
    fun saidAt(ids: List<String>, rec: Recording): List<Long> {
        val lib = speech ?: return emptyList()
        val range = runCatching { org.inkstead.app.speech.SpeechBridge.support?.page(controller.pageHandle)?.transcriptRange(ids, rec.id) }.getOrNull() ?: return emptyList()
        val pause = org.inkstead.app.speech.SpeechPrefs(context).load().pauseMs
        val t = runCatching { lib.transcript(org.inkstead.app.speech.audioLibraryPath(controller.notebookPath, rec), pause) }.getOrNull() ?: return emptyList()
        return org.inkstead.app.speech.SpeechLogic.saidAt(t.cues, range)
    }

    fun copyTimeLink(hit: AudioHit) {
        menu = null
        val rec = recordingOf(hit.rec) ?: return
        val link = runCatching { support.timeLink(controller.notebookPath, rec.id, rec.ext, hit.playFromMs) }.getOrNull() ?: return
        context.getSystemService(ClipboardManager::class.java)?.setPrimaryClip(ClipData.newPlainText(rec.title, link))
        show(context.getString(R.string.audio_link_copied))
    }

    // What the canvas draws

    private var stampCache: Pair<Pair<String, Int>, List<StampedItem>>? = null

    internal fun stamped(): List<StampedItem> {
        val key = controller.state.currentPage.id to controller.scene.version
        stampCache?.let { if (it.first == key) return it.second }
        val known = recordings.map { it.id }.toSet()
        val items = runCatching { page()?.stampedItems().orEmpty() }.getOrDefault(emptyList()).filter { it.rec in known }
        stampCache = key to items
        return items
    }

    private var marksKey: Any? = null
    private var marks: TapMarksFrame? = null

    /**
     * Dotted lines under stamped ink while the panel is open; null otherwise. Ink the replay
     * hides ([frame], Build up) gets no line, so the mark does not give it away.
     */
    fun tapMarks(accent: Int, frame: ReplayFrame?): TapMarksFrame? {
        if (!panelOpen || AudioRecorder.isRecording || settings.tapMarks == TapMarks.Nothing) return null
        val hidden = frame?.items?.values?.filter { !it.visible }?.map { it.id }?.toSet().orEmpty()
        val items = stamped()
        val key = listOf(items, hidden, settings.tapMarks, accent)
        if (key == marksKey) return marks
        marksKey = key
        val boxes = items.filter { it.id !in hidden }.mapNotNull { item ->
            controller.scene[item.id]?.bbox ?: controller.scene.objectOf(item.id)?.let { InkRect(it.x, it.y, it.w, it.h) }
        }
        marks = if (boxes.isEmpty()) null else TapMarksFrame(TapLines.group(boxes), glow = settings.tapMarks == TapMarks.Glow, accent = accent)
        return marks
    }

    private var lastFrameKey: Any? = null
    private var lastFrame: ReplayFrame? = null
    private val partialCache = HashMap<Pair<String, Int>, Path>()

    /** The canvas at the player's position (AUD-03), or null to draw the page as it is. */
    fun replayFrame(s: AudioPlayer.State?, accent: Int): ReplayFrame? {
        val own = ownPlayer(s) ?: return null
        val settings = replaySettings
        if (!panelOpen || settings.mode == ReplayMode.Off || AudioRecorder.isRecording) return null
        val key = listOf(own.recording.id, own.positionMs, settings, controller.state.currentPage.id, controller.scene.version)
        if (key == lastFrameKey) return lastFrame
        lastFrameKey = key
        val items = runCatching { page()?.replay(own.recording.id, own.positionMs, settings).orEmpty() }.getOrDefault(emptyList())
        val changed = items.filter { !it.visible || it.opacity < 0.999f || it.highlight > 0f || it.points != null }
        if (changed.isEmpty()) {
            lastFrame = null
            return null
        }
        if (partialCache.size > 512) partialCache.clear()
        val partial = HashMap<String, Path>()
        val p = page()
        for (it in changed) {
            val n = it.points ?: continue
            if (n <= 0 || !it.visible || p == null) continue
            val path = partialCache.getOrPut(it.id to n) {
                val outline = p.partialOutline(it.id, n)
                if (outline.isEmpty()) Path() else SceneRenderer.pathOf(outline)
            }
            if (!path.isEmpty) partial[it.id] = path
        }
        return ReplayFrame(changed.associateBy { it.id }, partial, accent).also { lastFrame = it }
    }

    private val momentCache = HashMap<String, List<PageMoment>>()
    private var followed: String? = null

    /** "Follow page" (AUD-03): turns to the page of the moment being played, once per moment. */
    fun followPage(s: AudioPlayer.State?) {
        val own = ownPlayer(s) ?: return
        if (!own.playing || !replaySettings.followPage) return
        val moments = momentCache.getOrPut(own.recording.id) { runCatching { notebook.moments(own.recording.id) }.getOrDefault(emptyList()) }
        val page = AudioTimeline.followPage(moments, own.positionMs) ?: return
        if (page == followed) return
        followed = page
        if (page != controller.state.currentPage.id) controller.goToPageId(page)
    }

    /** Keeps the write-along clock on the player (AUD-06). */
    fun writeAlongTick(s: AudioPlayer.State?) {
        val rec = writeAlong ?: return
        val own = ownPlayer(s)
        if (own == null || own.recording.id != rec) {
            stopWriteAlong()
            return
        }
        runCatching { lib.updateWriteAlong(own.positionMs, own.playing, own.speed) }
    }

    // Managing recordings (AUD-06)

    fun startWriteAlong(rec: Recording) {
        load(rec, null, play = false)
        val pos = AudioPlayer.state.value?.positionMs ?: 0
        runCatching { lib.startWriteAlong(controller.notebookId, rec.id, pos) }
            .onSuccess {
                writeAlong = rec.id
                show(context.getString(R.string.audio_write_along_on))
            }
            .onFailure { show(context.getString(R.string.toast_edit_failed)) }
    }

    fun stopWriteAlong() {
        if (writeAlong == null) return
        writeAlong = null
        runCatching { lib.stopWriteAlong() }
    }

    fun rename(rec: Recording, title: String) {
        val t = title.trim().ifEmpty { return }
        runCatching { notebook.renameRecording(rec.id, t) }
            .onSuccess { AudioPlayer.renamed(it); reload() }
            .onFailure { show(context.getString(R.string.toast_edit_failed)) }
    }

    fun delete(rec: Recording, removeTimestamps: Boolean) {
        AudioPlayer.forget(rec.id)
        if (writeAlong == rec.id) stopWriteAlong()
        background({ lib.deleteRecording(controller.notebookId, rec.id, removeTimestamps) }) { result ->
            reload()
            // The page on screen lost its stamps; read them again.
            if (removeTimestamps) controller.remoteChanged()
            show(context.getString(if (result.isSuccess) R.string.audio_deleted else R.string.toast_edit_failed))
        }
    }

    fun import(uri: android.net.Uri) {
        show(context.getString(R.string.audio_importing))
        background({ AudioImport.import(context, lib, controller.notebookId, uri, settings.quality.bitrate) }) { result ->
            reload()
            result.onSuccess { rec ->
                selectedId = rec.id
                panelOpen = true
                show(context.getString(R.string.audio_imported, rec.title, time(rec.durationMs)))
            }.onFailure { show(context.getString(R.string.audio_import_failed, it.message ?: "")) }
        }
    }

    fun export(rec: Recording, uri: android.net.Uri) {
        val path = runCatching { notebook.audioPath(rec.id) }.getOrNull() ?: return
        background({ AudioImport.export(context, path, uri) }) { result ->
            show(context.getString(if (result.isSuccess) R.string.audio_exported else R.string.audio_not_on_device))
        }
    }

    /**
     * Export with transcript (owner-kept rows, flow 5, `5:transcript-export`): the recording and its transcript as
     * Markdown, shared together. Without a transcript the audio goes alone, and the message says so.
     */
    fun exportWithTranscript(rec: Recording) {
        val path = runCatching { notebook.audioPath(rec.id) }.getOrNull() ?: return
        background({
            val dir = java.io.File(context.cacheDir, "export/${System.nanoTime()}").apply { mkdirs() }
            val name = rec.title.replace(Regex("[\\\\/:*?\"<>|]"), " ").trim().ifEmpty { "Recording" }
            val audioFile = java.io.File(path).copyTo(java.io.File(dir, "$name.${rec.ext}"), overwrite = true)
            val transcript = speech?.let { lib ->
                runCatching {
                    val pause = org.inkstead.app.speech.SpeechPrefs(context).load().pauseMs
                    val text = lib.exportTranscript(org.inkstead.app.speech.audioLibraryPath(controller.notebookPath, rec), org.inkstead.app.speech.TranscriptFormat.Markdown, pause)
                    text.takeIf { it.isNotBlank() }?.let { java.io.File(dir, "$name.md").apply { writeText(it) } }
                }.getOrNull()
            }
            listOfNotNull(audioFile, transcript)
        }) { result ->
            val files = result.getOrNull()
            if (files.isNullOrEmpty()) {
                show(context.getString(R.string.audio_not_on_device))
                return@background
            }
            if (files.size == 1) show(context.getString(R.string.rec_no_transcript_yet))
            val uris = ArrayList(files.map { androidx.core.content.FileProvider.getUriForFile(context, context.packageName + ".files", it) })
            val send = android.content.Intent(android.content.Intent.ACTION_SEND_MULTIPLE)
                .setType("*/*")
                .putParcelableArrayListExtra(android.content.Intent.EXTRA_STREAM, uris)
                .addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
            runCatching {
                context.startActivity(android.content.Intent.createChooser(send, null).addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK))
            }
        }
    }

    fun nameMark(atMs: Long, label: String) {
        AudioRecorder.nameMark(atMs, label.trim())
    }

    private fun <T> background(work: () -> T, done: (Result<T>) -> Unit) {
        busy = true
        io.execute {
            val r = runCatching { work() }
            main.post {
                busy = false
                done(r)
            }
        }
    }

    // Last, so every field above exists when the recordings are first read.
    init {
        AudioPrefs.addListener(settingsListener)
        reload()
    }
}
