// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.importer

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R

internal interface ImportJournal {
    fun runs(offset: Int, limit: Int): List<HistoryRun>
    fun report(id: String): HistoryReport
    fun preview(id: String): UndoCounts
    fun undo(id: String): UndoCounts
}

internal data class HistoryRun(
    val id: String,
    val source: String,
    val startedMs: Long,
    val endedMs: Long?,
    val state: String,
    val notes: Long,
    val notebooks: Long,
    val files: Long,
    val issues: Long,
) {
    val canPreview get() = state == "complete" || state == "interrupted" || state == "undoing"
}

internal data class HistoryReport(
    val run: HistoryRun,
    val details: Map<Int, Long>,
    val issues: Map<String, Int>,
    val outcomes: UndoCounts,
)

internal data class UndoCounts(
    val moved: Long = 0,
    val changed: Long = 0,
    val used: Long = 0,
    val missing: Long = 0,
    val uncertain: Long = 0,
    val changedInTrash: Long = 0,
    val otherDevices: Boolean = false,
)

internal fun Map<String, UInt>.undoCounts() = UndoCounts(
    moved = get("moved")?.toLong() ?: 0,
    changed = get("changed")?.toLong() ?: 0,
    used = get("used")?.toLong() ?: 0,
    missing = get("missing")?.toLong() ?: 0,
    uncertain = get("uncertain")?.toLong() ?: 0,
    changedInTrash = get("changed_in_trash")?.toLong() ?: 0,
)

internal sealed interface HistoryPage {
    data object ListRuns : HistoryPage
    data class Report(val value: HistoryReport) : HistoryPage
    data class Preview(val report: HistoryReport, val counts: UndoCounts) : HistoryPage
    data class Result(val run: HistoryRun, val counts: UndoCounts) : HistoryPage
    data class Unfinished(val id: String) : HistoryPage
}

/** Owned by the library's ImportFlow so rotation never repeats a write or loses a preview. */
internal class ImportHistory(
    private val scope: CoroutineScope,
    private val journal: () -> ImportJournal,
    private val changed: () -> Unit,
    private val io: CoroutineDispatcher = Dispatchers.IO,
) {
    var page by mutableStateOf<HistoryPage?>(null)
        private set
    var rows by mutableStateOf(emptyList<HistoryRun>())
        private set
    var more by mutableStateOf(false)
        private set
    var busy by mutableStateOf(false)
        private set
    var error by mutableStateOf<Int?>(null)
        private set
    private var work: Job? = null
    private var failedRun: String? = null
    private var applying = false
    private var fromRecent = false

    suspend fun recent(): List<HistoryRun> = withContext(io) {
        try {
            journal().runs(0, 2)
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            // The full history page owns errors and retry.
            emptyList()
        }
    }

    fun open() {
        if (page != null) return
        page = HistoryPage.ListRuns
        rows = emptyList()
        more = false
        load()
    }

    fun load() {
        if (page != HistoryPage.ListRuns) return
        val offset = rows.size
        request(R.string.ih_read_error, { runs(offset, PAGE_SIZE + 1) }) { batch ->
            rows = (rows + batch.take(PAGE_SIZE)).distinctBy { it.id }
            more = batch.size > PAGE_SIZE
        }
    }

    fun retryList() {
        failedRun?.let { select(it) } ?: load()
    }

    fun openRecent(run: HistoryRun) {
        if (busy || page != null) return
        page = HistoryPage.ListRuns
        fromRecent = true
        more = false
        rows = listOf(run)
        select(run.id)
    }

    fun select(id: String) {
        request(R.string.ih_read_error, { report(id) }, id) { report ->
            rows = rows.map { if (it.id == id) report.run else it }
            page = HistoryPage.Report(report)
        }
    }

    fun preview() {
        val report = (page as? HistoryPage.Report)?.value ?: return
        if (!report.run.canPreview) return
        request(R.string.ih_preview_error, { preview(report.run.id) }) {
            page = HistoryPage.Preview(report, it)
        }
    }

    fun confirm() {
        val preview = page as? HistoryPage.Preview ?: return
        if (busy || preview.counts.moved == 0L) return
        val run = preview.report.run
        // Consume the confirmation before launching. A partial failure needs a fresh report.
        applying = true
        page = HistoryPage.Unfinished(run.id)
        request(R.string.ih_undo_error, { undo(run.id) }) {
            page = HistoryPage.Result(run, it)
        }
    }

    fun back() {
        if (applying) return
        val current = page
        cancelRead()
        when (current) {
            is HistoryPage.Preview -> page = HistoryPage.Report(current.report)
            is HistoryPage.Report -> if (fromRecent) close() else page = HistoryPage.ListRuns
            is HistoryPage.Result, is HistoryPage.Unfinished -> {
                close()
                open()
            }
            else -> close()
        }
    }

    fun close() {
        if (applying) return
        cancelRead()
        fromRecent = false
        page = null
        rows = emptyList()
    }

    private fun cancelRead() {
        work?.cancel()
        busy = false
        error = null
        failedRun = null
    }

    private fun <T> request(message: Int, call: ImportJournal.() -> T, runId: String? = null, accept: (T) -> Unit) {
        if (busy) return
        busy = true
        error = null
        failedRun = null
        work = scope.launch {
            try {
                accept(withContext(io) { journal().call() })
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                failedRun = runId
                error = message
            } finally {
                if (isActive) {
                    busy = false
                    if (applying) {
                        applying = false
                        changed()
                    }
                }
            }
        }
    }

    private companion object {
        const val PAGE_SIZE = 20
    }
}
