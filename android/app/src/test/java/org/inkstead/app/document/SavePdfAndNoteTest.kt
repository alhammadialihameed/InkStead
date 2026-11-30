// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Web page: Also save as a Markdown note (owner-kept rows, flow 4). */
class SavePdfAndNoteTest {
    @Test
    fun theNoteComesAfterThePdf() = runBlocking {
        val done = mutableListOf<String>()
        val saved = savePdfAndNote({ done += "pdf"; "Page.pdf" }, { done += "note" })
        assertEquals("Page.pdf", saved)
        assertEquals(listOf("pdf", "note"), done)
    }

    @Test
    fun withoutTheCheckThereIsOnlyThePdf() = runBlocking {
        assertEquals("Page.pdf", savePdfAndNote({ "Page.pdf" }, null))
    }

    @Test
    fun thePdfIsKeptWhenTheNoteFails() = runBlocking {
        assertEquals("Page.pdf", savePdfAndNote({ "Page.pdf" }, { error("no readable part") }))
    }

    @Test
    fun withoutAPdfThereIsNoNoteEither() = runBlocking {
        var noted = false
        val result = runCatching { savePdfAndNote<String>({ error("offline") }, { noted = true }) }
        assertTrue(result.isFailure)
        assertEquals(false, noted)
    }
}
