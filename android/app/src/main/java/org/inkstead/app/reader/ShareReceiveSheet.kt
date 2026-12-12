// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.capture.QuickCaptureFolderRouting
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.LibraryItem
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/**
 * Pure formatting and routing logic for the Android share receiver (Flow 13: "Save to",
 * "Add to a note…"). Tested directly on JVM.
 */
object ShareReceivePlanner {
    /** Appends shared text/link cleanly to an existing Markdown note's content. */
    fun appendContentToNote(
        existingText: String,
        payloadText: String?,
        url: String?,
        subject: String?,
    ): String {
        val block = buildString {
            if (!subject.isNullOrBlank()) appendLine("## ${subject.trim()}")
            when {
                !payloadText.isNullOrBlank() -> append(payloadText.trim())
                !url.isNullOrBlank() -> append(url.trim())
            }
        }.trim()
        if (block.isEmpty()) return existingText
        val trimmed = existingText.trimEnd()
        return if (trimmed.isEmpty()) "$block\n" else "$trimmed\n\n$block\n"
    }

    /** Picks a safe title for a newly created shared note. */
    fun suggestedNoteTitle(
        subject: String?,
        text: String?,
        url: String?,
        fallback: String = "Shared note",
    ): String {
        val raw = subject?.takeIf { it.isNotBlank() }
            ?: text?.lineSequence()?.firstOrNull { it.isNotBlank() }?.take(48)
            ?: url?.removePrefix("https://")?.removePrefix("http://")?.substringBefore('/')
            ?: fallback
        val clean = raw.replace(Regex("""[\\/:*?"<>|]"""), " ").replace(Regex("""\s+"""), " ").trim().take(60)
        return clean.ifEmpty { fallback }
    }
}

/**
 * Hosted in [org.inkstead.app.ui.InksteadApp]: presents "Save to" (folder picker) and
 * "Add to a note…" whenever another app shares text, links, images, or PDFs to Inkstead.
 */
