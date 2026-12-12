// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.layout.Arrangement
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
import org.inkstead.app.knowledge.KbChip
import org.inkstead.app.library.TagChanges
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

@Composable
internal fun TagRemoval(repository: InkRepository, tag: String, close: () -> Unit) {
    val library = repository.librarySwitches
    val version = repository.revision
    val root = repository.libraryRoot
    val lock = repository.encryptionRevision
    var subtree by remember(tag) { mutableStateOf(false) }
    val includeChildren = subtree
    var running by remember { mutableStateOf(false) }
    var report by remember { mutableStateOf<TagChanges?>(null) }
    var failed by remember(subtree) { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    var preview by remember(subtree, repository.revision) { mutableStateOf<TagChanges?>(null) }
    suspend fun remove(dryRun: Boolean): TagChanges? = try {
        repository.io {
            check(repository.librarySwitches == library && repository.libraryRoot == root && repository.encryptionRevision == lock)
            check(dryRun || repository.revision == version)
            removeTagEverywhere(tag, includeChildren, dryRun)
        }
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (_: Exception) {
        failed = true
        null
    }
    if (!running && report == null && !failed) {
        LaunchedEffect(subtree, repository.revision) { preview = remove(true) }
    }
    val result = report
    val current = result ?: preview
    InkAlertDialog(
        onDismissRequest = { if (!running) close() },
        title = { Text(stringResource(R.string.lk_remove)) },
        text = {
            LazyColumn(Modifier.heightIn(max = 360.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (!running && result == null && !failed) {
                    item { KbChip(stringResource(R.string.lk_exact), !subtree, tag = "tagScopeExact") { subtree = false } }
                    item { KbChip(stringResource(R.string.lk_subtree), subtree, tag = "tagScopeTree") { subtree = true } }
                }
                when {
                    failed -> item { Text(stringResource(R.string.kb_action_failed)) }
                    running || current == null -> item { Text(stringResource(R.string.lk_working)) }
                    else -> {
                        if (result == null) {
                            item { Text(stringResource(R.string.lk_confirm, isolate("#$tag"), current.matched)) }
                        } else {
                            item { Text(stringResource(R.string.lk_report, result.changed.size, result.skipped), Modifier.testTag("tagReport")) }
                            items(result.changed) { Text(stringResource(R.string.lk_changed, isolate(it))) }
                        }
                        items(current.locked) { Text(stringResource(R.string.lk_locked, isolate(it))) }
                        items(current.failed) { Text(stringResource(R.string.lk_failed, isolate(it))) }
                    }
                }
            }
        },
        confirmButton = {
            if (!running && !failed && result == null && (preview?.matched ?: 0) > 0) {
                InkButton(stringResource(R.string.lk_remove), {
                    if (!running && includeChildren == subtree) {
                        running = true
                        scope.launch {
                            try {
                                report = remove(false)
                            } finally {
                                running = false
                                if (repository.librarySwitches == library && repository.libraryRoot == root) repository.changed()
                            }
                        }
                    }
                }, style = InkButtonStyle.QuietDanger, modifier = Modifier.testTag("tagRemoveConfirm"))
            }
        },
        dismissButton = {
            if (!running) InkButton(stringResource(if (result == null) R.string.cancel else R.string.close), close, style = InkButtonStyle.Quiet)
        },
    )
}
