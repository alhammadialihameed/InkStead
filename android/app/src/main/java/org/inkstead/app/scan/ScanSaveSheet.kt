// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import android.text.format.Formatter
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import org.inkstead.app.R
import org.inkstead.app.lumen.scan.ScanChoice
import org.inkstead.app.lumen.scan.lumenScan
import org.inkstead.app.lumen.scan.scanPath
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.SortOrder
import org.inkstead.app.reader.DocumentSettings
import org.inkstead.app.reader.NotePickerDialog
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.folderLabel
import org.inkstead.app.ui.isolate
import java.util.Locale
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkCheckbox
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkSettingsValueRow
import org.inkstead.inkdesign.InkSwitch
import org.inkstead.inkdesign.InkTextField

/**
 * Save scan (Save A1 to A3): New PDF, Notebook pages or Note attachment, the name and folder (or
 * the note, or where the pages go in the notebook), and Recognize text. The button names the
 * choice ("Save PDF").
 */
@Composable
internal fun ScanSaveSheet(
    repository: InkRepository,
    flow: ScanFlow,
    form: SaveForm,
    onForm: (SaveForm) -> Unit,
    onCancel: () -> Unit,
    onSave: () -> Unit,
    saveError: String? = null,
    onRetryInFolder: (String) -> Unit = {},
) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val ink = LocalInkColors.current
    val lumen = lumenScan()
    val docSettings = LocalAppSettings.current?.documents
    val count = flow.pages.size
    val origin = flow.origin
    val intoNotebook = origin is ScanOrigin.Notebook && flow.notebook != null
    var noteName by remember { mutableStateOf<String?>(form.notePath?.let(LibraryPaths::stem)) }
    var picking by remember { mutableStateOf(false) }
    var pickingAnotherFolder by remember { mutableStateOf(false) }
    val bytes = remember(flow.pages) { flow.photoBytes() }
    InkDialog(onDismissRequest = { if (!flow.saving) onCancel() }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            color = ink.surfaceRaised,
            shape = RoundedCornerShape(if (lumen) 28.dp else 24.dp),
            modifier = Modifier.padding(if (lumen) Spacing.s3 else Spacing.s6).widthIn(max = 600.dp).testTag("scanSaveSheet"),
        ) {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(Spacing.s6), verticalArrangement = Arrangement.spacedBy(Spacing.s4)) {
                Row(verticalAlignment = Alignment.Top) {
                    Column(Modifier.weight(1f)) {
                        Text(stringResource(R.string.scan_save_title), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold, color = ink.onSurface, modifier = Modifier.semantics { heading() })
                        Text(
                            stringResource(R.string.scan_save_sub, pluralStringResource(R.plurals.scan_pages, count, count), Formatter.formatShortFileSize(context, bytes)),
                            style = MaterialTheme.typography.bodyMedium,
                            color = ink.onSurfaceMuted,
                        )
                    }
                    InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.close), onCancel, enabled = !flow.saving, tint = ink.onSurface)
                }
                val group = Modifier.fillMaxWidth().selectableGroup().semantics { contentDescription = uiResources.getString(R.string.scan_save_as) }
                if (lumen) {
                    Column(group, verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                        ScanDestination.entries.forEach { destination ->
                            val (icon, title, sub) = when (destination) {
                                ScanDestination.Pdf -> Triple(R.drawable.ic_pdf, R.string.scan_dest_pdf, R.string.scan_dest_pdf_sub)
                                ScanDestination.NotebookPages -> Triple(R.drawable.ic_notebook, R.string.scan_dest_notebook, R.string.scan_dest_notebook_sub)
                                ScanDestination.NoteAttachment -> Triple(R.drawable.ic_link, R.string.scan_dest_note, R.string.scan_dest_note_sub)
                            }
                            ScanChoice(destination, destination == form.destination, icon, title, sub) { onForm(form.copy(destination = destination)) }
                        }
                    }
                } else Row(group, horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                    Destination(ScanDestination.Pdf, form.destination, R.drawable.ic_pdf, R.string.scan_dest_pdf, R.string.scan_dest_pdf_sub, Modifier.weight(1f)) { onForm(form.copy(destination = it)) }
                    Destination(ScanDestination.NotebookPages, form.destination, R.drawable.ic_notebook, R.string.scan_dest_notebook, R.string.scan_dest_notebook_sub, Modifier.weight(1f)) { onForm(form.copy(destination = it)) }
                    Destination(ScanDestination.NoteAttachment, form.destination, R.drawable.ic_link, R.string.scan_dest_note, R.string.scan_dest_note_sub, Modifier.weight(1f)) { onForm(form.copy(destination = it)) }
                }
                when {
                    form.destination == ScanDestination.NotebookPages && intoNotebook -> {
                        val nb = origin as ScanOrigin.Notebook
                        val pagesNow = flow.notebook?.state?.pages?.size ?: nb.pageCount
                        Label(R.string.scan_insert)
                        if (lumen) {
                            org.inkstead.inkdesign.LumenSelectionPillRow(
                                options = listOf(stringResource(R.string.scan_at_end), stringResource(R.string.scan_at_start)),
                                selected = InsertAt.entries.indexOf(form.insertAt),
                                onSelect = { onForm(form.copy(insertAt = InsertAt.entries[it])) },
                                tags = InsertAt.entries.map { "scanInsert-${it.name}" },
                            )
                        } else Row(Modifier.clip(RoundedCornerShape(12.dp)).background(ink.surfaceSunken).padding(3.dp).selectableGroup()) {
                            listOf(InsertAt.End to R.string.scan_at_end, InsertAt.Start to R.string.scan_at_start).forEach { (at, label) ->
                                val on = form.insertAt == at
                                Text(
                                    stringResource(label),
                                    style = MaterialTheme.typography.labelLarge,
                                    fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium,
                                    color = if (on) ink.accent else ink.onSurface,
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(10.dp))
                                        .background(if (on) ink.surfaceRaised else ink.surfaceSunken)
                                        .selectable(selected = on, role = Role.RadioButton) { onForm(form.copy(insertAt = at)) }
                                        .heightIn(min = 40.dp)
                                        .padding(horizontal = Spacing.s4, vertical = 10.dp)
                                        .testTag("scanInsert-${at.name}"),
                                )
                            }
                        }
                        val range = ScanSave.insertedRange(pagesNow, count, form.insertAt)
                        Text(stringResource(R.string.scan_insert_hint, range.first, range.last), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    }
                    form.destination == ScanDestination.NoteAttachment -> {
                        InkSettingsValueRow(
                            title = stringResource(R.string.scan_note),
                            value = noteName?.let(::isolate) ?: stringResource(R.string.scan_pick_note),
                            onClick = { picking = true },
                            modifier = Modifier.testTag("scanPickNote"),
                        )
                        Text(stringResource(R.string.scan_note_end), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                        NameField(R.string.scan_file_name, form.name) { onForm(form.copy(name = it)) }
                        form.notePath?.let { note ->
                            Text(
                                stringResource(R.string.scan_saved_in, isolate(folderLabel(context, LibraryPaths.parentOf(note)))),
                                style = MaterialTheme.typography.bodySmall,
                                color = ink.onSurfaceMuted,
                                modifier = Modifier.testTag("scanPathLine"),
                            )
                        }
                    }
                    else -> {
                        NameField(R.string.scan_name, form.name) { onForm(form.copy(name = it)) }
                        FolderPicker(repository, form.folder) { onForm(form.copy(folder = it)) }
                        Text(
                            if (form.destination == ScanDestination.NotebookPages) stringResource(R.string.scan_new_notebook_hint) else if (lumen) scanPath(ScanSave.pathLine(form)) else ScanSave.pathLine(form),
                            style = MaterialTheme.typography.bodySmall,
                            color = ink.onSurfaceMuted,
                            modifier = Modifier.testTag("scanPathLine"),
                        )
                    }
                }
                if (OcrBridge.available) {
                    RecognizeCard(
                        form = form,
                        count = count,
                        onRecognize = { onForm(form.copy(recognize = it)) },
                        onLanguages = { next ->
                            onForm(form.copy(languages = next))
                            docSettings?.updateRecognitionLanguages(next)
                        },
                    )
                }
                if (saveError != null) {
                    Column(
                        verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(ink.dangerContainer)
                            .padding(Spacing.s3)
                            .testTag("scanSaveError"),
                    ) {
                        Text(
                            saveError,
                            style = MaterialTheme.typography.bodyMedium,
                            color = ink.danger,
                            fontWeight = FontWeight.SemiBold,
                        )
                        InkButton(
                            stringResource(R.string.scan_pick_another_folder),
                            { pickingAnotherFolder = true },
                            style = InkButtonStyle.Secondary,
                            enabled = !flow.saving,
                            modifier = Modifier.heightIn(min = 44.dp).testTag("scanPickAnotherFolder"),
                        )
                    }
                }
                val problem = ScanSave.problem(form, count, intoNotebook)
                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3), verticalAlignment = Alignment.CenterVertically) {
                    InkButton(stringResource(R.string.cancel), onCancel, style = InkButtonStyle.Secondary, enabled = !flow.saving, modifier = Modifier.weight(1f).heightIn(min = 48.dp).testTag("scanSaveCancel"))
                    val title = (origin as? ScanOrigin.Notebook)?.title.orEmpty()
                    InkButton(
                        if (flow.saving) stringResource(R.string.scan_saving)
                        else when (form.destination) {
                            ScanDestination.Pdf -> stringResource(R.string.scan_save_pdf)
                            ScanDestination.NotebookPages -> if (intoNotebook) pluralStringResource(R.plurals.scan_add_to, count, count, isolate(title)) else stringResource(R.string.scan_create_notebook)
                            ScanDestination.NoteAttachment -> stringResource(R.string.scan_attach)
                        },
                        onSave,
                        enabled = problem == null && !flow.saving,
                        modifier = Modifier.weight(2f).heightIn(min = 48.dp).testTag("scanSaveGo"),
                    )
                }
                when (problem) {
                    SaveProblem.NoName -> Hint(R.string.scan_need_name)
                    SaveProblem.NoNote -> Hint(R.string.scan_need_note)
                    else -> Unit
                }
            }
        }
    }
    if (picking) {
        NotePickerDialog(repository, title = R.string.scan_pick_note, onDismiss = { picking = false }) { note ->
            picking = false
            noteName = note.name
            onForm(form.copy(notePath = note.path))
        }
    }
    if (pickingAnotherFolder) {
        ScanFolderPickerDialog(
            repository = repository,
            currentFolder = form.folder,
            onDismiss = { pickingAnotherFolder = false },
            onPick = { chosen ->
                pickingAnotherFolder = false
                onRetryInFolder(chosen)
            },
        )
    }
}

