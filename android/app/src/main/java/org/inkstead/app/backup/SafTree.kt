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
            while (c.moveToNext()) out[c.getString(1)] = c.getString(0)
        } ?: throw IllegalStateException("The backup folder can't be reached.")
        return out
    }

    private fun docUri(tree: String, id: String): Uri = DocumentsContract.buildDocumentUriUsingTree(Uri.parse(tree), id)

    override fun list(tree: String): List<String> = children(tree).keys.toList()

    override fun copyIn(tree: String, file: File, name: String) {
        children(tree)[name]?.let { DocumentsContract.deleteDocument(resolver, docUri(tree, it)) }
        val (uri, docId) = treeDoc(tree)
        val parent = DocumentsContract.buildDocumentUriUsingTree(uri, docId)
        // A neutral type, so no provider adds an extension of its own.
        val created = DocumentsContract.createDocument(resolver, parent, "application/octet-stream", name)
            ?: throw IllegalStateException("The backup folder does not take new files.")
        try {
            resolver.openOutputStream(created, "w")?.use { out -> file.inputStream().use { it.copyTo(out) } }
                ?: throw IllegalStateException("The backup folder does not take new files.")
        } catch (e: Exception) {
            runCatching { DocumentsContract.deleteDocument(resolver, created) }
            throw e
        }
    }

    override fun copyOut(tree: String, name: String, dest: File): Boolean {
        val id = children(tree)[name] ?: return false
        resolver.openInputStream(docUri(tree, id))?.use { input -> dest.outputStream().use { input.copyTo(it) } } ?: return false
        return true
    }

    override fun delete(tree: String, name: String) {
        children(tree)[name]?.let { DocumentsContract.deleteDocument(resolver, docUri(tree, it)) }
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
