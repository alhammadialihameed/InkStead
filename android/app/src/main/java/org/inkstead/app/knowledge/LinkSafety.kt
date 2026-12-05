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

    /**
     * Nothing runs while the app is locked, except a blank quick note when quick capture while locked
     * is on. A link that writes text from the link or starts the microphone asks first; one that
     * only shows something is followed.
     */
    fun step(link: KnowledgeRoutes.Link, appLocked: Boolean, capturesWhileLocked: Boolean): Step = when {
        appLocked && !(link is KnowledgeRoutes.Link.Capture && capturesWhileLocked) -> Step.AfterUnlock
        link is KnowledgeRoutes.Link.NewNote || link is KnowledgeRoutes.Link.AddToNote ||
            link is KnowledgeRoutes.Link.AddTask || link == KnowledgeRoutes.Link.Record -> Step.Confirm
        else -> Step.Follow
    }

    /**
     * The item a new window was asked for ("Open in new window"). MainActivity is exported, so the path can come from
     * any app: it becomes the inkstead://open link for it, with that link's checks. Null when no such link can be made.
     */
    fun window(path: String?): KnowledgeRoutes.Link.Open? =
        path?.let { KnowledgeRoutes.parseLink(KnowledgeRoutes.openLink(it)) } as? KnowledgeRoutes.Link.Open

    /**
     * A link shared from another app (DOC-12): saving it fetches the page and writes a PDF into
     * Web/, and any app can share. It waits while the app is locked, like a link.
     */
    fun share(appLocked: Boolean): Step = if (appLocked) Step.AfterUnlock else Step.Follow
}
