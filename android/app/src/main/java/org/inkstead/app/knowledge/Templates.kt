// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.inkdesign.InkTextField
import android.widget.Toast
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import java.util.Locale
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/*
 * Note templates (MD-11): pick one, answer its prompts, then a new note from it or the text
 * inserted at the cursor. The core expands the variables; prompts come back as questions and
 * the expansion runs again with the answers.
 */

/**
 * The templates in the templates folder, with the first lines as a preview. With a [folder], a
 * long press makes a template that folder's default (MD-11 step 7), as the context menu on iPad.
 */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)
@Composable
fun TemplatePickerSheet(
    repository: InkRepository,
    onDismiss: () -> Unit,
    folder: String? = null,
    onSave: (() -> Unit)? = null,
    onPick: (LibraryItem) -> Unit,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val settings = remember { KnowledgeSettings.forApp(context) }
    val folderDefault = folder?.let { settings.folderTemplate(it) }
    var menuFor by remember { mutableStateOf<String?>(null) }
    var templates by remember { mutableStateOf<List<Pair<LibraryItem, String>>?>(null) }
    LaunchedEffect(repository) {
        templates = runCatching {
            repository.know { templates() }.map { item ->
                // Without the fields ({{date:MMM D}}, {{cursor}}): the preview reads as the note would.
                item to TemplateGallery.plainPreview(runCatching { repository.io { openNote(item.path).text() } }.getOrDefault(""))
            }
        }.getOrDefault(emptyList())
    }
    InkBottomSheet(onDismissRequest = onDismiss) {
        Column(Modifier.fillMaxWidth().navigationBarsPadding().testTag("templatePicker")) {
            Text(
                stringResource(R.string.kb_choose_template),
                style = MaterialTheme.typography.titleMedium,
                color = ink.onSurface,
                modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
            )
            val list = templates
            if (folder != null && !list.isNullOrEmpty()) {
                Text(
                    stringResource(R.string.kb_template_folder_hint),
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, bottom = Spacing.s2),
                )
            }
            when {
                list == null -> Unit
                list.isEmpty() -> Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState())) {
                    KbEmpty(
                        stringResource(R.string.kb_no_templates),
                        stringResource(R.string.kb_no_templates_body, settings[KnowledgeSettings.TEMPLATES_FOLDER]),
                        Modifier.heightIn(max = 260.dp),
                    )
                    InkButton(
                        stringResource(R.string.md_start_blank),
                        onDismiss,
                        style = InkButtonStyle.Secondary,
                        modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4).testTag("templateStartBlank"),
                    )
                    if (onSave != null) {
                        InkButton(
                            stringResource(R.string.md_save_note_as_template),
                            onSave,
                            modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s2).testTag("templateSaveNote"),
                        )
                    }
                }
                else -> LazyColumn(Modifier.heightIn(max = 480.dp)) {
                    items(list, key = { it.first.path }) { (item, preview) ->
                        val isDefault = item.path == folderDefault
                        val useLabel = stringResource(if (isDefault) R.string.kb_template_stop_for_folder else R.string.kb_template_use_for_folder)
                        fun toggleDefault() {
                            menuFor = null
                            if (folder != null) settings.setFolderTemplate(folder, if (isDefault) null else item.path)
                        }
                        Box {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .combinedClickable(
                                        role = Role.Button,
                                        onLongClick = if (folder != null) ({ menuFor = item.path }) else null,
                                        onClick = { onPick(item) },
                                    )
                                    .then(
                                        if (folder != null) {
                                            Modifier.semantics { customActions = listOf(CustomAccessibilityAction(useLabel) { toggleDefault(); true }) }
                                        } else {
                                            Modifier
                                        },
                                    )
                                    .heightIn(min = 56.dp)
                                    .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                                    .testTag("template-${item.name}"),
                            ) {
                                Icon(painterResource(R.drawable.ic_kb_template), contentDescription = null, tint = ink.accent, modifier = Modifier.size(22.dp))
                                Column(Modifier.weight(1f)) {
                                    Text(item.name, style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont), color = ink.onSurface)
                                    if (preview.isNotEmpty()) {
                                        Text(preview, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    }
                                    if (isDefault) {
                                        Text(stringResource(R.string.kb_template_folder_default), style = MaterialTheme.typography.bodySmall, color = ink.accent)
                                    }
                                }
                                if (isDefault) {
                                    Icon(painterResource(R.drawable.ic_pin), contentDescription = null, tint = ink.accent, modifier = Modifier.size(20.dp))
                                }
                            }
                            InkDropdownMenu(expanded = menuFor == item.path, onDismissRequest = { menuFor = null }) {
                                DropdownMenuItem(
                                    text = { Text(useLabel) },
                                    leadingIcon = { Icon(painterResource(R.drawable.ic_pin), contentDescription = null) },
                                    onClick = { toggleDefault() },
                                    modifier = Modifier.testTag("templateFolderDefault"),
                                )
                            }
                        }
                        HorizontalDivider(color = ink.outline)
                    }
                }
            }
        }
    }
}