@Composable
private fun ScanFolderPickerDialog(
    repository: InkRepository,
    currentFolder: String,
    onDismiss: () -> Unit,
    onPick: (String) -> Unit,
) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    var folders by remember { mutableStateOf(listOf("")) }
    LaunchedEffect(Unit) {
        folders = runCatching {
            repository.io {
                val top = listFolder("", SortOrder.Default).filter { it.kind == ItemKind.Folder }
                val all = ArrayList<String>()
                all += ""
                top.forEach { f ->
                    all += f.path
                    runCatching { listFolder(f.path, SortOrder.Default) }.getOrDefault(emptyList())
                        .filter { it.kind == ItemKind.Folder }
                        .forEach { all += it.path }
                }
                all
            }
        }.getOrDefault(listOf(""))
            .let { if (currentFolder in it) it else it + currentFolder }
    }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.scan_pick_another_folder)) },
        text = {
            Column(
                verticalArrangement = Arrangement.spacedBy(Spacing.s1),
                modifier = Modifier.verticalScroll(rememberScrollState()),
            ) {
                folders.forEach { f ->
                    val label = if (f.isEmpty()) folderLabel(context, "") else f
                    InkButton(
                        label,
                        { onPick(f) },
                        style = if (f == currentFolder) InkButtonStyle.Primary else InkButtonStyle.Secondary,
                        modifier = Modifier.fillMaxWidth().testTag("scanFolderOption-$f"),
                    )
                }
            }
        },
        confirmButton = {},
        dismissButton = {
            InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet)
        },
        modifier = Modifier.testTag("scanFolderPickerDialog"),
    )
}

