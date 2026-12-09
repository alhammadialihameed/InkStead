// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.cloudfolder

import java.io.File
import java.io.IOException
import java.io.InputStream

/** The picked folder can't be reached: the permission was taken back or the folder is gone. */
class FolderUnreachable(message: String, cause: Throwable? = null) : IOException(message, cause)

/**
 * The picked folder, as the mirror needs it. SafFolderTree does it with DocumentsContract; tests
 * use a folder in memory. Paths are relative to the picked folder, with `/`. Every call blocks.
 * A call throws [FolderUnreachable] when the folder can't be reached at all, and another
 * [IOException] when only that one file failed.
 */
interface FolderTree {
    /** Every file and folder under the picked folder, recursively. */
    fun list(): List<RemoteFile>

    /** The file at [path] now, or null when it is gone. */
    fun stat(path: String): RemoteFile?

    fun read(path: String): InputStream

    /** Writes the file, making its folders first. Replaces a file that is there. */
    fun write(path: String, from: InputStream)

    /** Makes the folder and the folders above it. */
    fun makeFolder(path: String)

    /** Deletes the file or folder with everything in it. Nothing happens when it is gone. */
    fun delete(path: String)
}

/** What one mirror run did. */
data class MirrorResult(val steps: Int, val failed: Int, val status: CloudFolderStatus)

/**
 * One mirror run between the working copy at [root] and [tree] (docs/cloud-folders.md,
 * "Android"): list the tree, let the core plan, do each step and report it, then rescan. Call
 * it off the main thread, one run at a time.
 */
class FolderMirror(
    private val tree: FolderTree,
    private val library: CloudFolderLibrary,
    private val root: File,
    private val deviceName: String,
) {
    /**
     * Runs once. A step that fails is left out and planned again next time; the run goes on
     * with the others. Throws [FolderUnreachable] when the tree can't be reached.
     */
    /**
     * Only plans: lists the tree and asks the core what a run would do, without doing any step. Empty when the
     * working copy and the tree are the same as far as the core knows. Throws [FolderUnreachable] like [run].
     */
    fun plan(): List<MirrorStep> = library.mirrorPlan(tree.list(), deviceName)

    fun run(): MirrorResult {
        val remote = tree.list()
        val steps = library.mirrorPlan(remote, deviceName)
        var failed = 0
        for (step in steps) {
            try {
                perform(step)
            } catch (e: FolderUnreachable) {
                throw e
            } catch (e: IOException) {
                failed++
            } catch (e: SecurityException) {
                throw FolderUnreachable("no access to ${step.path}", e)
            }
        }
        val status = library.rescan()
        return MirrorResult(steps = steps.size, failed = failed, status = status)
    }

    private fun perform(step: MirrorStep) {
        when (step.action) {
            MirrorAction.Pull -> {
                pull(step.path)
                library.mirrorDone(step, tree.stat(step.path))
            }
            MirrorAction.Push -> {
                push(step.path)
                library.mirrorDone(step, tree.stat(step.path))
            }
            MirrorAction.DeleteHere -> {
                local(step.path).deleteRecursively()
                library.mirrorDone(step, null)
            }
            MirrorAction.DeleteThere -> {
                tree.delete(step.path)
                library.mirrorDone(step, null)
            }
            MirrorAction.MakeFolderHere -> {
                local(step.path).mkdirs()
                library.mirrorDone(step, null)
            }
            MirrorAction.MakeFolderThere -> {
                tree.makeFolder(step.path)
                library.mirrorDone(step, null)
            }
            MirrorAction.KeepBoth -> {
                val copy = step.copy ?: throw IOException("keep both without a copy name: ${step.path}")
                // This device's version under the conflict name, here and there; then theirs.
                local(step.path).copyTo(local(copy), overwrite = true)
                push(copy)
                pull(step.path)
                library.mirrorDone(step, tree.stat(step.path))
                library.mirrorDone(MirrorStep(MirrorAction.Push, copy), tree.stat(copy))
            }
        }
    }

    /** Copies the file from the tree into the working copy through a temporary file. */
    private fun pull(path: String) {
        val target = local(path)
        target.parentFile?.mkdirs()
        val tmp = File(target.parentFile, ".${target.name}$TMP_SUFFIX")
        try {
            tree.read(path).use { input -> tmp.outputStream().use { input.copyTo(it) } }
            if (!tmp.renameTo(target)) {
                target.delete()
                if (!tmp.renameTo(target)) throw IOException("could not replace $path")
            }
        } finally {
            tmp.delete()
        }
    }

    private fun push(path: String) {
        local(path).inputStream().use { tree.write(path, it) }
    }

    private fun local(path: String): File = localFile(root, path)

    companion object {
        /** The core skips files with this ending, so a pull cut off half way is never read. */
        const val TMP_SUFFIX = ".inkstead-tmp"

        /**
         * Fills an empty working copy from the tree before the library is opened there, so it
         * opens as the library that is in the folder (or as a new one when the folder has none).
         * Leaves out what the core never mirrors. Returns what was copied, for [recordClone].
         */
        fun clone(tree: FolderTree, root: File): List<RemoteFile> {
            // Only into a folder that is there and empty: a clone never writes over a working copy.
            val there = root.list() ?: throw IOException("the working copy folder isn't there: $root")
            if (there.isNotEmpty()) throw IOException("the working copy folder isn't empty: $root")
            val copied = ArrayList<RemoteFile>()
            for (item in tree.list().sortedBy { it.path }) {
                if (skipped(item.path)) continue
                val target = localFile(root, item.path)
                if (item.isDir) {
                    target.mkdirs()
                    copied += item
                    continue
                }
                target.parentFile?.mkdirs()
                // A new file only: never replaces one that is there.
                if (!target.createNewFile()) throw IOException("${item.path} is there already")
                tree.read(item.path).use { input -> target.outputStream().use { input.copyTo(it) } }
                copied += item
            }
            return copied
        }

        /** Tells the core that the files [clone] copied are the same on both sides. */
        fun recordClone(library: CloudFolderLibrary, copied: List<RemoteFile>) {
            for (item in copied) {
                if (item.isDir) {
                    library.mirrorDone(MirrorStep(MirrorAction.MakeFolderHere, item.path), null)
                } else {
                    library.mirrorDone(MirrorStep(MirrorAction.Pull, item.path), item)
                }
            }
        }

        /** Paths the core never mirrors: this device's own state, half-written files, stand-ins. */
        internal fun skipped(path: String): Boolean {
            val name = path.substringAfterLast('/')
            return path == ".inkstead/local" ||
                path.startsWith(".inkstead/local/") ||
                name.endsWith(TMP_SUFFIX) ||
                (name.startsWith('.') && name.endsWith(".icloud"))
        }

        /** The file for [path] inside [root]; a path that would leave it is refused. */
        internal fun localFile(root: File, path: String): File {
            val parts = path.split('/').filter { it.isNotEmpty() }
            if (parts.isEmpty() || parts.any { it == "." || it == ".." }) throw IOException("bad path: $path")
            return parts.fold(root) { dir, part -> File(dir, part) }
        }
    }
}