/**
 * Expands [templatePath], asking its prompts one by one ({{prompt:…}} and {{select:…}}), and
 * hands the finished result to [onResult]. Null on cancel.
 */
@Composable
fun TemplateRunner(
    repository: InkRepository,
    templatePath: String,
    title: String,
    folder: String,
    onResult: (TemplateResult?, Map<String, String>) -> Unit,
) {
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    var answers by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    var prompt by remember { mutableStateOf<TemplatePrompt?>(null) }
    LaunchedEffect(answers) {
        val ctx = TemplateContext(
            title = title,
            folder = folder,
            nowMs = System.currentTimeMillis(),
            lang = Locale.getDefault().language,
            clipboard = runCatching { clipboard.getText()?.text }.getOrNull().orEmpty(),
            answers = answers,
        )
        val result = runCatching { repository.know { expandTemplate(templatePath, ctx) } }.getOrNull()
        when {
            result == null -> {
                Toast.makeText(context, R.string.kb_template_failed, Toast.LENGTH_SHORT).show()
                onResult(null, answers)
            }
            result.prompts.isNotEmpty() -> prompt = result.prompts.first()
            else -> {
                result.warning?.let { Toast.makeText(context, it, Toast.LENGTH_LONG).show() }
                onResult(result, answers)
            }
        }
    }
    prompt?.let { p ->
        PromptDialog(
            prompt = p,
            onDismiss = {
                prompt = null
                onResult(null, answers)
            },
            onAnswer = { answer ->
                prompt = null
                answers = answers + (p.key to answer)
            },
        )
    }
}

@Composable
private fun PromptDialog(prompt: TemplatePrompt, onDismiss: () -> Unit, onAnswer: (String) -> Unit) {
    val ink = LocalInkColors.current
    var text by remember(prompt.key) { mutableStateOf("") }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(prompt.question.ifBlank { stringResource(R.string.kb_template_question) }) },
        text = {
            if (prompt.options.isNotEmpty()) {
                Column {
                    prompt.options.forEach { option ->
                        Text(
                            option,
                            style = MaterialTheme.typography.bodyLarge,
                            color = ink.onSurface,
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable(role = Role.Button) { onAnswer(option) }
                                .heightIn(min = 44.dp)
                                .padding(vertical = Spacing.s2),
                        )
                    }
                }
            } else {
                InkTextField(text, { text = it }, prompt.question.ifBlank { stringResource(R.string.kb_template_question) }, modifier = Modifier.fillMaxWidth().testTag("templateAnswer"), showLabel = false)
            }
        },
        confirmButton = {
            if (prompt.options.isEmpty()) InkButton(stringResource(R.string.done), { onAnswer(text) }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("templateAnswerDone"))
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

/**
 * "New note from template": pick a template, name the note, answer the prompts; [onCreated]
 * gets the new note. A new note in a folder with a default template comes in with [template]
 * and [noteTitle] already set, so only the template's prompts are asked (MD-11 step 7).
 */
@Composable
fun NewFromTemplateFlow(
    repository: InkRepository,
    folder: String,
    onDismiss: () -> Unit,
    template: String? = null,
    noteTitle: String? = null,
    onCreated: (LibraryItem) -> Unit,
) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    var picked by remember { mutableStateOf(template) }
    var starter by remember { mutableStateOf<BuiltInStarter?>(null) }
    var title by remember { mutableStateOf(noteTitle) }
    val t = picked
    when {
        // Flow 3, Templates A1: the gallery, with Blank first and the folder default switch.
        t == null -> NewNoteGallery(repository, folder, onDismiss = onDismiss) { selection, makeDefault ->
            val item = selection.item
            val settings = KnowledgeSettings.forApp(context)
            val current = settings.folderTemplate(folder)
            when {
                makeDefault && item?.path != current -> settings.setFolderTemplate(folder, item?.path)
                !makeDefault && item != null && item.path == current -> settings.setFolderTemplate(folder, null)
            }
            starter = selection.starter
            picked = item?.path ?: BLANK
        }
        title == null -> TextPromptDialog(
            title = stringResource(if (t == BLANK && starter == null) R.string.f3_gallery_title else R.string.kb_new_from_template),
            label = stringResource(R.string.kb_title),
            initial = if (t == BLANK) "" else LibraryPaths.stem(t),
            confirm = stringResource(R.string.create),
            onDismiss = onDismiss,
            onConfirm = { name -> title = LibraryPaths.cleanName(name) ?: if (t == BLANK) uiResources.getString(R.string.new_note_name) else LibraryPaths.stem(t) },
        )
        t == BLANK -> {
            val name = title!!
            val source = starter?.let { it.source(name, stringResource(it.body)) }
            LaunchedEffect(name, source) {
                val created = runCatching { repository.io { createMarkdownNote(folder, name, source) } }.getOrNull()
                if (created == null) {
                    Toast.makeText(context, R.string.kb_action_failed, Toast.LENGTH_SHORT).show()
                    onDismiss()
                } else {
                    repository.changed()
                    onCreated(created)
                }
            }
        }
        else -> {
            val name = title!!
            TemplateRunner(repository, t, name, folder) { result, answers ->
                if (result == null) {
                    onDismiss()
                    return@TemplateRunner
                }
                val ctx = TemplateContext(name, folder, System.currentTimeMillis(), Locale.getDefault().language, answers = answers)
                scope.launch {
                    val created = runCatching { repository.know { createNoteFromTemplate(folder, name, t, ctx) } }.getOrNull()
                    if (created == null) {
                        Toast.makeText(context, R.string.kb_template_failed, Toast.LENGTH_SHORT).show()
                        onDismiss()
                    } else {
                        repository.changed()
                        onCreated(created)
                    }
                }
            }
        }
    }
}

