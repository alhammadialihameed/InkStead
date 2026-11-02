// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import android.webkit.MimeTypeMap
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.StringRes
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import java.io.File
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.exchange.ExchangeBridge
import org.inkstead.app.exchange.ExportFormat
import org.inkstead.app.exchange.ImportFinding
import org.inkstead.app.exchange.ImportReport
import org.inkstead.app.exchange.ImportSource
import org.inkstead.app.library.LibraryPaths

/**
 * Export and import from the library (M8, SYN-21, SYN-22, ORG-15, ORG-16): the work runs off
 * the main thread, an export ends in the share sheet, an import in the report (flow 1, Report
 * A2). Null when the core has no export and import API.
 */
@Stable
class Exchange internal constructor(
    private val context: Context,
    private val repository: InkRepository,
    private val scope: CoroutineScope,
    private val snackbar: SnackbarHostState,
) {
    @get:StringRes
    var busy by mutableStateOf<Int?>(null)
        private set
    var report by mutableStateOf<ImportReport?>(null)
    internal var pickArchive: () -> Unit = {}
    internal var pickVault: () -> Unit = {}
    internal var pickAppExport: () -> Unit = {}
    internal var parent = ""

    private val support get() = ExchangeBridge.support

    fun export(path: String, format: ExportFormat) {
        val support = support ?: return
        if (busy != null) return
        busy = R.string.ex_exporting
        scope.launch {
            val files = runCatching {
                withContext(Dispatchers.IO) {
                    // Only the cache's export/ folder is shared through the FileProvider.
                    val dir = File(context.cacheDir, "export/${System.nanoTime()}").apply { mkdirs() }
                    support.export(repository.library, path, format, dir.absolutePath, 300, false).map(::File)
                }
            }
            busy = null
            files
                .onSuccess { shareFiles(context, it) }
                .onFailure { snackbar.showSnackbar(context.getString(R.string.ex_export_failed)) }
        }
    }

    fun importArchive(folder: String) {
        parent = folder
        pickArchive()
    }

    fun importVault(folder: String) {
        parent = folder
        pickVault()
    }

    /** An Evernote `.enex` or a OneNote `.mht`; the core tells them apart by name (ORG-19). */
    fun importAppExport(folder: String) {
        parent = folder
        pickAppExport()
    }

    internal enum class Kind { Archive, Folder, AppExport }

    internal fun run(copy: (File) -> File, kind: Kind) {
        val support = support ?: return
        val parent = parent
        busy = R.string.ex_importing
        scope.launch {
            val result = runCatching {
                withContext(Dispatchers.IO) {
                    val dir = File(context.cacheDir, "import/${System.nanoTime()}").apply { mkdirs() }
                    try {
                        val source = copy(dir)
                        when (kind) {
                            Kind.Folder -> support.importFolder(repository.library, source.absolutePath, parent)
                            Kind.Archive -> support.importArchive(repository.library, source.absolutePath, parent)
                            Kind.AppExport -> support.importAppExport(repository.library, source.absolutePath, parent)
                        }
                    } finally {
                        dir.deleteRecursively()
                    }
                }
            }
            busy = null
            repository.changed()
            result
                .onSuccess { report = it }
                .onFailure { snackbar.showSnackbar(context.getString(R.string.ex_import_failed)) }
        }
    }
}

/** The library's [Exchange], with its two pickers; null without the core API. */
@Composable
fun rememberExchange(repository: InkRepository, snackbar: SnackbarHostState): Exchange? {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val exchange = remember(repository) { Exchange(context.applicationContext, repository, scope, snackbar) }
    val archive = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) exchange.run({ dir -> copyDocument(context, uri, dir) }, Exchange.Kind.Archive)
    }
    // .enex and .mht have no MIME type Android knows, so any file can be picked.
    val appExport = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) exchange.run({ dir -> copyDocument(context, uri, dir) }, Exchange.Kind.AppExport)
    }
    val vault = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri ->
        if (uri != null) exchange.run({ dir -> copyTree(context, uri, dir) }, Exchange.Kind.Folder)
    }
    exchange.pickArchive = { archive.launch(arrayOf("application/zip", "application/x-zip-compressed")) }
    exchange.pickVault = { vault.launch(null) }
    exchange.pickAppExport = { appExport.launch(arrayOf("*/*")) }
    return if (ExchangeBridge.support != null) exchange else null
}

