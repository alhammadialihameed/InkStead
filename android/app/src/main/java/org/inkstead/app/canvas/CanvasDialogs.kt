// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.Sticker
import org.inkstead.app.ink.StickerPack

/**
 * Typing in a text box or table cell (PAG-15, PAG-16). The field holds the raw Markdown; every
 * change goes to the core as the smallest splice, so two devices merge per character (Q-PAG-5).
 * With a stylus on Android 14 and later, the system's handwriting input writes into the field.
 */
@Composable
fun TextBoxEditor(canvas: CanvasController, target: TextTarget, onClose: () -> Unit) {
    val ink = LocalInkColors.current
    val o = canvas.editor.scene.objectOf(target.objectId)
    var value by remember(target) {
        val text = canvas.objectText(target.objectId, target.cell)
        mutableStateOf(TextFieldValue(text, TextRange(text.length)))
    }
    val focus = remember { FocusRequester() }
    LaunchedEffect(target) { runCatching { focus.requestFocus() } }
    fun set(next: TextFieldValue) {
        if (next.text != value.text) canvas.editText(target.objectId, target.cell, value.text, next.text)
        value = next
    }
    fun apply(r: TextEdits.Result) = set(TextFieldValue(r.text, TextRange(r.selStart, r.selEnd)))
    val shortcuts = canvas.state.prefs.markdownShortcuts
    CvCard(modifier = Modifier.widthIn(max = 640.dp).fillMaxWidth().testTag("textBoxEditor"), radius = 18.dp) {
        Column(Modifier.padding(Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.horizontalScroll(rememberScrollState())) {
                FormatButton("B", R.string.cv_bold) { apply(TextEdits.toggleWrap(value.text, value.selection.min, value.selection.max, "**")) }
                FormatButton("I", R.string.cv_italic) { apply(TextEdits.toggleWrap(value.text, value.selection.min, value.selection.max, "*")) }
                FormatButton("S", R.string.cv_strike) { apply(TextEdits.toggleWrap(value.text, value.selection.min, value.selection.max, "~~")) }
                FormatButton("</>", R.string.cv_code) { apply(TextEdits.toggleWrap(value.text, value.selection.min, value.selection.max, "`")) }
                FormatButton("H", R.string.cv_heading) { apply(TextEdits.setLinePrefix(value.text, value.selection.min, value.selection.max, "## ")) }
                FormatButton("•", R.string.cv_bullets) { apply(TextEdits.setLinePrefix(value.text, value.selection.min, value.selection.max, "- ")) }
                FormatButton("1.", R.string.cv_numbered) { apply(TextEdits.setLinePrefix(value.text, value.selection.min, value.selection.max, "1. ")) }
                FormatButton("☐", R.string.cv_tasks) { apply(TextEdits.setLinePrefix(value.text, value.selection.min, value.selection.max, "- [ ] ")) }
                if (o?.kind == ObjectKind.Table) {
                    TableActions(canvas, target)
                }
                TextButton(onClick = onClose, modifier = Modifier.testTag("textDone")) { Text(stringResource(R.string.done), color = ink.accent) }
            }
            BasicTextField(
                value = value,
                onValueChange = { next ->
                    // Enter continues a list (PAG-15) when Markdown shortcuts are on.
                    val enter = shortcuts && next.text.length == value.text.length + 1 &&
                        next.selection.collapsed && next.selection.start > 0 && next.text[next.selection.start - 1] == '\n'
                    val continued = if (enter) TextEdits.enter(value.text, value.selection.start) else null
                    if (continued != null) apply(continued) else set(next)
                },
                textStyle = MaterialTheme.typography.bodyLarge.copy(color = ink.onSurface),
                cursorBrush = SolidColor(ink.accent),
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 72.dp, max = 260.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(ink.surface)
                    .border(1.dp, ink.outline, RoundedCornerShape(10.dp))
                    .padding(Spacing.s3)
                    .focusRequester(focus)
                    .onPreviewKeyEvent { e ->
                        if (e.type != KeyEventType.KeyDown || e.key != Key.Tab || o?.kind != ObjectKind.Table || target.cell == null) return@onPreviewKeyEvent false
                        val t = TableLayout.of(canvas.editor.scene.objectOf(target.objectId) ?: return@onPreviewKeyEvent false)
                        val (r, c) = target.cell.split(':').let { parts ->
                            t.rows.indexOfFirst { it.id == parts[0] } to t.cols.indexOfFirst { it.first == parts.getOrNull(1) }
                        }
                        val next = if (r >= 0 && c >= 0) t.next(r, c, e.isShiftPressed) else null
                        if (next != null) canvas.startEditing(target.objectId, t.key(next.first, next.second))
                        else if (!e.isShiftPressed) canvas.tableEdit(target.objectId, "addRow", t.rows.size)
                        true
                    }
                    .testTag("textBoxField"),
            )
        }
    }
}

