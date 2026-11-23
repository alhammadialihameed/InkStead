// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import org.inkstead.app.ink.InkLibraryHandle

/**
 * LRN-16 edge case: handwriting that isn't recognized yet is recognized first, with progress,
 * before cards are made from a notebook. The pages come from the core (`pagesToRecognize`) and are
 * read as the background queue reads them, on the device. Blocking: call it off the main thread.
 */
object RecognizeFirst {
    /** Returns how many pages were read; [progress] gets (done, total) before each page and at the end. */
    fun run(library: InkLibraryHandle, notebookId: String, progress: (Int, Int) -> Unit): Int {
        val notebook = runCatching { library.openNotebook(notebookId) }.getOrNull()
        val pending = notebook?.let { runCatching { it.pagesToRecognize() }.getOrDefault(emptyList()) }.orEmpty()
        var read = 0
        pending.forEachIndexed { i, id ->
            progress(i, pending.size)
            val ok = runCatching { notebook?.openPage(id)?.recognizePage() }.isSuccess
            if (ok) read++
        }
        progress(pending.size, pending.size)
        return read
    }
}
