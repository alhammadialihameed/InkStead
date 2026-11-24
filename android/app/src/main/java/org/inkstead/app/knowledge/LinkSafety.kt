// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

/**
 * What an inkstead:// link may do. The links come from anywhere (a web page, another app, Google
 * Assistant), so each one is checked here first; pure, so the JVM tests run it.
 */
object LinkSafety {
    enum class Step {
        /** Follow it now. */
        Follow,

        /** Ask the person first. */
        Confirm,

        /** Wait until the app is unlocked, then check again. */
        AfterUnlock,
    }

    /** Today's rule: every link is followed. */
    fun step(link: KnowledgeRoutes.Link, appLocked: Boolean, capturesWhileLocked: Boolean): Step = Step.Follow
}
