// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.sync

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import org.inkstead.app.library.TransportText

/**
 * The OAuth redirect from the browser, on its way from [OAuthRedirectActivity] to the screen
 * that started signing in. Holds at most one URL until that screen takes it.
 */
object OAuthRedirects {
    private val latest = MutableStateFlow<String?>(null)

    val urls: StateFlow<String?> get() = latest

    /** Keeps [url] when it is a sign-in redirect. Returns whether it was one. */
    fun deliver(url: String?): Boolean {
        if (!TransportText.isOAuthRedirect(url)) return false
        latest.value = url
        return true
    }

    /** Takes the waiting redirect, so it is handled once. */
    fun take(): String? {
        while (true) {
            val url = latest.value ?: return null
            if (latest.compareAndSet(url, null)) return url
        }
    }
}

/**
 * The redirect of a OneNote sign-in (`org.inkstead.app://onenote?...`, ORG-19), on its way from
 * [OAuthRedirectActivity] to the import sheet. Holds at most one URL until the sheet takes it.
 */
object OneNoteRedirects {
    private val latest = MutableStateFlow<String?>(null)

    val urls: StateFlow<String?> get() = latest

    fun deliver(url: String?): Boolean {
        if (!org.inkstead.app.library.OneNoteConfig.isRedirect(url)) return false
        latest.value = url
        return true
    }

    fun take(): String? {
        while (true) {
            val url = latest.value ?: return null
            if (latest.compareAndSet(url, null)) return url
        }
    }
}

/**
 * Routes an incoming custom-scheme redirect from [OAuthRedirectActivity] to OneNote import or
 * cloud sync, never both. Returns whether either channel accepted [url].
 */
internal fun routeOAuthRedirect(url: String?): Boolean =
    OneNoteRedirects.deliver(url) || OAuthRedirects.deliver(url)
