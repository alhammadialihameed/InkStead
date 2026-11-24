// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedCard
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

// Reading (group 6: `local-graph.json`, `table-view.json`, `kanban-board.json`, `presenter-bar.json`,
// `pdf-selection-menu.json`, `extra-margin.json`, `excerpt.json`, `pdf-form-field.json`, `epub-reader-settings.json`,
// `look-up-card.json`). The same names and scope as HarmonyOS's InkReaderPieces.

/** A note in the local graph: where it sits ([at], dp in the card), its [name], and whether it is the [current] one. */
class InkGraphNode(val name: String, val at: DpOffset, val current: Boolean = false, val onOpen: () -> Unit = {})

/**
 * Local graph (`local-graph.json`): the notes linked to this one in a card: nodes and their lines ([links], pairs of
 * node indexes), the current note in the accent. Android ladder step: none, a Compose Canvas with a node for TalkBack
 * per note ("Physics lab, note, 3 links").
 */
@Composable
fun InkGraphCard(title: String, nodes: List<InkGraphNode>, links: List<Pair<Int, Int>>, modifier: Modifier = Modifier, height: Dp = 220.dp) {
    val ink = LocalInkColors.current
    OutlinedCard(colors = CardDefaults.outlinedCardColors(containerColor = LocalGraphTokens.card(ink)), border = BorderStroke(1.dp, LocalGraphTokens.cardEdge(ink)), modifier = modifier.fillMaxWidth()) {
        Column(Modifier.padding(12.dp)) {
            Text(title, style = MaterialTheme.typography.titleSmall, color = LocalGraphTokens.cardTitle(ink), modifier = Modifier.semantics { heading() })
            Box(Modifier.fillMaxWidth().heightIn(min = height)) {
                Canvas(Modifier.matchParentSize()) {
                    for ((a, b) in links) {
                        val pa = nodes[a].at; val pb = nodes[b].at
                        drawLine(LocalGraphTokens.line(ink), Offset(pa.x.toPx(), pa.y.toPx()), Offset(pb.x.toPx(), pb.y.toPx()), 1.dp.toPx())
                    }
                    for (n in nodes) {
                        val c = Offset(n.at.x.toPx(), n.at.y.toPx())
                        drawCircle(if (n.current) LocalGraphTokens.current(ink) else LocalGraphTokens.node(ink), (if (n.current) 9.dp else 6.dp).toPx(), c)
                        drawCircle(LocalGraphTokens.nodeEdge(ink), (if (n.current) 9.dp else 6.dp).toPx(), c, style = Stroke(1.dp.toPx()))
                    }
                }
                for (n in nodes) {
                    Text(
                        n.name,
                        style = MaterialTheme.typography.labelSmall,
                        color = if (n.current) LocalGraphTokens.currentLabel(ink) else LocalGraphTokens.label(ink),
                        modifier = Modifier
                            .padding(start = n.at.x - 24.dp, top = n.at.y + 10.dp)
                            .widthIn(max = 96.dp)
                            .heightIn(min = 24.dp)
                            .clickable(role = Role.Button, onClick = n.onOpen)
                            .semantics { selected = n.current },
                    )
                }
            }
        }
    }
}

/** The header row of a table view: the [columns], the [sorted] one marked; a tap sorts by it. */
@Composable
fun InkTableHeader(columns: List<String>, sorted: Int, onSort: (Int) -> Unit, modifier: Modifier = Modifier, width: Dp = 140.dp) {
    val ink = LocalInkColors.current
    Row(modifier.background(TableViewTokens.container(ink)).border(width = 1.dp, color = TableViewTokens.headerLine(ink))) {
        columns.forEachIndexed { i, c ->
            Text(
                c,
                style = MaterialTheme.typography.labelLarge,
                color = if (i == sorted) TableViewTokens.headerSorted(ink) else TableViewTokens.header(ink),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.size(width = width, height = 48.dp).selectable(selected = i == sorted, role = Role.Button, onClick = { onSort(i) }).padding(12.dp).semantics { heading() },
            )
        }
    }
}

/** A row of a table view: its [cells]; a tap opens the note. */
@Composable
fun InkTableRow(cells: List<String>, onOpen: () -> Unit, modifier: Modifier = Modifier, selected: Boolean = false, width: Dp = 140.dp) {
    val ink = LocalInkColors.current
    Row(
        modifier
            .background(if (selected) TableViewTokens.selectedFill(ink) else Color.Transparent)
            .clickable(role = Role.Button, onClick = onOpen)
            .semantics(mergeDescendants = true) { this.selected = selected },
    ) {
        cells.forEachIndexed { i, c ->
            Text(c, style = MaterialTheme.typography.bodyMedium, color = if (i == 0) TableViewTokens.cell(ink) else TableViewTokens.meta(ink), maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.size(width = width, height = 48.dp).padding(12.dp))
        }
    }
}

