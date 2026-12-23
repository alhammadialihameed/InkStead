// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.io.File
import java.net.URI
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.backup.WebDavCredentials

/** A folder or file on a WebDAV server. */
data class ServerItem(val name: String, val isFolder: Boolean)

/** A note file below the chosen folder; [path] starts there. */
data class ServerFile(val path: String, val size: Long)

/** The core's reading of a WebDAV server for an import. Calls block: never on the main thread. */
interface ServerFiles {
    /** Checks the sign-in; the address of the folder that answered. */
    fun check(account: WebDavCredentials): String

    /** What is in the folder [path] ("" for the top), folders first. */
    fun folder(account: WebDavCredentials, path: String): List<ServerItem>

    /** Every file below [path] with one of [extensions]. */
    fun find(account: WebDavCredentials, path: String, extensions: List<String>): List<ServerFile>

    /** Copies [file] below [path] into [target], in the same folders. */
    fun fetch(account: WebDavCredentials, path: String, file: String, target: File)
}

/** The files of the chosen folder, copied to the device: [dir] has the folder's name. */
data class ServerCopy(val dir: File, val files: Int, val bytes: Long)

/**
 * Choosing another app's backup on a WebDAV server: sign in, go to the folder, and its note files
 * are copied to [root], where the import reads them like a picked folder. The account is kept in
 * memory only, until this is closed. State is read and changed on the main thread.
 */
class ServerImport(
    private val files: ServerFiles,
    private val root: File,
    private val scope: CoroutineScope,
    private val extensions: List<String>,
    private val io: CoroutineDispatcher = Dispatchers.IO,
    private val onReady: (ServerCopy) -> Unit,
) {
    enum class Work { SignIn, Folder, Search, Download }

    /** What runs now; null when the person can act. */
    var work by mutableStateOf<Work?>(null)
        private set
    var signedIn by mutableStateOf(false)
        private set

    /** The open folder, from the top. */
    var folder by mutableStateOf<List<String>>(emptyList())
        private set
    var items by mutableStateOf<List<ServerItem>>(emptyList())
        private set
    var progress by mutableStateOf(ImportProgress(0, 0))
        private set
    var problem by mutableStateOf<String?>(null)
        private set

    /** The core refused a plain http:// address (#877). */
    var needsHttps by mutableStateOf(false)
        private set

    /** The chosen folder has no note files of the app. */
    var foundNothing by mutableStateOf(false)
        private set

    /** How many of the note files could not be copied, when some could not; [problem] says why. */
    var missing by mutableStateOf<ImportProgress?>(null)
        private set

    /** What did come over while others are [missing]; null when nothing did. */
    var partial by mutableStateOf<ServerCopy?>(null)
        private set

    /** The server's name, for the top folder. */
    val host: String get() = account?.let { runCatching { URI(it.url).host }.getOrNull() }.orEmpty().trim('[', ']')

    private var account: WebDavCredentials? = null
    private var job: Job? = null

    /** The copy under way, kept after a failure so the next try goes on where it stopped. */
    private var copy: Pair<List<String>, File>? = null
    private var handedOver = false

    fun signIn(credentials: WebDavCredentials) = start(Work.SignIn) {
        val checked = credentials.copy(url = withContext(io) { files.check(credentials) })
        items = withContext(io) { files.folder(checked, "") }
        account = checked
        folder = emptyList()
        signedIn = true
    }

    fun open(name: String) = go(folder + name)

    fun up() {
        if (folder.isNotEmpty()) go(folder.dropLast(1))
    }

    private fun go(to: List<String>) = start(Work.Folder) {
        val account = account ?: return@start
        items = withContext(io) { files.folder(account, to.joinToString("/")) }
        folder = to
    }

    /** Copies the note files of the open folder and hands them over. */
    fun choose() = start(Work.Search) {
        val account = account ?: return@start
        val from = folder
        val path = from.joinToString("/")
        val found = withContext(io) { files.find(account, path, extensions) }
        if (found.isEmpty()) {
            foundNothing = true
            return@start
        }
        val dir = copy?.takeIf { it.first == from }?.second ?: withContext(io) {
            root.deleteRecursively()
            File(root, from.lastOrNull() ?: host.ifEmpty { "WebDAV" }).apply { mkdirs() }
        }
        copy = from to dir
        progress = ImportProgress(0, found.size)
        work = Work.Download
        val here = mutableListOf<ServerFile>()
        for ((i, file) in found.withIndex()) {
            try {
                // A file has its name only when all of it is there.
                withContext(io) { if (!File(dir, file.path).isFile) files.fetch(account, path, file.path, dir) }
                here += file
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                if (problem == null) problem = reason(e)
                // One file the server will not give is passed over; a server that has gone ends the copy.
                if (!answers(account, path)) break
            }
            progress = ImportProgress(i + 1, found.size)
        }
        val copied = ServerCopy(dir, here.size, here.sumOf { it.size })
        if (here.size == found.size) {
            handOver(copied)
        } else {
            missing = ImportProgress(found.size - here.size, found.size)
            partial = copied.takeIf { it.files > 0 }
        }
    }

    /** Hands over what did come over, without the [missing] files. */
    fun usePartial() {
        val copied = partial ?: return
        if (work == null) handOver(copied)
    }

    private fun handOver(copied: ServerCopy) {
        handedOver = true
        onReady(copied)
    }

    private suspend fun answers(account: WebDavCredentials, path: String): Boolean = try {
        withContext(io) { files.folder(account, path) }
        true
    } catch (e: CancellationException) {
        throw e
    } catch (e: Exception) {
        false
    }

    private fun reason(e: Exception): String = SyncErrors.clean(e.message) ?: e.toString()

    /** Stops and forgets the account; a copy that was not handed over is removed. */
    fun close() {
        val running = job
        job = null
        account = null
        running?.cancel()
        scope.launch {
            running?.join()
            if (!handedOver) withContext(io) { root.deleteRecursively() }
        }
    }

    private fun start(kind: Work, block: suspend CoroutineScope.() -> Unit) {
        if (work != null) return
        work = kind
        problem = null
        needsHttps = false
        foundNothing = false
        missing = null
        partial = null
        val step = scope.launch(start = CoroutineStart.LAZY) {
            try {
                block()
                ensureActive()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                needsHttps = e.isInsecureTransport()
                problem = reason(e)
            } finally {
                work = null
            }
        }
        // Known before it runs, so closing always finds it.
        job = step
        step.start()
    }
}
