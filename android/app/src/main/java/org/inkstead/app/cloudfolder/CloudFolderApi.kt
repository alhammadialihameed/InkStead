// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.cloudfolder

import java.util.WeakHashMap
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.ink.InkLibraryHandle

/*
 * Libraries in cloud folders (M8), as in docs/cloud-folders.md, "Android". The library lives in a
 * working copy in app storage, opened in cloud folder mode, and FolderMirror copies changes
 * between it and the folder picked with the Storage Access Framework. The app's copy of the
 * core's types, like SyncTypes: NativeCloudFolder maps them to the bindings. No Android imports,
 * so the logic is tested on the JVM.
 */

/** A file or folder in the picked folder. [path] is relative to it, with `/`. */
data class RemoteFile(val path: String, val isDir: Boolean, val size: Long, val modifiedMs: Long)

enum class MirrorAction {
    /** Copy the file from the picked folder to the working copy. */
    Pull,

    /** Copy the file from the working copy to the picked folder. */
    Push,

    /** Delete the file or folder in the working copy. */
    DeleteHere,

    /** Delete the file or folder in the picked folder. */
    DeleteThere,
    MakeFolderThere,
    MakeFolderHere,

    /**
     * Changed on both sides: copy the working copy's file to [MirrorStep.copy] here and there, pull
     * [MirrorStep.path], then report the step and the copy as a [Push].
     */
    KeepBoth,
}

/** One step of a mirror run, in the order the core gives them. */
data class MirrorStep(val action: MirrorAction, val path: String, val copy: String? = null)

/** Items not on this device yet (the provider still has to bring them) and items that wait to settle. */
data class CloudFolderStatus(val notLocal: List<String> = emptyList(), val waiting: List<String> = emptyList()) {
    companion object {
        val EMPTY = CloudFolderStatus()
    }
}

/** The cloud folder calls on one open library. Every call can block on disk: call them off the main thread. */
interface CloudFolderLibrary {
    /** True when the library was opened in cloud folder mode. */
    val isCloudFolder: Boolean

    /** Reads what came in: other devices' log records, then the files. */
    fun rescan(): CloudFolderStatus

    /** The status as of the last scan. */
    fun status(): CloudFolderStatus

    /** Plans a mirror run from a listing of the picked folder. */
    fun mirrorPlan(remote: List<RemoteFile>, deviceName: String): List<MirrorStep>

    /** Records a step that was done; [remote] is the file in the picked folder now, null when gone or a folder. */
    fun mirrorDone(step: MirrorStep, remote: RemoteFile?)
}

/** The cloud folder side of the core. */
interface CloudFolderSupport {
    /** Opens (or makes) the library in [path] in cloud folder mode. */
    fun open(path: String, appDataDir: String, deviceId: String?): InkLibraryHandle

    /** The calls for [library], or null when it is not a library of this core. */
    fun library(library: InkLibraryHandle): CloudFolderLibrary?
}

/**
 * Picks the cloud folder side of the core like BackupBridge does: the adapter in
 * src/nativecloudfolder when it was compiled and the library loads, the stub with the stub core,
 * and none when the native core is older than M8 (Settings then has no Library location row).
 */
object CloudFolderBridge {
    internal const val NATIVE_CLASS = "org.inkstead.app.core.NativeCloudFolder"

    val support: CloudFolderSupport? by lazy {
        load(NATIVE_CLASS) ?: if (CoreBridge.core.isNative) null else StubCloudFolder()
    }

    internal fun load(className: String): CloudFolderSupport? =
        try {
            Class.forName(className).getField("INSTANCE").get(null) as CloudFolderSupport
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }
}

/**
 * The stub core's cloud folders: libraries open in memory, so nothing is mirrored. The plan
 * pulls what the picked folder has that this library has not seen yet and remembers it, which
 * is enough to try the Library location screen without a native core.
 */
class StubCloudFolder(private val opener: (String) -> InkLibraryHandle = { CoreBridge.core.openLibrary(it, null) }) : CloudFolderSupport {
    private val libraries = WeakHashMap<InkLibraryHandle, StubLibrary>()

