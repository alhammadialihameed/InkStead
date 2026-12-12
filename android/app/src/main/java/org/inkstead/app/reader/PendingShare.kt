// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.inkstead.app.document.DocFiles
import org.json.JSONArray
import org.json.JSONObject

/** Incoming share payload from ACTION_SEND or ACTION_SEND_MULTIPLE (Flow 13: Save to / Add to a note). */
data class SharedPayload(
    val text: String? = null,
    val subject: String? = null,
    val url: String? = null,
    val uris: List<Uri> = emptyList(),
    val mimeType: String? = null,
) {
    val isEmpty: Boolean get() = text.isNullOrBlank() && url.isNullOrBlank() && uris.isEmpty()
}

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
    internal val openTypes = setOf("text/markdown", "text/plain", "application/epub+zip", "application/pdf")

    private const val PREFS = "inkstead-pending-share"
    private const val KEY = "links"
    private var queue: ShareQueue? = null

    var url by mutableStateOf<String?>(null)
        private set

    /** Incoming share payload awaiting "Save to" or "Add to a note…" in the app frame. */
    var payload by mutableStateOf<SharedPayload?>(null)
        private set

    fun consumePayload() {
        payload = null
    }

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

    /** Takes a share or a file opened from a content provider. */
    fun take(context: Context, intent: Intent?): Boolean {
        // Android may have matched a provider MIME type without setting Intent.type.
        val inferred = if (intent?.action == Intent.ACTION_VIEW && intent.type == null && intent.data?.scheme == "content") {
            runCatching { intent.resolveType(context) }.getOrNull()
        } else null
        val parsed = parseIntent(intent, inferred) ?: return false
        if (parsed.isEmpty) return false
        // Preserve existing URL queue persistence for pure web links too.
        if (parsed.url != null && parsed.uris.isEmpty()) {
            load(context)
        }
        payload = parsed
        return true
    }

    @Suppress("DEPRECATION")
    fun parseIntent(intent: Intent?, inferred: String? = null): SharedPayload? {
        if (intent == null) return null
        val action = intent.action
        if (action == Intent.ACTION_VIEW) {
            // Accept only file-provider attachments. Web, OAuth and inkstead:// links have their own handlers.
            val uri = intent.data ?: return null
            val type = intent.type ?: inferred ?: return null
            if (uri.scheme != "content" || uri.authority.isNullOrEmpty() || type !in openTypes) return null
            return SharedPayload(uris = listOf(uri), mimeType = type)
        }
        if (action != Intent.ACTION_SEND && action != Intent.ACTION_SEND_MULTIPLE) return null
        val text = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()?.takeIf { it.isNotEmpty() }
        val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT)?.trim()?.takeIf { it.isNotEmpty() }
        val url = text?.let { DocFiles.urlIn(it) }
        val uris: List<Uri> = when (action) {
            Intent.ACTION_SEND -> {
                val single = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM)
                }
                listOfNotNull(single)
            }
            Intent.ACTION_SEND_MULTIPLE -> {
                val list = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
                }
                list?.filterNotNull().orEmpty()
            }
            else -> emptyList()
        }
        return SharedPayload(
            text = text,
            subject = subject,
            url = url,
            uris = uris,
            mimeType = intent.type,
        ).takeUnless { it.isEmpty }
    }
}
