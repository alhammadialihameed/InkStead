// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import org.inkstead.app.R
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.StubCore
import org.inkstead.app.listen.ListenVoice
import org.junit.Assert.*
import org.junit.Test

class BookToolsTest {
    @Test fun lassoMovesOnlySelectedInkAndUndoRestoresIt() {
        val library = StubCore().openLibrary("book-tools", null)
        val controller = EpubInkMarginController(library, "Notes.epub", MemoryEpubMarginPageStore())
        fun stroke(vararg xy: Pair<Int, Int>) = controller.commitStroke(xy.mapIndexed { i, (x, y) ->
            InkPoint(x.toFloat(), y.toFloat(), 0.5f, 1.5f, 0f, i * 10)
        })
        controller.selectChapter("one", "One")
        stroke(10 to 10, 20 to 20, 30 to 30)
        stroke(110 to 10, 120 to 20, 130 to 30)
        val first = controller.strokes.first()
        controller.activeTool = EpubInkMarginTool.Lasso
        stroke(0 to 0, 50 to 0, 50 to 50, 0 to 50)
        assertEquals(1, controller.selectionCount)
        stroke(10 to 10, 30 to 10)
        assertEquals(2, controller.strokes.size)
        assertEquals(first.bbox.x + 20f, controller.strokes.first { it.id == first.id }.bbox.x, 0.01f)
        controller.undo()
        assertEquals(first.bbox, controller.strokes.first { it.id == first.id }.bbox)
        stroke(0 to 0, 50 to 0, 50 to 50, 0 to 50)
        controller.selectChapter("two", "Two")
        assertEquals(0, controller.selectionCount)
    }

    @Test fun onlyAnExplicitProtectionSignalGetsTheProtectedMessage() {
        assertEquals(R.string.doc_open_failed, restrictedBookMessage(false))
        assertEquals(R.string.book_protected, restrictedBookMessage(true))
    }

    @Test fun deniedFocusPauseAndBookCloseInvalidateSpeech() {
        var granted = false
        var stops = 0
        val session = SpeechSession({ granted }) { stops++ }
        assertFalse(session.start())
        assertFalse(session.playing)
        granted = true
        assertTrue(session.start())
        val first = session.nextId()
        assertTrue(session.accepts(first))
        session.pause()
        assertFalse(session.accepts(first))
        assertTrue(session.start())
        val resumed = session.nextId()
        assertFalse(session.accepts(first))
        session.close()
        assertFalse(session.accepts(resumed))
        assertFalse(session.start())
        assertEquals(2, stops)
    }

    @Test fun voiceMustMatchAndSpeechChunksKeepSurrogatePairs() {
        val voices = listOf(ListenVoice("local", "nl-NL", 2), ListenVoice("online", "ar", 0))
        assertTrue(installedVoices(voices, "ar").isEmpty())
        assertEquals("local", installedVoices(voices, "nl-BE").single().id)
        assertEquals(listOf("abc", "𝄞de"), speechChunks("abc𝄞de", 4))
    }
}
