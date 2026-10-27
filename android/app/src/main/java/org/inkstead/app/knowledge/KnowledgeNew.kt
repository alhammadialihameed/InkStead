// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import android.widget.Toast
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.LibraryItem

/**
 * The M6 entries of the library's New menu: a checklist, a note from a template and a database
 * view. The menu closes before the dialogs open, so they live in [KnowledgeNewFlowHost], which
 * the frame keeps on screen through [KnowledgeAppEffects].
 */
object KnowledgeNewFlow {
    const val CHECKLIST = "checklist"
    const val TEMPLATE = "template"
    const val BASE = "base"

    /** A new note in a folder with a default template (MD-11 step 7); [title] is its name. */
    const val FOLDER_DEFAULT = "folderDefault"

    /** What to make, and in which folder. */
    var request by mutableStateOf<Pair<String, String>?>(null)

    /** The new note's name for [FOLDER_DEFAULT]. */
    var title: String? = null

    /**
     * Starts a new note named [title] in [folder] from the folder's default template, when it
     * has one. False when it has none: the caller makes a plain note.
     */
    fun newNoteFromDefault(settings: KnowledgeSettings, folder: String, title: String): Boolean {
        if (settings.folderTemplate(folder) == null) return false
        this.title = title
        request = FOLDER_DEFAULT to folder
        return true
    }
}

@Composable
fun KnowledgeNewMenuEntries(folder: String, onClose: () -> Unit) {
    listOf(
        Triple(KnowledgeNewFlow.CHECKLIST, R.string.kb_new_checklist, R.drawable.ic_kb_checklist),
        Triple(KnowledgeNewFlow.TEMPLATE, R.string.kb_new_from_template, R.drawable.ic_kb_template),
        Triple(KnowledgeNewFlow.BASE, R.string.kb_new_base, R.drawable.ic_kb_database),
    ).forEach { (kind, label, icon) ->
        DropdownMenuItem(
            text = { Text(stringResource(label)) },
            leadingIcon = { Icon(painterResource(icon), contentDescription = null) },
            onClick = {
                onClose()
                KnowledgeNewFlow.request = kind to folder
            },
            modifier = Modifier.testTag("new-$kind"),
        )
    }
}

@Composable
internal fun KnowledgeNewFlowHost(repository: InkRepository, openPath: (String, Int?) -> Unit) {
    val (kind, folder) = KnowledgeNewFlow.request ?: return
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val done = { KnowledgeNewFlow.request = null }
    fun make(block: KnowledgeLibrary.() -> LibraryItem) {
        done()
        scope.launch {
            runCatching { repository.know(block) }
                .onSuccess {
                    repository.changed()
                    openPath(it.path, null)
                }
                .onFailure { Toast.makeText(context, R.string.toast_action_failed, Toast.LENGTH_SHORT).show() }
        }
    }
    when (kind) {
        KnowledgeNewFlow.CHECKLIST -> TextPromptDialog(
            title = stringResource(R.string.kb_new_checklist),
            label = stringResource(R.string.kb_checklist_name),
            initial = stringResource(R.string.kb_checklist_default_name),
            confirm = stringResource(R.string.create),
            onDismiss = done,
        ) { title -> make { newChecklist(folder, title) } }
        KnowledgeNewFlow.TEMPLATE -> NewFromTemplateFlow(repository, folder, onDismiss = done) { item ->
            done()
            repository.changed()
            openPath(item.path, null)
        }
        KnowledgeNewFlow.FOLDER_DEFAULT -> {
            val template = remember(folder) { KnowledgeSettings.forApp(context).folderTemplate(folder) }
            if (template == null) {
                done()
            } else {
                NewFromTemplateFlow(repository, folder, onDismiss = done, template = template, noteTitle = KnowledgeNewFlow.title) { item ->
                    done()
                    repository.changed()
                    openPath(item.path, null)
                }
            }
        }
        KnowledgeNewFlow.BASE -> NewBaseDialog(folder, onDismiss = done) { name, scopeValue -> make { newBase(folder, name, scopeValue) } }
        else -> done()
    }
}
