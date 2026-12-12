// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.ink.FontNames
import org.inkstead.inkdesign.InkListRow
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
import androidx.compose.foundation.layout.aspectRatio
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
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Checkbox
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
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
import org.inkstead.app.lumen.share.LumenPageChoice
import org.inkstead.app.lumen.share.notebookTiles
import org.inkstead.app.lumen.share.LumenExportSheet
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.Sticker
import org.inkstead.app.ink.StickerPack
import org.inkstead.app.selection.SelectionText
import org.inkstead.app.selection.SelectionToolCall
import org.inkstead.app.selection.SelectionToolsHost
import org.inkstead.app.selection.rememberSelectionMenuLabels
import org.inkstead.app.selection.selectionTools
import org.inkstead.app.editor.NotebookExportFormat
import org.inkstead.app.editor.NotebookExportOptions
import org.inkstead.app.editor.NotebookExportPages
import org.inkstead.app.reader.PageRangeParser
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkCheckbox
import org.inkstead.inkdesign.InkCheckboxRow
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkRadio
import org.inkstead.inkdesign.InkSegmented
import org.inkstead.inkdesign.InkTextField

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
    // UI-28: Look up, Translate and Search the web in the field's text menu; a translation may replace the
    // selection, which is the person's own text.
    var tool by remember(target) { mutableStateOf<SelectionToolCall?>(null) }
    val toolLabels = rememberSelectionMenuLabels()
    val context = androidx.compose.ui.platform.LocalContext.current
    SelectionToolsHost(tool, onDone = { tool = null }, onMessage = { android.widget.Toast.makeText(context, it, android.widget.Toast.LENGTH_SHORT).show() })
    CvCard(modifier = Modifier.widthIn(max = 640.dp).fillMaxWidth().testTag("textBoxEditor"), radius = 18.dp) {
        Column(Modifier.padding(Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            // Done stays in view on a narrow phone; the format buttons scroll beside it.
            Row(verticalAlignment = Alignment.CenterVertically) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.weight(1f).horizontalScroll(rememberScrollState())) {
                // In a cell, Table (rows and columns) comes first: on a phone the row scrolls,
                // and an action at its end is out of sight.
                if (o?.kind == ObjectKind.Table) {
                    TableActions(canvas, target)
                }
                FormatButton("B", R.string.cv_bold) { apply(TextEdits.toggleWrap(value.text, value.selection.min, value.selection.max, "**")) }
                FormatButton("I", R.string.cv_italic) { apply(TextEdits.toggleWrap(value.text, value.selection.min, value.selection.max, "*")) }
                FormatButton("S", R.string.cv_strike) { apply(TextEdits.toggleWrap(value.text, value.selection.min, value.selection.max, "~~")) }
                FormatButton("</>", R.string.cv_code) { apply(TextEdits.toggleWrap(value.text, value.selection.min, value.selection.max, "`")) }
                FormatButton("H", R.string.cv_heading) { apply(TextEdits.setLinePrefix(value.text, value.selection.min, value.selection.max, "## ")) }
                FormatButton("•", R.string.cv_bullets) { apply(TextEdits.setLinePrefix(value.text, value.selection.min, value.selection.max, "- ")) }
                FormatButton("1.", R.string.cv_numbered) { apply(TextEdits.setLinePrefix(value.text, value.selection.min, value.selection.max, "1. ")) }
                FormatButton("☐", R.string.cv_tasks) { apply(TextEdits.setLinePrefix(value.text, value.selection.min, value.selection.max, "- [ ] ")) }
                if (o?.kind == ObjectKind.Text) {
                    FontMenu(canvas, target.objectId)
                }
            }
                InkButton(stringResource(R.string.done), onClose, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("textDone"))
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
                    .selectionTools(toolLabels, { SelectionText.selected(value) }) { kind, text ->
                        val at = value
                        tool = SelectionToolCall(kind, text) { translated -> set(SelectionText.replaced(at, translated)) }
                    }
                    .onPreviewKeyEvent { e ->
                        if (e.type != KeyEventType.KeyDown || e.key != Key.Tab || o?.kind != ObjectKind.Table || target.cell == null) return@onPreviewKeyEvent false
                        canvas.tableTab(target, back = e.isShiftPressed)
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
    InkButton(text, onClick, style = InkButtonStyle.Quiet, modifier = Modifier.semantics { contentDescription = description })
}

@Composable
private fun TableActions(canvas: CanvasController, target: TextTarget) {
    var menu by remember { mutableStateOf(false) }
    val clipboard = androidx.compose.ui.platform.LocalClipboardManager.current
    Box {
        InkButton(stringResource(R.string.cv_table), { menu = true }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("table.actions"))
        InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
            val t = canvas.editor.scene.objectOf(target.objectId)?.let { TableLayout.of(it) }
            val (r, c) = t?.indexOf(target.cell) ?: (-1 to -1)
            @Composable fun item(label: Int, tag: String, action: () -> Unit) = androidx.compose.material3.DropdownMenuItem(
                text = { Text(stringResource(label)) }, onClick = { menu = false; action() }, modifier = Modifier.testTag(tag),
            )
            // Op names are the core's (PAG-16): insertRow, insertCol, deleteRow, deleteCol, moveRow, moveCol.
            // Typing goes on in the cell each action leaves you in (#173).
            item(R.string.cv_add_row, "table.addRow") { canvas.tableAction(target, "insertRow", r + 1) }
            item(R.string.cv_add_column, "table.addColumn") { canvas.tableAction(target, "insertCol", c + 1) }
            val rowCount = t?.rows?.size ?: 0
            val colCount = t?.cols?.size ?: 0
            if (r > 0) item(R.string.cv_move_row_up, "table.rowUp") { canvas.tableAction(target, "moveRow", r, r - 1) }
            if (r >= 0 && r < rowCount - 1) item(R.string.cv_move_row_down, "table.rowDown") { canvas.tableAction(target, "moveRow", r, r + 1) }
            if (c > 0) item(R.string.cv_move_col_earlier, "table.columnEarlier") { canvas.tableAction(target, "moveCol", c, c - 1) }
            if (c >= 0 && c < colCount - 1) item(R.string.cv_move_col_later, "table.columnLater") { canvas.tableAction(target, "moveCol", c, c + 1) }
            if (r >= 0 && rowCount > 1) item(R.string.cv_delete_row, "table.deleteRow") { canvas.tableAction(target, "deleteRow", r) }
            if (c >= 0 && colCount > 1) item(R.string.cv_delete_column, "table.deleteColumn") { canvas.tableAction(target, "deleteCol", c) }
            item(R.string.cv_copy_markdown, "table.copyMarkdown") { clipboard.setText(androidx.compose.ui.text.AnnotatedString(canvas.tableMarkdown(target.objectId))) }
            item(R.string.cv_copy_tsv, "table.copyTsv") { clipboard.setText(androidx.compose.ui.text.AnnotatedString(canvas.tableTsv(target.objectId))) }
        }
    }
}

/** A new table (PAG-16): rows and columns, right to left in an Arabic interface. */
@Composable
fun NewTableDialog(rtl: Boolean, onDismiss: () -> Unit, onCreate: (rows: Int, cols: Int) -> Unit) {
    var rows by remember { mutableStateOf(3) }
    var cols by remember { mutableStateOf(3) }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.cv_new_table)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                Stepper(stringResource(R.string.cv_rows), rows, 1..20) { rows = it }
                Stepper(stringResource(R.string.cv_columns), cols, 1..10) { cols = it }
            }
        },
        confirmButton = { InkButton(stringResource(R.string.cv_insert), { onCreate(rows, cols) }, style = InkButtonStyle.Quiet) },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

