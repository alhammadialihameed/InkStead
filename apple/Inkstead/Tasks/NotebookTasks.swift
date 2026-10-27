// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Ticks and clears tasks. A task from a notebook is a checkbox on a page: the
/// core finds it but cannot change it, so it is toggled on its page like a tap
/// on the canvas would (LRN-01).
enum NotebookTasks {
    /// Sets a task done or open. Returns the updated task when the core
    /// returns one (Markdown and todo.txt tasks).
    @discardableResult
    static func setDone(_ task: TaskEntry, _ done: Bool, library: LibraryBackend) throws -> TaskEntry? {
        guard task.source == .notebook else {
            return try library.knowledge?.setTaskDone(task.id, done: done)
        }
        guard task.done != done else { return nil }
        guard let objectID = task.objectID, let pageID = task.pageID,
              let notebookID = try library.item(task.path).notebookID else {
            throw CocoaError(.featureUnsupported)
        }
        let page = try library.openNotebook(id: notebookID).openPage(id: pageID)
        guard let canvas = page as? CanvasPageBackend else { throw CocoaError(.featureUnsupported) }
        _ = try canvas.toggleCheckbox(objectID)
        try page.save()
        return nil
    }
}
