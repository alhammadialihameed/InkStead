// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import java.net.URLEncoder
import org.inkstead.app.knowledge.KnowledgeRoutes

/**
 * Deep `inkstead://` links for library items (Flow 13: "Copy link to this item"). Pure URL
 * builders are tested directly on the JVM; [copy] puts the link on the Android clipboard.
 */
object ItemLink {
    /** Builds an `inkstead://` link for a library item at [path], optionally at [page] (1-based). */
    fun forPath(path: String, page: Int? = null): String {
        val encoded = URLEncoder.encode(path, "UTF-8").replace("+", "%20")
        val pagePart = page?.takeIf { it > 0 }?.let { "&page=$it" }.orEmpty()
        return "inkstead://open?path=$encoded$pagePart"
    }

    /** Builds an `inkstead://` link for a notebook by [notebookId] (or its [path] fallback). */
    fun forNotebook(notebookId: String?, path: String): String =
        if (!notebookId.isNullOrBlank()) KnowledgeRoutes.openNotebookLink(notebookId) else forPath(path)

    /** Copies [link] to the system clipboard. Returns true when copied. */
    fun copy(context: Context, link: String, label: String = "Inkstead link"): Boolean {
        val clipboard = context.getSystemService(ClipboardManager::class.java) ?: return false
        clipboard.setPrimaryClip(ClipData.newPlainText(label, link))
        return true
    }
}
