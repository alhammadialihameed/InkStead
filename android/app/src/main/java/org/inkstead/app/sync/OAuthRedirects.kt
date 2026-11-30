// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.sync

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import org.inkstead.app.library.LinkQuery
import org.inkstead.app.library.OneNoteConfig
import org.inkstead.app.library.TransportText

/**
 * Sign-in redirects from the browser, on their way from [OAuthRedirectActivity] to the screen that
 * started signing in. Any app or web page can send one, so a redirect counts only for the sign-in
 * whose `state` it carries ([take]). Any other changes nothing, and the sign-in keeps waiting. The
 * core checks the state again.
 */
open class SignInRedirects(private val isRedirect: (String?) -> Boolean) {
    private val waiting = MutableStateFlow<List<String>>(emptyList())

    /** Changes when a redirect arrives or is taken. */
    val urls: StateFlow<List<String>> get() = waiting

    @Volatile
    private var expected: String? = null

    /**
     * A sign-in with [state] started: from now on only its redirect is kept. After the system
     * ended the app none is expected yet, so the last [MAX_WAITING] are kept until a screen asks.
     */
    fun expect(state: String) {
        expected = state
        waiting.update { list -> list.filter { stateOf(it) == state } }
    }

    /** The sign-in finished or was cancelled. Only that one, so a newer one isn't stopped. */
    fun forget(state: String) {
        if (expected != state) return
        expected = null
        waiting.value = emptyList()
    }

    /** Keeps [url] when a sign-in may be waiting for it. Returns whether it was a sign-in redirect at all. */
    fun deliver(url: String?): Boolean {
        if (url == null || !isRedirect(url)) return false
        val state = if (url.length <= LinkQuery.MAX_LENGTH) stateOf(url) else null
        val wanted = expected
        if (state != null && (wanted == null || state == wanted)) {
            waiting.update { (it - url + url).takeLast(MAX_WAITING) }
        }
        return true
    }

    /** Takes the redirect of the sign-in with [state], so it is handled once. Any other stays out of it. */
    fun take(state: String): String? {
        while (true) {
            val list = waiting.value
            val url = list.firstOrNull { stateOf(it) == state } ?: return null
            if (waiting.compareAndSet(list, emptyList())) return url
        }
    }

    private fun stateOf(url: String): String? = TransportText.queryParam(url, "state")?.takeIf { it.isNotEmpty() }

    companion object {
        const val MAX_WAITING = 20
    }
}

/** Redirects of the cloud sign-ins (SYN-29). */
object OAuthRedirects : SignInRedirects(TransportText::isOAuthRedirect)

/** Redirects of a OneNote sign-in (`org.inkstead.app://onenote?...`, ORG-19), for the import sheet. */
object OneNoteRedirects : SignInRedirects(OneNoteConfig::isRedirect)