@Composable
private fun Hint(text: Int) {
    Text(stringResource(text), style = MaterialTheme.typography.bodySmall, color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("scanSaveHint"))
}

@Composable
private fun Label(text: Int) {
    Text(stringResource(text), style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.SemiBold, color = LocalInkColors.current.onSurface)
}

@Composable
private fun NameField(label: Int, value: String, onValue: (String) -> Unit) {
    InkTextField(value, onValue, stringResource(label), modifier = Modifier.fillMaxWidth().testTag("scanName"))
}

/** One of the three destinations, a card with its icon, ringed in the accent when chosen. */
@Composable
private fun Destination(value: ScanDestination, chosen: ScanDestination, icon: Int, title: Int, sub: Int, modifier: Modifier, onPick: (ScanDestination) -> Unit) {
    val ink = LocalInkColors.current
    val on = value == chosen
    Column(
        verticalArrangement = Arrangement.spacedBy(Spacing.s1),
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .background(if (on) ink.accentContainer else ink.surfaceRaised)
            .border(if (on) 2.dp else 1.dp, if (on) ink.accent else ink.outline, RoundedCornerShape(16.dp))
            .selectable(selected = on, role = Role.RadioButton) { onPick(value) }
            .heightIn(min = 96.dp)
            .padding(Spacing.s3)
            .testTag("scanDest-${value.name}"),
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier.size(32.dp).clip(RoundedCornerShape(9.dp)).background(if (on) ink.accent else ink.surfaceSunken),
        ) {
            Icon(painterResource(icon), contentDescription = null, tint = if (on) ink.onAccent else ink.onSurface, modifier = Modifier.size(18.dp))
        }
        Text(stringResource(title), style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = if (on) ink.onAccentContainer else ink.onSurface)
        Text(stringResource(sub), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
    }
}

