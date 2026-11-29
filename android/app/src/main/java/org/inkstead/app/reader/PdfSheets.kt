// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Context
import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.foundation.layout.widthIn
import org.inkstead.app.document.HighlightColor
import androidx.compose.ui.res.painterResource
import androidx.compose.foundation.layout.Spacer
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.document.DocFiles
import org.inkstead.app.document.Highlight
import org.inkstead.app.document.Margins
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import java.io.File
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkCheckbox
import org.inkstead.inkdesign.InkRadio
import org.inkstead.inkdesign.InkTextField

/** Export types (DOC-06). */
enum class ExportType { Flattened, Layers, Original }

data class ExportChoice(
    val type: ExportType,
    val saveNext: Boolean,
    val share: Boolean,
    /** The file's name without `.pdf` (owner-kept rows, flow 4: Export › File name); null keeps the default. */
    val name: String? = null,
)

/**
 * A reader sheet as Android draws it (android-css `.ovl .sheet`): a 28 dp dialog on the raised surface on tablets,
 * a modal bottom sheet on phones.
 */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
internal fun ReaderSheetOrDialog(onDismiss: () -> Unit, tag: String, content: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit) {
    val compact = org.inkstead.app.ui.currentWidthClass().isCompact
    if (compact) {
        InkBottomSheet(onDismissRequest = onDismiss, modifier = Modifier.testTag(tag), content = content)
    } else {
        org.inkstead.app.design.InkDialog(onDismissRequest = onDismiss, properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false)) {
            androidx.compose.material3.Surface(
                shape = androidx.compose.foundation.shape.RoundedCornerShape(28.dp),
                color = LocalInkColors.current.surfaceRaised,
                modifier = Modifier.padding(Spacing.s6).widthIn(max = 560.dp).fillMaxWidth().testTag(tag),
            ) {
                Column(Modifier.padding(top = Spacing.s6), content = content)
            }
        }
    }
}

/**
 * "Export as PDF" (`f4_pdf_export`): the kind of file and where it goes, as a dialog on tablets and a sheet on phones.
 * Defaults: flattened, saved next to the original.
 */
@Composable
internal fun ExportSheet(fileName: String, onDismiss: () -> Unit, onExport: (ExportChoice) -> Unit) {
    var type by remember { mutableStateOf(ExportType.Flattened) }
    // Save is one choice: next to the original, or Share… (`f4_pdf_export`).
    var shareIt by remember { mutableStateOf(false) }
    // File name (owner-kept rows, flow 4): the default follows the type until it is changed here.
    fun defaultName(t: ExportType): String = (if (t == ExportType.Original) fileName else DocFiles.exportName(fileName)).substringBeforeLast('.')
    var typedName by remember { mutableStateOf<String?>(null) }
    val name = typedName ?: defaultName(type)
    ReaderSheetOrDialog(onDismiss, "exportSheet") {
        Column(Modifier.padding(horizontal = Spacing.s6).padding(bottom = Spacing.s6), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            Text(stringResource(R.string.doc_export_title), style = MaterialTheme.typography.titleLarge, modifier = Modifier.semantics { heading() })
            Text(stringResource(R.string.reader_export_subline, fileName), style = MaterialTheme.typography.bodyMedium, color = LocalInkColors.current.onSurfaceMuted)
            ExportType.entries.forEach { t ->
                val (title, detail) = when (t) {
                    ExportType.Flattened -> R.string.doc_export_flattened to R.string.doc_export_flattened_hint
                    ExportType.Layers -> R.string.doc_export_layers to R.string.doc_export_layers_hint
                    ExportType.Original -> R.string.doc_export_original to R.string.doc_export_original_hint
                }
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).selectable(selected = type == t, role = Role.RadioButton) { type = t },
                ) {
                    InkRadio(selected = type == t, onClick = null)
                    Column(Modifier.padding(start = Spacing.s2)) {
                        Text(stringResource(title), style = MaterialTheme.typography.bodyLarge)
                        Text(stringResource(detail), style = MaterialTheme.typography.bodySmall, color = LocalInkColors.current.onSurfaceMuted)
                    }
                }
            }
            InkTextField(
                name,
                { typedName = it },
                stringResource(R.string.doc_export_file_name),
                modifier = Modifier.fillMaxWidth().padding(top = Spacing.s2).testTag("exportName"),
                hint = stringResource(R.string.doc_export_file_name_hint),
            )
            Text(stringResource(R.string.reader_export_save), style = MaterialTheme.typography.labelLarge, modifier = Modifier.padding(top = Spacing.s2))
            org.inkstead.inkdesign.InkSegmented(
                options = listOf(stringResource(R.string.doc_export_save_next), stringResource(R.string.reader_export_share_choice)),
                selected = if (shareIt) 1 else 0,
                onSelect = { shareIt = it == 1 },
                modifier = Modifier.fillMaxWidth().testTag("exportSave"),
                tags = listOf("exportSaveNext", "exportShare"),
            )
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2, Alignment.End), modifier = Modifier.fillMaxWidth().padding(top = Spacing.s3)) {
                InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("exportCancel"))
                InkButton(stringResource(R.string.doc_export_action), { onExport(ExportChoice(type, saveNext = !shareIt, share = shareIt, name = typedName?.let { LibraryPaths.cleanName(it) })) }, modifier = Modifier.testTag("exportButton"))
            }
        }
    }
}

