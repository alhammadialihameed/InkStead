// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.InkCore
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.NotebookInfo
import org.inkstead.app.ink.StubCore
import org.inkstead.app.library.IndexStatus
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.NoteSession
import java.io.File
import java.util.concurrent.Executor

/**
 * The library on this device and the way into the editors. The library folder is
 * `files/Library` in the app's private storage, the search index `no_backup/index` (never inside
 * the library), and the device id lives in shared preferences.
 *
 * Screens read through [io], which runs on a background thread, and call [changed] after they
 * change the library so that every list reloads.
 */
class InkRepository(
    val core: InkCore,
    private val libraryPath: String,
    private val indexPath: String?,
    private val deviceId: () -> String?,
    private val mainExecutor: Executor,
) {
    val library: InkLibraryHandle by lazy { core.openLibrary(libraryPath, deviceId()) }

    /** Bumped after every change to the library; lists use it as a key to reload. */
    var revision by mutableIntStateOf(0)
        private set

    /** The search index, or null before [prepare] has run. */
    var indexStatus by mutableStateOf<IndexStatus?>(null)
        private set

    fun changed() {
        revision++
    }

    /** Runs [block] on a background thread. Calls into the core can block on disk. */
    suspend fun <T> io(block: InkLibraryHandle.() -> T): T = withContext(Dispatchers.IO) { library.block() }

    /**
     * Purges the trash (30 days, ORG-05), attaches the index and brings it up to date. Called
     * when the app opens and again when it comes back to the foreground.
     */
    suspend fun prepare(firstTime: Boolean) {
        val status = runCatching {
            io {
                if (firstTime) {
                    purgeTrash(TRASH_RETENTION_DAYS)
                    if (indexPath != null) attachIndex(indexPath)
                }
                reindex()
            }
        }.getOrNull()
        indexStatus = status
        changed()
    }

    /** The full path of a library item on disk, for images and imports. Null for the stub. */
    fun fileOf(path: String): File? = if (core.isNative) File(libraryPath, path) else null

    val libraryRoot: String get() = libraryPath

    fun notebooks(): List<NotebookInfo> = library.listNotebooks()

    fun createNotebook(title: String): NotebookInfo = library.createNotebook(title)

    /** Opens the editor for a notebook. Call [EditorController.close] when done. */
    fun openEditor(notebookId: String): EditorController {
        val saver = ExecutorSaveScheduler()
        val controller = EditorController(core, library, library.openNotebook(notebookId), saver, mainExecutor)
        return controller
    }

    /** Opens a Markdown note. Flush and shut down the returned scheduler when the editor closes. */
    fun openNote(path: String, onSaveFailed: (Throwable) -> Unit): Pair<NoteSession, ExecutorSaveScheduler> {
        val saver = ExecutorSaveScheduler()
        val session = NoteSession(library.openNote(path), saver, onSaveFailed = { e -> mainExecutor.execute { onSaveFailed(e) } })
        return session to saver
    }

    /** The folder a note lives in, for the context line and new notes made from links. */
    fun folderOf(path: String): String = LibraryPaths.parentOf(path)

    companion object {
        private const val PREFS = "inkstead"
        private const val KEY_DEVICE_ID = "deviceId"
        const val TRASH_RETENTION_DAYS = 30

        fun forApp(context: Context): InkRepository {
            val app = context.applicationContext
            val core = CoreBridge.core
            val folder = File(app.filesDir, "Library").apply { mkdirs() }
            val index = File(app.noBackupFilesDir, "index").apply { mkdirs() }
            val prefs = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val handler = Handler(Looper.getMainLooper())
            return InkRepository(
                core = core,
                libraryPath = folder.absolutePath,
                indexPath = index.absolutePath,
                deviceId = {
                    // The stub has no files and no real device ids; never store one of its ids.
                    if (!core.isNative) {
                        null
                    } else {
                        prefs.getString(KEY_DEVICE_ID, null) ?: core.newDeviceId().also {
                            prefs.edit().putString(KEY_DEVICE_ID, it).apply()
                        }
                    }
                },
                mainExecutor = { handler.post(it) },
            )
        }

        /** An empty in-memory library, for previews and UI tests. */
        fun inMemory(): InkRepository {
            val handler = Handler(Looper.getMainLooper())
            return InkRepository(StubCore(), "memory", null, { null }, { handler.post(it) })
        }
    }
}

/** The repository for the running app. Null in previews, which then use [InkRepository.inMemory]. */
val LocalInkRepository = staticCompositionLocalOf<InkRepository?> { null }
