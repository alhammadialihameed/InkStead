// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

/**
 * The one place that answers a device that asks to be added (WindowsWaitForTheLockTest checks
 * that), whichever way it came: the server, the local network or a cloud folder.
 */
object PairingAnswers {
    enum class Result {
        /** The answer went to the request the person saw. */
        Sent,

        /** The app is locked: nothing was answered, and the request keeps waiting. */
        Locked,

        /** The request the person saw is gone, or another took its place: nothing was answered. */
        Gone,
    }

    /**
     * Answers [seen], the request the person saw. Both checks run on the thread that answers, right
     * before the answer. A tap made before the lock whose turn comes after it changes nothing.
     *
     * The core's answer has no request id, so it could still go to a request that takes [seen]'s
     * place between the check and the call, or that has the same name, platform and code. Only an
     * id in the core can rule that out.
     */
    fun answer(sync: LibrarySync, seen: PairingRequest, accept: Boolean, locked: () -> Boolean): Result {
        if (sync.pairingRequest() != seen) return Result.Gone
        if (locked()) return Result.Locked
        sync.answerPairing(accept)
        return Result.Sent
    }
}
