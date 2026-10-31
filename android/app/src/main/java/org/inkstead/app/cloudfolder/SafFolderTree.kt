// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.cloudfolder

import android.content.ContentResolver
import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import java.io.FileNotFoundException
import java.io.IOException
import java.io.InputStream
import java.util.concurrent.ConcurrentHashMap

/**
 * A folder picked with ACTION_OPEN_DOCUMENT_TREE, read and written through DocumentsContract.
 * Android gives no file path for it, hence the working copy (docs/cloud-folders.md, "Android").
 * With [subfolder] the library is that folder inside the picked one (New library in a folder):
 * the permission covers the picked folder, so the tree stays the picked one and paths get the
 * subfolder in front.
 */
class SafFolderTree(context: Context, private val treeUri: Uri, private val subfolder: String = "") : FolderTree {
    private val resolver: ContentResolver = context.applicationContext.contentResolver

    /** Document ids by path, from the last listing and lookups since; checked again when they fail. */
    private val ids = ConcurrentHashMap<String, String>()

    private val rootId: String = DocumentsContract.getTreeDocumentId(treeUri)

    private class Doc(val id: String, val name: String, val isDir: Boolean, val size: Long, val modifiedMs: Long)

    override fun list(): List<RemoteFile> = guard("list") {
        checkAccess()
        ids.clear()
        val start = if (subfolder.isEmpty()) rootId else find(subfolder)?.takeIf { it.isDir }?.id
            ?: throw FolderUnreachable("the folder is gone")
        val out = ArrayList<RemoteFile>()
        val pending = ArrayDeque<Pair<String, String>>()
        pending += "" to start
        while (pending.isNotEmpty()) {
            val (dir, id) = pending.removeFirst()
            val children = children(id) ?: if (dir.isEmpty()) throw FolderUnreachable("the folder is gone") else continue
            for (child in children) {
                val path = if (dir.isEmpty()) child.name else "$dir/${child.name}"
                ids[full(path)] = child.id
                out += RemoteFile(path, child.isDir, if (child.isDir) 0 else child.size, child.modifiedMs)
                if (child.isDir) pending += path to child.id
            }
        }
        out
    }

    override fun stat(path: String): RemoteFile? = guard(path) {
        val doc = find(full(path)) ?: return@guard null
        RemoteFile(path, doc.isDir, if (doc.isDir) 0 else doc.size, doc.modifiedMs)
    }

    override fun read(path: String): InputStream = guard(path) {
        val doc = find(full(path)) ?: throw FileNotFoundException(path)
        resolver.openInputStream(uriOf(doc.id)) ?: throw IOException("could not read $path")
    }

    override fun write(path: String, from: InputStream): Unit = guard(path) {
        val at = full(path)
        val existing = find(at)
        val id = if (existing != null && !existing.isDir) {
            existing.id
        } else {
            if (existing != null) delete(path)
            val parent = makeFolders(at.substringBeforeLast('/', ""))
            val uri = DocumentsContract.createDocument(resolver, uriOf(parent), MIME_FILE, at.substringAfterLast('/'))
                ?: throw IOException("could not make $path")
            // A provider that took the name already makes "name (1)"; it is used as it is.
            DocumentsContract.getDocumentId(uri).also { ids[at] = it }
        }
        // "wt" empties the file first; some providers only know "w", which then replaces it.
        val out = runCatching { resolver.openOutputStream(uriOf(id), "wt") }.getOrNull()
            ?: resolver.openOutputStream(uriOf(id), "w")
            ?: throw IOException("could not write $path")
        from.use { input -> out.use { input.copyTo(it) } }
        Unit
    }

    override fun makeFolder(path: String) = guard(path) {
        makeFolders(full(path))
        Unit
    }

    override fun delete(path: String): Unit = guard(path) {
        val at = full(path)
        val doc = find(at) ?: return@guard
        if (!DocumentsContract.deleteDocument(resolver, uriOf(doc.id))) throw IOException("could not delete $path")
        val prefix = "$at/"
        ids.keys.removeAll { it == at || it.startsWith(prefix) }
    }

    /** True when the folder has nothing in it with this name yet. */
    fun isFree(name: String): Boolean = guard(name) { find(full(name)) == null }

