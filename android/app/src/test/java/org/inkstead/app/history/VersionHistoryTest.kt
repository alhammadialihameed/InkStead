// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.history

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId

/** Version history (ORG-12) through the stub, and the timeline's grouping by day. */
class VersionHistoryTest {
    private val lib: InkLibraryHandle = StubCore().openLibrary("test", null)
    private var now = 1_761_912_000_000L
    private val history = StubHistory(lib) { now }

    @Test
    fun firstVersionCheckpointAndRestore() {
        val item = lib.createNote("", "Essay")
        val note = lib.openNote(item.path)
        note.setText("one two")
        note.save()
        assertEquals(listOf(VersionReason.FIRST), history.noteVersions(item.path).map { it.reason })

        note.setText("one three four")
        note.save()
        now += 60_000
        assertTrue(history.checkpointNote(item.path))
        assertFalse(history.checkpointNote(item.path))
        val versions = history.noteVersions(item.path)
        assertEquals(listOf(VersionReason.EDITED, VersionReason.FIRST), versions.map { it.reason })

        val changes = history.versionChanges(item.path, versions[0].id)
        assertEquals("two", changes.filter { it.kind == DiffKind.REMOVED }.joinToString("") { it.text })
        assertEquals("three four", changes.filter { it.kind == DiffKind.ADDED }.joinToString("") { it.text })

        history.restoreVersion(item.path, versions[1].id)
        assertEquals("one two", lib.openNote(item.path).text())
        val after = history.noteVersions(item.path)
        assertEquals(VersionReason.RESTORED, after.first().reason)
        assertEquals(versions[1].timeMs, after.first().restoredFromMs)
    }

    @Test
    fun names() {
        val item = lib.createNote("", "Essay")
        val version = history.noteVersions(item.path).first()
        history.nameVersion(item.path, version.id, "  Before the exam ")
        assertEquals("Before the exam", history.noteVersions(item.path).first().name)
        history.nameVersion(item.path, version.id, "")
        assertNull(history.noteVersions(item.path).first().name)
    }

    @Test
    fun groupsByDayNewestFirst() {
        val zone = ZoneId.of("Europe/Amsterdam")
        val day = 86_400_000L
        val noon = 1_761_912_000_000L // 31 Oct 2025, 13:00 in Amsterdam
        fun v(id: String, ms: Long) = NoteVersion(id, ms, "", true, VersionReason.EDITED, null, null, 0)
        val days = groupByDay(listOf(v("a", noon - day), v("b", noon), v("c", noon + 60_000), v("d", noon - 3 * day)), zone)
        assertEquals(listOf(listOf("c", "b"), listOf("a"), listOf("d")), days.map { d -> d.versions.map { it.id } })
        assertEquals(LocalDate.of(2025, 10, 31), days.first().day)
    }

    @Test
    fun wordDiffKeepsSpaces() {
        val spans = WordDiff.diff("a b c", "a x c")
        assertEquals("a bx c", spans.joinToString("") { it.text })
        assertEquals(listOf("b"), spans.filter { it.kind == DiffKind.REMOVED }.map { it.text })
        assertEquals(listOf("x"), spans.filter { it.kind == DiffKind.ADDED }.map { it.text })
    }

    @Test
    fun noteSourceShowsTextOrChanges() {
        val item = lib.createNote("", "Essay")
        val note = lib.openNote(item.path)
        note.setText("one two")
        note.save()
        val source = NoteVersionSource(history, item.path)
        assertEquals(VersionSourceKind.NOTE, source.kind)
        val version = source.versions().single()
        assertEquals(VersionPart.Note, version.part)
        assertEquals("one two", (source.content(version, changes = false) as VersionContent.Text).text)
        assertTrue(source.content(version, changes = true) is VersionContent.Changes)
    }

    @Test
    fun pageHistoryNeedsTheCore() {
        assertNull(PageHistoryBridge.load(coreIsNative = false))
        assertNull(PageHistoryBridge.load(className = "org.inkstead.app.history.Missing", coreIsNative = true))
        assertEquals("p-1", VersionPart.Page("p-1", 0).pageId)
        assertNull(VersionPart.Annotations.pageId)
    }

    @Test
    fun copyNoteVersionCreatesSiblingWithoutChangingOriginal() {
        lib.createFolder("", "Notes")
        val item = lib.createNote("Notes", "Plan")
        val note = lib.openNote(item.path)
        note.setText("Version one")
        note.save()
        val first = history.noteVersions(item.path).single()

        note.setText("Version two")
        note.save()
        now += 60_000
        assertTrue(history.checkpointNote(item.path))

        val source = NoteVersionSource(history, item.path)
        assertTrue(source.canCopy)
        val copy = source.copy(first)
        assertEquals("Notes", copy.parent)
        assertTrue(copy.path != item.path)
        assertEquals("Version one", lib.openNote(copy.path).text())
        assertEquals("Version two", lib.openNote(item.path).text())
        assertEquals(2, history.noteVersions(item.path).size)
    }

    @Test
    fun copyNotebookVersionCreatesSiblingNotebook() {
        lib.createFolder("", "Science")
        val book = lib.createNotebookIn("Science", "Physics")
        val copy = history.copyNotebookVersion(book.path, "page-1", "v-1")
        assertEquals("Science", copy.parent)
        assertTrue(copy.path != book.path)
        assertEquals(org.inkstead.app.library.ItemKind.Notebook, copy.kind)
    }
}
