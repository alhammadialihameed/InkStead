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
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalAppLocked
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkLoader
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.encryption.AppLockGuards
import org.inkstead.app.exchange.EncryptedArchiveRules
import org.inkstead.app.exchange.EncryptedExportPasswordError
import org.inkstead.app.exchange.ExchangeBridge
import org.inkstead.app.exchange.ExportFormat
import org.inkstead.app.exchange.ImportFinding
import org.inkstead.app.exchange.ImportReport
import org.inkstead.app.exchange.ImportSource
import org.inkstead.app.library.LibraryPaths
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkPasswordField
import java.io.File

/**
 * Export from the library (M8, SYN-21, SYN-22): the work runs off the main thread and ends in
 * the share sheet. Imports (ORG-15, ORG-16) run in [ImportFlow]. Null when the core has no
 * export and import API.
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

    /**
     * Exports several items in one go (#313, Select's Export), each in its first format (a
     * notebook or note as PDF, a folder as .zip), and shares the files together.
     */
    fun exportAll(items: List<org.inkstead.app.library.LibraryItem>) {
        val support = support ?: return
        if (busy != null) return
        val jobs = items.mapNotNull { item -> ExportFormat.formats(item.kind).firstOrNull()?.let { item.path to it } }
        if (jobs.isEmpty()) return
        busy = R.string.ex_exporting
        scope.launch {
            val files = runCatching {
                withContext(Dispatchers.IO) {
                    val dir = File(context.cacheDir, "export/${System.nanoTime()}").apply { mkdirs() }
                    jobs.flatMap { (path, format) -> support.export(repository.library, path, format, dir.absolutePath, 300, false).map(::File) }
                }
            }
            busy = null
            files
                .onSuccess { shareFiles(context, it) }
                .onFailure { snackbar.showSnackbar(context.getString(R.string.ex_export_failed)) }
        }
    }

    /**
     * Writes a password-encrypted `.zip.age` archive of the whole library and hands it to the
     * share sheet. Blocked while the app lock is active.
     */
    fun exportEncryptedLibrary(password: String, withHistory: Boolean = false) {
        val support = support ?: return
        if (busy != null) return
        if (!AppLockGuards.canExportEncrypted(AppLockController.of(context).locked)) return
        if (password.isEmpty()) return
        busy = R.string.ex_exporting
        scope.launch {
            val file = runCatching {
                withContext(Dispatchers.IO) {
                    val dir = File(context.cacheDir, "export/${System.nanoTime()}").apply { mkdirs() }
                    File(support.exportEncryptedLibrary(repository.library, dir.absolutePath, withHistory, password))
                }
            }
            busy = null
            file
                .onSuccess { out ->
                    if (AppLockGuards.canExportEncrypted(AppLockController.of(context).locked)) {
                        shareFiles(context, listOf(out))
                    }
                }
                .onFailure { snackbar.showSnackbar(context.getString(R.string.ex_export_failed)) }
        }
    }
}

/** The library's [Exchange] for exports; null without the core API. Imports go through [ImportFlow]. */
@Composable
fun rememberExchange(repository: InkRepository, snackbar: SnackbarHostState): Exchange? {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val exchange = remember(repository) { Exchange(context.applicationContext, repository, scope, snackbar) }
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

/**
 * Password prompt for exporting the whole library as an encrypted `.zip.age` archive (flow 8).
 * Validates non-empty and matching passwords and blocks export while the app is locked.
 */
@Composable
fun EncryptedExportDialog(
    onDismiss: () -> Unit,
    onExport: (String) -> Unit,
) {
    val ink = LocalInkColors.current
    val appLocked = LocalAppLocked.current
    var password by remember { mutableStateOf("") }
    var confirm by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<EncryptedExportPasswordError?>(null) }

    fun submit() {
        if (!AppLockGuards.canExportEncrypted(appLocked)) return
        val validation = EncryptedArchiveRules.validateExportPassword(password, confirm)
        if (validation != null) {
            error = validation
            return
        }
        onExport(password)
    }

    val errorText = when (error) {
        EncryptedExportPasswordError.EMPTY -> stringResource(R.string.ex_encrypted_password_required)
        EncryptedExportPasswordError.MISMATCH -> stringResource(R.string.enc_mismatch)
        null -> null
    }

    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.ex_export_encrypted_zip_age)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                Text(
                    stringResource(R.string.ex_export_encrypted_dialog_body),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurfaceMuted,
                )
                InkPasswordField(
                    value = password,
                    onValueChange = {
                        password = it
                        error = null
                    },
                    label = stringResource(R.string.enc_password),
                    showLabel = stringResource(R.string.password_show),
                    hideLabel = stringResource(R.string.password_hide),
                    error = if (error == EncryptedExportPasswordError.EMPTY) errorText else null,
                    fieldModifier = Modifier.testTag("encryptedExportPassword"),
                )
                InkPasswordField(
                    value = confirm,
                    onValueChange = {
                        confirm = it
                        error = null
                    },
                    label = stringResource(R.string.enc_repeat_password),
                    showLabel = stringResource(R.string.password_show),
                    hideLabel = stringResource(R.string.password_hide),
                    error = if (error == EncryptedExportPasswordError.MISMATCH) errorText else null,
                    fieldModifier = Modifier.testTag("encryptedExportConfirm"),
                )
            }
        },
        confirmButton = {
            InkButton(
                stringResource(R.string.ex_export_action),
                ::submit,
                enabled = !appLocked,
                modifier = Modifier.testTag("encryptedExportConfirmButton"),
            )
        },
        dismissButton = {
            InkButton(
                stringResource(R.string.cancel),
                onDismiss,
                style = InkButtonStyle.Quiet,
                modifier = Modifier.testTag("encryptedExportCancelButton"),
            )
        },
        modifier = Modifier.testTag("encryptedExportDialog"),
    )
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
    val chooser = Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    org.inkstead.app.encryption.AppLockController.of(context).runOrDeferWhileLocked {
        runCatching { context.startActivity(chooser) }
    }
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
