// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.importer

import kotlin.coroutines.CoroutineContext
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import org.inkstead.app.R
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ImportHistoryTest {
    @Test
    fun pdfNotebookHasItsOwnHistoryLabel() {
        assertEquals(R.string.ih_pdf_notebook, historySource("pdf-notebook"))
        assertEquals(R.string.ih_notebook, historySource("notebook"))
        assertNull(historySource("unknown"))
    }

    private val first = HistoryRun("first", "folder", 123, null, "interrupted", 2, 1, 0, 3)
    private var selected = first
    private var previewCounts = UndoCounts(moved = 2, used = 1, otherDevices = true)
    private val actual = UndoCounts(moved = 1, changed = 1, used = 1)
    private var fail = false
    private var changes = 0
    private val calls = mutableListOf<String>()
    private val journal = object : ImportJournal {
        override fun runs(offset: Int, limit: Int): List<HistoryRun> {
            calls += "runs $offset $limit"
            return List(22) { first.copy(id = it.toString()) }.drop(offset).take(limit)
        }

        override fun report(id: String): HistoryReport {
            check(!fail)
            return HistoryReport(selected, emptyMap(), emptyMap(), UndoCounts())
        }

        override fun preview(id: String): UndoCounts {
            calls += "preview $id"
            check(!fail)
            return previewCounts
        }

        override fun undo(id: String): UndoCounts {
            calls += "undo $id"
            check(!fail)
            return actual
        }
    }
    private val history = ImportHistory(CoroutineScope(Dispatchers.Unconfined), { journal }, { changes++ }, Dispatchers.Unconfined)

    @Test fun recentRunsDoNotOpenHistoryOrAdvancePagination() = kotlinx.coroutines.runBlocking {
        assertEquals(listOf("0", "1"), history.recent().map { it.id })
        assertNull(history.page)
        assertTrue(history.rows.isEmpty())
        history.open()
        assertEquals(listOf("runs 0 2", "runs 0 21"), calls)
    }

    @Test fun recentReportSkipsTheListAndOmitsEmptyKinds() {
        assertEquals(listOf(2L, 1L), first.contents().map { it.second })
        history.openRecent(first)
        assertEquals(first, (history.page as HistoryPage.Report).value.run)
        history.back()
        assertNull(history.page)
        assertTrue(calls.isEmpty())
        history.open()
        history.select(first.id)
        history.back()
        assertEquals(HistoryPage.ListRuns, history.page)
    }

    @Test fun pagesUseOneExtraRowWithoutSkippingIt() {
        history.open()
        assertTrue(history.more)
        assertEquals(20, history.rows.size)
        history.load()
        assertFalse(history.more)
        assertEquals(List(22) { it.toString() }, history.rows.map { it.id })
        assertEquals(listOf("runs 0 21", "runs 20 21"), calls)
        history.back()
        assertNull(history.page)
    }

    @Test fun runningAndFinishedUndoCannotBePreviewed() {
        for (state in listOf("running", "undone", "unknown")) {
            selected = first.copy(state = state)
            history.select(first.id)
            history.preview()
            history.confirm()
            assertTrue(history.page is HistoryPage.Report)
        }
        assertTrue(calls.isEmpty())
        assertEquals(R.string.ih_interrupted, historyState(first.state))
        assertTrue(first.copy(state = "undoing").canPreview)
    }

    @Test fun cancelDiscardsPermissionAndResultUsesActualCounts() {
        history.select(first.id)
        history.confirm()
        history.preview()
        assertEquals(previewCounts, (history.page as HistoryPage.Preview).counts)
        history.back()
        history.confirm()
        assertEquals(listOf("preview first"), calls)
        history.preview()
        history.confirm()
        history.confirm()
        assertEquals(1, changes)
        assertEquals(actual, (history.page as HistoryPage.Result).counts)
        assertEquals(listOf("preview first", "preview first", "undo first"), calls)
    }

    @Test fun noEligibleFilesCannotBeConfirmed() {
        previewCounts = UndoCounts(changed = 3)
        history.select(first.id)
        history.preview()
        history.confirm()
        assertEquals(listOf("preview first"), calls)
    }

    @Test fun failedPreviewAndPartialUndoNeverReplayTheWrite() {
        history.select(first.id)
        fail = true
        history.preview()
        history.confirm()
        assertEquals(R.string.ih_preview_error, history.error)
        fail = false
        history.preview()
        fail = true
        history.confirm()
        history.confirm()
        assertEquals(R.string.ih_undo_error, history.error)
        assertTrue(history.page is HistoryPage.Unfinished)
        assertEquals(1, changes)
        assertEquals(listOf("preview first", "preview first", "undo first"), calls)
    }

    @Test fun failedReportRetriesTheSameRunInsteadOfPaging() {
        history.open()
        fail = true
        history.select(first.id)
        assertEquals(R.string.ih_read_error, history.error)
        fail = false
        history.retryList()
        assertNull(history.error)
        assertEquals(first, (history.page as HistoryPage.Report).value.run)
        assertEquals(listOf("runs 0 21"), calls)
    }

    @Test fun leavingWhileUndoRunsPreservesOneWriteAndItsResult() {
        val pending = ArrayDeque<Runnable>()
        val dispatcher = object : CoroutineDispatcher() {
            override fun dispatch(context: CoroutineContext, block: Runnable) {
                pending.addLast(block)
            }
        }
        val state = ImportHistory(CoroutineScope(Dispatchers.Unconfined), { journal }, { changes++ }, dispatcher)
        state.select(first.id)
        pending.removeFirst().run()
        state.preview()
        pending.removeFirst().run()
        state.confirm()
        state.close()
        state.open()
        state.confirm()
        assertTrue(state.busy)
        assertEquals(1, pending.size)
        pending.removeFirst().run()
        assertEquals(actual, (state.page as HistoryPage.Result).counts)
        assertFalse(state.busy)
        assertEquals(1, changes)
    }

    @Test fun previousResultsKeepLateEditsSeparateFromNormalMoves() {
        val outcomes = mapOf(
            "moved" to 3u, "changed" to 1u, "used" to 2u,
            "missing" to 4u, "uncertain" to 5u, "changed_in_trash" to 6u,
        )
        assertEquals(UndoCounts(3, 1, 2, 4, 5, 6), outcomes.undoCounts())
        assertEquals(UndoCounts(), emptyMap<String, UInt>().undoCounts())
    }
}