@Composable
fun Stepper(label: String, value: Int, range: IntRange, onChange: (Int) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(label, modifier = Modifier.weight(1f))
        InkButton("−", { onChange((value - 1).coerceIn(range)) }, style = InkButtonStyle.Quiet, enabled = value > range.first)
        Text(value.toString(), style = MaterialTheme.typography.titleMedium)
        InkButton("+", { onChange((value + 1).coerceIn(range)) }, style = InkButtonStyle.Quiet, enabled = value < range.last)
    }
}

/** What to export from a notebook (Flow 2 & Flow 13, `13:export*`). */
data class ExportChoice(val allPages: Boolean, val layerIds: List<String>, val tape: Boolean)

@Composable
fun ExportPdfDialog(
    state: CanvasState,
    totalPages: Int = 1,
    currentPageIndex: Int = 0,
    hasRecordings: Boolean = false,
    namedVersionCount: Int = 0,
    onDismiss: () -> Unit,
    initialAllPages: Boolean = true,
    onExport: (NotebookExportOptions) -> Unit,
) {
    val live = state.layers.filter { !it.isDeleted }.sortedByDescending { it.order }
    var format by remember { mutableStateOf(NotebookExportFormat.Pdf) }
    var pagesMode by remember(initialAllPages) {
        mutableStateOf(if (initialAllPages) NotebookExportPages.All else NotebookExportPages.ThisPage)
    }
    var rangeText by remember(currentPageIndex) { mutableStateOf("${currentPageIndex + 1}") }
    var chosenLayers by remember { mutableStateOf(live.filter { it.visible }.map { it.id }.toSet()) }
    var includeTape by remember { mutableStateOf(true) }
    var includePageTemplate by remember { mutableStateOf(true) }
    var includeLinksAndBookmarks by remember { mutableStateOf(true) }
    var includeRecognizedText by remember { mutableStateOf(true) }
    var includeHiddenLayers by remember { mutableStateOf(false) }
    var includeRecordings by remember { mutableStateOf(true) }
    var includeNamedVersions by remember { mutableStateOf(false) }

    val options = NotebookExportOptions(
        format = format,
        pages = pagesMode,
        pageRangeText = rangeText,
        layerIds = live.filter { it.id in chosenLayers }.map { it.id },
        includeTape = includeTape,
        includePageTemplate = includePageTemplate,
        includeLinksAndBookmarks = includeLinksAndBookmarks,
        includeRecognizedText = includeRecognizedText,
        includeHiddenLayers = includeHiddenLayers,
        includeRecordings = includeRecordings,
        includeNamedVersionHistory = includeNamedVersions,
    )
    val resolvedPages = options.resolvePageIndices(totalPages, currentPageIndex)
    val rangeError = if (format != NotebookExportFormat.Notebook && pagesMode == NotebookExportPages.ChoosePages) {
        when (PageRangeParser.parse(rangeText, totalPages)) {
            is PageRangeParser.Result.Valid -> null
            is PageRangeParser.Result.Invalid -> stringResource(R.string.export_range_invalid, totalPages)
        }
    } else null
    val sizeEstimate = options.formattedSizeEstimate(
        totalPages = totalPages,
        selectedPagesCount = resolvedPages.size,
        hasRecordings = hasRecordings,
        namedVersionCount = namedVersionCount,
    )
    val canExport = options.canExport(totalPages, currentPageIndex, hasLayers = live.size > 1)

    val lumen = LocalAppSettings.current?.lumen?.share == true
    val fields: @Composable () -> Unit = {
        // Pages (PDF & Images)
        if (format != NotebookExportFormat.Notebook) {
            Text(
                stringResource(R.string.pdf_export_pages_section),
                style = MaterialTheme.typography.labelLarge,
                modifier = Modifier.padding(top = Spacing.s1),
            )
            if (lumen) {
                LumenPageChoice(stringResource(R.string.cv_export_all_pages), pagesMode == NotebookExportPages.All, "nbExportPagesAll") {
                    pagesMode = NotebookExportPages.All
                }
                LumenPageChoice(stringResource(R.string.cv_export_this_page), pagesMode == NotebookExportPages.ThisPage, "nbExportPagesThis") {
                    pagesMode = NotebookExportPages.ThisPage
                }
                LumenPageChoice(stringResource(R.string.nb_export_choose_pages), pagesMode == NotebookExportPages.ChoosePages, "nbExportPagesChoose") {
                    pagesMode = NotebookExportPages.ChoosePages
                }
            } else {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.fillMaxWidth().clickable { pagesMode = NotebookExportPages.All }.testTag("nbExportPagesAll"),
                ) {
                    InkRadio(selected = pagesMode == NotebookExportPages.All, onClick = { pagesMode = NotebookExportPages.All })
                    Text(stringResource(R.string.cv_export_all_pages))
                }
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.fillMaxWidth().clickable { pagesMode = NotebookExportPages.ThisPage }.testTag("nbExportPagesThis"),
                ) {
                    InkRadio(selected = pagesMode == NotebookExportPages.ThisPage, onClick = { pagesMode = NotebookExportPages.ThisPage })
                    Text(stringResource(R.string.cv_export_this_page))
                }
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.fillMaxWidth().clickable { pagesMode = NotebookExportPages.ChoosePages }.testTag("nbExportPagesChoose"),
                ) {
                    InkRadio(selected = pagesMode == NotebookExportPages.ChoosePages, onClick = { pagesMode = NotebookExportPages.ChoosePages })
                    Text(stringResource(R.string.nb_export_choose_pages))
                }
            }
            if (pagesMode == NotebookExportPages.ChoosePages) {
                InkTextField(
                    value = rangeText,
                    onValueChange = { rangeText = it },
                    label = stringResource(R.string.pdf_export_range_label),
                    placeholder = stringResource(R.string.pdf_export_range_placeholder),
                    error = rangeError,
                    modifier = Modifier.fillMaxWidth().testTag("nbExportRangeField"),
                )
            }

            // Include (PDF / Images)
            Text(
                stringResource(R.string.pdf_export_include_section),
                style = MaterialTheme.typography.labelLarge,
                modifier = Modifier.padding(top = Spacing.s1),
            )
            InkCheckboxRow(
                label = stringResource(R.string.nb_export_include_template),
                checked = includePageTemplate,
                onCheckedChange = { includePageTemplate = it },
                modifier = Modifier.testTag("nbExportTemplate"),
            )
            if (format == NotebookExportFormat.Pdf) {
                InkCheckboxRow(
                    label = stringResource(R.string.nb_export_include_links),
                    checked = includeLinksAndBookmarks,
                    onCheckedChange = { includeLinksAndBookmarks = it },
                    modifier = Modifier.testTag("nbExportLinks"),
                )
                InkCheckboxRow(
                    label = stringResource(R.string.nb_export_include_recognized_text),
                    checked = includeRecognizedText,
                    onCheckedChange = { includeRecognizedText = it },
                    modifier = Modifier.testTag("nbExportRecognizedText"),
                )
            }
            InkCheckboxRow(
                label = stringResource(R.string.nb_export_include_hidden_layers),
                checked = includeHiddenLayers,
                onCheckedChange = { includeHiddenLayers = it },
                modifier = Modifier.testTag("nbExportHiddenLayers"),
            )
            if (live.size > 1 && !includeHiddenLayers) {
                Text(stringResource(R.string.cv_export_layers), style = MaterialTheme.typography.labelMedium, modifier = Modifier.padding(top = Spacing.s1))
                live.forEach { l ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        InkCheckbox(checked = l.id in chosenLayers, onCheckedChange = { on -> chosenLayers = if (on) chosenLayers + l.id else chosenLayers - l.id })
                        Text(l.name, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
            InkCheckboxRow(
                label = stringResource(R.string.cv_export_hide_tape),
                checked = !includeTape,
                onCheckedChange = { includeTape = !it },
                modifier = Modifier.testTag("nbExportHideTape"),
            )
        } else {
            // Include (Inkstead notebook .ink)
            Text(
                stringResource(R.string.pdf_export_include_section),
                style = MaterialTheme.typography.labelLarge,
                modifier = Modifier.padding(top = Spacing.s1),
            )
            InkCheckboxRow(
                label = stringResource(R.string.nb_export_include_recordings),
                checked = includeRecordings,
                onCheckedChange = { includeRecordings = it },
                modifier = Modifier.testTag("nbExportRecordings"),
            )
            InkCheckboxRow(
                label = stringResource(R.string.nb_export_include_named_versions),
                checked = includeNamedVersions,
                onCheckedChange = { includeNamedVersions = it },
                modifier = Modifier.testTag("nbExportNamedVersions"),
            )
        }
    }
    if (lumen) {
        LumenExportSheet(
            tag = "notebookExportDialog",
            title = stringResource(R.string.nb_export_title),
            tiles = notebookTiles,
            selected = format.ordinal,
            onSelect = { format = NotebookExportFormat.entries[it] },
            estimate = sizeEstimate,
            enabled = canExport,
            actionTag = "nbExportConfirm",
            onExport = { onExport(options) },
            onDismiss = onDismiss,
        ) {
            fields()
        }
        return
    }

    InkAlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.testTag("notebookExportDialog"),
        title = { Text(stringResource(R.string.nb_export_title)) },
        text = {
            Column(
                Modifier.verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(Spacing.s2),
            ) {
                // Format
                Text(stringResource(R.string.nb_export_format), style = MaterialTheme.typography.labelLarge)
                InkSegmented(
                    options = listOf(
                        stringResource(R.string.nb_export_format_pdf),
                        stringResource(R.string.nb_export_format_images),
                        stringResource(R.string.nb_export_format_notebook),
                    ),
                    selected = format.ordinal,
                    onSelect = { format = NotebookExportFormat.entries[it] },
                    modifier = Modifier.fillMaxWidth().testTag("nbExportFormat"),
                )

                fields()
            }
        },
        confirmButton = {
            InkButton(
                text = stringResource(R.string.export_action_with_size, sizeEstimate),
                onClick = { onExport(options) },
                style = InkButtonStyle.Quiet,
                enabled = canExport,
                modifier = Modifier.testTag("nbExportConfirm"),
            )
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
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
                InkButton(stringResource(R.string.cv_import_pack), onImportPack, style = InkButtonStyle.Quiet)
                InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.close), onClose)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.horizontalScroll(rememberScrollState())) {
                packs.forEach { p -> CvChip(p.name, p.id == pack?.id, { pack = p }) }
            }
            InkTextField(query, { query = it }, stringResource(R.string.cv_search_stickers), modifier = Modifier.fillMaxWidth(), showLabel = false)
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