/** A gallery entry without a template file. */
private const val BLANK = "\u0000blank"

private fun InkLibraryHandle.createMarkdownNote(folder: String, title: String, source: String?): LibraryItem {
    val created = createNote(folder, title)
    if (source != null) {
        val note = openNote(created.path)
        note.setText(source)
        note.save()
    }
    return created
}

internal fun InkLibraryHandle.saveNoteAsTemplate(folder: String, title: String, text: String): LibraryItem {
    val destinationFolder = folder.trim().trim('/')
    for (path in LibraryPaths.ancestry(destinationFolder).drop(1)) {
        val existing = runCatching { item(path) }.getOrNull()
        val destination = existing ?: createFolder(LibraryPaths.parentOf(path), LibraryPaths.fileName(path))
        require(destination.path == path && destination.kind == ItemKind.Folder)
    }
    return createMarkdownNote(destinationFolder, title, text)
}

/** "Insert template" in the editor: the expanded text goes to [onInsert], for the editor to place. */
@Composable
fun InsertTemplateFlow(
    repository: InkRepository,
    notePath: String,
    noteTitle: String,
    noteText: () -> String,
    onDismiss: () -> Unit,
    onInsert: (TemplateResult) -> Unit,
) {
    var template by remember { mutableStateOf<LibraryItem?>(null) }
    var saving by remember { mutableStateOf(false) }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val t = template
    if (t == null) {
        TemplatePickerSheet(
            repository,
            onDismiss = { if (!saving) onDismiss() },
            folder = LibraryPaths.parentOf(notePath),
            onSave = {
                if (!saving) {
                    saving = true
                    val text = noteText()
                    val folder = KnowledgeSettings.forApp(context)[KnowledgeSettings.TEMPLATES_FOLDER]
                    scope.launch {
                        runCatching { repository.io { saveNoteAsTemplate(folder, noteTitle, text) } }
                            .onSuccess {
                                repository.changed()
                                Toast.makeText(context, R.string.md_template_saved, Toast.LENGTH_SHORT).show()
                                onDismiss()
                            }
                            .onFailure { Toast.makeText(context, R.string.kb_template_failed, Toast.LENGTH_SHORT).show() }
                        saving = false
                    }
                }
            },
            onPick = { template = it },
        )
    } else {
        TemplateRunner(repository, t.path, noteTitle, LibraryPaths.parentOf(notePath)) { result, _ ->
            if (result == null) onDismiss() else onInsert(result)
        }
    }
}
