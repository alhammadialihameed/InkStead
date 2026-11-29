// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkCheckboxRow
import org.inkstead.inkdesign.InkTextField

/**
 * Move here (owner-kept rows, flow 1, `1:folder-empty`): from an empty folder, find notes, notebooks and files
 * elsewhere in the library and move the ticked ones into [folder]. [onMoved] gets how many moved.
 */
@Composable
internal fun MoveHereDialog(repository: InkRepository, folder: String, onDismiss: () -> Unit, onMoved: (Int) -> Unit) {
    val scope = rememberCoroutineScope()
    var query by remember { mutableStateOf("") }
    var found by remember { mutableStateOf<List<LibraryItem>>(emptyList()) }
    var ticked by remember { mutableStateOf<Map<String, LibraryItem>>(emptyMap()) }
    var moving by remember { mutableStateOf(false) }
    LaunchedEffect(query, repository.revision) {
        found = runCatching { repository.io { quickSwitch(query, 40) } }.getOrDefault(emptyList())
            .filter { MoveHere.offered(it, folder) }
    }
    InkAlertDialog(
        onDismissRequest = { if (!moving) onDismiss() },
        modifier = Modifier.testTag("moveHere"),
        title = { Text(stringResource(R.string.lib_move_here_title, isolate(LibraryPaths.fileName(folder)))) },
        text = {
            Column {
                InkTextField(query, { query = it }, stringResource(R.string.lib_move_here_find), modifier = Modifier.fillMaxWidth().testTag("moveHereFind"), showLabel = false)
                LazyColumn(Modifier.heightIn(max = 320.dp)) {
                    items(found, key = { it.path }) { item ->
                        InkCheckboxRow(
                            item.name,
                            item.path in ticked,
                            { on -> ticked = if (on) ticked + (item.path to item) else ticked - item.path },
                            modifier = Modifier.testTag("moveHereItem-${item.name}"),
                        )
                    }
                }
            }
        },
        confirmButton = {
            InkButton(
                stringResource(R.string.lib_move_here_go, ticked.size),
                {
                    moving = true
                    scope.launch {
                        val moved = ticked.values.count { item -> runCatching { repository.io { moveItem(item.path, folder) } }.isSuccess }
                        moving = false
                        onMoved(moved)
                    }
                },
                style = InkButtonStyle.Quiet,
                enabled = ticked.isNotEmpty() && !moving,
                modifier = Modifier.testTag("moveHereGo"),
            )
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet, enabled = !moving) },
    )
}

/** What Move here offers: not what is already in [folder], not [folder] itself, nor a folder that holds it. */
internal object MoveHere {
    fun offered(item: LibraryItem, folder: String): Boolean {
        if (item.parent == folder) return false
        if (item.path == folder) return false
        if (item.kind == ItemKind.Folder && (folder == item.path || folder.startsWith(item.path + "/"))) return false
        return true
    }
}

/** Name clash (owner-kept rows, flow 1, `1:name-clash`): whether a name is taken, and the next free one. */
internal object NameClash {
    fun isTaken(name: String, taken: List<String>): Boolean = taken.any { it.equals(name, ignoreCase = true) }

    /** "Biology (2)", or the next number not taken; a name that already ends in "(N)" counts on from it. */
    fun nextFree(name: String, taken: List<String>): String {
        val match = Regex("^(.*) \\((\\d+)\\)$").find(name)
        val stem = match?.groupValues?.get(1) ?: name
        var n = (match?.groupValues?.get(2)?.toIntOrNull() ?: 1) + 1
        while (isTaken("$stem ($n)", taken)) n++
        return "$stem ($n)"
    }
}
