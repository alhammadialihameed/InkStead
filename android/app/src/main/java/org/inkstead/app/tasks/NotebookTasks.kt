// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.canvas.CanvasBridge
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.knowledge.know

/**
 * Notebook checkboxes in the task lists (LRN-01 step 10). The core lists them but leaves them
 * alone; they are ticked on their page, through the canvas, like a tap on the page would.
 */
object NotebookTasks {
    /** Ticks or clears the checkbox of [task] on its page. False when the page cannot do it. */
    fun toggle(library: InkLibraryHandle, task: TaskItem): Boolean {
        val pageId = task.pageId ?: return false
        val objectId = task.objectId ?: return false
        val notebookId = library.item(task.path).notebookId ?: return false
        val handle = library.openNotebook(notebookId).openPage(pageId)
        val page = CanvasBridge.support.page(handle) ?: return false
        page.toggleCheckbox(objectId)
        handle.save()
        return true
    }

    /**
     * Sets or clears the date of the checkbox of [task] on its page (`task.due` of the checkbox,
     * which the core reads back). False when the page cannot do it.
     */
    fun setDue(library: InkLibraryHandle, task: TaskItem, due: String?): Boolean {
        val pageId = task.pageId ?: return false
        val objectId = task.objectId ?: return false
        val notebookId = library.item(task.path).notebookId ?: return false
        val handle = library.openNotebook(notebookId).openPage(pageId)
        val page = CanvasBridge.support.page(handle) ?: return false
        val patch = org.json.JSONObject().put("task", org.json.JSONObject().put("due", due ?: org.json.JSONObject.NULL))
        page.updateObject(objectId, patch.toString())
        handle.save()
        return true
    }
}

/**
 * Marks a task done or not done, wherever it lives: a line in a note or todo.txt through the
 * core's task calls, a notebook checkbox on its page. Throws when it could not be changed.
 */
suspend fun InkRepository.setTaskDone(task: TaskItem, done: Boolean) {
    if (task.source == "notebook") {
        if (task.done == done) return
        val ok = withContext(Dispatchers.IO) { NotebookTasks.toggle(library, task) }
        check(ok) { "The checkbox could not be changed" }
    } else {
        know { setTaskDone(task.id, done) }
    }
}

/**
 * Sets a task's fields wherever it lives: through the core for notes and todo.txt, on its page
 * for a notebook checkbox (only the date: the page keeps no reminder, repeat or priority).
 * Throws when it could not be changed.
 */
suspend fun InkRepository.setTaskFields(task: TaskItem, fields: org.inkstead.app.knowledge.TaskFields) {
    if (task.source == "notebook") {
        val ok = withContext(Dispatchers.IO) { NotebookTasks.setDue(library, task, fields.due) }
        check(ok) { "The checkbox could not be changed" }
    } else {
        know { setTaskFields(task.id, fields) }
    }
}
