// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.cloudfolder

import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.io.File
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.SYNC_PLATFORM

/**
 * Where the library in a cloud folder is: the picked tree, the library folder inside it (empty
 * for the picked folder itself), the working copy in app storage, and the names the Library
 * location screen shows.
 */
data class LibraryLocation(
    val treeUri: String,
    val subfolder: String,
    val workingCopy: String,
    val name: String,
    /** The provider app's name, such as "Nextcloud"; null for this device's own storage. */
    val provider: String?,
)

/** The library location in the app's device settings (the "inkstead" preferences). */
class LibraryLocations(private val prefs: SharedPreferences) {
    var current: LibraryLocation?
        get() {
            val tree = prefs.getString(KEY_TREE, null) ?: return null
            val copy = prefs.getString(KEY_COPY, null) ?: return null
            return LibraryLocation(
                treeUri = tree,
                subfolder = prefs.getString(KEY_SUBFOLDER, null).orEmpty(),
                workingCopy = copy,
                name = prefs.getString(KEY_NAME, null).orEmpty(),
                provider = prefs.getString(KEY_PROVIDER, null),
            )
        }
        set(value) {
            val edit = prefs.edit()
            if (value == null) {
                listOf(KEY_TREE, KEY_SUBFOLDER, KEY_COPY, KEY_NAME, KEY_PROVIDER).forEach { edit.remove(it) }
            } else {
                edit.putString(KEY_TREE, value.treeUri)
                    .putString(KEY_SUBFOLDER, value.subfolder)
                    .putString(KEY_COPY, value.workingCopy)
                    .putString(KEY_NAME, value.name)
                    .putString(KEY_PROVIDER, value.provider)
            }
            edit.apply()
        }

    private companion object {
        const val KEY_TREE = "cloudFolderTree"
        const val KEY_SUBFOLDER = "cloudFolderSubfolder"
        const val KEY_COPY = "cloudFolderWorkingCopy"
        const val KEY_NAME = "cloudFolderName"
        const val KEY_PROVIDER = "cloudFolderProvider"
    }
}

/**
 * Keeps a library in a cloud folder in step with the picked folder (docs/cloud-folders.md,
 * "Android"). A mirror run ([FolderMirror]) happens when the library opens, when the app comes
 * to the foreground, every 60 seconds while it is in front, a few seconds after a change to the
 * library, and on "Check now". Runs happen one at a time, off the main thread. The state is
 * Compose state for the Library location screen; it changes on the main thread.
 */
object CloudFolderSync {
    private const val TAG = "InksteadCloudFolder"
    private const val PERIOD_MS = 60_000L
    private const val AFTER_CHANGE_MS = 4_000L
    private const val PREFS = "inkstead"
    private const val EXTERNAL_STORAGE = "com.android.externalstorage.documents"

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val mutex = Mutex()
    private val main = android.os.Handler(android.os.Looper.getMainLooper())

    private var app: Context? = null
    private var repository: InkRepository? = null
    private var locations: LibraryLocations? = null
    private var periodic: Job? = null
    private var soon: Job? = null
    private var foreground = false

    /** The library in a folder that is open, or null for the library on this device. */
    var location by mutableStateOf<LibraryLocation?>(null)
        private set

    var status by mutableStateOf(CloudFolderStatus.EMPTY)
        private set

    /** False once the permission or the folder is gone. */
    var reachable by mutableStateOf(true)
        private set

    /** True during a run started from "Check now", for its progress. */
    var checking by mutableStateOf(false)
        private set

    val state: FolderState get() = CloudFolderText.state(status, reachable)

    /** True when this build can open libraries in folders. */
    val available: Boolean get() = CloudFolderBridge.support != null

    /** Ties the mirror to [repository]. Main thread; safe to call again. */
    fun attach(context: Context, repository: InkRepository) {
        val app = context.applicationContext
        if (this.repository === repository) return
        this.app = app
        this.repository = repository
        locations = LibraryLocations(app.getSharedPreferences(PREFS, Context.MODE_PRIVATE))
        // Changes are reported on the main thread; posted again so a call from elsewhere is safe too.
        repository.onLibraryChange = { main.post { soon() } }
        refreshLocation()
        if (location != null) {
            scope.launch {
                // After the library is open, so the run does not wait on the open.
                withContext(Dispatchers.IO) {
                    runCatching { repository.library }
                    announce()
                }
                status = runCatching { withContext(Dispatchers.IO) { library()?.status() } }.getOrNull() ?: CloudFolderStatus.EMPTY
                run()
            }
        }
    }

    /** The app came to the foreground: a run now, then one every minute. */
    fun foreground() {
        foreground = true
        periodic?.cancel()
        periodic = scope.launch {
            while (true) {
                if (location != null) run()
                delay(PERIOD_MS)
            }
        }
    }

    /** The app went to the background: no more runs until it comes back. */
    fun background() {
        foreground = false
        periodic?.cancel()
        periodic = null
        soon?.cancel()
        soon = null
    }

    /** A run a few seconds after a change, once changes stop coming. */
    private fun soon() {
        if (location == null || !foreground) return
        soon?.cancel()
        soon = scope.launch {
            delay(AFTER_CHANGE_MS)
            run()
        }
    }

    /** "Check now": a mirror run, then a rescan. */
    suspend fun checkNow() {
        checking = true
        try {
            run()
        } finally {
            checking = false
        }
    }

