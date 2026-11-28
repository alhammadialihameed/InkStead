// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.backup

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlin.coroutines.coroutineContext
import org.inkstead.app.library.isInsecureTransport

/**
 * Nextcloud Login Flow v2 (SYN-19) on the app's side: the core starts the login, the browser
 * shows Nextcloud's own sign-in, and the app asks every few seconds whether access was granted.
 * The person never types a password into Inkstead; the app password the server hands over is
 * passed on once ([take]) and not kept here. The steps are passed in, so tests drive it without
 * a server or a browser.
 */
class NextcloudSignIn(
    private val begin: suspend (String) -> NextcloudStep,
    private val poll: suspend (NextcloudStep) -> WebDavCredentials?,
    private val open: suspend (String) -> Boolean,
    private val clock: () -> Long = System::currentTimeMillis,
) {
    sealed interface Phase {
        data object Idle : Phase
        data object Starting : Phase
        data object Browser : Phase
        data object Done : Phase
        /** [insecure]: the server is plain http:// outside the person's own network (#877). */
        data class Failed(val message: String?, val timedOut: Boolean = false, val insecure: Boolean = false) : Phase
    }

    var phase by mutableStateOf<Phase>(Phase.Idle)
        private set

    private var credentials: WebDavCredentials? = null
    private var step: NextcloudStep? = null
    private var startedMs = 0L
    private var generation = 0

    /** Starts a login and opens its page in the browser. */
    suspend fun start(server: String) {
        val mine = ++generation
        phase = Phase.Starting
        credentials = null
        step = null
        val result = runCatching { begin(server.trim()) }
        if (mine != generation) return
        val started = result.getOrElse {
            phase = Phase.Failed(BackupText.error(it.message), insecure = it.isInsecureTransport())
            return
        }
        step = started
        startedMs = clock()
        val opened = runCatching { open(started.loginUrl) }.getOrDefault(false)
        if (mine != generation) return
        if (!opened) {
            step = null
            phase = Phase.Failed(null)
            return
        }
        phase = Phase.Browser
    }

    /** One poll; true once the app password is here. */
    suspend fun tick(): Boolean {
        val current = step
        if (phase != Phase.Browser || current == null) return false
        if (clock() - startedMs >= TIMEOUT_MS) {
            step = null
            phase = Phase.Failed(null, timedOut = true)
            return false
        }
        val mine = generation
        val result = runCatching { poll(current) }
        if (mine != generation) return false
        val answer = result.getOrElse {
            step = null
            phase = Phase.Failed(BackupText.error(it.message), insecure = it.isInsecureTransport())
            return false
        } ?: return false
        step = null
        credentials = answer
        phase = Phase.Done
        return true
    }

    /** Polls until the person is done, gave up, or the time ran out. */
    suspend fun waitForAccess() {
        while (phase == Phase.Browser && coroutineContext.isActive) {
            delay(POLL_MS)
            tick()
        }
    }

    /** The person gave up; a late answer is dropped. */
    fun cancel() {
        generation++
        step = null
        phase = Phase.Idle
    }

    /** Hands the app password over once and forgets it. */
    fun take(): WebDavCredentials? {
        val c = credentials
        credentials = null
        if (phase == Phase.Done) phase = Phase.Idle
        return c
    }

    companion object {
        const val POLL_MS = 3_000L

        /** The server forgets the login after 20 minutes. */
        const val TIMEOUT_MS = 20 * 60_000L

        /** A Nextcloud address: something with a dot or a port, no spaces. */
        fun canStart(server: String): Boolean {
            val s = server.trim()
            return s.length > 3 && ('.' in s || ':' in s) && ' ' !in s
        }
    }
}