/**
 * Builds the export in the app cache, then saves it next to the original as
 * "File (annotated).pdf" and/or shares it. Blocking: run it on the document thread.
 * Returns the saved item, if any.
 */
internal fun runExport(context: Context, session: PdfSession, item: LibraryItem, choice: ExportChoice): Pair<LibraryItem?, File> {
    val dir = File(context.cacheDir, "export/${System.nanoTime()}").apply { mkdirs() }
    val name = choice.name?.let { "$it.pdf" }
        ?: if (choice.type == ExportType.Original) LibraryPaths.fileName(item.path) else DocFiles.exportName(item.path)
    val out = File(dir, name)
    when (choice.type) {
        ExportType.Original -> {
            val source = session.repository.fileOf(item.path) ?: throw IllegalStateException("No file for ${item.path}")
            source.copyTo(out, overwrite = true)
        }
        else -> {
            session.controller.saveAll()
            session.doc.save()
            session.doc.exportPdf(out.absolutePath, flatten = choice.type == ExportType.Flattened)
        }
    }
    val saved = if (choice.saveNext && choice.type != ExportType.Original) {
        session.repository.library.importFile(out.absolutePath, item.parent)
    } else {
        null
    }
    return saved to out
}

/** Hands a file to the share sheet through the app's FileProvider. */
internal fun shareFile(context: Context, file: File) {
    val uri = FileProvider.getUriForFile(context, context.packageName + ".files", file)
    val send = Intent(Intent.ACTION_SEND).apply {
        type = "application/pdf"
        putExtra(Intent.EXTRA_STREAM, uri)
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
    context.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
}

/**
 * The Extra margin panel (DOC-05, Margin A1): a switch beside the title, the width as a share of
 * the page, This page or All pages, and the line that the PDF is not changed. Changes apply as
 * they are made; [onApply] with 0 removes the margin.
 */
@Composable
internal fun MarginPanel(current: Float, onApply: (fraction: Float, allPages: Boolean) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    var on by remember { mutableStateOf(current > 0f) }
    var fraction by remember { mutableStateOf(if (current > 0f) current else Margins.DEFAULT_FRACTION) }
    var all by remember { mutableStateOf(false) }
    androidx.compose.material3.Surface(
        color = ink.surfaceRaised,
        shape = androidx.compose.foundation.shape.RoundedCornerShape(16.dp),
        border = androidx.compose.foundation.BorderStroke(1.dp, ink.outline),
        shadowElevation = 8.dp,
        modifier = modifier.width(296.dp).testTag("marginSheet"),
    ) {
        Column(Modifier.padding(16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(bottom = 10.dp)) {
                val title = stringResource(R.string.doc_margin_title)
                Text(
                    title,
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
                    color = ink.onSurface,
                    modifier = Modifier.weight(1f).semantics { heading() },
                )
                // Kept: with no "None" width, this is the way to take the margin off here (the edge pull is the other).
                org.inkstead.inkdesign.InkSwitch(
                    checked = on,
                    onCheckedChange = {
                        on = it
                        onApply(if (it) fraction else 0f, all)
                    },
                    modifier = Modifier.testTag("marginSwitch").semantics { contentDescription = title },
                )
            }
            // Apply to, then Width, as in `f4_pdf_margin`, on the InkDesign controls.
            PanelLabel(stringResource(R.string.doc_margin_apply_to))
            org.inkstead.inkdesign.InkSegmented(
                options = listOf(stringResource(R.string.doc_margin_this_page), stringResource(R.string.doc_margin_all_pages)),
                selected = if (all) 1 else 0,
                onSelect = {
                    all = it == 1
                    if (on) onApply(fraction, all)
                },
                modifier = Modifier.fillMaxWidth().padding(top = 6.dp, bottom = 10.dp),
            )
            org.inkstead.inkdesign.InkSlider(
                label = stringResource(R.string.doc_margin_width),
                value = fraction,
                onValue = { fraction = (it * 20).toInt() / 20f },
                valueText = stringResource(R.string.reader_percent, (fraction * 100).toInt()),
                valueRange = Margins.MIN_FRACTION..Margins.MAX_FRACTION,
                onValueEnd = {
                    on = true
                    onApply(fraction, all)
                },
                modifier = Modifier.padding(bottom = 10.dp).testTag("marginWidth"),
            )
            Text(stringResource(R.string.doc_margin_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
    }
}

/** A small muted label over a group in a reader panel (13, semibold). */
@Composable
internal fun PanelLabel(text: String, modifier: Modifier = Modifier) {
    Text(
        text,
        style = MaterialTheme.typography.labelLarge,
        fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = modifier,
    )
}

/** Choices on a sunken track, the chosen one raised in the accent (flow 4 panels). */
@Composable
internal fun SegmentedTrack(options: List<String>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier, icons: List<Int>? = null) {
    val ink = LocalInkColors.current
    Row(
        modifier
            .fillMaxWidth()
            .clip(androidx.compose.foundation.shape.RoundedCornerShape(11.dp))
            .background(ink.surfaceSunken)
            .padding(3.dp),
        horizontalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        options.forEachIndexed { i, label ->
            val on = i == selected
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .weight(1f)
                    .heightIn(min = 36.dp)
                    .clip(androidx.compose.foundation.shape.RoundedCornerShape(8.dp))
                    .background(if (on) ink.surfaceRaised else androidx.compose.ui.graphics.Color.Transparent)
                    .clickable { onSelect(i) }
                    .semantics { role = Role.RadioButton; this.selected = on; if (icons != null) contentDescription = label }
                    .padding(horizontal = 8.dp, vertical = 6.dp),
            ) {
                if (icons != null) {
                    androidx.compose.material3.Icon(
                        androidx.compose.ui.res.painterResource(icons[i]),
                        contentDescription = null,
                        tint = if (on) ink.accent else ink.onSurface,
                    )
                } else {
                    Text(label, style = MaterialTheme.typography.labelLarge, color = if (on) ink.accent else ink.onSurface, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                }
            }
        }
    }
}

/** Go to page (DOC-04): type a page number. */
@Composable
internal fun GoToPageDialog(pageCount: Int, onDismiss: () -> Unit, onGo: (Int) -> Unit) {
    var text by remember { mutableStateOf("") }
    val page = text.trim().toIntOrNull()?.takeIf { it in 1..pageCount }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.doc_go_to_page)) },
        text = {
            InkTextField(
                text,
                { text = it.filter(Char::isDigit).take(6) },
                stringResource(R.string.doc_page_range, pageCount),
                // Enter (or the keyboard's Go key) goes to the page; both halves of the key
                // press stay in the dialog, so nothing reaches the reader behind it (C7).
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number, imeAction = ImeAction.Go),
                keyboardActions = KeyboardActions(onGo = { page?.let { onGo(it - 1) } }),
                modifier = Modifier
                    .onPreviewKeyEvent { e ->
                        if (e.key != Key.Enter && e.key != Key.NumPadEnter) return@onPreviewKeyEvent false
                        if (e.type == KeyEventType.KeyUp) page?.let { onGo(it - 1) }
                        true
                    }
                    .testTag("goToPageField"),
            )
        },
        confirmButton = { InkButton(stringResource(R.string.doc_go), { page?.let { onGo(it - 1) } }, style = InkButtonStyle.Quiet, enabled = page != null) },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

/** Tapping a highlight: change its color, write a note, copy or delete it (DOC-03 step 4). */
@Composable
internal fun HighlightDialog(
    highlight: Highlight,
    onDismiss: () -> Unit,
    onSave: (color: String, note: String) -> Unit,
    onCopy: () -> Unit,
    onDelete: () -> Unit,
    /** Mark A2: switches the mark between highlight, underline and strikethrough; none in the ePub reader. */
    onKind: ((String) -> Unit)? = null,
    /** Makes a flashcard from the quote (`f4_pdf_highlight`); null leaves it out. */
    onFlashcard: (() -> Unit)? = null,
) {
    var color by remember(highlight.id, highlight.kind) { mutableStateOf(highlight.color) }
    var note by remember(highlight.id) { mutableStateOf(highlight.note) }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.testTag("highlightDialog"),
        title = { Text(stringResource(R.string.doc_highlight_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                Text(highlight.quote, style = MaterialTheme.typography.bodyMedium, maxLines = 4)
                if (onKind != null) MarkKindRow(highlight.kind, onKind)
                // The colours as named radio rows (highlight-colors), in the design's order.
                if (!highlight.isLine) {
                    val order = listOf(HighlightColor.Yellow, HighlightColor.Green, HighlightColor.Pink, HighlightColor.Blue, HighlightColor.Orange)
                    org.inkstead.inkdesign.InkHighlightColorRow(
                        colors = order.map { org.inkstead.inkdesign.InkSwatchColor(stringResource(colorName(it)), androidx.compose.ui.graphics.Color(org.inkstead.app.ink.InkColor.toArgb(it.hex))) },
                        selected = order.indexOfFirst { it.hex.equals(color, ignoreCase = true) },
                        onSelect = { color = order[it].hex },
                        modifier = Modifier.testTag("highlightColors"),
                    )
                }
                InkTextField(note, { note = it }, stringResource(R.string.reader_highlight_note_label), modifier = Modifier.fillMaxWidth().testTag("highlightNote"), lines = 2, minLines = 2)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    org.inkstead.inkdesign.InkIconButton(
                        painterResource(R.drawable.ic_trash),
                        stringResource(R.string.reader_delete_highlight),
                        onDelete,
                        modifier = Modifier.testTag("highlightDelete"),
                    )
                    InkButton(stringResource(R.string.doc_copy), onCopy, style = InkButtonStyle.Secondary)
                    if (onFlashcard != null) {
                        Spacer(Modifier.width(Spacing.s2))
                        InkButton(stringResource(R.string.study_flashcard), onFlashcard, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("highlightFlashcard"))
                    }
                }
            }
        },
        confirmButton = { InkButton(stringResource(R.string.done), { onSave(color, note) }, style = InkButtonStyle.Quiet) },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

/** Mark A2: Highlight, Underline and Strike as an M3 segmented button; the mark's own kind is on. */
@Composable
private fun MarkKindRow(kind: String, onKind: (String) -> Unit) {
    val kinds = org.inkstead.app.document.MarkKinds.switchable
    val labels = kinds.map { k ->
        stringResource(
            when (k) {
                org.inkstead.app.document.MarkKinds.UNDERLINE -> R.string.reader_underline
                org.inkstead.app.document.MarkKinds.STRIKETHROUGH -> R.string.reader_strike
                else -> R.string.reader_mark_highlight
            },
        )
    }
    org.inkstead.inkdesign.InkSegmented(
        options = labels,
        selected = kinds.indexOf(kind).coerceAtLeast(0),
        onSelect = { i -> if (kinds[i] != kind) onKind(kinds[i]) },
        modifier = Modifier.fillMaxWidth().testTag("markKind"),
        tags = kinds.map { "markKind-$it" },
    )
}

/** "Send to...": pick a Markdown note for an excerpt (DOC-10). */
@Composable
internal fun NotePickerDialog(repository: InkRepository, title: Int = R.string.doc_send_to_note, onDismiss: () -> Unit, onPick: (LibraryItem) -> Unit) {
    var query by remember { mutableStateOf("") }
    var notes by remember { mutableStateOf<List<LibraryItem>>(emptyList()) }
    LaunchedEffect(query, repository.revision) {
        notes = runCatching { repository.io { quickSwitch(query, 30) } }.getOrDefault(emptyList()).filter { it.kind == ItemKind.Note }
    }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.testTag("notePicker"),
        title = { Text(stringResource(title)) },
        text = {
            Column {
                InkTextField(query, { query = it }, stringResource(R.string.doc_find_note), modifier = Modifier.fillMaxWidth(), showLabel = false)
                LazyColumn(Modifier.heightIn(max = 320.dp)) {
                    items(notes, key = { it.path }) { n ->
                        Text(
                            n.name,
                            style = MaterialTheme.typography.bodyLarge,
                            modifier = Modifier.fillMaxWidth().clickable { onPick(n) }.padding(vertical = Spacing.s3),
                        )
                    }
                }
            }
        },
        confirmButton = {},
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

/** Shown before the margin is removed from a page with ink in it (DOC-05). */
@Composable
internal fun HideMarginInkDialog(onDismiss: () -> Unit, onConfirm: () -> Unit) {
    InkAlertDialog(
        onDismissRequest = onDismiss,
        text = { Text(stringResource(R.string.doc_margin_hide_ink)) },
        confirmButton = { InkButton(stringResource(R.string.doc_continue), onConfirm, style = InkButtonStyle.Quiet) },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

/**
 * Look up (`f4_pdf_lookup`, P5): the words in an InkLookUpCard, then This book, My notes with its count, Define when an
 * app on the device defines words, and Search the web, which asks first. A dialog on tablets, a sheet on phones.
 */
@Composable
internal fun LookUpSheet(
    words: String,
    notes: Int?,
    canDefine: Boolean,
    onDismiss: () -> Unit,
    /** This book and My notes: a note's Look up (UI-28) has neither. */
    onBook: (() -> Unit)?,
    onNotes: (() -> Unit)?,
    onDefine: () -> Unit,
    onWeb: () -> Unit,
    text: String = stringResource(R.string.reader_lookup_text),
) {
    val ink = LocalInkColors.current
    ReaderSheetOrDialog(onDismiss, "lookUpSheet") {
        Column(Modifier.padding(horizontal = Spacing.s4).padding(bottom = Spacing.s4)) {
            org.inkstead.inkdesign.InkLookUpCard(
                word = words.take(80),
                meta = stringResource(R.string.reader_look_up),
                text = text,
                actions = emptyList(),
                modifier = Modifier.fillMaxWidth(),
            )
            Column(Modifier.padding(top = Spacing.s2)) {
                onBook?.let { LookUpChoice(stringResource(R.string.reader_lookup_book), "lookUpBook", onClick = it) }
                onNotes?.let { LookUpChoice(stringResource(R.string.reader_lookup_notes), "lookUpNotes", trailing = notes?.toString(), onClick = it) }
                if (canDefine) LookUpChoice(stringResource(R.string.reader_lookup_define), "lookUpDefine", onClick = onDefine)
                LookUpChoice(stringResource(R.string.reader_lookup_web), "lookUpWeb", onClick = onWeb)
            }
        }
    }
}

@Composable
private fun LookUpChoice(label: String, tag: String, trailing: String? = null, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = Spacing.s3)
            .testTag(tag),
    ) {
        Text(label, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
        if (trailing != null) Text(trailing, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
    }
}

/** "Search the web for “…”?" before Inkstead hands the words to the browser (`f4_pdf_link_confirm`, P5). */
@Composable
internal fun WebSearchConfirm(words: String, onDismiss: () -> Unit, onOpen: () -> Unit) {
    InkAlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.testTag("webSearchConfirm"),
        title = { Text(stringResource(R.string.reader_web_confirm_title, words.take(60))) },
        text = { Text(stringResource(R.string.reader_web_confirm_text)) },
        confirmButton = { InkButton(stringResource(R.string.reader_open_browser), onOpen, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("webSearchOpen")) },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}
