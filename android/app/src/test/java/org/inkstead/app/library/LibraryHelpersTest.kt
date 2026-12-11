// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LibraryHelpersTest {

    @Test
    fun paths() {
        assertEquals("A/B", LibraryPaths.join("A", "B"))
        assertEquals("B", LibraryPaths.join("", "B"))
        assertEquals("A", LibraryPaths.parentOf("A/B.md"))
        assertEquals("", LibraryPaths.parentOf("B.md"))
        assertEquals("B", LibraryPaths.stem("A/B.md"))
        assertEquals(listOf("", "A", "A/B"), LibraryPaths.ancestry("A/B"))
        assertTrue(LibraryPaths.isInside("A/B", "A"))
        assertFalse(LibraryPaths.isInside("AB", "A"))
        assertEquals("a b", LibraryPaths.cleanName("  a/b "))
        assertNull(LibraryPaths.cleanName(" ... "))
        // NFC: "e" with a combining accent becomes one character.
        assertEquals("é", LibraryPaths.nfc("é"))
    }

    @Test
    fun naturalOrder() {
        val sorted = listOf("Lesson 10", "lesson 2", "Lesson 1", "Appendix").sortedWith(NaturalOrder)
        assertEquals(listOf("Appendix", "Lesson 1", "lesson 2", "Lesson 10"), sorted)
    }

    @Test
    fun snippets() {
        val parts = Snippets.parts("in \u0002chloroplasts\u0003 only")
        assertEquals(listOf(Snippets.Part("in ", false), Snippets.Part("chloroplasts", true), Snippets.Part(" only", false)), parts)
        assertEquals("in chloroplasts only", Snippets.plain("in \u0002chloroplasts\u0003 only"))
    }

    private fun note(name: String, folder: String = "") =
        LibraryItem(LibraryPaths.join(folder, "$name.md"), name, ItemKind.Note, folder, 0, 0, 0)

    @Test
    fun switcherListsMatchesBeforeCreate() {
        val ideas = note("Ideas")
        val later = note("Ideas for later", "Projects")
        // Only the rows for notes: "Search everywhere" and commands follow them (flow 5).
        fun noteRows(query: String, matches: List<LibraryItem>) =
            SwitcherRows.rows(query, matches).filter { it is SwitcherRows.Row.Open || it is SwitcherRows.Row.Create }
        // A partial match: open the match first, create after it, then search everywhere.
        assertEquals(
            listOf(
                SwitcherRows.Row.Open(later),
                SwitcherRows.Row.Create("Ideas for"),
                SwitcherRows.Row.SearchEverywhere("Ideas for"),
            ),
            SwitcherRows.rows(" Ideas for ", listOf(later)),
        )
        // A note with exactly that name, in any case: no create row.
        assertEquals(
            listOf(SwitcherRows.Row.Open(ideas), SwitcherRows.Row.Open(later)),
            noteRows("ideas", listOf(ideas, later)),
        )
        // A folder with the name does not count as a note.
        val folder = LibraryItem("Ideas", "Ideas", ItemKind.Folder, "", 0, 0, 0)
        assertEquals(SwitcherRows.Row.Create("Ideas"), noteRows("Ideas", listOf(folder)).last())
        // Nothing matches: create only. Empty or unusable names: matches only.
        assertEquals(listOf(SwitcherRows.Row.Create("New idea")), noteRows("New idea", emptyList()))
        assertEquals(listOf(SwitcherRows.Row.Open(ideas)), noteRows("", listOf(ideas)))
        assertEquals(emptyList<SwitcherRows.Row>(), noteRows(" ... ", emptyList()))
    }

    @Test
    fun kindChipsWriteQuerySyntax() {
        val q = SearchSyntax.toggleKind("cells", "note")
        assertEquals("cells type:note ", q)
        assertEquals("note", SearchSyntax.kindOf(q))
        assertEquals("cells type:file ", SearchSyntax.toggleKind(q, "file"))
        assertEquals("cells", SearchSyntax.toggleKind(q, "note"))
        assertEquals("tag:#a/b", SearchSyntax.tagQuery("a/b"))
        // `kind:` typed by hand is still read, and a chip replaces it with `type:`.
        assertEquals("file", SearchSyntax.kindOf("cells kind:file"))
        assertEquals("cells type:note ", SearchSyntax.toggleKind("cells kind:file", "note"))
        // Folder and Tag write `path:` and `tag:#`, quoted when the folder has a space (R8).
        val f = SearchSyntax.withFolder("cells", "Lab reports")
        assertEquals("cells path:\"Lab reports\" ", f)
        assertEquals("Lab reports", SearchSyntax.folderOf(f))
        assertEquals("cells path:Biology ", SearchSyntax.withFolder(f, "Biology"))
        assertEquals("cells", SearchSyntax.withFolder(f, null))
        val t = SearchSyntax.withTag("cells", "exam")
        assertEquals("cells tag:#exam ", t)
        assertEquals("exam", SearchSyntax.tagOf(t))
        assertEquals("cells", SearchSyntax.withoutFilters("cells type:note path:Biology tag:#exam"))
    }

    @Test
    fun folderViewRoundTrip() {
        val view = FolderView(FolderLayout.List, SortOrder(SortField.Modified, ascending = false, foldersFirst = false))
        assertEquals(view, FolderView.decode(view.encode()))
        assertEquals(FolderView.Default, FolderView.decode("nonsense"))
        assertEquals(FolderView.Default, FolderView.decode(null))
        assertEquals(NoteView.Reading, NoteView.decode("Reading"))
        assertEquals(NoteView.Live, NoteView.decode(null))
    }

    @Test
    fun indexPercent() {
        assertEquals(64, IndexStatus(64, 100, false).percent)
        assertEquals(100, IndexStatus(0, 0, true).percent)
    }

    private class ManualSaver : SaveScheduler {
        val tasks = LinkedHashMap<String, () -> Unit>()
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) {
            tasks[key] = task
        }
        override fun flush() {
            val run = tasks.values.toList()
            tasks.clear()
            run.forEach { it() }
        }
        override fun shutdown() = flush()
    }

    @Test
    fun noteSessionSendsSmallEditsAndSaves() {
        val lib = StubCore().openLibrary("session", null)
        val item = lib.createNote("", "Draft")
        val saver = ManualSaver()
        val session = NoteSession(lib.openNote(item.path), saver)
        assertTrue(session.edit("# Draft\nHello"))
        assertFalse(session.edit("# Draft\nHello"))
        assertTrue(session.dirty)
        saver.flush()
        assertFalse(session.dirty)
        assertEquals("# Draft\nHello", lib.openNote(item.path).text())
        assertEquals(8, session.undo())
        assertEquals("# Draft\n", session.text)
        assertTrue(session.canRedo)
        assertEquals(13, session.redo())
        assertNull(session.redo())
    }
}
