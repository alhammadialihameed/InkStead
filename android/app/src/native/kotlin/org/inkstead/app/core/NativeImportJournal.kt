// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.R
import org.inkstead.app.lumen.importer.HistoryReport
import org.inkstead.app.lumen.importer.HistoryRun
import org.inkstead.app.lumen.importer.ImportJournal
import org.inkstead.app.lumen.importer.UndoCounts
import org.inkstead.app.lumen.importer.undoCounts
import org.inkstead.core.ImportRun
import org.inkstead.core.ImportUndo
import org.inkstead.core.InkLibrary

internal class NativeImportJournal(private val lib: InkLibrary) : ImportJournal {
    override fun runs(offset: Int, limit: Int) =
        lib.listImportRuns(offset.toUInt(), limit.toUInt()).map { it.summary() }

    override fun report(id: String) = lib.importRunReport(id).let {
        HistoryReport(
            it.run.summary(),
            mapOf(
                R.string.ih_folders to it.folders.toLong(),
                R.string.ih_relinked to it.relinked.toLong(),
                R.string.ih_unresolved to it.unresolvedLinks.toLong(),
                R.string.ih_pages to it.pages.toLong(),
                R.string.ih_strokes to it.strokes.toLong(),
                R.string.ih_images to it.images.toLong(),
                R.string.ih_texts to it.texts.toLong(),
            ),
            it.issues.mapValues { issue -> issue.value.toInt() },
            it.outcomes.undoCounts(),
        )
    }

    override fun preview(id: String) = lib.previewImportUndo(id).counts()
    override fun undo(id: String) = lib.undoImport(id).counts()

    private fun ImportRun.summary() = HistoryRun(
        id, source, startedMs, endedMs, state, notes.toLong(), notebooks.toLong(), files.toLong(), issueCount.toLong(),
    )

    private fun ImportUndo.counts() = UndoCounts(
        moved = moved.toLong(), changed = changed.toLong(), used = used.toLong(), missing = missing.toLong(),
        uncertain = uncertain.toLong(), changedInTrash = changedInTrash.toLong(), otherDevices = otherDevices,
    )
}
