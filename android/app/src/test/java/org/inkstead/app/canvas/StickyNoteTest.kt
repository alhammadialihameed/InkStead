// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.a11y.PageObjectA11y
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.ink.StickyNote
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/**
 * Sticky notes on Android (docs/spec/tools/sticky-notes.md): Insert puts a yellow 60 mm note (T1),
 * typing goes into the note (T2), a tap opens a folded note and a tap elsewhere folds it back (T4),
 * and TalkBack reads the first line and whether it is folded (T8).
 */
class StickyNoteTest {

    private object NoSaver : SaveScheduler {
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) = task()
        override fun flush() {}
        override fun shutdown() {}
    }

    private lateinit var editor: EditorController
    private lateinit var canvas: CanvasController

    @Before
    fun setUp() {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        val nb = lib.openNotebook(lib.createNotebook("Physics lab").id)
        editor = EditorController(core, lib, nb, NoSaver, { it.run() }, canvas = StubCanvas)
        canvas = CanvasController(editor)
        canvas.refreshLayers()
    }

    private fun note(id: String) = editor.scene.objectOf(id)?.let(StickyNote::of)

    @Test
    fun insertPutsAYellowNoteWhereTapped() {
        val o = canvas.addStickyNote(300f, 400f)!!
        assertEquals(ObjectKind.Unknown, o.kind)
        val n = note(o.id)!!
        assertEquals("#FFE9A8FF", n.color)
        assertFalse(n.folded)
        assertEquals(StickyNote.SIDE, o.w, 0.5f)
        assertEquals(300f, o.x + StickyNote.SIDE / 2, 0.5f)
        // The last color used is the next default; "start folded" folds new notes.
        canvas.setStickyColor(listOf(o.id), StickyNote.COLORS[2])
        canvas.stickiesStartFolded = true
        val next = canvas.addStickyNote(100f, 100f)!!
        assertEquals(StickyNote.COLORS[2], note(next.id)!!.color)
        assertTrue(note(next.id)!!.folded)
    }

    @Test
    fun typingGoesIntoTheNote() {
        val o = canvas.addStickyNote(300f, 400f)!!
        canvas.editText(o.id, null, "", "Ask Dr. Lewis:\ndoes air drag change T?")
        assertEquals("Ask Dr. Lewis:\ndoes air drag change T?", note(o.id)!!.text)
        assertEquals("Ask Dr. Lewis:", note(o.id)!!.firstLine)
    }

    @Test
    fun aTapOpensAFoldedNoteAndATapOutsideFoldsIt() {
        canvas.stickiesStartFolded = true
        val o = canvas.addStickyNote(300f, 400f)!!
        val inside = o.x + 5f to o.y + 5f
        assertTrue(note(o.id)!!.folded)
        assertTrue("a tap opens it", canvas.stickyTap(inside.first, inside.second))
        assertFalse(note(o.id)!!.folded)
        assertFalse(canvas.stickyTap(10f, 10f))
        assertTrue("a tap elsewhere folds it back", note(o.id)!!.folded)
        // A note opened another way stays open.
        canvas.setStickyFolded(o.id, folded = false)
        canvas.stickyTap(10f, 10f)
        assertFalse(note(o.id)!!.folded)
    }

    @Test
    fun talkBackReadsTheFirstLineAndFolded() {
        val o = canvas.addStickyNote(300f, 400f)!!
        canvas.editText(o.id, null, "", "## Bring scales\nand a ruler")
        val open = PageObjectA11y.of(ObjectKind.Unknown, editor.scene.objectOf(o.id)!!.json)!!
        assertTrue(open.isSticky)
        assertTrue(open.open)
        assertEquals("Bring scales", open.text)
        canvas.setStickyFolded(o.id, folded = true)
        val folded = PageObjectA11y.of(ObjectKind.Unknown, editor.scene.objectOf(o.id)!!.json)!!
        assertFalse(folded.open)
        // A folded note shows a 20 mm square.
        val shown = StickyNote.shownRect(editor.scene.objectOf(o.id)!!, note(o.id)!!)
        assertEquals(StickyNote.FOLDED, shown.width, 0.01f)
    }
}
