// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.pdf

import android.text.format.Formatter
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.document.Margins
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.lumen.notebook.LumenInspectorTab
import org.inkstead.app.lumen.reader.ReaderButtonGroup
import org.inkstead.app.lumen.reader.ReaderChoiceRow
import org.inkstead.app.lumen.reader.ReaderRow
import org.inkstead.app.lumen.reader.ReaderRows
import org.inkstead.app.lumen.reader.ReaderSheet
import org.inkstead.app.lumen.reader.ReaderSheetTabs
import org.inkstead.app.lumen.reader.ReaderSwitchRow
import org.inkstead.app.lumen.reader.ReaderTile
import org.inkstead.app.reader.PdfSession
import org.inkstead.app.ui.isolate
import org.inkstead.inkdesign.InkSlider

private val papers = listOf(
    "lined" to R.string.template_lined,
    "grid" to R.string.template_grid,
    "blank" to R.string.template_blank,
    "dotted" to R.string.template_dotted,
)

/**
 * "Pen, page and info" and "Document info" (board read/pdf.js). Reading and writing are not in here: their buttons stay
 * on the page, where the change shows.
 */
@Composable
internal fun PdfInspector(
    session: PdfSession,
    item: LibraryItem,
    page: Int,
    onClose: () -> Unit,
    onInsert: (String) -> Unit,
    onMargin: (fraction: Float, allPages: Boolean) -> Unit,
    pen: @Composable () -> Unit,
) {
    var tab by rememberSaveable { mutableStateOf(LumenInspectorTab.Pen) }
    var paper by rememberSaveable { mutableIntStateOf(0) }
    // The pen box scrolls by itself, so the tabs stay in place above all three.
    ReaderSheet(stringResource(R.string.lumen_pdf_inspector), "pdfInspectorBody", onClose, panelWidth = 380.dp, scroll = false) {
        ReaderSheetTabs(
            LumenInspectorTab.entries.map { stringResource(it.label) }, tab.ordinal,
            LumenInspectorTab.entries.map { it.tag },
        ) { tab = LumenInspectorTab.entries[it] }
        when (tab) {
            LumenInspectorTab.Pen -> Box(Modifier.weight(1f, fill = false).padding(top = 12.dp)) { pen() }
            LumenInspectorTab.Page -> Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()).padding(top = 12.dp)) {
                ReaderRows {
                    ReaderChoiceRow(
                        stringResource(R.string.lumen_pdf_paper), papers.map { stringResource(it.second) }, paper, "pdf.paper",
                    ) { paper = it }
                    ReaderRow(
                        stringResource(R.string.reader_insert_page_after), Modifier.testTag("pdf.insert"), chevron = true,
                        action = Modifier.clickable(role = Role.Button) { onInsert(papers[paper].first) },
                    )
                    MarginRows(session, page, onMargin)
                }
                Text(
                    stringResource(R.string.doc_margin_hint), Modifier.padding(horizontal = 4.dp, vertical = 8.dp),
                    style = MaterialTheme.typography.bodySmall, color = LocalInkColors.current.onSurfaceMuted,
                )
            }
            LumenInspectorTab.Info -> Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()).padding(top = 12.dp)) {
                InfoRows(session, item, page)
            }
        }
    }
}

@Composable
internal fun PdfDocumentInfo(session: PdfSession, item: LibraryItem, page: Int, onClose: () -> Unit) {
    ReaderSheet(stringResource(R.string.lumen_pdf_info), "pdfInfo", onClose) { InfoRows(session, item, page) }
}

/** The margin the way the Extra margin card has it: a switch, then where it applies and how wide it is. */
@Composable
private fun ColumnScope.MarginRows(session: PdfSession, page: Int, onMargin: (Float, Boolean) -> Unit) {
    val current = session.notebook.margin(page) / session.notebook.pageSize(page).width
    var on by remember(page) { mutableStateOf(current > 0f) }
    var fraction by remember(page) { mutableFloatStateOf(if (current > 0f) current else Margins.DEFAULT_FRACTION) }
    var all by remember(page) { mutableStateOf(false) }
    ReaderSwitchRow(
        stringResource(R.string.doc_margin_title), on, "pdf.margin", stringResource(R.string.lumen_pdf_margin_hint),
    ) {
        on = it
        onMargin(if (it) fraction else 0f, all)
    }
    if (!on) return
    ReaderRow(stringResource(R.string.doc_margin_apply_to)) {
        ReaderButtonGroup(
            listOf(stringResource(R.string.doc_margin_this_page), stringResource(R.string.doc_margin_all_pages)),
            if (all) 1 else 0, listOf("pdf.margin.page", "pdf.margin.all"),
        ) {
            all = it == 1
            onMargin(fraction, all)
        }
    }
    ReaderTile {
        InkSlider(
            label = stringResource(R.string.doc_margin_width), value = fraction,
            onValue = { fraction = (it * 20).toInt() / 20f },
            valueText = stringResource(R.string.reader_percent, (fraction * 100).toInt()),
            valueRange = Margins.MIN_FRACTION..Margins.MAX_FRACTION,
            onValueEnd = { onMargin(fraction, all) },
            modifier = Modifier.testTag("pdf.margin.width"),
        )
    }
}

/** Only what the file, the library and the core say; a value that is still being read has no row yet. */
@Composable
private fun InfoRows(session: PdfSession, item: LibraryItem, page: Int) {
    val context = LocalContext.current
    val locale = LocalConfiguration.current.locales[0]
    fun number(value: Int) = String.format(locale, "%d", value)
    var annotated by remember(session) { mutableStateOf<Int?>(null) }
    var label by remember(session, page) { mutableStateOf<String?>(null) }
    LaunchedEffect(session, page, session.lookRevision, session.editorState.savedVersions) {
        session.run({ session.doc.annotatedPages().size }, failed = { annotated = null }) { annotated = it }
        session.run({ session.doc.pageLabel(page) }) { label = it.takeIf { l -> l.isNotBlank() && l != (page + 1).toString() } }
    }
    val own = session.readingOrder.count { it.isInserted }
    val size = session.notebook.pageSize(page)
    val text = session.pageText
    ReaderRows(Modifier.testTag("pdf.info")) {
        ReaderRow(stringResource(R.string.lumen_pdf_info_title), value = isolate(session.doc.title()))
        ReaderRow(
            stringResource(R.string.lumen_pdf_info_pages),
            value = if (own == 0) number(session.pageCount) else stringResource(R.string.lumen_pdf_info_pages_own, number(session.pageCount), number(own)),
        )
        ReaderRow(
            stringResource(R.string.editor_context, page + 1, session.pageCount),
            hint = label?.let { isolate(it) },
            value = stringResource(R.string.canvas_page_size, size.width, size.height),
        )
        if (item.size > 0) ReaderRow(stringResource(R.string.lumen_pdf_info_size), value = isolate(Formatter.formatShortFileSize(context, item.size)))
        if (text != null) ReaderRow(
            stringResource(R.string.lumen_pdf_info_text),
            value = stringResource(if (text.isEmpty) R.string.lumen_pdf_info_text_no else R.string.lumen_pdf_info_text_yes),
        )
        ReaderRow(stringResource(R.string.lumen_pdf_info_marks), value = number(session.highlights.size))
        annotated?.let { ReaderRow(stringResource(R.string.lumen_pdf_info_annotated), value = number(it)) }
        ReaderRow(stringResource(R.string.lumen_pdf_info_saved), hint = isolate(item.path + ".ink/"))
    }
    Spacer(Modifier.fillMaxWidth().height(4.dp))
}
