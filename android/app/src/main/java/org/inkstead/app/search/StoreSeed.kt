// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.search

import android.content.Context
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeStyle
import org.json.JSONArray
import java.io.File

/** Kept on its own branch, never merged: seeds the store screenshot library from files/store-seed. */
object StoreSeed {
    fun seed(context: Context, library: InkLibraryHandle): Boolean {
        val dir = context.getExternalFilesDir("store-seed") ?: return false
        val nbFile = File(dir, "notebooks.json")
        val done = File(dir, "done")
        if (!nbFile.isFile) return false
        if (done.exists()) return true
        fun folder(path: String) {
            if (path.isEmpty()) return
            val parent = path.substringBeforeLast('/', "")
            folder(parent)
            runCatching { library.createFolder(parent, path.substringAfterLast('/')) }
        }
        File(dir, "files").walkTopDown().filter { it.isFile }.sortedBy { it.path }.forEach { f ->
            val rel = f.relativeTo(File(dir, "files")).parent ?: ""
            folder(rel)
            runCatching { library.importFile(f.absolutePath, rel) }.onFailure { android.util.Log.w("StoreSeed", "import ${f.name}", it) }
        }
        val nbs = JSONArray(nbFile.readText())
        for (i in 0 until nbs.length()) {
            val nb = nbs.getJSONObject(i)
            val parent = nb.getString("folder")
            folder(parent)
            val item = library.createNotebookIn(parent, nb.getString("title"))
            val notebook = library.openNotebook(item.notebookId ?: continue)
            val pages = nb.getJSONArray("pages")
            for (p in 0 until pages.length()) {
                val page = pages.getJSONObject(p)
                val template = page.getString("template")
                val existing = notebook.pages().getOrNull(p)
                val pageId = existing?.id ?: notebook.addPage(p, template).id
                if (existing != null) notebook.setTemplate(pageId, template)
                val handle = notebook.openPage(pageId)
                val strokes = page.getJSONArray("strokes")
                for (s in 0 until strokes.length()) {
                    val st = strokes.getJSONObject(s)
                    val style = StrokeStyle(PenTool.valueOf(st.getString("tool")), st.getString("color"), st.getDouble("width").toFloat())
                    val pts = st.getJSONArray("pts")
                    val points = (0 until pts.length()).map { k ->
                        val a = pts.getJSONArray(k)
                        InkPoint(a.getDouble(0).toFloat(), a.getDouble(1).toFloat(), a.getDouble(2).toFloat(), 1.2f, 0.8f, a.getInt(3))
                    }
                    handle.addStroke(style, points)
                }
                handle.save()
            }
        }
        done.writeText("ok")
        return true
    }
}
