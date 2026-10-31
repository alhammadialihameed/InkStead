// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.NotebookImportIssue
import org.inkstead.app.library.NotebookImportReport
import org.inkstead.app.library.NotebookImportSupport

/** Adapts the core's notebook import (M8); NotebookImportBridge loads it by name. */
object NativeNotebookImport : NotebookImportSupport {
    override val isNative: Boolean = true

    override fun importNotebook(library: InkLibraryHandle, sourcePath: String, parent: String): NotebookImportReport {
        val lib = (library as? NativeLibrary)?.lib
            ?: throw IllegalArgumentException("Importing notebooks needs a library opened by the native core")
        val r = lib.importNotebook(sourcePath, parent)
        return NotebookImportReport(
            format = r.format,
            title = r.title,
            items = r.items.map { it.toApp() },
            pages = r.pages.toInt(),
            strokes = r.strokes.toInt(),
            images = r.images.toInt(),
            texts = r.texts.toInt(),
            issues = r.issues.map { i -> NotebookImportIssue(i.code, i.count.toInt(), i.pages.map { it.toInt() }) },
        )
    }
}
