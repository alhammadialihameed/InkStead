// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import org.inkstead.app.ink.Json
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.knowledge.KnowledgeBridge
import kotlinx.coroutines.withContext
import org.inkstead.app.canvas.CanvasBridge
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.knowledge.know

/**
 * Notebook checkboxes in the task lists (LRN-01 step 10). They are ticked on their page, through
 * the canvas, like a tap on the page would; their fields are kept by the core (flow 9).
 */
object NotebookTasks {
    /** A notebook's path (`Name.ink`): a reminder of a task in it opens a page, not a line. */
    fun isNotebook(path: String): Boolean = path.lowercase().endsWith(".ink")

    /** Ticks or clears the checkbox of [task] on its page. False when the page cannot do it. */
    fun toggle(library: InkLibraryHandle, task: TaskItem, done: Boolean = !task.done): Boolean {
        val pageId = task.pageId ?: return false
        val objectId = task.objectId ?: return false
        val notebookId = library.item(task.path).notebookId ?: return false
        val handle = library.openNotebook(notebookId).openPage(pageId)
        val page = CanvasBridge.support.page(handle) ?: return false
        val box = page.objects().firstOrNull { it.id == objectId && it.kind == ObjectKind.Checkbox } ?: return false
        if ((Json.obj(box.json)["checked"] == true) == done) return true
        if (page.toggleCheckbox(objectId).isEmpty) return false
        handle.save()
        return true
    }

    /**
     * Where a handwritten task sits (flow 9, Notify A4): its page, the page's number and the
     * task's line, the box and the ink beside it (page points, null when the box is gone).
     * Null when [task] is no notebook checkbox. Runs on a background thread.
     */
    data class Place(val pageId: String, val pageNumber: Int?, val line: org.inkstead.app.ink.InkRect?)

    fun place(library: InkLibraryHandle, task: TaskItem, rtl: Boolean = false): Place? {
        val pageId = task.pageId ?: return null
        val notebookId = library.item(task.path).notebookId ?: return null
        val notebook = library.openNotebook(notebookId)
        val number = notebook.pages().indexOfFirst { it.id == pageId }.takeIf { it >= 0 }?.plus(1)
        val handle = notebook.openPage(pageId)
        val box = task.objectId?.let { id -> CanvasBridge.support.page(handle)?.objects()?.firstOrNull { it.id == id }?.bounds }
            ?: return Place(pageId, number, null)
        val strokes = handle.strokes().filter { it.style.tool != org.inkstead.app.ink.PenTool.Highlighter }.map { it.bbox }
        val beside = TaskInk.lineStrokes(box, strokes, rtl).ifEmpty { TaskInk.lineStrokes(box, strokes, !rtl) }
        val line = beside.fold(box) { acc, i -> acc.union(strokes[i]) }
        return Place(pageId, number, line)
    }

    /**
     * Done from a reminder (its notification, the bar over the opened task): a notebook checkbox
     * is ticked on its page, any other task in its file. A box already ticked stays ticked.
     */
    fun complete(library: InkLibraryHandle, knowledge: org.inkstead.app.knowledge.KnowledgeLibrary, taskId: String) {
        val task = runCatching { knowledge.tasks(org.inkstead.app.knowledge.TaskFilter(includeDone = true)) }.getOrNull()
            ?.firstOrNull { it.id == taskId }
        if (task?.source == "notebook") {
            if (!task.done) check(toggle(library, task)) { "The checkbox could not be changed" }
        } else {
            knowledge.setTaskDone(taskId, true)
        }
    }
}

/**
 * Marks a task done or not done, wherever it lives: a line in a note or todo.txt through the
 * core's task calls, a notebook checkbox on its page. Throws when it could not be changed.
 */
suspend fun InkRepository.setTaskDone(task: TaskItem, done: Boolean) {
    TaskWrite(library, task) {}.save(done)
}

// Keep the original handle across the snackbar delay, even if the repository switches libraries.
internal class TaskWrite(
    private val library: InkLibraryHandle,
    private val task: TaskItem,
    private val reschedule: () -> Unit,
) {
    suspend fun save(done: Boolean) = withContext(Dispatchers.IO) {
        if (task.source == "notebook") {
            check(NotebookTasks.toggle(library, task, done)) { "The checkbox could not be changed" }
        } else {
            KnowledgeBridge.library(library).setTaskDone(task.id, done)
        }
        reschedule()
    }

    suspend fun undo(reload: () -> Unit, failed: suspend () -> Unit) {
        try {
            save(false)
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            reload()
            failed()
            return
        }
        reload()
    }
}

/**
 * Sets a task's fields through the core, wherever it lives: a line in a note or todo.txt, or a
 * notebook checkbox, which keeps its date, reminder, repeat and priority in its task map on the
 * page (flow 9), where every device reads them. Throws when it could not be changed.
 */
suspend fun InkRepository.setTaskFields(task: TaskItem, fields: org.inkstead.app.knowledge.TaskFields) {
    know { setTaskFields(task.id, fields) }
}