    /** The library folder's own name, for the Library location screen. */
    fun folderName(): String? = runCatching {
        if (subfolder.isNotEmpty()) subfolder.substringAfterLast('/') else query(uriOf(rootId))?.name
    }.getOrNull()

    /** [path] from the picked folder. */
    private fun full(path: String): String {
        val p = path.trim('/')
        return if (subfolder.isEmpty()) p else if (p.isEmpty()) subfolder else "$subfolder/$p"
    }

    /** The id of the folder at [path], made with the folders above it when missing. */
    private fun makeFolders(path: String): String {
        var id = rootId
        var at = ""
        for (part in path.split('/').filter { it.isNotEmpty() }) {
            at = if (at.isEmpty()) part else "$at/$part"
            val existing = find(at)
            id = if (existing != null && existing.isDir) {
                existing.id
            } else {
                val uri = DocumentsContract.createDocument(resolver, uriOf(id), Document.MIME_TYPE_DIR, part)
                    ?: throw IOException("could not make $at")
                DocumentsContract.getDocumentId(uri).also { ids[at] = it }
            }
        }
        return id
    }

    /** The document at [path], or null when it is not there. */
    private fun find(path: String): Doc? {
        ids[path]?.let { id -> query(uriOf(id))?.let { return it } }
        ids.remove(path)
        var id = rootId
        var at = ""
        var doc: Doc? = null
        for (part in path.split('/').filter { it.isNotEmpty() }) {
            at = if (at.isEmpty()) part else "$at/$part"
            doc = children(id)?.firstOrNull { it.name == part } ?: return null
            ids[at] = doc.id
            id = doc.id
        }
        return doc
    }

    private fun uriOf(id: String): Uri = DocumentsContract.buildDocumentUriUsingTree(treeUri, id)

    private fun children(id: String): List<Doc>? {
        val uri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, id)
        val cursor = try {
            resolver.query(uri, COLUMNS, null, null, null)
        } catch (e: FileNotFoundException) {
            return null
        } catch (e: IllegalArgumentException) {
            return null
        } ?: return null
        return cursor.use { c ->
            val out = ArrayList<Doc>(c.count)
            while (c.moveToNext()) out += c.doc()
            out
        }
    }

    private fun query(uri: Uri): Doc? {
        val cursor = try {
            resolver.query(uri, COLUMNS, null, null, null)
        } catch (e: FileNotFoundException) {
            return null
        } catch (e: IllegalArgumentException) {
            return null
        } ?: return null
        return cursor.use { c -> if (c.moveToFirst()) c.doc() else null }
    }

    private fun android.database.Cursor.doc(): Doc = Doc(
        id = getString(0),
        name = getString(1) ?: "",
        isDir = getString(2) == Document.MIME_TYPE_DIR,
        size = if (isNull(3)) 0 else getLong(3),
        modifiedMs = if (isNull(4)) 0 else getLong(4),
    )

    /** The permission to the tree must still be there; otherwise the folder can't be reached. */
    private fun checkAccess() {
        val granted = resolver.persistedUriPermissions.any { it.uri == treeUri && it.isReadPermission && it.isWritePermission }
        if (!granted) throw FolderUnreachable("no permission for the folder")
    }

    /** A missing permission becomes [FolderUnreachable]; other failures stay per file. */
    private inline fun <T> guard(what: String, block: () -> T): T =
        try {
            block()
        } catch (e: SecurityException) {
            throw FolderUnreachable("no access: $what", e)
        } catch (e: IOException) {
            throw e
        } catch (e: UnsupportedOperationException) {
            throw IOException("not supported here: $what", e)
        } catch (e: IllegalStateException) {
            throw IOException("failed: $what", e)
        } catch (e: IllegalArgumentException) {
            throw IOException("failed: $what", e)
        }

    companion object {
        private const val MIME_FILE = "application/octet-stream"
        private val COLUMNS = arrayOf(
            Document.COLUMN_DOCUMENT_ID,
            Document.COLUMN_DISPLAY_NAME,
            Document.COLUMN_MIME_TYPE,
            Document.COLUMN_SIZE,
            Document.COLUMN_LAST_MODIFIED,
        )
    }
}
