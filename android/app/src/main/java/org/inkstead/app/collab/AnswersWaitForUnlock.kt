// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.collab

/** An answer given while the app is locked: nothing was sent, and the request keeps waiting. */
class AppLockedException : IllegalStateException()

/**
 * The app's only way to a shared library's service ([rememberCollabService]): someone's request to
 * join is never answered while the app is locked. The check runs on the thread that answers, right
 * before the call. The request's id ties the answer to the request the person saw.
 */
class AnswersWaitForUnlock(private val service: CollabService, private val locked: () -> Boolean) : CollabService by service {
    override fun answerJoinRequest(id: String, accept: Boolean) {
        if (locked()) throw AppLockedException()
        service.answerJoinRequest(id, accept)
    }
}
