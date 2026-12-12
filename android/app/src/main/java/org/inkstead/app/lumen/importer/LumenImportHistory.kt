// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.importer

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.runtime.produceState
import androidx.compose.foundation.layout.Row
import androidx.compose.ui.Alignment
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.pluralStringResource
import org.inkstead.app.lumen.extras.TonalAction
import org.inkstead.app.lumen.library.lumenSegment
import org.inkstead.inkdesign.LumenSettingsTile
import org.inkstead.inkdesign.LumenTileHue
import androidx.compose.ui.res.painterResource
import androidx.compose.material3.Icon
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import java.text.DateFormat
import java.util.Date
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.library.ImportApp
import org.inkstead.app.library.NotebookFiles
import org.inkstead.app.library.NotebookImportIssue
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.lumenCard

internal fun historyState(state: String) = when (state) {
    "running" -> R.string.ih_running
    "complete" -> R.string.ih_complete
    "interrupted" -> R.string.ih_interrupted
    "undoing" -> R.string.ih_undoing
    "undone" -> R.string.ih_undone
    else -> R.string.ih_unknown
}

internal fun historySource(source: String): Int? = when (source) {
    "file" -> R.string.ih_file
    "folder" -> R.string.ih_folder
    "archive" -> R.string.ih_archive
    "encrypted_archive" -> R.string.ih_encrypted
    "backup" -> R.string.ih_backup
    "notebook" -> R.string.ih_notebook
    "pdf-notebook" -> R.string.ih_pdf_notebook
    "office" -> R.string.ih_office
    "web_page" -> R.string.ih_web
    "recording", "spoken_recording" -> R.string.ih_audio
    "pack" -> R.string.ih_pack
    else -> null
}

@Composable
private fun sourceName(source: String): String {
    historySource(source)?.let { return stringResource(it) }
    if (source == "pdf" || source == "pdf_export") return importLtr("PDF")
    return ImportApp.entries.firstOrNull { it.name.equals(source, ignoreCase = true) }
        ?.let { importLtr(it.title) } ?: stringResource(R.string.ih_export)
}

@Composable
private fun timestamp(ms: Long): String {
    val locale = LocalResources.current.configuration.locales[0]
    return DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.MEDIUM, locale).format(Date(ms))
}

internal fun HistoryRun.contents(): List<Pair<Int, Long>> = listOf(
    R.string.imp_stat_notes to notes,
    R.string.imp_stat_notebooks to notebooks,
    R.string.imp_stat_files to files,
).filter { it.second > 0 }

@Composable
private fun summary(run: HistoryRun): String {
    val labels = run.contents().map { (label, count) ->
        stringResource(R.string.lumen_import_count, stringResource(label), count)
    }
    val issues = if (run.issues > 0) {
        pluralStringResource(R.plurals.imp_report_look, run.issues.coerceAtMost(Int.MAX_VALUE.toLong()).toInt(), run.issues)
    } else null
    return importCounts((labels + listOfNotNull(issues)).joinToString(" · "))
}

@Composable
internal fun EarlierImports(history: ImportHistory) {
    val recent = produceState(emptyList<HistoryRun>(), history) { value = history.recent() }
    val ink = LocalInkColors.current
    Column(Modifier.fillMaxWidth()) {
        Row(
            Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = history::open)
                .heightIn(min = 48.dp).testTag("importHistory"),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(stringResource(R.string.lumen_import_earlier), Modifier.weight(1f).semantics { heading() },
                style = MaterialTheme.typography.titleLarge)
            Icon(painterResource(R.drawable.ic_chevron_right), null, tint = ink.onSurfaceMuted)
        }
        if (recent.value.isNotEmpty()) {
            Column(Modifier.fillMaxWidth().testTag("importRecent"), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                recent.value.forEachIndexed { index, run ->
                    HistoryRow(run, Modifier.lumenSegment(index, recent.value.size).testTag("recentImport-$index")) {
                        history.openRecent(run)
                    }
                }
            }
        }
    }
}

