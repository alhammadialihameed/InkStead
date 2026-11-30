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

/** Why a shared link wasn't kept. */
enum class ShareProblem {
    /** [ShareQueue.MAX_LINKS] links wait already. */
    Full,

    /** Longer than [ShareQueue.MAX_URL]. */
    TooLong,

    /** It waited longer than [ShareQueue.MAX_AGE_MS]. */
    TooOld,
}

/** A link shared to the app and when (epoch ms). */
data class SharedLink(val url: String, val atMs: Long)

/**
 * Links shared to the app, waiting in turn to be saved as a PDF (DOC-12). A queue kept on disk:
 * a link shared while the app is locked waits for the unlock, and a second share no longer
 * replaced the first, nor did the system ending the app in the meantime lose it. A link leaves the
 * disk only once its save has finished ([done]), and waits 10 minutes at most: an old share never
 * fetches a page days later. At most [MAX_LINKS] wait. A new one beyond that is refused, and
 * none that waits is dropped for it.
 */
class ShareQueue(
    initial: List<SharedLink>,
    private val now: () -> Long = System::currentTimeMillis,
    private val store: (List<SharedLink>) -> Unit,
) {
    private val items = ArrayDeque(initial)
    /** The link being saved: the next waits for it. */
    private var claimed: SharedLink? = null

    /** The link whose turn it is; none while one is being saved. */
    val head: String? get() = if (claimed != null) null else items.firstOrNull { fresh(it) }?.url

    /** Keeps [url], or says why not. */
    fun add(url: String): ShareProblem? {
        val t = now()
        if (url.length > MAX_URL) return ShareProblem.TooLong
        // One that is too old never holds up a new one; [dropOld] reports it.
        if (items.lastOrNull()?.url != url && items.count { fresh(it) } >= MAX_LINKS) return ShareProblem.Full
        if (items.lastOrNull()?.url == url) {
            items[items.size - 1] = SharedLink(url, t)
        } else {
            items.addLast(SharedLink(url, t))
        }
        store(items.toList())
        return null
    }

    /** Removes the links that waited too long, except one being saved now. Returns how many. */
    fun dropOld(): Int {
        val old = items.filter { !fresh(it) && it != claimed }
        if (old.isEmpty()) return 0
        items.removeAll(old.toSet())
        store(items.toList())
        return old.size
    }

    /**
     * Takes the link whose turn it is to save it: it stays on disk until [done], so the system
     * ending the app during the save loses nothing. Links too old to save wait for [dropOld].
     */
    fun claim(): String? {
        if (claimed != null) return null
        return items.firstOrNull { fresh(it) }?.also { claimed = it }?.url
    }

    /** The save of [url] finished (saved or failed): it leaves the queue, and the next one's turn comes. */
    fun done(url: String) {
        // The one that was being saved, not an older copy of the same link.
        val i = items.indexOf(claimed).takeIf { it >= 0 && claimed?.url == url } ?: items.indexOfFirst { it.url == url }
        if (claimed?.url == url) claimed = null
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

        /** How many links wait at once, and how long one may be. */
        const val MAX_LINKS = 20
        const val MAX_URL = 8_192
    }
}

/** The app's share queue, with the link whose turn it is as Compose state. Main thread. */
object PendingShare {
    private const val PREFS = "inkstead-pending-share"
    private const val KEY = "links"
    private const val KEY_PROBLEM = "problem"
    private var queue: ShareQueue? = null
    private var saveProblem: (ShareProblem?) -> Unit = {}

    /** The last shared link that wasn't kept, until [takeProblem]; on disk too. */
    var problem by mutableStateOf<ShareProblem?>(null)
        private set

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
        saveProblem = { p -> prefs.edit().apply { if (p == null) remove(KEY_PROBLEM) else putString(KEY_PROBLEM, p.name) }.apply() }
        problem = prefs.getString(KEY_PROBLEM, null)?.let { name -> ShareProblem.entries.firstOrNull { it.name == name } }
        url = queue?.head
    }

    /** Removes the links that waited too long and keeps that as the [problem] to tell. Main thread. */
    fun dropOld() {
        if ((queue?.dropOld() ?: 0) > 0) note(ShareProblem.TooOld)
        url = queue?.head
    }

    /** The [problem] to tell the person, once. Main thread, and only after the unlock. */
    fun takeProblem(): ShareProblem? = problem.also { if (it != null) note(null) }

    private fun note(what: ShareProblem?) {
        problem = what
        saveProblem(what)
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
        queue?.add(link)?.let(::note)
        url = queue?.head
        return true
    }
}
