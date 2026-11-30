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
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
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
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkLoader
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.exchange.ExchangeBridge
import org.inkstead.app.exchange.ExchangeSupport
import org.inkstead.app.exchange.ExportFormat
import org.inkstead.app.exchange.ImportFinding
import org.inkstead.app.exchange.ImportReport
import org.inkstead.app.exchange.ImportSource
import org.inkstead.app.exchange.WaitingExports
import org.inkstead.app.library.LibraryPaths
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import java.io.File

/** What an [Exchange] needs: the core's export, null without it, and where the files go. Tests put in their own. */
internal class ExchangePorts(val support: ExchangeSupport?, val share: (Context, List<File>) -> Unit)

internal val LocalExchangePorts = staticCompositionLocalOf { ExchangePorts(ExchangeBridge.support, ::shareFiles) }

/**
 * Whether something may open now. Only when this window is on screen and Inkstead isn't locked. A lock that is due shows
 * when its window comes back, so a window that isn't on screen counts as locked. The same goes for a lock that can't be
 * read. Ask on the main thread right before opening, with nothing that suspends in between.
 */
internal class OpenGate(private val window: Lifecycle, private val locked: () -> Boolean) {
    fun isOpen(): Boolean = runCatching { window.currentState.isAtLeast(Lifecycle.State.STARTED) && !locked() }.getOrDefault(false)
}

/** The exports that wait, in app storage that other apps can't be given anything from. */
private fun waitingExports(context: Context) =
    WaitingExports(root = File(context.noBackupFilesDir, "exports"), shared = File(context.cacheDir, "export"))

/** Opens finished exports, and only when [gate] says so at that moment. */
internal class ExportOpener(
    private val context: Context,
    private val ports: ExchangePorts,
    private val gate: OpenGate,
    val exports: WaitingExports,
) {
    val isOpen: Boolean get() = gate.isOpen()

    /** Opens export [id]. False when something is locked, or when it couldn't be opened; it waits then. Main thread. */
    fun open(id: String): Boolean {
        if (!gate.isOpen()) return false
        val files = exports.release(id) ?: return false
        ports.share(context, files)
        return true
    }
}

@Composable
private fun rememberExportOpener(): ExportOpener {
    val app = LocalContext.current.applicationContext
    val ports = LocalExchangePorts.current
    val window = LocalLifecycleOwner.current.lifecycle
    return remember(app, ports, window) { ExportOpener(app, ports, OpenGate(window) { AppLockController.of(app).locked }, waitingExports(app)) }
}

/**
 * Export from the library (M8, SYN-21, SYN-22): the work runs off the main thread and ends in
 * the share sheet. Imports (ORG-15, ORG-16) run in [ImportFlow]. Null when the core has no
 * export and import API.
 *
 * Every export here goes through [start]. When it ends, it opens only if this window is on screen and nothing is
 * locked ([OpenGate]). Otherwise it waits in private storage, and [WaitingExportHost] asks the person after the unlock.
 * One that fails is reported there too.
 */
@Stable
class Exchange internal constructor(
    private val repository: InkRepository,
    private val scope: CoroutineScope,
    private val support: ExchangeSupport?,
    private val opener: ExportOpener,
) {
    @get:StringRes
    var busy by mutableStateOf<Int?>(null)
        private set

    /** Exports the item at [path] ("" is the whole library) as [format]. */
    fun export(path: String, format: ExportFormat) = start { support, dir ->
        support.export(repository.library, path, format, dir.absolutePath, 300, false).map(::File)
    }

    /**
     * Exports several items in one go (#313, Select's Export), each in its first format (a
     * notebook or note as PDF, a folder as .zip), and shares the files together.
     */
    fun exportAll(items: List<org.inkstead.app.library.LibraryItem>) {
        val jobs = items.mapNotNull { item -> ExportFormat.formats(item.kind).firstOrNull()?.let { item.path to it } }
        if (jobs.isEmpty()) return
        start { support, dir ->
            jobs.flatMap { (path, format) -> support.export(repository.library, path, format, dir.absolutePath, 300, false).map(::File) }
        }
    }

    private fun start(make: (ExchangeSupport, File) -> List<File>) {
        val support = support ?: return
        if (busy != null) return
        busy = R.string.ex_exporting
        scope.launch {
            var id: String? = null
            try {
                // It also finishes when this screen goes away. Then it isn't opened here, so it waits.
                withContext(Dispatchers.IO + NonCancellable) { id = opener.exports.make { dir -> make(support, dir) } }
                ensureActive()
                busy = null
                id?.let(opener::open)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                // Its empty folder is still there, and WaitingExportHost says that it didn't finish.
                // Only its kind: its text may have a note's name in it.
                android.util.Log.w("Inkstead", "The export failed: ${e.javaClass.simpleName}")
            } finally {
                busy = null
                id?.let(opener.exports::letGo)
            }
        }
    }
}