/** A kanban column's header: its [title] and [count], read as a heading. */
@Composable
fun InkKanbanHeader(title: String, count: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(modifier.fillMaxWidth().heightIn(min = 40.dp).semantics(mergeDescendants = true) { heading() }, horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(title, style = MaterialTheme.typography.titleSmall, color = KanbanBoardTokens.columnTitle(ink))
        Text(count, style = MaterialTheme.typography.labelMedium, color = KanbanBoardTokens.count(ink))
    }
}

/** A card on a kanban board (`kanban-board.json`): its [title] and [meta]; [lifted] while it is dragged. */
@Composable
fun InkKanbanCard(title: String, meta: String, onOpen: () -> Unit, modifier: Modifier = Modifier, lifted: Boolean = false) {
    val ink = LocalInkColors.current
    Surface(
        onClick = onOpen,
        shape = RoundedCornerShape(10.dp),
        color = KanbanBoardTokens.card(ink),
        border = BorderStroke(if (lifted) 2.dp else 1.dp, if (lifted) KanbanBoardTokens.liftedEdge(ink) else KanbanBoardTokens.cardEdge(ink)),
        shadowElevation = if (lifted) 6.dp else 0.dp,
        modifier = modifier.fillMaxWidth().heightIn(min = 48.dp),
    ) {
        Column(Modifier.padding(10.dp)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, color = KanbanBoardTokens.cardTitle(ink))
            Text(meta, style = MaterialTheme.typography.bodySmall, color = KanbanBoardTokens.cardMeta(ink))
        }
    }
}

/** A button on the presenter bar: its [icon] and [label]. */
class InkPresenterButton(val icon: Painter, val label: String, val onClick: () -> Unit, val enabled: Boolean = true)

/**
 * Presenter bar (`presenter-bar.json`): while presenting, the slide [number] ("3 / 12"), the [time], the [buttons] and
 * End ([endLabel], in danger). Android ladder step: own style, Material 3 Expressive's floating toolbar shape.
 */
@Composable
fun InkPresenterBar(number: String, time: String, buttons: List<InkPresenterButton>, endLabel: String, onEnd: () -> Unit, name: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Surface(shape = RoundedCornerShape(50), color = PresenterBarTokens.bar(ink), border = BorderStroke(1.dp, PresenterBarTokens.edge(ink)), shadowElevation = 3.dp, modifier = modifier.semantics { paneTitle = name }) {
        Row(Modifier.padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(number, style = MaterialTheme.typography.labelLarge, color = PresenterBarTokens.number(ink), modifier = Modifier.padding(horizontal = 8.dp))
            buttons.forEach { b -> InkToolbarButton(b.icon, b.label, b.onClick, enabled = b.enabled) }
            Text(time, style = MaterialTheme.typography.labelLarge, color = PresenterBarTokens.time(ink), modifier = Modifier.padding(horizontal = 8.dp))
            TextButton(onClick = onEnd, colors = ButtonDefaults.textButtonColors(contentColor = PresenterBarTokens.end(ink))) { Text(endLabel) }
        }
    }
}

/** An action on the PDF selection menu: its [label], an [icon], and [open] while its colors or menu are open. */
class InkSelectionAction(val label: String, val onClick: () -> Unit, val icon: Painter? = null, val open: Boolean = false, val enabled: Boolean = true)

/**
 * PDF selection menu (`pdf-selection-menu.json`): the actions on selected text in a PDF (Highlight, Note, Copy, Look up)
 * and the highlight [colors] before them. Android ladder step: own control in the floating toolbar's shape, read as
 * the pane [name].
 */
@Composable
fun InkSelectionMenu(name: String, actions: List<InkSelectionAction>, modifier: Modifier = Modifier, colors: List<InkSwatchColor> = emptyList(), onColor: (Int) -> Unit = {}) {
    val ink = LocalInkColors.current
    Surface(shape = RoundedCornerShape(24.dp), color = PdfSelectionMenuTokens.bar(ink), border = BorderStroke(1.dp, PdfSelectionMenuTokens.edge(ink)), shadowElevation = 3.dp, modifier = modifier.semantics { paneTitle = name }) {
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(4.dp), verticalAlignment = Alignment.CenterVertically) {
            colors.forEachIndexed { i, c ->
                Box(contentAlignment = Alignment.Center, modifier = Modifier.size(48.dp).clickable(role = Role.Button) { onColor(i) }.semantics { contentDescription = c.name }) {
                    Box(Modifier.size(24.dp).background(c.color, CircleShape).border(1.dp, PdfSelectionMenuTokens.colorEdge(ink), CircleShape))
                }
            }
            if (colors.isNotEmpty() && actions.isNotEmpty()) Box(Modifier.padding(horizontal = 4.dp).size(width = 1.dp, height = 24.dp).background(PdfSelectionMenuTokens.divider(ink)))
            actions.forEach { a -> InkEditBarItem(a.label, a.onClick, icon = a.icon, enabled = a.enabled) }
        }
    }
}