/** The folder, with the library's folders two levels deep to choose from. */
@Composable
private fun FolderPicker(repository: InkRepository, folder: String, onFolder: (String) -> Unit) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    var open by remember { mutableStateOf(false) }
    var folders by remember { mutableStateOf(listOf("")) }
    LaunchedEffect(Unit) {
        folders = runCatching {
            repository.io {
                val top = listFolder("", SortOrder.Default).filter { it.kind == ItemKind.Folder }
                val all = ArrayList<String>()
                all += ""
                top.forEach { f ->
                    all += f.path
                    runCatching { listFolder(f.path, SortOrder.Default) }.getOrDefault(emptyList()).filter { it.kind == ItemKind.Folder }.forEach { all += it.path }
                }
                all
            }
        }.getOrDefault(listOf(""))
            .let { if (folder in it) it else it + folder }
    }
    Box {
        InkSettingsValueRow(
            title = stringResource(R.string.scan_folder),
            value = isolate(if (folder.isEmpty()) folderLabel(context, "") else folder),
            onClick = { open = true },
            modifier = Modifier.testTag("scanFolder"),
        )
        InkDropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            folders.forEach { f ->
                DropdownMenuItem(
                    text = { Text(if (f.isEmpty()) folderLabel(context, "") else f) },
                    leadingIcon = { Icon(painterResource(R.drawable.ic_folder), contentDescription = null) },
                    onClick = {
                        open = false
                        onFolder(f)
                    },
                    modifier = Modifier.background(if (f == folder) ink.accentContainer else Color.Transparent),
                )
            }
        }
    }
}

