// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.knowledge.KnowledgeRoutes.Link
import org.inkstead.app.knowledge.LinkSafety.Step
import org.inkstead.app.ui.Place
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Security review of ORG-20: inkstead:// links can come from a web page, so nothing runs while the
 * app is locked, nothing is written without the person, and no link starts the microphone.
 */
class LinkSafetyTest {
    private fun step(uri: String, locked: Boolean = false, capturesWhileLocked: Boolean = false): Step =
        LinkSafety.step(KnowledgeRoutes.parseLink(uri)!!, locked, capturesWhileLocked)

    @Test
    fun aSharedPageWaitsWhileTheAppIsLocked() {
        // Any app can share a link; saving it fetches the page and writes into the library.
        assertEquals(Step.AfterUnlock, LinkSafety.share(appLocked = true))
        assertEquals(Step.Follow, LinkSafety.share(appLocked = false))
    }

    @Test
    fun aWindowsItemIsALinkLikeAnyOther() {
        // MainActivity is exported: the path of "Open in new window" can come from any app.
        for (path in listOf("Cells.md", "School/Lab 4 & 5+6.pdf", "مختبر/ملاحظة.md", "a?line=3")) {
            val link = LinkSafety.window(path)
            assertEquals(Link.Open(path, null), link)
            assertEquals(Step.AfterUnlock, LinkSafety.step(link!!, appLocked = true, capturesWhileLocked = true))
            assertEquals(Step.Follow, LinkSafety.step(link, appLocked = false, capturesWhileLocked = false))
        }
        assertEquals(null, LinkSafety.window(null))
        assertEquals(null, LinkSafety.window(""))
    }

    @Test
    fun linksThatWriteAskFirst() {
        assertEquals(Step.Confirm, step("inkstead://assistant/new?text=Buy%20milk"))
        assertEquals(Step.Confirm, step("inkstead://assistant/add?path=Diary.md&text=hello"))
        assertEquals(Step.Confirm, step("inkstead://assistant/task?text=Call%20Ana"))
    }

    @Test
    fun aNotebookHandoffKeepsItsIdAndWaitsForAppUnlock() {
        val id = "b-capture"
        val uri = KnowledgeRoutes.openNotebookLink(id)
        assertEquals(Link.OpenNotebook(id), KnowledgeRoutes.parseLink(uri))
        assertEquals(Step.AfterUnlock, step(uri, locked = true, capturesWhileLocked = true))
        assertEquals(Step.Follow, step(uri))
    }

    @Test
    fun aLinkNeverStartsTheMicrophoneByItself() {
        assertEquals(Step.Confirm, step("inkstead://assistant/record"))
    }

    @Test
    fun linksThatOnlyShowAreFollowed() {
        assertEquals(Step.Follow, step("inkstead://assistant/find?q=cells"))
        assertEquals(Step.Follow, step("inkstead://assistant/open?path=Cells.md"))
        assertEquals(Step.Follow, step("inkstead://daily"))
        // A blank note from the widget or a shortcut carries nothing from the link.
        assertEquals(Step.Follow, step("inkstead://capture?kind=note&via=widget"))
        assertEquals(Link.Go(Place.Tasks), KnowledgeRoutes.parseLink("inkstead://assistant/tasks"))
    }

    @Test
    fun nothingRunsWhileTheAppIsLocked() {
        for (uri in listOf(
            "inkstead://assistant/open?path=Cells.md", "inkstead://assistant/add?path=Diary.md&text=x",
            "inkstead://assistant/record", "inkstead://daily", "inkstead://assistant/find?q=x",
        )) {
            assertEquals(uri, Step.AfterUnlock, step(uri, locked = true, capturesWhileLocked = true))
        }
        // Quick capture keeps its own setting: a blank note while locked only when it allows that.
        assertEquals(Step.Follow, step("inkstead://capture?kind=note&via=widget", locked = true, capturesWhileLocked = true))
        assertEquals(Step.AfterUnlock, step("inkstead://capture?kind=note&via=widget", locked = true, capturesWhileLocked = false))
    }
}