@Composable
private fun FormatButton(text: String, label: Int, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val description = stringResource(label)
    TextButton(onClick = onClick, modifier = Modifier.semantics { contentDescription = description }) {
        Text(text, color = ink.onSurface, style = MaterialTheme.typography.titleSmall)
    }
}

@Composable
private fun TableActions(canvas: CanvasController, target: TextTarget) {
    var menu by remember { mutableStateOf(false) }
    val clipboard = androidx.compose.ui.platform.LocalClipboardManager.current
    Box {
        TextButton(onClick = { menu = true }) { Text(stringResource(R.string.cv_table)) }
        androidx.compose.material3.DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
            val t = canvas.editor.scene.objectOf(target.objectId)?.let { TableLayout.of(it) }
            val parts = target.cell?.split(':')
            val r = t?.rows?.indexOfFirst { it.id == parts?.getOrNull(0) } ?: -1
            val c = t?.cols?.indexOfFirst { it.first == parts?.getOrNull(1) } ?: -1
            @Composable fun item(label: Int, action: () -> Unit) = androidx.compose.material3.DropdownMenuItem(text = { Text(stringResource(label)) }, onClick = { menu = false; action() })
            item(R.string.cv_add_row) { canvas.tableEdit(target.objectId, "addRow", r + 1) }
            item(R.string.cv_add_column) { canvas.tableEdit(target.objectId, "addCol", c + 1) }
            if (r >= 0 && (t?.rows?.size ?: 0) > 1) item(R.string.cv_delete_row) { canvas.tableEdit(target.objectId, "deleteRow", r); canvas.stopEditing() }
            if (c >= 0 && (t?.cols?.size ?: 0) > 1) item(R.string.cv_delete_column) { canvas.tableEdit(target.objectId, "deleteCol", c); canvas.stopEditing() }
            item(R.string.cv_copy_markdown) { clipboard.setText(androidx.compose.ui.text.AnnotatedString(canvas.tableMarkdown(target.objectId))) }
            item(R.string.cv_copy_tsv) { clipboard.setText(androidx.compose.ui.text.AnnotatedString(canvas.tableTsv(target.objectId))) }
        }
    }
}

/** A new table (PAG-16): rows and columns, right to left in an Arabic interface. */
@Composable
fun NewTableDialog(rtl: Boolean, onDismiss: () -> Unit, onCreate: (rows: Int, cols: Int) -> Unit) {
    var rows by remember { mutableStateOf(3) }
    var cols by remember { mutableStateOf(3) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.cv_new_table)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                Stepper(stringResource(R.string.cv_rows), rows, 1..20) { rows = it }
                Stepper(stringResource(R.string.cv_columns), cols, 1..10) { cols = it }
            }
        },
        confirmButton = { TextButton(onClick = { onCreate(rows, cols) }) { Text(stringResource(R.string.cv_insert)) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}

@Composable
fun Stepper(label: String, value: Int, range: IntRange, onChange: (Int) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(label, modifier = Modifier.weight(1f))
        TextButton(onClick = { onChange((value - 1).coerceIn(range)) }, enabled = value > range.first) { Text("−") }
        Text(value.toString(), style = MaterialTheme.typography.titleMedium)
        TextButton(onClick = { onChange((value + 1).coerceIn(range)) }, enabled = value < range.last) { Text("+") }
    }
}

/** What to export as PDF (PEN-20): pages, layers and whether tape is shown. */
data class ExportChoice(val allPages: Boolean, val layerIds: List<String>, val tape: Boolean)

