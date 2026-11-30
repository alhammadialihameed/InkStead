// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

/** What the app lock asks of the repository: answers and a change of library wait for the unlock. */
interface LockGuard {
    val locked: Boolean

    /** Returns once the app is unlocked, at once when it isn't locked. */
    suspend fun awaitUnlock()

    /** The folder of a library that arrived while the app was locked. It opens after the unlock, also after a restart. */
    var waitingLibrary: String?
}

/** No app lock, for previews and tests. */
class NoLock : LockGuard {
    override val locked get() = false
    override suspend fun awaitUnlock() = Unit
    override var waitingLibrary: String? = null
}