@Composable
private fun HistoryRow(run: HistoryRun, modifier: Modifier, select: () -> Unit) {
    val ink = LocalInkColors.current
    val (icon, hue) = when (run.source.lowercase()) {
        "folder", "obsidian" -> R.drawable.ic_folder to LumenTileHue.Purple
        "pdf", "pdf_export", "pdf-notebook", "noteful", "starnote" -> R.drawable.ic_pdf to LumenTileHue.Red
        "archive", "backup", "encrypted_archive" -> R.drawable.ic_import to LumenTileHue.Teal
        "notebook", "goodnotes" -> R.drawable.ic_notebook to LumenTileHue.Cobalt
        else -> R.drawable.ic_file to LumenTileHue.Blue
    }
    val date = DateFormat.getDateInstance(DateFormat.MEDIUM, LocalResources.current.configuration.locales[0])
    Row(
        modifier.fillMaxWidth().clickable(role = Role.Button, onClickLabel = stringResource(R.string.ih_report), onClick = select)
            .heightIn(min = 60.dp).padding(horizontal = Spacing.s4, vertical = Spacing.s2),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
    ) {
        LumenSettingsTile(painterResource(icon), hue, Modifier.size(40.dp).clip(CircleShape))
        Column(Modifier.weight(1f)) {
            Text(sourceName(run.source), style = MaterialTheme.typography.titleMedium)
            val state = if (run.state == "complete") null else stringResource(historyState(run.state))
            Text(listOfNotNull(date.format(Date(run.startedMs)), summary(run).ifBlank { null }, state).joinToString(" · "),
                style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        Icon(painterResource(R.drawable.ic_chevron_right), null, tint = ink.onSurfaceMuted)
    }
}

@Composable
private fun RunCard(run: HistoryRun, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(
        modifier.fillMaxWidth().lumenCard().padding(Spacing.s4),
        verticalArrangement = Arrangement.spacedBy(Spacing.s1),
    ) {
        Text(sourceName(run.source), style = MaterialTheme.typography.titleLarge)
        Text(timestamp(run.startedMs), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
        if (run.endedMs != null) Text(stringResource(R.string.ih_end, timestamp(run.endedMs)), style = MaterialTheme.typography.bodyMedium)
        Text(stringResource(historyState(run.state)), style = MaterialTheme.typography.labelLarge, color = ink.accent)
        summary(run).takeIf { it.isNotBlank() }?.let { Text(it, style = MaterialTheme.typography.bodyMedium) }
    }
}

@Composable
private fun HistoryAction(label: Int, tag: String, onClick: () -> Unit, primary: Boolean = false) {
    val modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).testTag(tag)
    if (primary) InkButton(stringResource(label), onClick, modifier)
    else TonalAction(stringResource(label), onClick, modifier)
}

@Composable
private fun CountLine(label: Int, value: Long) {
    if (value > 0) Text(importCounts(stringResource(label, value)), style = MaterialTheme.typography.bodyLarge)
}

@Composable
private fun Outcomes(counts: UndoCounts, preview: Boolean = false) {
    if (counts.copy(otherDevices = false) != UndoCounts()) Column(
        Modifier.importSection(true), verticalArrangement = Arrangement.spacedBy(Spacing.s2),
    ) {
        CountLine(if (preview) R.string.ih_eligible else R.string.ih_moved, counts.moved)
        if (counts.changedInTrash > 0) CountLine(R.string.ih_late, counts.changedInTrash)
        CountLine(R.string.ih_changed, counts.changed)
        CountLine(R.string.ih_used, counts.used)
        CountLine(R.string.ih_uncertain, counts.uncertain)
        CountLine(R.string.ih_missing, counts.missing)
    }
    if (preview) {
        Text(stringResource(R.string.ih_keep))
        if (counts.otherDevices) Text(stringResource(R.string.ih_devices), style = MaterialTheme.typography.titleSmall)
    }
}

@Composable
private fun Issue(code: String, count: Int) {
    val label = when (code) {
        "UnsafePath" -> R.string.ex_finding_unsafe
        "Encrypted" -> R.string.ex_finding_encrypted
        "Unreadable" -> R.string.ex_finding_unreadable
        "AppSettings" -> R.string.ih_settings
        "Trash" -> R.string.ih_trash
        "UnresolvedLink" -> R.string.ex_finding_links
        "EncryptedText" -> R.string.ex_finding_encrypted_text
        "MissingAttachment" -> R.string.ex_finding_missing
        "Unsupported" -> R.string.ex_finding_unsupported
        "AppLink" -> R.string.ex_finding_app_links
        else -> null
    }
    val line = if (label != null) stringResource(label, count)
    else NotebookFiles.issueLine(LocalResources.current, NotebookImportIssue(code, count, emptyList()))
    Text(importCounts(line))
}

@Composable
private fun Report(report: HistoryReport, history: ImportHistory) {
    RunCard(report.run, Modifier.testTag("historyReport"))
    val details = report.details.filterValues { it > 0 }
    val issues = report.issues.filterValues { it > 0 }
    if (details.isNotEmpty()) {
        Text(stringResource(R.string.lumen_import_contents), Modifier.semantics { heading() }, style = MaterialTheme.typography.titleLarge)
        Column(Modifier.importSection(true), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            details.forEach { (label, value) -> CountLine(label, value) }
        }
    }
    if (issues.isNotEmpty()) {
        Text(stringResource(R.string.lumen_import_issues), Modifier.semantics { heading() }, style = MaterialTheme.typography.titleLarge)
        Column(Modifier.importSection(true), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            issues.toSortedMap().forEach { (code, count) -> Issue(code, count) }
        }
    }
    if (report.run.state == "undone" || report.outcomes != UndoCounts()) {
        Text(
            stringResource(R.string.ih_previous),
            Modifier.semantics { heading() }.testTag("historyPrevious"),
            style = MaterialTheme.typography.titleMedium,
        )
        Outcomes(report.outcomes)
    }
    if (!history.busy && report.run.canPreview) {
        HistoryAction(R.string.ih_preview, "historyPreview", history::preview)
    }
    if (!history.busy && report.run.state == "running") {
        Text(stringResource(R.string.ih_wait))
        HistoryAction(R.string.ih_refresh, "historyRefresh", { history.select(report.run.id) })
    }
}

@Composable
internal fun LumenImportHistory(history: ImportHistory, page: HistoryPage, close: () -> Unit) {
    val title = when (page) {
        HistoryPage.ListRuns -> R.string.ih_title
        is HistoryPage.Report -> R.string.ih_report
        is HistoryPage.Preview -> R.string.ih_preview
        is HistoryPage.Result -> R.string.ih_result
        is HistoryPage.Unfinished -> R.string.ih_undo
    }
    Column {
        LumenImportHeader(stringResource(title), close, if (page is HistoryPage.Unfinished && history.busy) null else history::back)
        val listScroll = rememberScrollState()
        key(page) {
            val scroll = if (page == HistoryPage.ListRuns) listScroll else rememberScrollState()
            LaunchedEffect(history.error) {
                if (history.error != null) scroll.scrollTo(0)
            }
            Column(
                Modifier.verticalScroll(scroll).padding(horizontal = Spacing.s4).padding(bottom = Spacing.s4),
                verticalArrangement = Arrangement.spacedBy(Spacing.s3),
            ) {
                val status = history.error ?: if (history.busy) R.string.ih_busy else null
                if (status != null) {
                    Text(stringResource(status), Modifier.semantics { liveRegion = LiveRegionMode.Polite })
                }
                when (page) {
                    HistoryPage.ListRuns -> {
                        Text(stringResource(R.string.ih_local), color = LocalInkColors.current.onSurfaceMuted)
                        if (history.rows.isEmpty() && status == null) {
                            Text(stringResource(R.string.ih_empty), Modifier.testTag("historyEmpty"))
                        }
                        if (history.error != null) {
                            HistoryAction(R.string.ih_retry, "historyRetry", history::retryList)
                        }
                        history.rows.forEachIndexed { index, run ->
                            HistoryRow(run, Modifier.lumenCard().testTag("historyRun-$index")) { history.select(run.id) }
                        }
                        if (status == null && history.more) {
                            HistoryAction(R.string.ih_more, "historyMore", history::load)
                        }
                    }
                    is HistoryPage.Report -> Report(page.value, history)
                    is HistoryPage.Preview -> {
                        Text(sourceName(page.report.run.source), style = MaterialTheme.typography.titleMedium)
                        Text(timestamp(page.report.run.startedMs))
                        Outcomes(page.counts, preview = true)
                        if (page.counts.moved > 0) {
                            HistoryAction(R.string.ih_confirm, "historyConfirm", history::confirm, primary = true)
                        }
                        HistoryAction(R.string.cancel, "historyCancel", history::back)
                    }
                    is HistoryPage.Result -> {
                        Text(stringResource(R.string.ih_actual), Modifier.testTag("historyResult"))
                        Outcomes(page.counts)
                        HistoryAction(R.string.ih_report, "historyReopen", { history.select(page.run.id) })
                        HistoryAction(R.string.done, "historyDone", history::back)
                    }
                    is HistoryPage.Unfinished -> if (!history.busy) {
                        HistoryAction(R.string.ih_report, "historyReopen", { history.select(page.id) })
                    }
                }
            }
        }
    }
}