/** "Export as PDF" and the other formats of an item, for its context menu. */
@Composable
fun ExportMenuItems(kind: org.inkstead.app.library.ItemKind, onExport: (ExportFormat) -> Unit) {
    ExportFormat.formats(kind).forEach { format ->
        DropdownMenuItem(
            text = { Text(stringResource(format.label)) },
            leadingIcon = { Icon(painterResource(R.drawable.ic_share), contentDescription = null) },
            onClick = { onExport(format) },
            modifier = Modifier.testTag("export-${format.name}"),
        )
    }
}

@get:StringRes
private val ExportFormat.label: Int
    get() = when (this) {
        ExportFormat.Pdf -> R.string.ex_export_pdf
        ExportFormat.Png -> R.string.ex_export_png
        ExportFormat.Markdown -> R.string.ex_export_markdown
        ExportFormat.Zip -> R.string.ex_export_zip
    }

/** The progress dialog and the report of [exchange]. */
@Composable
fun ExchangeDialogs(exchange: Exchange, onShowFolder: (String) -> Unit) {
    exchange.busy?.let { message ->
        AlertDialog(
            onDismissRequest = {},
            confirmButton = {},
            text = {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    CircularProgressIndicator(Modifier.size(24.dp), strokeWidth = 3.dp)
                    Text(stringResource(message), style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(start = Spacing.s4))
                }
            },
            modifier = Modifier.testTag("exchangeProgress"),
        )
    }
    exchange.report?.let { report ->
        ImportReportSheet(
            report = report,
            onDismiss = { exchange.report = null },
            onShow = {
                exchange.report = null
                onShowFolder(report.folder)
            },
        )
    }
}

/** The import report (ORG-15 step 7, ORG-16 step 8): what came in, and what needs a look. */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun ImportReportSheet(report: ImportReport, onDismiss: () -> Unit, onShow: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val name = LibraryPaths.fileName(report.folder)
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = ink.surface,
        modifier = Modifier.testTag("importReport"),
    ) {
        Column(Modifier.fillMaxWidth().padding(horizontal = Spacing.s6)) {
            Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(Spacing.s6)) {
                Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    Row(verticalAlignment = Alignment.Top) {
                        Icon(painterResource(R.drawable.ic_import), contentDescription = null, tint = ink.accent, modifier = Modifier.size(32.dp))
                        Spacer(Modifier.weight(1f))
                        IconButton(onClick = onDismiss, modifier = Modifier.testTag("reportClose")) {
                            Icon(painterResource(R.drawable.ic_close), contentDescription = stringResource(R.string.close), tint = ink.onSurfaceMuted)
                        }
                    }
                    Text(
                        stringResource(R.string.ex_report_title, isolate(name)),
                        style = MaterialTheme.typography.headlineSmall,
                        color = ink.onSurface,
                        modifier = Modifier.semantics { heading() }.testTag("reportTitle"),
                    )
                    val subtitle = when (report.source) {
                        ImportSource.Obsidian -> R.string.ex_report_from_obsidian
                        ImportSource.Inkstead -> R.string.ex_report_from_inkstead
                        ImportSource.Folder -> R.string.ex_report_from_folder
                        ImportSource.Evernote -> R.string.ex_report_from_evernote
                        ImportSource.OneNote -> R.string.ex_report_from_onenote
                    }
                    Text(stringResource(subtitle, isolate(report.folder)), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                }
                FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                    StatTile(report.notes, R.string.ex_stat_notes)
                    if (report.notebooks > 0) StatTile(report.notebooks, R.string.ex_stat_notebooks)
                    StatTile(report.files, R.string.ex_stat_files)
                    if (report.relinked > 0) StatTile(report.relinked, R.string.ex_stat_relinked)
                }
                val findings = ImportFinding.list(report)
                if (findings.isEmpty()) {
                    Text(stringResource(R.string.ex_report_clean), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                } else {
                    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                        Text(
                            stringResource(R.string.ex_report_look),
                            style = MaterialTheme.typography.titleMedium,
                            color = ink.onSurface,
                            modifier = Modifier.semantics { heading() },
                        )
                        Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.medium, border = BorderStroke(1.dp, ink.outline)) {
                            Column {
                                findings.forEachIndexed { i, finding ->
                                    if (i > 0) HorizontalDivider(color = ink.outline)
                                    FindingRow(finding, report)
                                }
                            }
                        }
                    }
                }
            }
            HorizontalDivider(color = ink.outline, modifier = Modifier.padding(top = Spacing.s4))
            Row(
                horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.fillMaxWidth().padding(vertical = Spacing.s4),
            ) {
                OutlinedButton(onClick = { saveReport(context, report) }, modifier = Modifier.testTag("reportSave")) {
                    Text(stringResource(R.string.ex_report_save))
                }
                Spacer(Modifier.weight(1f))
                Button(
                    onClick = onShow,
                    colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                    modifier = Modifier.testTag("reportShow"),
                ) { Text(stringResource(R.string.ex_report_show)) }
            }
        }
    }
}

