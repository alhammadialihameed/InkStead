// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** The stub core follows the M2 library contract, so the app can be tried without the native core. */
class StubLibraryTest {

    private val core = StubCore()
    private val lib: InkLibraryHandle = core.openLibrary("test", null)

    private fun names(path: String, sort: SortOrder = SortOrder.Default) = lib.listFolder(path, sort).map { it.name }

    @Test
    fun foldersNotesAndNotebooks() {
        val school = lib.createFolder("", "School")
        assertEquals(ItemKind.Folder, school.kind)
        val note = lib.createNote("School", "Pendulum")
        assertEquals("School/Pendulum.md", note.path)
        assertEquals("Pendulum", note.name)
        assertEquals("School", note.parent)
        val book = lib.createNotebookIn("School", "Physics")
        assertNotNull(book.notebookId)
        assertEquals("Physics", lib.openNotebook(book.notebookId!!).title)
        assertEquals(2, lib.item("School").childCount)
        assertEquals(listOf("Pendulum", "Physics"), names("School"))
        // The M1 call still makes a notebook in the root.
        val root = lib.createNotebook("Diary")
        assertTrue(lib.listFolder("", SortOrder.Default).any { it.notebookId == root.id })
    }

    @Test
    fun uniqueNamesOnClash() {
        lib.createFolder("", "New folder")
        assertEquals("New folder (2)", lib.createFolder("", "New folder").name)
        lib.createNote("", "Idea")
        assertEquals("Idea (2)", lib.createNote("", "Idea").name)
    }

    @Test
    fun naturalSortAndFoldersFirst() {
        lib.createNote("", "Lesson 10")
        lib.createNote("", "Lesson 2")
        lib.createFolder("", "Zoo")
        assertEquals(listOf("Zoo", "Lesson 2", "Lesson 10"), names(""))
        val mixed = SortOrder(SortField.Name, ascending = true, foldersFirst = false)
        assertEquals(listOf("Lesson 2", "Lesson 10", "Zoo"), names("", mixed))
        val descending = SortOrder(SortField.Name, ascending = false, foldersFirst = true)
        assertEquals(listOf("Zoo", "Lesson 10", "Lesson 2"), names("", descending))
    }

    @Test
    fun renameUpdatesWikilinks() {
        lib.createNote("", "Simple harmonic motion")
        val pendulum = lib.createNote("", "Pendulum")
        val note = lib.openNote(pendulum.path)
        note.setText("See [[Simple harmonic motion]] and [[Simple harmonic motion#Springs|springs]].")
        note.save()
        val renamed = lib.renameItem("Simple harmonic motion.md", "SHM")
        assertEquals("SHM.md", renamed.path)
        assertEquals("See [[SHM]] and [[SHM#Springs|springs]].", lib.openNote(pendulum.path).text())
    }

    @Test
    fun moveRefusesMovingIntoItself() {
        lib.createFolder("", "A")
        lib.createFolder("A", "B")
        lib.createNote("A/B", "Deep")
        val moved = lib.moveItem("A/B", "")
        assertEquals("B", moved.path)
        assertEquals("Deep", lib.item("B/Deep.md").name)
        val failed = runCatching { lib.moveItem("B", "B") }
        assertTrue(failed.isFailure)
    }

    @Test
    fun trashRestoreAndRestoreToRootWhenFolderIsGone() {
        lib.createFolder("", "Work")
        lib.createNote("Work", "Plan")
        val entry = lib.trashItem("Work/Plan.md")
        assertEquals("Work", entry.originalParent)
        assertEquals(30, entry.daysLeft)
        assertTrue(names("Work").isEmpty())
        assertEquals("Work/Plan.md", lib.restoreTrash(entry.id).path)

        val again = lib.trashItem("Work/Plan.md")
        lib.trashItem("Work")
        assertEquals("Plan.md", lib.restoreTrash(again.id).path)
        assertEquals(1, lib.listTrash().size)
        lib.emptyTrash()
        assertTrue(lib.listTrash().isEmpty())
    }

    @Test
    fun deletingANotebookPermanently() {
        val book = lib.createNotebookIn("", "Old")
        val entry = lib.trashItem(book.path)
        lib.deleteTrash(entry.id)
        assertTrue(lib.listNotebooks().none { it.id == book.notebookId })
        assertEquals(0, lib.purgeTrash(30))
    }