/**
 * Crop for an image (PAG-17): two range sliders over a preview, the kept part outlined. The
 * crop is stored as fractions of the image, as the other platforms read it.
 */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
fun CropDialog(canvas: CanvasController, objectId: String, onDismiss: () -> Unit) {
    val ink = LocalInkColors.current
    val o = canvas.editor.scene.objectOf(objectId)
    val fields = remember(objectId) { o?.let { org.inkstead.app.ink.Json.obj(it.json) }.orEmpty() }
    val src = fields["src"] as? String ?: fields["path"] as? String
    val bitmap = remember(src) {
        src?.let { s ->
            val path = canvas.editor.canvasNotebook?.assetPath(s) ?: s
            runCatching {
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeFile(path, bounds)
                var sample = 1
                while (maxOf(bounds.outWidth, bounds.outHeight) / sample > 1024) sample *= 2
                org.inkstead.app.editor.uprightBitmap(BitmapFactory.decodeFile(path, BitmapFactory.Options().apply { inSampleSize = sample }), path)
            }.getOrNull()
        }
    }
    val start = (fields["crop"] as? List<*>)?.mapNotNull { (it as? Number)?.toFloat() }?.takeIf { it.size == 4 } ?: listOf(0f, 0f, 1f, 1f)
    var xs by remember(objectId) { mutableStateOf(start[0]..(start[0] + start[2]).coerceAtMost(1f)) }
    var ys by remember(objectId) { mutableStateOf(start[1]..(start[1] + start[3]).coerceAtMost(1f)) }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.cv_crop)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.testTag("cropDialog")) {
                if (bitmap != null) {
                    val ratio = bitmap.width.toFloat() / maxOf(1, bitmap.height)
                    Box(
                        Modifier
                            .fillMaxWidth()
                            .heightIn(max = 280.dp)
                            .aspectRatio(ratio.coerceIn(0.2f, 5f), matchHeightConstraintsFirst = true),
                    ) {
                        Image(
                            bitmap.asImageBitmap(),
                            contentDescription = null,
                            contentScale = androidx.compose.ui.layout.ContentScale.FillBounds,
                            modifier = Modifier.matchParentSize(),
                        )
                        androidx.compose.foundation.Canvas(Modifier.matchParentSize()) {
                            val l = xs.start * size.width
                            val r = xs.endInclusive * size.width
                            val t = ys.start * size.height
                            val b = ys.endInclusive * size.height
                            // Outside the crop the picture is dimmed: the ink palette's black at 45 %.
                            val dim = org.inkstead.app.design.InkTokens.Ink.inkBlack
                            drawRect(dim, size = androidx.compose.ui.geometry.Size(size.width, t), alpha = 0.45f)
                            drawRect(dim, topLeft = androidx.compose.ui.geometry.Offset(0f, b), size = androidx.compose.ui.geometry.Size(size.width, size.height - b), alpha = 0.45f)
                            drawRect(dim, topLeft = androidx.compose.ui.geometry.Offset(0f, t), size = androidx.compose.ui.geometry.Size(l, b - t), alpha = 0.45f)
                            drawRect(dim, topLeft = androidx.compose.ui.geometry.Offset(r, t), size = androidx.compose.ui.geometry.Size(size.width - r, b - t), alpha = 0.45f)
                            drawRect(
                                ink.accent,
                                topLeft = androidx.compose.ui.geometry.Offset(l, t),
                                size = androidx.compose.ui.geometry.Size(r - l, b - t),
                                style = androidx.compose.ui.graphics.drawscope.Stroke(width = 2.dp.toPx()),
                            )
                        }
                    }
                }
                Text(stringResource(R.string.cv_crop_width), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
                androidx.compose.material3.RangeSlider(
                    value = xs,
                    onValueChange = { if (it.endInclusive - it.start >= MIN_CROP) xs = it },
                    valueRange = 0f..1f,
                    modifier = Modifier.testTag("cropX"),
                )
                Text(stringResource(R.string.cv_crop_height), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
                androidx.compose.material3.RangeSlider(
                    value = ys,
                    onValueChange = { if (it.endInclusive - it.start >= MIN_CROP) ys = it },
                    valueRange = 0f..1f,
                    modifier = Modifier.testTag("cropY"),
                )
                InkButton(stringResource(R.string.cv_crop_reset), { xs = 0f..1f; ys = 0f..1f }, style = InkButtonStyle.Quiet)
            }
        },
        confirmButton = {
            InkButton(stringResource(R.string.cv_apply), {
                canvas.cropImage(objectId, listOf(xs.start, ys.start, xs.endInclusive - xs.start, ys.endInclusive - ys.start))
                onDismiss()
            }, style = InkButtonStyle.Quiet)
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

private const val MIN_CROP = 0.05f

/**
 * "Add link" (PAG-12): a page of this notebook picked from the list, or a typed target (a note,
 * another notebook, a document page or a web address). [onConfirm] gets the link target.
 */
@Composable
fun LinkPrompt(
    pages: List<org.inkstead.app.ink.PageSummary>,
    currentPageId: String,
    notebookPath: String,
    onDismiss: () -> Unit,
    onConfirm: (String) -> Unit,
) {
    val ink = LocalInkColors.current
    var text by remember { mutableStateOf("") }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.cv_link_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                InkTextField(text, { text = it }, stringResource(R.string.cv_link_hint), modifier = Modifier.fillMaxWidth().testTag("textPrompt"), showLabel = false)
                if (pages.size > 1) {
                    Text(stringResource(R.string.cv_link_pages), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                    Column(Modifier.heightIn(max = 240.dp).verticalScroll(rememberScrollState())) {
                        pages.forEach { page ->
                            val label = stringResource(R.string.cv_page_n, page.index + 1) + (page.plannerDate?.let { "  $it" } ?: "")
                            InkListRow(
                                label,
                                modifier = Modifier.testTag("linkPage-${page.index + 1}"),
                                selected = page.id == currentPageId,
                                enabled = page.id != currentPageId,
                                // The same form as a wikilink to a page (`[[Notebook.ink#p-...]]`), so it survives renames.
                                onClick = { onConfirm(if (notebookPath.isNotEmpty()) "[[$notebookPath#${page.id}]]" else "#page=${page.id}") },
                            )
                        }
                    }
                }
            }
        },
        confirmButton = { InkButton(stringResource(R.string.done), { onConfirm(linkTargetOf(text)) }, style = InkButtonStyle.Quiet, enabled = text.isNotBlank()) },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

/** A typed link target: `www.example.org` becomes a web address, everything else stays as written. */
fun linkTargetOf(typed: String): String {
    val t = typed.trim()
    return if (t.startsWith("www.", ignoreCase = true) && ' ' !in t) "https://$t" else t
}

/**
 * The text box fonts (PAG-15) as stored in `style.font`, with their names; the same ids as on iPad.
 * Older notes may say `mono` or `caveat`: read them through [FontNames.of] (UI-27).
 */
val TextBoxFonts: List<Pair<String, Int>> = listOf(
    "system" to R.string.cv_font_system,
    "serif" to R.string.cv_font_serif,
    "monospace" to R.string.cv_font_mono,
    "handwriting" to R.string.cv_font_handwriting,
    "naskh" to R.string.cv_font_naskh,
    "sans-arabic" to R.string.cv_font_sans_arabic,
)

/**
 * The font of the text box being edited (PAG-15, UI-27 f2-m12): the built-in fonts, the fonts this
 * library keeps, and More fonts… (the catalog). The pick goes into the box's style as one step.
 */
@Composable
private fun FontMenu(canvas: CanvasController, objectId: String) {
    val repository = org.inkstead.app.editor.LocalInkRepository.current
    var menu by remember { mutableStateOf(false) }
    var more by remember { mutableStateOf(false) }
    val fields = canvas.editor.scene.objectOf(objectId)?.let { runCatching { org.inkstead.app.ink.Json.obj(it.json) }.getOrNull() }
    val style = fields?.get("style") as? Map<*, *>
    var current by remember(objectId) { mutableStateOf((style?.get("font") as? String).let { f -> if (f == "inkstead") "serif" else f?.let(FontNames::of) ?: "system" }) }
    var kept by remember { mutableStateOf<List<org.inkstead.app.ink.KeptFont>>(emptyList()) }
    LaunchedEffect(menu) {
        if (menu && repository != null) {
            kept = org.inkstead.app.fonts.FontChoices.keptByName(
                kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { runCatching { repository.library.keptFonts() }.getOrDefault(emptyList()) },
            )
            org.inkstead.app.ink.CatalogFonts.keep(kept)
        }
    }
    val builtIn = TextBoxFonts.map { (id, name) -> id to org.inkstead.inkdesign.InkFont(stringResource(name), builtInFamily(id)) }
    val downloaded = kept.map { it.id to org.inkstead.inkdesign.InkFont(it.name, org.inkstead.app.fonts.keptFamily(it.id)) }
    val currentName = (builtIn + downloaded).firstOrNull { it.first == current }?.second?.name
        ?: org.inkstead.app.ink.CatalogFonts.nameOf(current)
        ?: stringResource(R.string.cv_font_system)
    fun pick(id: String) {
        menu = false
        more = false
        current = id
        canvas.updateObject(objectId, "style" to linkedMapOf("font" to id))
    }
    val description = stringResource(R.string.cv_font)
    Box {
        InkButton(currentName, { menu = true }, style = InkButtonStyle.Quiet, modifier = Modifier.semantics { contentDescription = description }.testTag("textFont"))
        org.inkstead.inkdesign.InkFontMenu(
            expanded = menu,
            onDismiss = { menu = false },
            builtIn = builtIn.map { it.second },
            downloaded = downloaded.map { it.second },
            current = currentName,
            onChoose = { font -> (builtIn + downloaded).firstOrNull { it.second === font }?.first?.let(::pick) },
            moreLabel = stringResource(R.string.fonts_more_ellipsis),
            onMore = {
                menu = false
                more = true
            },
            modifier = Modifier.testTag("textFontMenu"),
        )
    }
    if (more && repository != null) {
        org.inkstead.app.fonts.MoreFontsSheet(
            library = repository.library,
            preview = org.inkstead.app.fonts.FontChoices.firstLine(fields?.get("md") as? String ?: ""),
            onPick = ::pick,
            onDismiss = { more = false },
        )
    }
}

/** How a built-in text box font looks in the menu (the canvas draws it with [org.inkstead.app.editor.CanvasPainter.typefaceOf]). */
private fun builtInFamily(id: String): androidx.compose.ui.text.font.FontFamily = when (id) {
    "serif" -> androidx.compose.ui.text.font.FontFamily(androidx.compose.ui.text.font.Font(R.font.inkstead_text_regular))
    "monospace" -> androidx.compose.ui.text.font.FontFamily.Monospace
    "handwriting" -> androidx.compose.ui.text.font.FontFamily(androidx.compose.ui.text.font.Font(R.font.caveat_medium))
    "naskh" -> androidx.compose.ui.text.font.FontFamily.Serif
    "sans-arabic" -> androidx.compose.ui.text.font.FontFamily.SansSerif
    else -> androidx.compose.ui.text.font.FontFamily.Default
}
