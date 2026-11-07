// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.search

import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkRect

/**
 * Reads a notebook page's recognized words (`<notebook>/<page>.text.json`), to tell a word's own
 * box from the box of the whole page's writing. Reads a file: not on the main thread.
 */
object PageWords {
    fun load(repository: InkRepository, notebookPath: String, pageId: String): List<RecognizedWord> =
        runCatching {
            repository.fileOf(if (notebookPath.isEmpty()) "$pageId.text.json" else "$notebookPath/$pageId.text.json")
                ?.takeIf { it.isFile }
                ?.readText()
                ?.let(RecognizedWords::parse)
        }.getOrNull().orEmpty()

    /** Only the boxes that are where a word sits; a whole-page box is left out. */
    fun placedBoxes(repository: InkRepository, notebookPath: String, pageId: String, boxes: List<InkRect>): List<InkRect> {
        if (boxes.isEmpty()) return boxes
        val words = load(repository, notebookPath, pageId)
        return boxes.filter { RecognizedWords.placed(words, it) }
    }
}