/** Recognize text: the switch, the multi-select language picker and the time it takes (Save A1). */
@Composable
private fun RecognizeCard(
    form: SaveForm,
    count: Int,
    onRecognize: (Boolean) -> Unit,
    onLanguages: (List<String>) -> Unit,
) {
    val ink = LocalInkColors.current
    var pickingLanguages by remember { mutableStateOf(false) }
    val langs = if (form.languages.isEmpty()) {
        stringResource(R.string.scan_lang_automatic, remember { ocrLanguageNames() })
    } else {
        ocrLanguageNames(form.languages)
    }
    Column(
        verticalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).border(1.dp, ink.outline, RoundedCornerShape(16.dp)).padding(Spacing.s4),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.toggleable(value = form.recognize, role = Role.Switch, onValueChange = onRecognize).testTag("scanRecognize"),
        ) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.scan_recognize), style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = ink.onSurface)
                Text(stringResource(R.string.scan_recognize_sub), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
            InkSwitch(
                checked = form.recognize,
                onCheckedChange = null,
            )
        }
        if (form.recognize) {
            InkSettingsValueRow(
                title = stringResource(R.string.scan_languages),
                value = langs,
                onClick = { pickingLanguages = true },
                modifier = Modifier.testTag("scanLanguagesRow"),
            )
            Text(stringResource(R.string.scan_about_seconds, ScanSave.ocrSeconds(count)), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
    }
    if (pickingLanguages) {
        ScanLanguagesDialog(
            selected = form.languages,
            onDismiss = { pickingLanguages = false },
            onSave = { next ->
                pickingLanguages = false
                onLanguages(next)
            },
        )
    }
}

@Composable
private fun ScanLanguagesDialog(
    selected: List<String>,
    onDismiss: () -> Unit,
    onSave: (List<String>) -> Unit,
) {
    val ink = LocalInkColors.current
    var draft by remember(selected) { mutableStateOf(selected) }
    val automatic = draft.isEmpty()
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.scan_languages)) },
        text = {
            Column(
                verticalArrangement = Arrangement.spacedBy(Spacing.s1),
                modifier = Modifier.verticalScroll(rememberScrollState()),
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 48.dp)
                        .toggleable(value = automatic, role = Role.Checkbox) { if (it) draft = emptyList() }
                        .testTag("scanLangAuto"),
                ) {
                    InkCheckbox(checked = automatic, onCheckedChange = null)
                    Text(
                        stringResource(R.string.scan_lang_automatic, remember { ocrLanguageNames() }),
                        style = MaterialTheme.typography.bodyLarge,
                        color = ink.onSurface,
                        modifier = Modifier.weight(1f),
                    )
                }
                DocumentSettings.RECOGNITION_LANGUAGES.forEach { tag ->
                    val checked = tag in draft
                    val label = remember(tag) { displayLanguageName(tag) }
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 48.dp)
                            .toggleable(value = checked, role = Role.Checkbox) {
                                draft = if (checked) draft.filterNot { it == tag } else draft + tag
                            }
                            .testTag("scanLang-$tag"),
                    ) {
                        InkCheckbox(checked = checked, onCheckedChange = null)
                        Text(label, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
                    }
                }
            }
        },
        confirmButton = {
            InkButton(stringResource(R.string.done), { onSave(draft) }, modifier = Modifier.testTag("scanLangDone"))
        },
        dismissButton = {
            InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet)
        },
        modifier = Modifier.testTag("scanLanguagesDialog"),
    )
}

internal fun displayLanguageName(tag: String): String =
    Locale.forLanguageTag(tag).getDisplayLanguage(Locale.getDefault()).replaceFirstChar { it.titlecase(Locale.getDefault()) }

/** The languages recognition reads in, by name in the app's language ("English, Dutch"). */
internal fun ocrLanguageNames(selected: List<String> = emptyList()): String =
    OcrBridge.languages(org.inkstead.app.recognize.HandwritingReaders.preferredLanguages(), selected)
        .joinToString(", ", transform = ::displayLanguageName)
