// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.inkstead.app.document.DocFiles
import org.json.JSONArray
import org.json.JSONObject

/** A link shared to the app and when (epoch ms). */
data class SharedLink(val url: String, val atMs: Long)

/**
 * Links shared to the app, waiting in turn to be saved as a PDF (DOC-12). A queue kept on disk:
 * a link shared while the app is locked waits for the unlock, and a second share no longer
 * replaced the first, nor did the system ending the app in the meantime lose it. A link leaves the
 * disk only once its save has finished ([done]), and waits 10 minutes at most: an old share never
 * fetches a page days later.
 */
class ShareQueue(
    initial: List<SharedLink>,
    private val now: () -> Long = System::currentTimeMillis,
    private val store: (List<SharedLink>) -> Unit,
) {
    private val items = ArrayDeque(initial)
    /** The link being saved: the next waits for it. */
    private var claimed: String? = null

    /** The link whose turn it is; none while one is being saved. */
    val head: String? get() = if (claimed != null) null else items.firstOrNull { fresh(it) }?.url

    fun add(url: String) {
        val t = now()
        if (items.lastOrNull()?.url == url) {
            items[items.size - 1] = SharedLink(url, t)
        } else {
            items.addLast(SharedLink(url, t))
        }
        store(items.toList())
    }

    /**
     * Takes the link whose turn it is to save it: it stays on disk until [done], so the system
     * ending the app during the save loses nothing. Links too old to save go.
     */
    fun claim(): String? {
        if (claimed != null) return null
        if (items.removeAll { !fresh(it) }) store(items.toList())
        return items.firstOrNull()?.url?.also { claimed = it }
    }

    /** The save of [url] finished (saved or failed): it leaves the queue, and the next one's turn comes. */
    fun done(url: String) {
        if (claimed == url) claimed = null
        val i = items.indexOfFirst { it.url == url }
        if (i >= 0) {
            items.removeAt(i)
            store(items.toList())
        }
    }

    private fun fresh(link: SharedLink): Boolean {
        val age = now() - link.atMs
        return age in 0..MAX_AGE_MS
    }

    companion object {
        /** How long a shared link waits for the unlock. */
        const val MAX_AGE_MS = 10 * 60 * 1000L
    }
}

/** The app's share queue, with the link whose turn it is as Compose state. Main thread. */
object PendingShare {
    private const val PREFS = "inkstead-pending-share"
    private const val KEY = "links"
    private var queue: ShareQueue? = null

    var url by mutableStateOf<String?>(null)
        private set

    /** Reads the queue kept on disk (after the system ended the app, too). */
    fun load(context: Context) {
        if (queue != null) return
        val prefs = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        // An older version kept bare links under another key, without a time: they are dropped.
        prefs.edit().remove("urls").apply()
        val saved = runCatching { JSONArray(prefs.getString(KEY, "[]")) }.getOrDefault(JSONArray())
        val links = (0 until saved.length()).mapNotNull { i ->
            saved.optJSONObject(i)?.let { o -> o.optString("url").takeIf { it.isNotEmpty() }?.let { SharedLink(it, o.optLong("at")) } }
        }
        queue = ShareQueue(links) { items ->
            val json = JSONArray(items.map { JSONObject().put("url", it.url).put("at", it.atMs) })
            prefs.edit().putString(KEY, json.toString()).apply()
        }
        url = queue?.head
    }

    /**
     * The link whose turn it is, taken at once, so that only one screen saves it: a share can
     * start a second activity on top of the first, and both watch [url]. It stays on disk until
     * [done]. Main thread.
     */
    fun claim(): String? = queue?.claim().also { url = queue?.head }

    /** The save of [link] finished: the next one's turn comes. Main thread. */
    fun done(link: String) {
        queue?.done(link)
        url = queue?.head
    }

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
