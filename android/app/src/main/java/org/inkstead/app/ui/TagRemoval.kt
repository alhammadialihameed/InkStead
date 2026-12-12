// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.TagCount
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

// itemsWithTag includes descendants, while removeTagFromNote only removes the exact tag.
internal fun exactTagCountAvailable(tag: String, tags: List<TagCount>) =
    tags.any { it.tag == tag } && tags.none { it.tag.startsWith("$tag/") }

internal data class RemovalReport(val changed: Int, val failed: List<String>)

internal suspend fun removeFromNotes(paths: List<String>, remove: suspend (String) -> Boolean): RemovalReport {
    var changed = 0
    val failed = mutableListOf<String>()
    for (path in paths.distinct()) {
        try {
            if (remove(path)) changed++
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            failed.add(path)
        }
    }
    return RemovalReport(changed, failed)
}

@Composable
internal fun TagRemoval(repository: InkRepository, tag: String, close: () -> Unit) {
    var paths by remember(tag) { mutableStateOf<List<String>?>(null) }
    var running by remember { mutableStateOf(false) }
    var report by remember { mutableStateOf<RemovalReport?>(null) }
    var unavailable by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(tag, repository) {
        try {
            paths = repository.io {
                check(exactTagCountAvailable(tag, tags()))
                itemsWithTag(tag).filter { it.kind == ItemKind.Note }.map { it.path }.distinct()
            }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            unavailable = true
        }
    }
    val targets = paths.orEmpty()
    val result = report
    val retry = result?.failed.orEmpty()
    fun run(batch: List<String>) {
        if (running) return
        running = true
        scope.launch {
            try {
                val next = removeFromNotes(batch) { path -> repository.io { removeTagFromNote(path, tag) } }
                report = next.copy(changed = (result?.changed ?: 0) + next.changed)
            } finally {
                running = false
                repository.changed()
            }
        }
    }
    InkAlertDialog(
        onDismissRequest = { if (!running) close() },
        title = { Text(stringResource(R.string.lk_remove)) },
        text = {
            Column {
                when {
                    running || (paths == null && !unavailable) -> Text(stringResource(R.string.lk_working))
                    unavailable -> Text(stringResource(R.string.kb_action_failed))
                    result == null -> Text(stringResource(R.string.lk_confirm, isolate("#$tag"), targets.size))
                    else -> {
                        Text(stringResource(R.string.lk_report, result.changed, retry.size))
                        LazyColumn(Modifier.heightIn(max = 220.dp)) { items(retry) { Text(isolate(it)) } }
                    }
                }
            }
        },
        confirmButton = {
            if (!running && result == null && targets.isNotEmpty()) {
                InkButton(stringResource(R.string.lk_remove), { run(targets) }, style = InkButtonStyle.QuietDanger, modifier = Modifier.testTag("tagRemoveConfirm"))
            } else if (!running && retry.isNotEmpty()) {
                InkButton(stringResource(R.string.library_retry), { run(retry) }, modifier = Modifier.testTag("tagRemoveRetry"))
            }
        },
        dismissButton = {
            if (!running) InkButton(stringResource(if (result == null) R.string.cancel else R.string.close), close, style = InkButtonStyle.Quiet)
        },
    )
}