/** The library's [Exchange] for exports; null without the core API. Imports go through [ImportFlow]. */
@Composable
fun rememberExchange(repository: InkRepository): Exchange? {
    val scope = rememberCoroutineScope()
    val support = LocalExchangePorts.current.support
    val opener = rememberExportOpener()
    val exchange = remember(repository, support, opener) { Exchange(repository, scope, support, opener) }
    return if (support != null) exchange else null
}

/**
 * Asks about an export that finished while Inkstead was locked or closed, and says when one didn't finish. Once for the
 * whole app, so also with a notebook open. Nothing shows while Inkstead is locked or when that can't be read, and never
 * a name. Only an answer closes these, so no export is left behind unseen.
 */
@Composable
internal fun WaitingExportHost() {
    val context = LocalContext.current
    val window = LocalLifecycleOwner.current
    val scope = rememberCoroutineScope()
    val opener = rememberExportOpener()
    var found by remember(opener) { mutableStateOf(WaitingExports.Waiting()) }
    // The export that was tried, but couldn't be opened.
    var failed by remember(opener) { mutableStateOf<String?>(null) }
    val locked = runCatching { AppLockController.of(context).locked }.getOrDefault(true)

    suspend fun look() {
        found = withContext(Dispatchers.IO) { opener.exports.waiting() }
    }
    LaunchedEffect(opener, window, locked) {
        // Each time this window comes back, after an unlock or a restart, and when an export ends, opens or goes.
        if (!locked) window.repeatOnLifecycle(Lifecycle.State.STARTED) { WaitingExports.changes.collect { look() } }
    }
    if (locked) return
    val id = found.ready.firstOrNull()
    if (id != null) {
        InkAlertDialog(
            onDismissRequest = {},
            confirmButton = {
                InkButton(
                    stringResource(R.string.nb_share),
                    {
                        // Another window may have taken it: then it isn't there any more, and the next look says so.
                        failed = if (opener.isOpen && !opener.open(id)) id else null
                        scope.launch { look() }
                    },
                    style = InkButtonStyle.Quiet,
                    modifier = Modifier.testTag("waitingExportShare"),
                )
            },
            dismissButton = {
                InkButton(
                    stringResource(R.string.ex_waiting_remove),
                    { if (opener.isOpen) scope.launch { withContext(Dispatchers.IO + NonCancellable) { opener.exports.remove(id) } } },
                    style = InkButtonStyle.Quiet,
                    modifier = Modifier.testTag("waitingExportRemove"),
                )
            },
            title = { Text(stringResource(R.string.ex_waiting_title)) },
            text = { Text(stringResource(if (failed == id) R.string.ex_export_failed else R.string.ex_waiting_text)) },
            modifier = Modifier.testTag("waitingExport"),
        )
    } else if (found.unfinished) {
        InkAlertDialog(
            onDismissRequest = {},
            confirmButton = {
                InkButton(
                    stringResource(R.string.done),
                    {
                        // What was left of it goes only now that the person has seen this.
                        if (opener.isOpen) scope.launch {
                            withContext(Dispatchers.IO + NonCancellable) { opener.exports.takeUnfinished() }
                            look()
                        }
                    },
                    style = InkButtonStyle.Quiet,
                    modifier = Modifier.testTag("unfinishedExportDone"),
                )
            },
            text = { Text(stringResource(R.string.ex_export_unfinished)) },
            modifier = Modifier.testTag("unfinishedExport"),
        )
    }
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

/** The progress of an export of [exchange]. */
@Composable
fun ExchangeDialogs(exchange: Exchange) {
    exchange.busy?.let { message ->
        InkAlertDialog(
            onDismissRequest = {},
            confirmButton = {},
            text = {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    InkLoader(LocalInkColors.current.accent, InkTokens.Ink.hlYellow, Modifier.size(32.dp))
                    Text(stringResource(message), style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(start = Spacing.s4))
                }
            },
            modifier = Modifier.testTag("exchangeProgress"),
        )
    }
}

/** A finding of the core's import report as its title and the line under it. */
internal fun findingText(context: Context, finding: ImportFinding, report: ImportReport): Pair<String, String> {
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
internal fun copyDocument(context: Context, uri: Uri, dir: File): File {
    val name = displayName(context, uri) ?: "Import.zip"
    val out = File(dir, LibraryPaths.cleanName(name) ?: "Import.zip")
    context.contentResolver.openInputStream(uri)?.use { input -> out.outputStream().use { input.copyTo(it) } }
        ?: throw java.io.FileNotFoundException(uri.toString())
    return out
}

internal fun displayName(context: Context, uri: Uri): String? =
    context.contentResolver.query(uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
        if (c.moveToFirst()) c.getString(0) else null
    }

/**
 * Copies a folder picked with the Storage Access Framework into [dir], keeping its tree, so the
 * core can read it as files. Returns the copy.
 */
internal fun copyTree(context: Context, tree: Uri, dir: File): File {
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