@Composable
private fun StatTile(count: Int, @StringRes label: Int) {
    val ink = LocalInkColors.current
    Column(
        Modifier
            .widthIn(min = 140.dp)
            .background(ink.surfaceSunken, MaterialTheme.shapes.medium)
            .padding(Spacing.s4),
    ) {
        Text("%,d".format(count), style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold, color = ink.onSurface)
        Text(stringResource(label), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
    }
}

@Composable
private fun FindingRow(finding: ImportFinding, report: ImportReport) {
    val ink = LocalInkColors.current
    val (title, detail) = findingText(finding, report)
    Row(Modifier.fillMaxWidth().padding(Spacing.s4).testTag("finding-${finding.id}"), verticalAlignment = Alignment.Top) {
        Box(Modifier.size(32.dp).background(ink.warningContainer, CircleShape), contentAlignment = Alignment.Center) {
            Icon(painterResource(R.drawable.ic_alert), contentDescription = null, tint = ink.warning, modifier = Modifier.size(18.dp))
        }
        Column(Modifier.padding(start = Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
            Text(title, style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
            Text(detail, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            finding.entries.take(if (finding.id == "plugins") 0 else 3).forEach { entry ->
                Text(
                    entry,
                    style = MaterialTheme.typography.bodySmall.copy(fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace),
                    color = ink.onSurfaceMuted,
                    maxLines = 1,
                    overflow = TextOverflow.MiddleEllipsis,
                )
            }
        }
    }
}

@Composable
private fun findingText(finding: ImportFinding, report: ImportReport): Pair<String, String> {
    val context = LocalContext.current
    return findingText(context, finding, report)
}

private fun findingText(context: Context, finding: ImportFinding, report: ImportReport): Pair<String, String> {
    val n = finding.count
    return when (finding.id) {
        "links" -> context.getString(R.string.ex_finding_links, n) to context.getString(R.string.ex_finding_links_detail)
        "unsafe" -> context.getString(R.string.ex_finding_unsafe, n) to context.getString(R.string.ex_finding_unsafe_detail)
        "encrypted" -> context.getString(R.string.ex_finding_encrypted, n) to context.getString(
            // A OneNote section is unlocked in OneNote, not unzipped.
            if (report.source == ImportSource.OneNote) R.string.ex_finding_encrypted_onenote_detail else R.string.ex_finding_encrypted_detail
        )
        "unreadable" -> context.getString(R.string.ex_finding_unreadable, n) to context.getString(R.string.ex_finding_unreadable_detail)
        "settings" -> context.getString(R.string.ex_finding_settings) to context.getString(R.string.ex_finding_settings_detail)
        "trash" -> context.getString(R.string.ex_finding_trash) to context.getString(R.string.ex_finding_trash_detail)
        "encryptedText" -> context.getString(R.string.ex_finding_encrypted_text, n) to context.getString(R.string.ex_finding_encrypted_text_detail)
        "missing" -> context.getString(R.string.ex_finding_missing, n) to context.getString(R.string.ex_finding_missing_detail)
        "unsupported" -> context.getString(R.string.ex_finding_unsupported, n) to context.getString(R.string.ex_finding_unsupported_detail)
        "appLinks" -> context.getString(R.string.ex_finding_app_links, n) to context.getString(R.string.ex_finding_app_links_detail)
        else -> context.getString(R.string.ex_finding_plugins) to
            context.getString(R.string.ex_finding_plugins_detail, report.plugins.joinToString(", "))
    }
}

/** The report as a text file, shared. */
private fun saveReport(context: Context, report: ImportReport) {
    val name = LibraryPaths.fileName(report.folder)
    val lines = mutableListOf(context.getString(R.string.ex_report_title, name), "")
    lines += "${context.getString(R.string.ex_stat_notes)}: ${report.notes}"
    lines += "${context.getString(R.string.ex_stat_notebooks)}: ${report.notebooks}"
    lines += "${context.getString(R.string.ex_stat_files)}: ${report.files}"
    lines += "${context.getString(R.string.ex_stat_relinked)}: ${report.relinked}"
    ImportFinding.list(report).forEach { finding ->
        lines += ""
        lines += findingText(context, finding, report).first
        finding.entries.forEach { lines += "  $it" }
    }
    val dir = File(context.cacheDir, "export/${System.nanoTime()}").apply { mkdirs() }
    val file = File(dir, LibraryPaths.cleanName("${context.getString(R.string.ex_report_file)} $name.txt") ?: "report.txt")
    file.writeText(lines.joinToString("\n"))
    shareFiles(context, listOf(file))
}

/** Hands the exported files to the share sheet through the app's FileProvider. */
internal fun shareFiles(context: Context, files: List<File>) {
    if (files.isEmpty()) return
    val uris = files.map { FileProvider.getUriForFile(context, context.packageName + ".files", it) }
    val types = files.map { mimeOf(it.name) }.distinct()
    val send = if (uris.size == 1) {
        Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_STREAM, uris[0])
    } else {
        Intent(Intent.ACTION_SEND_MULTIPLE).putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList(uris))
    }.apply {
        type = types.singleOrNull() ?: "*/*"
        clipData = ClipData.newRawUri(null, uris[0]).also { clip -> uris.drop(1).forEach { clip.addItem(ClipData.Item(it)) } }
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
    context.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
}

internal fun mimeOf(name: String): String {
    val ext = name.substringAfterLast('.', "").lowercase()
    return when (ext) {
        "md" -> "text/markdown"
        "zip" -> "application/zip"
        else -> MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "application/octet-stream"
    }
}

/** Copies a picked document into [dir] under its own name. */
private fun copyDocument(context: Context, uri: Uri, dir: File): File {
    val name = displayName(context, uri) ?: "Import.zip"
    val out = File(dir, LibraryPaths.cleanName(name) ?: "Import.zip")
    context.contentResolver.openInputStream(uri)?.use { input -> out.outputStream().use { input.copyTo(it) } }
        ?: throw java.io.FileNotFoundException(uri.toString())
    return out
}

private fun displayName(context: Context, uri: Uri): String? =
    context.contentResolver.query(uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
        if (c.moveToFirst()) c.getString(0) else null
    }

/**
 * Copies a folder picked with the Storage Access Framework into [dir], keeping its tree, so the
 * core can read it as files. Returns the copy.
 */
private fun copyTree(context: Context, tree: Uri, dir: File): File {
    val rootId = DocumentsContract.getTreeDocumentId(tree)
    val rootName = queryName(context, DocumentsContract.buildDocumentUriUsingTree(tree, rootId)) ?: "Vault"
    val root = File(dir, LibraryPaths.cleanName(rootName) ?: "Vault").apply { mkdirs() }
    fun copy(docId: String, into: File, depth: Int) {
        if (depth > 64) return
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, docId)
        val columns = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
        )
        context.contentResolver.query(children, columns, null, null, null)?.use { c ->
            while (c.moveToNext()) {
                val id = c.getString(0)
                // Names come from another app; the core checks the tree again.
                val name = c.getString(1)?.takeIf { it.isNotEmpty() && it != "." && it != ".." && '/' !in it } ?: continue
                val target = File(into, name)
                if (c.getString(2) == DocumentsContract.Document.MIME_TYPE_DIR) {
                    target.mkdirs()
                    copy(id, target, depth + 1)
                } else {
                    runCatching {
                        context.contentResolver.openInputStream(DocumentsContract.buildDocumentUriUsingTree(tree, id))?.use { input ->
                            target.outputStream().use { input.copyTo(it) }
                        }
                    }
                }
            }
        }
    }
    copy(rootId, root, 0)
    return root
}

private fun queryName(context: Context, uri: Uri): String? =
    context.contentResolver.query(uri, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)?.use { c ->
        if (c.moveToFirst()) c.getString(0) else null
    }
