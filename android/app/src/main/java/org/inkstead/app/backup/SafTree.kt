// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.backup

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import java.io.File

/**
 * A backup folder picked with ACTION_OPEN_DOCUMENT_TREE (SYN-19): a folder on the tablet, a USB
 * drive, or a cloud app's folder that offers one. The app keeps the permission
 * (takePersistableUriPermission) so scheduled backups in the background reach it too.
 */
class SafTree(private val context: Context) : TreeStore {
    private val resolver get() = context.contentResolver

    private fun treeDoc(tree: String): Pair<Uri, String> {
        val uri = Uri.parse(tree)
        return uri to DocumentsContract.getTreeDocumentId(uri)
    }

    /** Name to document id, right in the tree. */
    private fun children(tree: String): Map<String, String> {
        val (uri, docId) = treeDoc(tree)
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(uri, docId)
        val out = HashMap<String, String>()
        resolver.query(
            children,
            arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_DISPLAY_NAME),
            null,
            null,
            null,
        )?.use { c ->
            while (c.moveToNext()) {
                val id = c.getString(0)
                val name = c.getString(1)
                if (id == null || name == null) throw IllegalStateException("The backup folder returned a file without an ID or name.")
                out[name] = id
            }
        } ?: throw IllegalStateException("The backup folder can't be reached.")
        return out
    }

    private fun docUri(tree: String, id: String): Uri = DocumentsContract.buildDocumentUriUsingTree(Uri.parse(tree), id)

    override fun list(tree: String): List<String> = children(tree).keys.toList()

    override fun docs(tree: String): TreeDocs = object : TreeDocs {
        override fun children(): Map<String, String> = this@SafTree.children(tree)

        override fun create(name: String): Pair<String, String?>? {
            val (uri, docId) = treeDoc(tree)
            val parent = DocumentsContract.buildDocumentUriUsingTree(uri, docId)
            // A neutral type, so no provider adds an extension of its own.
            val created = DocumentsContract.createDocument(resolver, parent, "application/octet-stream", name) ?: return null
            val id = DocumentsContract.getDocumentId(created)
            // The name the provider really gave it: some answer a taken name with "name (1)".
            return createdTreeDocument(id) {
                resolver.query(created, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)
                    ?.use { c -> if (c.moveToFirst()) c.getString(0) else null }
            }
        }

        override fun write(id: String, file: File) {
            resolver.openOutputStream(docUri(tree, id), "w")?.use { out -> file.inputStream().use { it.copyTo(out) } }
                ?: throw IllegalStateException("The backup folder does not take new files.")
        }

        override fun delete(id: String): Boolean = DocumentsContract.deleteDocument(resolver, docUri(tree, id))

        override fun rename(id: String, name: String): Boolean =
            DocumentsContract.renameDocument(resolver, docUri(tree, id), name) != null
    }

    override fun copyOut(tree: String, name: String, dest: File): Boolean {
        val id = children(tree)[name] ?: return false
        resolver.openInputStream(docUri(tree, id))?.use { input -> dest.outputStream().use { input.copyTo(it) } } ?: return false
        return true
    }

    companion object {
        /** The folder's name as the picker showed it. */
        fun label(context: Context, tree: Uri): String {
            val doc = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
            return runCatching {
                context.contentResolver.query(doc, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)
                    ?.use { c -> if (c.moveToFirst()) c.getString(0) else null }
            }.getOrNull() ?: tree.lastPathSegment?.substringAfterLast(':')?.substringAfterLast('/').orEmpty()
        }
    }
}