@Composable
fun ExportPdfDialog(state: CanvasState, onDismiss: () -> Unit, onExport: (ExportChoice) -> Unit) {
    val live = state.layers.filter { !it.isDeleted }.sortedByDescending { it.order }
    var all by remember { mutableStateOf(true) }
    var chosen by remember { mutableStateOf(live.filter { it.visible }.map { it.id }.toSet()) }
    var tape by remember { mutableStateOf(true) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.cv_export_pdf)) },
        text = {
            Column {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    RadioButton(selected = all, onClick = { all = true })
                    Text(stringResource(R.string.cv_export_all_pages))
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    RadioButton(selected = !all, onClick = { all = false })
                    Text(stringResource(R.string.cv_export_this_page))
                }
                if (live.size > 1) {
                    Text(stringResource(R.string.cv_export_layers), style = MaterialTheme.typography.labelLarge, modifier = Modifier.padding(top = Spacing.s2))
                    live.forEach { l ->
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Checkbox(checked = l.id in chosen, onCheckedChange = { on -> chosen = if (on) chosen + l.id else chosen - l.id })
                            Text(l.name, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Checkbox(checked = !tape, onCheckedChange = { tape = !it })
                    Text(stringResource(R.string.cv_export_hide_tape))
                }
            }
        },
        confirmButton = {
            TextButton(onClick = { onExport(ExportChoice(all, live.filter { it.id in chosen }.map { it.id }, tape)) }, enabled = chosen.isNotEmpty() || live.size <= 1) {
                Text(stringResource(R.string.cv_export))
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}

/** Stickers (PAG-18): packs as tabs, search by name and keyword in the interface language. */
@Composable
fun StickersSheet(canvas: CanvasController, lang: String, onPick: (StickerPack, Sticker) -> Unit, onImportPack: () -> Unit, onClose: () -> Unit) {
    val ink = LocalInkColors.current
    val lib = canvas.editor.canvasLibrary
    val packs = remember { lib?.let { runCatching { it.stickerPacks() }.getOrNull() }.orEmpty().filter { !it.hidden } }
    var pack by remember { mutableStateOf(packs.firstOrNull()) }
    var query by remember { mutableStateOf("") }
    val stickers = remember(pack, query) { pack?.let { p -> lib?.let { runCatching { it.stickers(p.id, query, lang) }.getOrNull() } }.orEmpty() }
    CvCard(modifier = Modifier.widthIn(max = 560.dp).fillMaxWidth().testTag("stickersSheet"), radius = 22.dp) {
        Column(Modifier.padding(Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.cv_stickers), style = MaterialTheme.typography.titleSmall, color = ink.onSurface, modifier = Modifier.weight(1f))
                TextButton(onClick = onImportPack) { Text(stringResource(R.string.cv_import_pack)) }
                IconButton(onClick = onClose) { Icon(painterResource(R.drawable.ic_close), contentDescription = stringResource(R.string.close)) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.horizontalScroll(rememberScrollState())) {
                packs.forEach { p -> CvChip(p.name, p.id == pack?.id, { pack = p }) }
            }
            OutlinedTextField(
                value = query,
                onValueChange = { query = it },
                singleLine = true,
                placeholder = { Text(stringResource(R.string.cv_search_stickers)) },
                modifier = Modifier.fillMaxWidth(),
            )
            if (stickers.isEmpty()) {
                Text(stringResource(R.string.cv_no_stickers), color = ink.onSurfaceMuted, modifier = Modifier.padding(Spacing.s3))
            } else {
                LazyVerticalGrid(columns = GridCells.Adaptive(64.dp), modifier = Modifier.heightIn(max = 300.dp)) {
                    items(stickers, key = { it.id }) { s ->
                        val bmp = remember(s.path) { runCatching { BitmapFactory.decodeFile(s.path) }.getOrNull() }
                        Box(
                            contentAlignment = Alignment.Center,
                            modifier = Modifier
                                .padding(4.dp)
                                .size(60.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .background(ink.surface)
                                .clickable { pack?.let { onPick(it, s) } },
                        ) {
                            if (bmp != null) {
                                Image(bmp.asImageBitmap(), contentDescription = s.name, modifier = Modifier.size(48.dp))
                            } else {
                                Text(s.name, style = MaterialTheme.typography.labelSmall, maxLines = 2, overflow = TextOverflow.Ellipsis, color = ink.onSurface)
                            }
                        }
                    }
                }
            }
        }
    }
}
