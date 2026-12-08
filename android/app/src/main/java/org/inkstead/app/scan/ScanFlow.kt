// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import android.content.Context
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import org.inkstead.app.ink.EditorController
import java.io.File

/** The screens of one scan (flow 10). The system scanner, when there is one, runs over them as its own activity. */
enum class ScanScreen {
    /** Waiting for the system scanner's result. */
    Scanner,

    /** "Start a scan" (C2): only before Inkstead's own camera first asks for the camera. */
    Start,

    /** Inkstead's own camera (Capture A4). */
    Camera,

    /** Camera access is off (Result A4). */
    Denied,

    /** Review scan (Review A1). */
    Review,
}

/**
 * One scan from start to save: the pages and what the review, crop and save sheet hold. Lives
 * on the main thread; pictures are read and written in [dir] off it.
 */
class ScanFlow(
    val origin: ScanOrigin,
    val dir: File,
    /** The open notebook the pages go into, for a scan started in a notebook. */
    val notebook: EditorController? = null,
    /** True when the system scanner is used; false for Inkstead's own camera. */
    var system: Boolean,
    /** Capture mode preference (Automatic or Manual). */
    initialCaptureMode: ScanCaptureMode = ScanCaptureMode.Automatic,
) {
    /** Starts waiting; the host moves on to the scanner, the camera or Camera access is off. */
    var screen by mutableStateOf(ScanScreen.Scanner)
    var pages by mutableStateOf<List<ScanPage>>(emptyList())
    var selected by mutableIntStateOf(0)

    /** The page being taken again, or -1 while new pages are added. */
    var retake by mutableIntStateOf(-1)

    /** The corners while the crop editor is open; null when it is closed. */
    var draft by mutableStateOf<ScanQuad?>(null)
    var saveOpen by mutableStateOf(false)
    var discardOpen by mutableStateOf(false)
    var saving by mutableStateOf(false)
    /** Error message shown in Save scan when saving fails, offering Pick another folder. */
    var saveError by mutableStateOf<String?>(null)

    /** Inkstead's camera: capture mode, flash (one toggle, C6: off means no flash), filter and grid. */
    var captureMode by mutableStateOf(initialCaptureMode)
    var flash by mutableStateOf(Flash.Off)
    var cameraFilter by mutableStateOf(ScanFilter.Original)
    var grid by mutableStateOf(false)

    private var nextId = 1L

    fun newId(): Long = nextId++

    val selectedPage: ScanPage? get() = pages.getOrNull(selected)

    /** Adds photos taken or scanned; in retake mode the first replaces the page being retaken. */
    fun add(photos: List<ScanPage>) {
        if (photos.isEmpty()) return
        val r = retake
        if (r >= 0 && r < pages.size) {
            pages = ScanPages.retake(pages, r, photos.first())
            selected = r
            retake = -1
        } else {
            val start = pages.size
            pages = pages + photos.map { if (system) it else it.copy(filter = cameraFilter) }
            selected = start
        }
    }

    fun update(transform: (ScanPage) -> ScanPage) {
        val i = selected
        if (i !in pages.indices) return
        pages = pages.mapIndexed { j, p -> if (j == i) transform(p) else p }
    }

    fun move(from: Int, to: Int) {
        if (from !in pages.indices || to !in pages.indices) return
        val keep = pages.getOrNull(selected)?.id
        pages = ScanPages.move(pages, from, to)
        selected = pages.indexOfFirst { it.id == keep }.coerceAtLeast(0)
    }

    /** The pages and selection before the last delete, for Undo; the picture files stay until [clear]. */
    private var beforeDelete: Pair<List<ScanPage>, Int>? = null

    fun delete() {
        val i = selected
        if (i !in pages.indices) return
        beforeDelete = pages to i
        val count = pages.size
        pages = ScanPages.delete(pages, i)
        selected = ScanPages.selectionAfterDelete(i, count)
    }

    /** Puts the last deleted page back where it was (the snackbar's Undo). */
    fun undoDelete() {
        val (before, i) = beforeDelete ?: return
        beforeDelete = null
        pages = before
        selected = i
    }

    /** Copies picked or scanned pictures into the scan as pages. Not on the main thread. */
    fun importPhotos(context: Context, uris: List<Uri>): List<ScanPage> =
        uris.mapNotNull { uri -> ScanImages.importPhoto(context, uri, dir, synchronized(this) { newId() }) }

    /** Throws the pictures away (Discard, or after saving). */
    fun clear() {
        dir.deleteRecursively()
    }

    /** The bytes of all photos, for "4 pages, 2.4 MB". */
    fun photoBytes(): Long = pages.sumOf { File(it.file).length() }

    enum class Flash { On, Off }
}

/** Persistent scan capture mode preference (Automatic vs Manual). */
object ScanCapturePrefs {
    const val KEY = "scan.captureMode"
    private const val PREFS = "inkstead"

    fun load(context: Context): ScanCaptureMode =
        load(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE))

    fun save(context: Context, mode: ScanCaptureMode) =
        save(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE), mode)

    fun load(prefs: android.content.SharedPreferences): ScanCaptureMode =
        ScanCaptureMode.fromStored(prefs.getString(KEY, null))

    fun save(prefs: android.content.SharedPreferences, mode: ScanCaptureMode) {
        prefs.edit().putString(KEY, mode.stored).apply()
    }
}

/** A raw shot can arrive after the scan directory has been discarded. */
internal fun scanShotFile(cacheDir: File): File =
    File(File(cacheDir, "scan-shots").apply { mkdirs() }, "shot-${System.nanoTime()}.jpg")

/** Starts a scan; null where the app frame has none (previews, tests of single screens). */
fun interface ScanLauncher {
    fun start(origin: ScanOrigin, notebook: EditorController?)
}

val LocalScan = staticCompositionLocalOf<ScanLauncher?> { null }

/**
 * A test and debug hook: pictures to start a scan with, straight in Review, as if they had just
 * been scanned (the emulator has no paper to point at). Set before the app frame starts.
 */
object ScanSamples {
    @Volatile
    var pending: List<File>? = null

    /** Takes the pending pictures once. */
    fun take(): List<File>? = synchronized(this) { pending.also { pending = null } }

    /** Pictures the next scan started from the app (a notebook's Insert menu) gets instead of the camera. */
    @Volatile
    var next: List<File>? = null

    fun takeNext(): List<File>? = synchronized(this) { next.also { next = null } }

    /** Debug builds: use Inkstead's own camera even where there is a system scanner. */
    @Volatile
    var ownCamera: Boolean = false
}
