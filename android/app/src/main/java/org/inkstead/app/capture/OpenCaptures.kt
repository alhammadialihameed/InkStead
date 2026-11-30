// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.mutableStateListOf
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenTool
import java.io.File
import java.util.UUID
import kotlin.coroutines.resume

/** One capture that is open: what the screen shows ([page] or [text]), and what saves it. */
internal class OpenCapture(val page: OnePage?, val text: OneText?, val saves: NumberedSaves, private val writer: CaptureWriter) {
    /** Whether its note still holds just [written]. Reads files. */
    fun holdsJust(written: Written): Boolean = writer.holdsJust(written)
}

/**
 * The captures that are open, outside any screen. A screen that is made again goes on with the same one and reads no
 * note. Main thread, except where it says otherwise.
 */
internal object OpenCaptures {
    /** One save thread for all of them, for as long as the app runs, so closing a screen never stops a save. */
    private val saver by lazy { ExecutorSaveScheduler() }
    private val main = Handler(Looper.getMainLooper())
    private val onMain: (() -> Unit) -> Unit = { main.post(it) }

    /** What each limited screen shows, by its name for the locks. */
    private val shown = HashMap<String, Captured>()

    /**
     * Captures whose last save failed. They stay here, in memory, until a save works, also after their screen closed.
     * The app's window says so, and only after the unlock.
     */
    val unsaved = mutableStateListOf<Captured>()

    fun show(window: String, capture: Captured) {
        shown[window] = capture
    }

    fun shownIn(window: String): Captured? = shown[window]

    fun close(window: String) {
        shown.remove(window)
    }

    /** Opens [capture], or goes on with it when it's open. Null when it isn't new and empty: then nothing of it shows. */
    fun open(context: Context, capture: Captured, repository: InkRepository, via: String): OpenCapture? {
        capture.open?.let { return it }
        val notes = CaptureNotes(repository, via)
        val first = notes.openNew(capture.item) ?: return null
        val drafts = CaptureDrafts.of(context)
        val id = drafts.newId()
        val start = if (first.text != null) Written.Text(first.text) else Written.Ink(emptyList())
        capture.written = start
        val writer = CaptureWriter(first.target, notes::make) { item ->
            onMain {
                capture.item = item
                repository.changed()
            }
        }
        val saves = NumberedSaves(
            saver,
            write = { drafts.around(id, capture.written ?: start, writer::write) },
            onMain,
            onSaved = { all ->
                if (all) unsaved.remove(capture) else if (capture !in unsaved) unsaved.add(capture)
                // A screen that shows it does this when it goes.
                if (shown.values.none { it === capture }) repository.changed()
            },
        )
        fun changed(written: Written) {
            capture.written = written
            saves.changed()
        }
        val opened = if (first.text != null) {
            OpenCapture(null, OwnText(first.text) { changed(Written.Text(it)) }, saves, writer)
        } else {
            val style = PenDefaults.defaultStyle(PenTool.Ballpoint)
            val outline: (List<InkPoint>) -> FloatArray = { repository.core.strokeOutline(style, it) }
            OpenCapture(OwnPage(first.width, first.height, outline) { changed(Written.Ink(it)) }, null, saves, writer)
        }
        capture.open = opened
        return opened
    }

    /** Waits until everything that was written so far has been saved, or has failed to. */
    suspend fun awaitSaves(capture: Captured) {
        capture.open?.saves?.save()
        // One thread runs them in order, so this comes after that save.
        suspendCancellableCoroutine { done -> saver.schedule("after-${UUID.randomUUID()}", 0) { done.resume(Unit) } }
    }

    /** Tries again to save what couldn't be saved. */
    fun saveUnsaved() = unsaved.toList().forEach { it.open?.saves?.save() }
}

/**
 * Copies of what couldn't be saved, in private app storage, so it isn't lost when the app ends. They can't be made when
 * that storage fails too. A copy goes once its note is saved. Any thread.
 *
 * Copies from before a restart become new notes, next to whatever was saved earlier. If the app ends between saving
 * that note and removing the copy, it becomes a note twice.
 */
internal class CaptureDrafts(private val folder: File) {
    fun newId(): String = "$PROCESS-${UUID.randomUUID()}"

    /** Runs [write] for [written], and keeps or removes copy [id] depending on whether it worked. */
    fun around(id: String, written: Written, write: (Written) -> Unit) {
        try {
            write(written)
        } catch (e: Exception) {
            runCatching { put(id, written) }
            throw e
        }
        File(folder, id).delete()
    }

    private fun put(id: String, written: Written) {
        folder.mkdirs()
        val next = File(folder, "$id$NEW")
        next.writeText(encode(written))
        // The old copy stays until the new one is complete.
        check(next.renameTo(File(folder, id))) { "The copy couldn't be kept" }
    }

    /** The copies from before a restart. One that can't be read stays where it is. */
    fun fromBefore(process: String = PROCESS): List<Pair<String, Written>> = folder.list().orEmpty()
        .filter { !it.endsWith(NEW) && !it.startsWith(process) }
        .mapNotNull { id -> runCatching { id to decode(File(folder, id).readText()) }.getOrNull() }

    /** Makes the copies from before a restart into new notes with [make]. Each goes once its note is saved. */
    fun recover(process: String = PROCESS, make: (Written) -> NoteTarget) {
        synchronized(recovering) {
            for ((id, written) in fromBefore(process)) {
                runCatching {
                    make(written).write(written)
                    File(folder, id).delete()
                }
            }
        }
    }

    companion object {
        private const val NEW = ".new"
        private val recovering = Any()

        /** Names this run of the app. */
        val PROCESS: String = UUID.randomUUID().toString()

        fun of(context: Context) = CaptureDrafts(File(context.applicationContext.noBackupFilesDir, "captures"))

        fun encode(written: Written): String = when (written) {
            is Written.Text -> "text\n${written.text}"
            is Written.Ink -> "ink\n" + written.strokes.joinToString("\n") { stroke ->
                stroke.points.joinToString(";") { p -> listOf(p.x, p.y, p.pressure, p.altitude, p.azimuth, p.tMs).joinToString(",") }
            }
        }

        fun decode(copy: String): Written {
            val rest = copy.substringAfter('\n')
            return when (copy.substringBefore('\n')) {
                "text" -> Written.Text(rest)
                "ink" -> Written.Ink(
                    rest.split('\n').filter { it.isNotEmpty() }.map { line ->
                        val points = line.split(';').map { point ->
                            val n = point.split(',')
                            require(n.size == 6)
                            InkPoint(n[0].toFloat(), n[1].toFloat(), n[2].toFloat(), n[3].toFloat(), n[4].toFloat(), n[5].toInt())
                        }
                        // Its shape is only needed on the screen, where this never shows.
                        OwnStroke(points, FloatArray(0))
                    },
                )
                else -> throw IllegalArgumentException("Not a copy of a quick note")
            }
        }

        private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

        /** Makes notes of the copies from before a restart. It shows nothing. */
        fun recoverAll(context: Context, repository: InkRepository) {
            val drafts = of(context)
            scope.launch {
                if (drafts.fromBefore().isEmpty()) return@launch
                drafts.recover { written -> CaptureNotes(repository, "shortcut").make(written).second }
                launch(Dispatchers.Main) { repository.changed() }
            }
        }
    }
}
