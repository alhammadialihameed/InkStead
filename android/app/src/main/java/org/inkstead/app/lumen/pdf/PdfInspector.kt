// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.pdf

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.lumen.notebook.LumenInspectorTab
import org.inkstead.app.lumen.notebook.LumenInspectorWidth
import org.inkstead.app.reader.PdfSession
import org.inkstead.inkdesign.*

private val papers = listOf(
    "lined" to R.string.template_lined,
    "grid" to R.string.template_grid,
    "blank" to R.string.template_blank,
    "dotted" to R.string.template_dotted,
)

@Composable
internal fun PdfInspector(
    session: PdfSession,
    page: Int,
    compact: Boolean,
    onClose: () -> Unit,
    onToggle: () -> Unit,
    onInsert: (String) -> Unit,
    pen: @Composable () -> Unit,
    margins: @Composable () -> Unit,
    modifier: Modifier,
) {
    val ink = LocalInkColors.current
    val title = stringResource(R.string.lumen_nb_inspector)
    var tab by rememberSaveable { mutableStateOf(LumenInspectorTab.Page) }
    var paper by rememberSaveable { mutableIntStateOf(0) }
    val body: @Composable () -> Unit = {
        Column(
            Modifier.fillMaxWidth().heightIn(max = (LocalConfiguration.current.screenHeightDp * 0.78f).dp)
                .testTag("pdfInspectorBody"),
            verticalArrangement = Arrangement.spacedBy(Spacing.s2),
        ) {
            InkSegmented(
                options = listOf(stringResource(R.string.canvas_read), stringResource(R.string.canvas_write)),
                selected = if (session.reading) 0 else 1,
                onSelect = { if ((it == 0) != session.reading) onToggle() },
                tags = listOf("pdf.read", "pdf.write"),
                modifier = Modifier.fillMaxWidth(),
            )
            InkSegmented(
                options = LumenInspectorTab.entries.map { stringResource(it.label) },
                selected = tab.ordinal,
                onSelect = { tab = LumenInspectorTab.entries[it] },
                tags = LumenInspectorTab.entries.map { it.tag },
                modifier = Modifier.fillMaxWidth(),
            )
            if (tab == LumenInspectorTab.Pen) {
                pen()
            } else {
                Column(
                    Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(Spacing.s2),
                    verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                ) {
                    if (tab == LumenInspectorTab.Page) {
                        Text(stringResource(R.string.nb_export_include_template), color = ink.onSurface)
                        InkSegmented(
                            options = papers.map { stringResource(it.second) },
                            selected = paper,
                            onSelect = { paper = it },
                            tags = papers.map { "pdf.paper." + it.first },
                            modifier = Modifier.fillMaxWidth(),
                        )
                        InkButton(stringResource(R.string.reader_insert_page_after), { onInsert(papers[paper].first) },
                            modifier = Modifier.testTag("pdf.insert"))
                        margins()
                    } else {
                        val size = session.notebook.pageSize(page)
                        var label by remember(session, page) { mutableStateOf((page + 1).toString()) }
                        LaunchedEffect(session, page) {
                            session.run({ session.doc.pageLabel(page) }) { if (it.isNotBlank()) label = it }
                        }
                        Text(session.doc.title(), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                        Text(stringResource(R.string.canvas_page_info, label, session.pageCount), color = ink.onSurface)
                        Text(stringResource(R.string.canvas_page_size, size.width, size.height), color = ink.onSurfaceMuted)
                    }
                }
            }
        }
    }
    if (compact) {
        InkSheet(title = title, cancelLabel = stringResource(R.string.done), onCancel = onClose, shape = InkSheetShape.Bottom) {
            body()
        }
    } else {
        // This card is a sibling over the viewport. It never participates in the page's fit calculation.
        Surface(
            modifier = modifier.width(LumenInspectorWidth),
            color = ink.surfaceRaised,
            shape = RoundedCornerShape(28.dp),
            shadowElevation = LumenSurfaces.cardShadow(ink, LocalEink.current),
        ) {
            Column(Modifier.padding(Spacing.s3)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(title, modifier = Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                    InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.lumen_nb_close_inspector),
                        onClose, tint = ink.onSurface, modifier = Modifier.testTag("pdfInspectorClose"))
                }
                body()
            }
        }
    }
}
