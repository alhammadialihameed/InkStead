// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.inkstead.app.document.DocFiles
import org.json.JSONArray

/**
 * Links shared to the app, waiting in turn to be saved as a PDF (DOC-12). A queue kept on disk:
 * a link shared while the app is locked waits for the unlock, and a second share no longer
 * replaced the first, nor did the system ending the app in the meantime lose it.
 */
class ShareQueue(initial: List<String>, private val store: (List<String>) -> Unit) {
    private val items = ArrayDeque(initial)

    /** The link whose turn it is. */
    val head: String? get() = items.firstOrNull()

    fun add(url: String) {
        if (items.lastOrNull() == url) return
        items.addLast(url)
        store(items.toList())
    }

    /** Takes the link whose turn it is; the next one's turn comes. */
    fun claim(): String? = items.removeFirstOrNull()?.also { store(items.toList()) }
}

/** The app's share queue, with the link whose turn it is as Compose state. Main thread. */
object PendingShare {
    private const val PREFS = "inkstead-pending-share"
    private const val KEY = "urls"
    private var queue: ShareQueue? = null

    var url by mutableStateOf<String?>(null)
        private set

    /** Reads the queue kept on disk (after the system ended the app, too). */
    fun load(context: Context) {
        if (queue != null) return
        val prefs = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val saved = runCatching { JSONArray(prefs.getString(KEY, "[]")) }.getOrDefault(JSONArray())
        queue = ShareQueue((0 until saved.length()).map { saved.getString(it) }) { items ->
            prefs.edit().putString(KEY, JSONArray(items).toString()).apply()
        }
        url = queue?.head
    }

    /**
     * The link whose turn it is, taken at once, so that only one screen saves it: a share can
     * start a second activity on top of the first, and both watch [url]. The next one's turn
     * comes. Main thread.
     */
    fun claim(): String? = queue?.claim().also { url = queue?.head }

    /** Takes the first web link from a share intent into the queue; false when there is none. */
    fun take(context: Context, intent: Intent?): Boolean {
        if (intent?.action != Intent.ACTION_SEND) return false
        val text = intent.getStringExtra(Intent.EXTRA_TEXT) ?: return false
        val link = DocFiles.urlIn(text) ?: return false
        load(context)
        queue?.add(link)
        url = queue?.head
        return true
    }
}