/**
 * Extra margin (`extra-margin.json`): the handle on a PDF page's edge that pulls out writing room beside it ([label],
 * "Extra margin"), read as a button. The paper is drawn by the reader.
 */
@Composable
fun InkMarginHandle(label: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier.size(width = 24.dp, height = 64.dp).clickable(role = Role.Button, onClick = onClick).semantics { contentDescription = label },
    ) {
        Box(Modifier.size(width = 6.dp, height = 40.dp).background(ExtraMarginTokens.handle(ink), RoundedCornerShape(3.dp)).border(1.dp, ExtraMarginTokens.handleEdge(ink), RoundedCornerShape(3.dp)))
    }
}

/**
 * Excerpt (`excerpt.json`): a clip from a page or a PDF in the collection: the clip ([content], drawn by the app), its
 * [source] in the footer; a tap goes back to it.
 */
@Composable
fun InkExcerpt(source: String, onOpen: () -> Unit, modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit = {}) {
    val ink = LocalInkColors.current
    OutlinedCard(onClick = onOpen, colors = CardDefaults.outlinedCardColors(containerColor = ExcerptTokens.clip(ink)), border = BorderStroke(1.dp, ExcerptTokens.edge(ink)), modifier = modifier.fillMaxWidth()) {
        Box(Modifier.fillMaxWidth().heightIn(min = 96.dp).padding(8.dp), content = content)
        Text(source, style = MaterialTheme.typography.labelMedium, color = ExcerptTokens.source(ink), modifier = Modifier.fillMaxWidth().background(ExcerptTokens.footer(ink)).padding(8.dp))
    }
}

/**
 * PDF form field (`pdf-form-field.json`): the frame drawn over a form widget of the page, its [label] read with it;
 * [focused] while it is filled in. The field itself is the app's (a text field or a checkbox).
 */
@Composable
fun InkFormFieldFrame(label: String, focused: Boolean, modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit = {}) {
    val ink = LocalInkColors.current
    Box(
        modifier
            .border(if (focused) 2.dp else 1.dp, if (focused) PdfFormFieldTokens.focus(ink) else PdfFormFieldTokens.edge(ink), RoundedCornerShape(4.dp))
            .semantics { contentDescription = label },
        content = content,
    )
}

/**
 * A page color in the ePub reader's settings (`epub-reader-settings.json`): the swatch of the page and its [name],
 * a radio button; the chosen one has its ring.
 */
@Composable
fun InkPageColorOption(name: String, page: Color, chosen: Boolean, onChoose: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = modifier.selectable(selected = chosen, role = Role.RadioButton, onClick = onChoose).semantics(mergeDescendants = true) {}.padding(4.dp),
    ) {
        Box(Modifier.size(44.dp).border(if (chosen) 2.5.dp else 1.dp, if (chosen) EpubReaderSettingsTokens.chosen(ink) else EpubReaderSettingsTokens.swatchEdge(ink), CircleShape).padding(4.dp).background(page, CircleShape))
        Text(name, style = MaterialTheme.typography.labelSmall, color = EpubReaderSettingsTokens.label(ink))
    }
}

/** An action on the look-up card (Search the web, Copy). */
class InkLookUpAction(val label: String, val onClick: () -> Unit)

/**
 * Look up card (`look-up-card.json`): the [word], what kind of word it is ([meta]) and its meaning ([text]), with
 * [actions]. Android ladder step: own style; put it in an [InkPopover] near the selection on tablets and an [InkSheet]
 * on phones.
 */
@Composable
fun InkLookUpCard(word: String, meta: String, text: String, actions: List<InkLookUpAction>, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Surface(shape = RoundedCornerShape(16.dp), color = LookUpCardTokens.card(ink), border = BorderStroke(1.dp, LookUpCardTokens.edge(ink)), modifier = modifier.widthIn(max = 400.dp)) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(word, style = MaterialTheme.typography.titleLarge, color = LookUpCardTokens.word(ink), modifier = Modifier.semantics { heading() })
            Text(meta, style = MaterialTheme.typography.labelMedium, color = LookUpCardTokens.meta(ink))
            Text(text, style = MaterialTheme.typography.bodyMedium, color = LookUpCardTokens.text(ink))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                actions.forEach { a -> TextButton(onClick = a.onClick, colors = ButtonDefaults.textButtonColors(contentColor = LookUpCardTokens.action(ink))) { Text(a.label) } }
            }
        }
    }
}