    /** One mirror run; waits for a run that is going on. Main thread. */
    private suspend fun run() {
        val repository = repository ?: return
        val app = app ?: return
        val loc = location ?: return
        if (!repository.inCloudFolder) {
            // Another library (a joined or restored one) was opened since.
            location = null
            return
        }
        val result = mutex.withLock {
            runCatching {
                withContext(Dispatchers.IO) {
                    if (!repository.inCloudFolder || repository.libraryRoot != loc.workingCopy) return@withContext null
                    val lib = library() ?: return@withContext null
                    val tree = SafFolderTree(app, Uri.parse(loc.treeUri), loc.subfolder)
                    FolderMirror(tree, lib, File(loc.workingCopy), repository.defaultDeviceName).run()
                }
            }
        }
        result.onSuccess { r ->
            if (r == null) return
            reachable = true
            status = r.status
            if (r.failed > 0) Log.w(TAG, "${r.failed} of ${r.steps} mirror steps failed; they are tried again next time")
            if (r.steps > 0) repository.changed()
        }.onFailure { e ->
            if (e is FolderUnreachable) {
                reachable = false
            } else {
                Log.w(TAG, "Mirror run failed", e)
            }
        }
    }

    /**
     * Tells the folder this device's name and platform, so the other devices list it by name
     * (#176); the next run copies it to the folder. Blocks on disk: call it off the main thread.
     */
    private fun announce() {
        val repository = repository ?: return
        runCatching {
            library()?.takeIf { it.isCloudFolder }?.setDeviceInfo(repository.defaultDeviceName, SYNC_PLATFORM)
        }.onFailure { Log.w(TAG, "Could not write this device's name", it) }
    }

    private fun library(): CloudFolderLibrary? {
        val repository = repository ?: return null
        return CloudFolderBridge.support?.library(repository.library)
    }

    private fun refreshLocation() {
        location = if (repository?.inCloudFolder == true) locations?.current else null
        reachable = true
    }

    /**
     * Opens a library in the folder at [treeUri] from the picker: the folder itself, or with
     * [newName] a new folder of that name inside it. The folder's files are copied into a new
     * working copy, the library opens there, and the first run copies the rest.
     */
    suspend fun open(treeUri: Uri, newName: String?) {
        val app = app ?: return
        val repository = repository ?: return
        val support = CloudFolderBridge.support ?: return
        takePermission(app, treeUri)
        val picked = SafFolderTree(app, treeUri)
        val (subfolder, name) = withContext(Dispatchers.IO) {
            if (newName == null) {
                "" to (picked.folderName() ?: CloudFolderText.DEFAULT_NAME)
            } else {
                val base = CloudFolderText.safeName(newName.trim().ifEmpty { CloudFolderText.DEFAULT_NAME })
                val free = CloudFolderText.freeName(base) { !picked.isFree(it) }
                picked.makeFolder(free)
                free to free
            }
        }
        val tree = SafFolderTree(app, treeUri, subfolder)
        val root = File(app.filesDir, "libraries").apply { mkdirs() }
        val dir = File(root, CloudFolderText.freeName(CloudFolderText.safeName(name)) { File(root, it).exists() })
        var copied = emptyList<RemoteFile>()
        try {
            mutex.withLock {
                repository.openCloudFolder(
                    dir,
                    prepare = { copied = FolderMirror.clone(tree, dir) },
                    opened = { handle -> support.library(handle)?.let { FolderMirror.recordClone(it, copied) } },
                )
            }
        } catch (e: Throwable) {
            // Only the new working copy goes; the picked folder is not touched.
            withContext(Dispatchers.IO) { if (!repository.inCloudFolder || repository.libraryRoot != dir.absolutePath) dir.deleteRecursively() }
            throw e
        }
        val previous = locations?.current
        val loc = LibraryLocation(
            treeUri = treeUri.toString(),
            subfolder = subfolder,
            workingCopy = dir.absolutePath,
            name = name,
            provider = providerName(app, treeUri),
        )
        locations?.current = loc
        previous?.let { if (it.treeUri != loc.treeUri) releasePermission(app, Uri.parse(it.treeUri)) }
        location = loc
        reachable = true
        status = CloudFolderStatus.EMPTY
        withContext(Dispatchers.IO) { announce() }
        run()
    }

    /** "Pick it again": the same library, reached through the folder picked now. */
    suspend fun pickAgain(treeUri: Uri) {
        val app = app ?: return
        val old = location ?: return
        takePermission(app, treeUri)
        val loc = old.copy(treeUri = treeUri.toString(), subfolder = "", provider = providerName(app, treeUri))
        locations?.current = loc
        if (old.treeUri != loc.treeUri) releasePermission(app, Uri.parse(old.treeUri))
        location = loc
        reachable = true
        run()
    }

    /** "Use the library on this tablet": opens it again. Nothing is copied or deleted. */
    suspend fun useDeviceLibrary() {
        val app = app ?: return
        val repository = repository ?: return
        val old = location
        // Waits for a run that is going on, so it does not copy into a closed library.
        mutex.withLock { repository.openDeviceLibrary() }
        locations?.current = null
        old?.let { releasePermission(app, Uri.parse(it.treeUri)) }
        location = null
        status = CloudFolderStatus.EMPTY
        reachable = true
    }

    private fun takePermission(context: Context, uri: Uri) {
        context.contentResolver.takePersistableUriPermission(
            uri,
            Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
        )
    }

    private fun releasePermission(context: Context, uri: Uri) {
        runCatching {
            context.contentResolver.releasePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
        }
    }

    /** The name of the app behind the folder, such as "Nextcloud"; null for the device's own storage. */
    private fun providerName(context: Context, uri: Uri): String? {
        val authority = uri.authority ?: return null
        if (authority == EXTERNAL_STORAGE) return null
        return runCatching {
            val pm = context.packageManager
            @Suppress("DEPRECATION") // The flags overload needs API 33.
            pm.resolveContentProvider(authority, 0)?.loadLabel(pm)?.toString()
        }.getOrNull()?.takeIf { it.isNotBlank() }
    }
}