    @Test
    fun importTextAndImages() {
        val dir = File(System.getProperty("java.io.tmpdir"), "inkstead-stub-${System.nanoTime()}").apply { mkdirs() }
        val md = File(dir, "Notes.md").apply { writeText("# Notes\n#imported") }
        val png = File(dir, "photo.png").apply { writeBytes(byteArrayOf(1, 2, 3)) }
        assertEquals(ItemKind.Note, lib.importFile(md.path, "").kind)
        val image = lib.importFile(png.path, "")
        assertEquals(ItemKind.File, image.kind)
        assertEquals("photo.png", image.path)
        assertEquals("photo (2).png", lib.importFile(png.path, "").path)
        dir.deleteRecursively()
    }

    @Test
    fun searchWithQuerySyntax() {
        lib.createFolder("", "Biology")
        val cells = lib.openNote(lib.createNote("Biology", "Cells").path)
        cells.setText("# Cells\nPhotosynthesis happens in chloroplasts. #biology/cell")
        cells.save()
        val exam = lib.openNote(lib.createNote("", "Exam").path)
        exam.setText("Photosynthesis questions for the exam. #biology")
        exam.save()

        assertEquals(2, lib.search("photosynthesis", 50).size)
        assertEquals(listOf("Cells"), lib.search("photosynthesis -exam", 50).map { it.title })
        assertEquals(listOf("Cells"), lib.search("tag:#biology/cell", 50).map { it.title })
        assertEquals(2, lib.search("tag:#biology", 50).size)
        assertEquals(listOf("Cells"), lib.search("path:Biology photosynthesis", 50).map { it.title })
        assertEquals(2, lib.search("chloroplasts OR questions", 50).size)
        val hit = lib.search("chloroplasts", 50).single()
        assertEquals(1, hit.line)
        assertTrue(hit.snippet.contains("\u0002chloroplasts\u0003"))
        assertTrue(lib.search("kind:notebook photosynthesis", 50).isEmpty())
    }

    @Test
    fun quickSwitchAndRecents() {
        lib.createNote("", "Biology chapter 3")
        lib.createNote("", "History")
        assertEquals("Biology chapter 3", lib.quickSwitch("biochap3", 10).first().name)
        assertTrue(lib.quickSwitch("", 10).isEmpty())
        lib.markOpened("History.md")
        assertEquals(listOf("History"), lib.quickSwitch("", 10).map { it.name })
        assertEquals(listOf("History"), lib.recent(10).map { it.name })
    }

    @Test
    fun backlinksMentionsTagsAndResolve() {
        lib.createFolder("", "Lab notes")
        lib.createNote("", "Simple harmonic motion")
        val lab = lib.openNote(lib.createNote("Lab notes", "Pendulum").path)
        lab.setText("The setup follows [[Simple harmonic motion]].\nSimple harmonic motion again. #physics/mechanics")
        lab.save()

        val back = lib.backlinks("Simple harmonic motion.md")
        assertEquals(listOf("Lab notes/Pendulum.md"), back.map { it.sourcePath })
        assertEquals(0, back.single().line)
        assertEquals(1, lib.unlinkedMentions("Simple harmonic motion.md").single().line)
        assertEquals("Simple harmonic motion.md", lib.resolveLink("Simple harmonic motion", "Lab notes/Pendulum.md"))
        assertNull(lib.resolveLink("Missing", ""))
        assertEquals(listOf("physics", "physics/mechanics"), lib.tags().map { it.tag })
        assertEquals(listOf("Pendulum"), lib.itemsWithTag("physics").map { it.name })
    }

    @Test
    fun noteUndoRedo() {
        val note = lib.openNote(lib.createNote("", "Draft").path)
        assertEquals("# Draft\n", note.text())
        note.replace(8, 0, "Hello")
        assertEquals("# Draft\nHello", note.text())
        assertTrue(note.undo())
        assertEquals("# Draft\n", note.text())
        assertTrue(note.canRedo())
        assertTrue(note.redo())
        assertFalse(note.redo())
    }

    @Test
    fun markdownFunctions() {
        val spans = core.markdownSpans("# Title\n**bold** [[Note]] #tag")
        assertTrue(spans.any { it.kind == MdSpanKind.Heading && it.level == 1 })
        assertTrue(spans.any { it.kind == MdSpanKind.Bold })
        assertTrue(spans.any { it.kind == MdSpanKind.Wikilink })
        assertTrue(spans.any { it.kind == MdSpanKind.Tag })
        val props = core.noteProperties("---\nstatus: done\ntags:\n  - lab\n  - physics\n---\n# Body")
        assertEquals(listOf(NoteProperty("status", "done"), NoteProperty("tags", "[\"lab\",\"physics\"]")), props)
        val html = core.markdownHtml("[[Missing]] and #tag", "")
        assertTrue(html.contains("class=\"unresolved\""))
        assertTrue(html.contains("inkstead://tag/tag"))
    }
}