@Composable
fun ShareReceiveHost(
    repository: InkRepository,
    locked: Boolean,
    onOpenItem: (LibraryItem) -> Unit,
    onOpenWebPage: (String) -> Unit,
    onMessage: (String) -> Unit,
) {
    val payload = PendingShare.payload
    if (payload == null || locked) return

    val context = LocalContext.current
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var folders by remember(payload) { mutableStateOf<List<String>>(listOf("")) }
    var selectedFolder by remember(payload) { mutableStateOf("") }
    var pickingFolder by remember(payload) { mutableStateOf(false) }
    var pickingNote by remember(payload) { mutableStateOf(false) }
    var saving by remember(payload) { mutableStateOf(false) }

    LaunchedEffect(payload) {
        folders = withContext(Dispatchers.IO) { QuickCaptureFolderRouting.listFolders(repository.library) }
    }

    val lumen = org.inkstead.app.ui.LocalAppSettings.current?.lumen?.share == true
    val libraryLabel = stringResource(R.string.library)
    val savedNotice = stringResource(R.string.share_in_saved)
    val addedNotice = stringResource(R.string.share_in_added_to_note)
    val failedNotice = stringResource(R.string.share_in_failed)

    if (pickingNote) {
        NotePickerDialog(
            repository = repository,
            title = R.string.share_in_add_to_note,
            onDismiss = { pickingNote = false },
            onPick = { targetNote ->
                pickingNote = false
                saving = true
                scope.launch {
                    val ok = withContext(Dispatchers.IO) {
                        runCatching {
                            val note = repository.library.openNote(targetNote.path)
                            val updated = ShareReceivePlanner.appendContentToNote(
                                existingText = note.text(),
                                payloadText = payload.text,
                                url = payload.url,
                                subject = payload.subject,
                            )
                            note.setText(updated)
                            note.save()
                            true
                        }.getOrDefault(false)
                    }
                    saving = false
                    PendingShare.consumePayload()
                    if (ok) {
                        repository.changed()
                        onMessage(addedNotice)
                        onOpenItem(targetNote)
                    } else {
                        onMessage(failedNotice)
                    }
                }
            },
        )
        return
    }

    if (pickingFolder) {
        InkAlertDialog(
            onDismissRequest = { pickingFolder = false },
            modifier = Modifier.testTag("shareSaveToFolderDialog"),
            title = { Text(stringResource(R.string.share_in_save_to)) },
            text = {
                LazyColumn(Modifier.fillMaxWidth().heightIn(max = 320.dp)) {
                    items(folders, key = { it }) { folder ->
                        val label = folder.ifEmpty { libraryLabel }
                        Text(
                            label,
                            style = MaterialTheme.typography.bodyLarge,
                            color = ink.onSurface,
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable {
                                    selectedFolder = folder
                                    pickingFolder = false
                                }
                                .padding(vertical = Spacing.s3),
                        )
                    }
                }
            },
            confirmButton = {},
            dismissButton = {
                InkButton(stringResource(R.string.cancel), { pickingFolder = false }, style = InkButtonStyle.Quiet)
            },
        )
        return
    }

    InkAlertDialog(
        onDismissRequest = { if (!saving) PendingShare.consumePayload() },
        modifier = Modifier.testTag("shareReceiveDialog"),
        title = { Text(stringResource(R.string.share_in_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.fillMaxWidth()) {
                val previewText = when {
                    payload.uris.isNotEmpty() -> pluralStringResource(R.plurals.share_in_files_count, payload.uris.size, payload.uris.size)
                    !payload.subject.isNullOrBlank() -> payload.subject
                    !payload.url.isNullOrBlank() -> payload.url
                    else -> payload.text.orEmpty()
                }
                if (lumen) {
                    org.inkstead.app.lumen.share.LumenSharePreview(previewText, payload.uris.isNotEmpty())
                } else Text(
                    previewText,
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurfaceMuted,
                    maxLines = 3,
                    overflow = TextOverflow.Ellipsis,
                )
                if (!lumen) HorizontalDivider(color = ink.outline)
                InkButton(
                    "${stringResource(R.string.share_in_save_to)}: ${selectedFolder.ifEmpty { libraryLabel }}",
                    onClick = { pickingFolder = true },
                    style = InkButtonStyle.Secondary,
                    enabled = !saving,
                    modifier = Modifier.fillMaxWidth().testTag("shareSaveToButton"),
                )
                if (!payload.text.isNullOrBlank() || !payload.url.isNullOrBlank()) {
                    InkButton(
                        stringResource(R.string.share_in_add_to_note),
                        onClick = { pickingNote = true },
                        style = InkButtonStyle.Secondary,
                        enabled = !saving,
                        modifier = Modifier.fillMaxWidth().testTag("shareAddToNoteButton"),
                    )
                }
                if (payload.url != null && payload.uris.isEmpty()) {
                    InkButton(
                        stringResource(R.string.web_sheet_title),
                        onClick = {
                            val link = payload.url
                            PendingShare.consumePayload()
                            onOpenWebPage(link)
                        },
                        style = InkButtonStyle.Quiet,
                        enabled = !saving,
                        modifier = Modifier.fillMaxWidth().testTag("shareSaveWebPageButton"),
                    )
                }
            }
        },
        confirmButton = {
            InkButton(
                stringResource(R.string.web_save),
                onClick = {
                    if (saving) return@InkButton
                    saving = true
                    scope.launch {
                        val saved = withContext(Dispatchers.IO) {
                            runCatching { saveSharedPayloadToFolder(context, repository, payload, selectedFolder) }.getOrNull()
                        }
                        saving = false
                        PendingShare.consumePayload()
                        if (saved != null) {
                            repository.changed()
                            onMessage(savedNotice)
                            onOpenItem(saved)
                        } else {
                            onMessage(failedNotice)
                        }
                    }
                },
                enabled = !saving,
                modifier = Modifier.testTag("shareSaveConfirm"),
            )
        },
        dismissButton = {
            InkButton(
                stringResource(R.string.cancel),
                onClick = { PendingShare.consumePayload() },
                style = InkButtonStyle.Quiet,
                enabled = !saving,
            )
        },
    )
}

private fun saveSharedPayloadToFolder(
    context: Context,
    repository: InkRepository,
    payload: SharedPayload,
    folder: String,
): LibraryItem? {
    if (payload.uris.isNotEmpty()) {
        var firstImported: LibraryItem? = null
        val tempDir = File(context.cacheDir, "share-in/${System.nanoTime()}").apply { mkdirs() }
        try {
            payload.uris.forEachIndexed { idx, uri ->
                val name = displayNameOf(context, uri) ?: "shared-${idx + 1}"
                val tempFile = File(tempDir, name.replace(Regex("""[\\/:*?"<>|]"""), "_"))
                context.contentResolver.openInputStream(uri)?.use { input ->
                    tempFile.outputStream().use { output -> input.copyTo(output) }
                }
                if (tempFile.exists() && tempFile.length() > 0L) {
                    val imported = repository.library.importFile(tempFile.absolutePath, folder)
                    if (firstImported == null) firstImported = imported
                }
            }
        } finally {
            tempDir.deleteRecursively()
        }
        return firstImported
    }
    val title = ShareReceivePlanner.suggestedNoteTitle(payload.subject, payload.text, payload.url)
    val item = repository.library.createNote(folder, title)
    val body = ShareReceivePlanner.appendContentToNote("", payload.text, payload.url, payload.subject)
    val note = repository.library.openNote(item.path)
    note.setText(body)
    note.save()
    return item
}

private fun displayNameOf(context: Context, uri: Uri): String? = runCatching {
    context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
        if (cursor.moveToFirst()) cursor.getString(0) else null
    }
}.getOrNull()
