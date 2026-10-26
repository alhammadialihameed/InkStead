// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.staticCompositionLocalOf
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.InkCore
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.NotebookInfo
import org.inkstead.app.ink.StubCore
import java.io.File
import java.util.concurrent.Executor

/**
 * The library on this device and the way into the editor. The library folder is
 * `files/Library` in the app's private storage; the device id lives in shared preferences.
 */
class InkRepository(
    val core: InkCore,
    private val libraryPath: String,
    private val deviceId: () -> String?,
    private val mainExecutor: Executor,
) {
    val library: InkLibraryHandle by lazy { core.openLibrary(libraryPath, deviceId()) }

    fun notebooks(): List<NotebookInfo> = library.listNotebooks()

    fun createNotebook(title: String): NotebookInfo = library.createNotebook(title)

    /** Opens the editor for a notebook. Call [EditorController.close] when done. */
    fun openEditor(notebookId: String): EditorController {
        val saver = ExecutorSaveScheduler()
        val controller = EditorController(core, library, library.openNotebook(notebookId), saver, mainExecutor)
        return controller
    }

    companion object {
        private const val PREFS = "inkstead"
        private const val KEY_DEVICE_ID = "deviceId"

        fun forApp(context: Context): InkRepository {
            val app = context.applicationContext
            val core = CoreBridge.core
            val folder = File(app.filesDir, "Library").apply { mkdirs() }
            val prefs = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val handler = Handler(Looper.getMainLooper())
            return InkRepository(
                core = core,
                libraryPath = folder.absolutePath,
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
            return InkRepository(StubCore(), "memory", { null }, { handler.post(it) })
        }
    }
}

/** The repository for the running app. Null in previews, which then use [InkRepository.inMemory]. */
val LocalInkRepository = staticCompositionLocalOf<InkRepository?> { null }
