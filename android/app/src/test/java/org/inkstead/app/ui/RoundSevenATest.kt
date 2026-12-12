// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import kotlinx.coroutines.runBlocking
import org.inkstead.app.canvas.CanvasBridge
import org.inkstead.app.ink.StubCore
import org.inkstead.app.ink.Json
import org.inkstead.app.knowledge.*
import org.inkstead.app.tasks.TaskWrite
import org.inkstead.app.lumen.shell.LumenShell
import org.inkstead.app.lumen.shell.LumenTab
import org.junit.Assert.*
import org.junit.Test

class RoundSevenATest {
    @Test fun searchTemporarilyCoversEveryFiveTabDestination() {
        val tabs = LumenShell.phoneTabs(true)
        for (origin in tabs) {
            assertEquals(LumenTab.Search, LumenShell.phoneSelection(origin, Place.Search, tabs))
            assertEquals(origin, LumenShell.phoneSelection(origin, Place.Folder("Labs"), tabs))
        }
    }

    @Test fun undoRebuildsFutureAlarmAfterCompletionPass() = runBlocking {
        val library = StubCore().openLibrary("tasks", null)
        val note = library.openNote(library.createNote("", "Lab").path)
        note.replace(0, note.text().length, "- [ ] Read")
        note.save()
        val kb = KnowledgeBridge.library(library)
        val task = kb.tasks(TaskFilter()).first { it.path == "Lab.md" }
        kb.setTaskFields(task.id, TaskFields(reminder = "2099-01-03 14:00"))
        val passes = mutableListOf<List<Reminder>>()
        val write = TaskWrite(library, task) { passes.add(kb.reminders(System.currentTimeMillis(), 20)) }
        write.save(true)
        assertTrue(passes.single().none { it.taskId == task.id })
        write.undo({}) { fail() }
        assertEquals(2, passes.size)
        assertTrue(passes.last().any { it.taskId == task.id })
    }

    @Test fun undoRestoresSavedNotebookAndIsIdempotent() = runBlocking {
        val library = StubCore().openLibrary("book", null)
        val item = library.createNotebookIn("", "Lab")
        val book = library.openNotebook(item.notebookId!!)
        val page = book.pages().first().id
        val handle = book.openPage(page)
        val box = CanvasBridge.support.page(handle)!!.addObject("""{"type":"checkbox","checked":false,"x":1,"y":1,"w":18,"h":18}""")
        handle.save()
        val task = TaskItem("box", item.path, "notebook", 0, page, "Read", objectId = box.id)
        val write = TaskWrite(library, task) {}
        fun checked() = Json.obj(CanvasBridge.support.page(book.openPage(page))!!.objects().single { it.id == box.id }.json)["checked"]
        write.save(true)
        assertEquals(true, checked())
        repeat(2) { write.undo({}) { fail() } }
        assertEquals(false, checked())
    }

    @Test fun missingCheckboxReloadsAndReportsFailure() = runBlocking {
        val write = TaskWrite(StubCore().openLibrary("lost", null), TaskItem("box", "lost.ink", "notebook", 0, text = "Read")) { fail() }
        val events = mutableListOf<String>()
        write.undo({ events.add("reload") }) { events.add("failed") }
        assertEquals(listOf("reload", "failed"), events)
    }

    @Test fun todayCannotBeEmptyUntilEverySourceSucceeds() {
        val empty = Result.success(emptyList<TaskItem>())
        assertTrue(org.inkstead.app.lumen.today.todayReady(listOf(empty, empty, empty)))
        assertFalse(org.inkstead.app.lumen.today.todayReady(listOf(empty, null, empty)))
        assertFalse(org.inkstead.app.lumen.today.todayReady(listOf(empty, empty, Result.failure<Unit>(Exception()))))
    }

    @Test fun headerIncludesOnlyVisibleOpenPaths() {
        val tasks = listOf("Physics", "Math").map { TaskItem(it, "$it.md", "markdown", 1, text = it) }
        assertNull(org.inkstead.app.tasks.taskHeaderCounts(null))
        val shown = tasks.filter { it.text == "Math" } + tasks.first().copy(done = true)
        assertEquals(org.inkstead.app.tasks.TaskHeaderCounts(1, 1), org.inkstead.app.tasks.taskHeaderCounts(shown))
    }

    @Test fun onlyColdLibraryReadsNeedProgress() {
        assertTrue(showLibraryProgress(true, null, false))
        assertFalse(showLibraryProgress(true, emptyList(), false))
        assertFalse(showLibraryProgress(true, null, true))
        assertFalse(showLibraryProgress(false, null, false))
    }

    @Test fun shareOffersOnlyUnlockedItemsWithExportFormats() {
        val library = StubCore().openLibrary("share", null)
        val note = library.createNote("", "Lab")
        assertTrue(org.inkstead.app.lumen.share.canSendCopy(note))
        assertFalse(org.inkstead.app.lumen.share.canSendCopy(note.copy(encrypted = true)))
    }

    @Test fun sharingRequiresWorkingKeysAndSupportedTransport() {
        val local = org.inkstead.app.library.SyncStatus.Off.copy(
            state = org.inkstead.app.library.SyncState.Online,
            transports = listOf(org.inkstead.app.library.Transport.Lan),
        )
        assertTrue(org.inkstead.app.collab.canReviewSharing(local))
        assertFalse(org.inkstead.app.collab.canReviewSharing(local.copy(secretsMissing = true)))
        assertFalse(org.inkstead.app.collab.canReviewSharing(local.copy(transports = emptyList())))
        assertFalse(org.inkstead.app.collab.canReviewSharing(org.inkstead.app.library.SyncStatus.Off))
    }
}