    override fun open(path: String, appDataDir: String, deviceId: String?): InkLibraryHandle =
        opener(path).also { synchronized(libraries) { libraries[it] = StubLibrary() } }

    override fun library(library: InkLibraryHandle): CloudFolderLibrary? =
        synchronized(libraries) { libraries.getOrPut(library) { StubLibrary(isCloudFolder = false) } }

    private class StubLibrary(override val isCloudFolder: Boolean = true) : CloudFolderLibrary {
        private val known = HashMap<String, RemoteFile>()

        override fun rescan(): CloudFolderStatus = CloudFolderStatus.EMPTY

        override fun status(): CloudFolderStatus = CloudFolderStatus.EMPTY

        @Synchronized
        override fun mirrorPlan(remote: List<RemoteFile>, deviceName: String): List<MirrorStep> =
            remote.filter { !it.isDir && known[it.path] != it }.map { MirrorStep(MirrorAction.Pull, it.path) }

        @Synchronized
        override fun mirrorDone(step: MirrorStep, remote: RemoteFile?) {
            if (remote != null) known[step.path] = remote else known.remove(step.path)
        }
    }
}

/** What the Library location screen says about a library in a folder. */
sealed interface FolderState {
    data object UpToDate : FolderState

    /** Files the provider has not brought to this device yet. */
    data class Waiting(val count: Int) : FolderState

    /** Changes that wait to settle before they are read. */
    data class Checking(val count: Int) : FolderState

    /** The permission is gone or the folder is: "Inkstead can't reach this folder any more." */
    data object Unreachable : FolderState
}

/** Pure helpers for the Library location screen. */
object CloudFolderText {
    fun state(status: CloudFolderStatus, reachable: Boolean): FolderState = when {
        !reachable -> FolderState.Unreachable
        status.notLocal.isNotEmpty() -> FolderState.Waiting(status.notLocal.size)
        status.waiting.isNotEmpty() -> FolderState.Checking(status.waiting.size)
        else -> FolderState.UpToDate
    }

    /** A folder name for the working copy: no separators or control characters, never empty. */
    fun safeName(name: String): String {
        val cleaned = name.map { c -> if (c == '/' || c == '\\' || c == ':' || c.isISOControl()) '_' else c }
            .joinToString("").trim().trim('.')
        return cleaned.ifEmpty { DEFAULT_NAME }.take(MAX_NAME)
    }

    /**
     * Makes a new, empty folder for [base] in [root] and returns it: "Name", "Name 2" and so on. A name counts as free
     * only when this call's own `mkdir` of it worked, so a folder that is there already is never returned. Two calls
     * at the same time get two different folders. A `mkdir` that fails while nothing is at that name (full storage,
     * no permission) stops at once with an [java.io.IOException]; so does running out of [MAX_TRIES] names.
     */
    fun makeFreeFolder(root: java.io.File, base: String): java.io.File {
        for (n in 1..MAX_TRIES) {
            val folder = java.io.File(root, if (n == 1) base else "$base $n")
            if (folder.mkdir()) return folder
            if (!folder.exists()) throw java.io.IOException("can't make a folder in ${root.path}")
        }
        throw java.io.IOException("no free folder name for $base")
    }

    /** "Inkstead", "Inkstead 2", ...: the first name [taken] says is free, within [MAX_TRIES] names, or it throws. */
    fun freeName(base: String, taken: (String) -> Boolean): String {
        for (n in 1..MAX_TRIES) {
            val name = if (n == 1) base else "$base $n"
            if (!taken(name)) return name
        }
        throw java.io.IOException("no free folder name for $base")
    }

    /** How many names ("Name", "Name 2", ...) are tried before it gives up. */
    const val MAX_TRIES = 1000

    /** The name a new library in a folder gets when the field is left empty. */
    const val DEFAULT_NAME = "Inkstead"
    private const val MAX_NAME = 100
}
