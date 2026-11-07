// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import android.text.format.Formatter
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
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
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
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
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import org.inkstead.app.R
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.SortOrder
import org.inkstead.app.reader.NotePickerDialog
import org.inkstead.app.ui.folderLabel
import org.inkstead.app.ui.isolate
import java.util.Locale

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
) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val count = flow.pages.size
    val origin = flow.origin
    val intoNotebook = origin is ScanOrigin.Notebook && flow.notebook != null
    var noteName by remember { mutableStateOf<String?>(form.notePath?.let(LibraryPaths::stem)) }
    var picking by remember { mutableStateOf(false) }
    val bytes = remember(flow.pages) { flow.photoBytes() }
    InkDialog(onDismissRequest = { if (!flow.saving) onCancel() }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            color = ink.surfaceRaised,
            shape = RoundedCornerShape(24.dp),
            modifier = Modifier.padding(Spacing.s6).widthIn(max = 600.dp).testTag("scanSaveSheet"),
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
                    IconButton(onClick = onCancel, enabled = !flow.saving) {
                        Icon(painterResource(R.drawable.ic_close), contentDescription = stringResource(R.string.close), tint = ink.onSurface)
                    }
                }
                Row(
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                    modifier = Modifier.fillMaxWidth().selectableGroup().semantics { contentDescription = context.getString(R.string.scan_save_as) },
                ) {
                    Destination(ScanDestination.Pdf, form.destination, R.drawable.ic_pdf, R.string.scan_dest_pdf, R.string.scan_dest_pdf_sub, Modifier.weight(1f)) { onForm(form.copy(destination = it)) }
                    Destination(ScanDestination.NotebookPages, form.destination, R.drawable.ic_notebook, R.string.scan_dest_notebook, R.string.scan_dest_notebook_sub, Modifier.weight(1f)) { onForm(form.copy(destination = it)) }
                    Destination(ScanDestination.NoteAttachment, form.destination, R.drawable.ic_link, R.string.scan_dest_note, R.string.scan_dest_note_sub, Modifier.weight(1f)) { onForm(form.copy(destination = it)) }
                }
                when {
                    form.destination == ScanDestination.NotebookPages && intoNotebook -> {
                        val nb = origin as ScanOrigin.Notebook
                        val pagesNow = flow.notebook?.state?.pages?.size ?: nb.pageCount
                        Label(R.string.scan_insert)
                        Row(Modifier.clip(RoundedCornerShape(12.dp)).background(ink.surfaceSunken).padding(3.dp).selectableGroup()) {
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
                        Label(R.string.scan_note)
                        OutlinedButton(
                            onClick = { picking = true },
                            shape = RoundedCornerShape(12.dp),
                            border = BorderStroke(1.dp, ink.outline),
                            modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).testTag("scanPickNote"),
                        ) {
                            Icon(painterResource(R.drawable.ic_note), contentDescription = null, tint = ink.onSurface, modifier = Modifier.size(18.dp))
                            Text(
                                noteName?.let(::isolate) ?: stringResource(R.string.scan_pick_note),
                                color = ink.onSurface,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f).padding(start = Spacing.s2),
                            )
                            Icon(painterResource(R.drawable.ic_chevron_down), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
                        }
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
                        Label(R.string.scan_folder)
                        FolderPicker(repository, form.folder) { onForm(form.copy(folder = it)) }
                        Text(
                            if (form.destination == ScanDestination.NotebookPages) stringResource(R.string.scan_new_notebook_hint) else ScanSave.pathLine(form),
                            style = MaterialTheme.typography.bodySmall,
                            color = ink.onSurfaceMuted,
                            modifier = Modifier.testTag("scanPathLine"),
                        )
                    }
                }
                if (OcrBridge.available) RecognizeCard(form, count) { onForm(form.copy(recognize = it)) }
                val problem = ScanSave.problem(form, count, intoNotebook)
                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3), verticalAlignment = Alignment.CenterVertically) {
                    OutlinedButton(
                        onClick = onCancel,
                        enabled = !flow.saving,
                        shape = RoundedCornerShape(12.dp),
                        border = BorderStroke(1.dp, ink.outline),
                        modifier = Modifier.weight(1f).heightIn(min = 48.dp).testTag("scanSaveCancel"),
                    ) { Text(stringResource(R.string.cancel), color = ink.onSurface, fontWeight = FontWeight.SemiBold) }
                    Button(
                        onClick = onSave,
                        enabled = problem == null && !flow.saving,
                        shape = RoundedCornerShape(12.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                        modifier = Modifier.weight(2f).heightIn(min = 48.dp).testTag("scanSaveGo"),
                    ) {
                        if (flow.saving) {
                            CircularProgressIndicator(color = ink.onAccent, strokeWidth = 2.dp, modifier = Modifier.size(18.dp))
                        } else {
                            val title = (origin as? ScanOrigin.Notebook)?.title.orEmpty()
                            Text(
                                when (form.destination) {
                                    ScanDestination.Pdf -> stringResource(R.string.scan_save_pdf)
                                    ScanDestination.NotebookPages -> if (intoNotebook) pluralStringResource(R.plurals.scan_add_to, count, count, isolate(title)) else stringResource(R.string.scan_create_notebook)
                                    ScanDestination.NoteAttachment -> stringResource(R.string.scan_attach)
                                },
                                fontWeight = FontWeight.SemiBold,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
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
    OutlinedTextField(
        value = value,
        onValueChange = onValue,
        singleLine = true,
        label = { Text(stringResource(label)) },
        shape = RoundedCornerShape(12.dp),
        modifier = Modifier.fillMaxWidth().testTag("scanName"),
    )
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
        OutlinedButton(
            onClick = { open = true },
            shape = RoundedCornerShape(12.dp),
            border = BorderStroke(1.dp, ink.outline),
            modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).testTag("scanFolder"),
        ) {
            Icon(painterResource(R.drawable.ic_folder), contentDescription = null, tint = ink.onSurface, modifier = Modifier.size(18.dp))
            Text(isolate(if (folder.isEmpty()) folderLabel(context, "") else folder), color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f).padding(start = Spacing.s2))
            Icon(painterResource(R.drawable.ic_chevron_down), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
        }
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

/** Recognize text: the switch, the languages the recognizer reads and the time it takes (Save A1). */
@Composable
private fun RecognizeCard(form: SaveForm, count: Int, onRecognize: (Boolean) -> Unit) {
    val ink = LocalInkColors.current
    val langs = remember { ocrLanguageNames() }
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
            Switch(
                checked = form.recognize,
                onCheckedChange = null,
                colors = SwitchDefaults.colors(checkedTrackColor = ink.accent, checkedThumbColor = ink.onAccent),
            )
        }
        if (form.recognize) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.scan_languages) + "  ", style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                Text(langs, style = MaterialTheme.typography.bodySmall, fontWeight = FontWeight.SemiBold, color = ink.onSurface, modifier = Modifier.weight(1f))
                Text(stringResource(R.string.scan_about_seconds, ScanSave.ocrSeconds(count)), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
        }
    }
}

/** The languages recognition reads in, by name in the app's language ("English, Dutch"). */
internal fun ocrLanguageNames(): String =
    OcrBridge.languages(org.inkstead.app.recognize.HandwritingReaders.preferredLanguages())
        .joinToString(", ") { tag -> Locale.forLanguageTag(tag).getDisplayLanguage(Locale.getDefault()).replaceFirstChar { it.titlecase(Locale.getDefault()) } }
