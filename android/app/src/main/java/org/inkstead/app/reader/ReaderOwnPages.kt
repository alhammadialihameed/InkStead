// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.document.DocSize
import org.inkstead.app.document.OwnOutlineEntry
import org.inkstead.app.document.ReaderPages
import org.inkstead.app.ink.Templates
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkTextField

/*
 * Flow 4 parts the core added in PR #137:
 * - "Your outline" (Nav A1): headings of your own beside the book's contents, kept in the
 *   annotation document so they sync. The PDF reader keeps them by page, the ePub reader by
 *   chapter href.
 * - "Insert page after" (Main, Nav A2): a lined page of your own after a PDF page, kept in the
 *   companion notebook and written on like a PDF page; the PDF file stays the same. The page
 *   strip and the page grid list the pages in reading order.
 */

@Composable
private fun insertedTemplate(session: PdfSession, id: String): String {
    if (org.inkstead.app.ui.LocalAppSettings.current?.lumen?.pdf != true) return ReaderPages.PAPER
    return remember(session, id) {
        runCatching { session.doc.openInsertedPage(id).summary().template }.getOrDefault(ReaderPages.PAPER)
    }
}

/** The paper of an inserted page, at the size of the PDF page before it. */
@Composable
internal fun InsertedPaper(size: DocSize, modifier: Modifier = Modifier, paper: String = ReaderPages.PAPER) {
    val ink = LocalInkColors.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val w = size.width.coerceAtLeast(1f)
    val h = size.height.coerceAtLeast(1f)
    Canvas(modifier.aspectRatio((w / h).coerceIn(0.3f, 3f)).background(Color.White)) { // ink-content: the page on white paper, as the file draws it
        val scale = this.size.width / w
        val pattern = Templates.pattern(paper, w, h, rtl)
        for (l in pattern.lines) {
            drawLine(
                ink.templateLine,
                Offset(l.x1 * scale, l.y1 * scale),
                Offset(l.x2 * scale, l.y2 * scale),
                strokeWidth = (Templates.LINE_WIDTH * scale).coerceAtLeast(1f),
            )
        }
    }
}

/**
 * An inserted page over the PDF (Main): Back to the PDF page and Delete page above the paper, and
 * "Inserted after page 112 · the PDF file stays the same" under it. The page is written on with
 * the reader's pens, through an editor of its own; the PDF page under it gets no touch.
 */
@Composable
internal fun InsertedPageView(
    session: PdfSession,
    id: String,
    onMessage: (String) -> Unit,
    penSettings: org.inkstead.app.editor.InkSurfaceView.InputSettings,
    canvasColors: org.inkstead.app.editor.CanvasColors,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val after = ReaderPages.after(session.readingOrder, id) ?: session.currentPage
    val label = session.pageEntries.firstOrNull { it.inserted == id }?.label ?: "${after + 1} +1"
    var confirm by remember(id) { mutableStateOf(false) }
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier
            .fillMaxSize()
            .background(ink.surfaceSunken)
            .pointerInput(id) {
                awaitPointerEventScope {
                    while (true) awaitPointerEvent().changes.forEach { it.consume() }
                }
            }
            .padding(Spacing.s4)
            .testTag("insertedPage"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
            InkButton(stringResource(R.string.reader_back_to_page, after + 1), { session.insertedShown = null }, style = InkButtonStyle.Secondary, icon = painterResource(R.drawable.ic_back), modifier = Modifier.testTag("insertedBack"))
            Spacer(Modifier.weight(1f))
            InkButton(stringResource(R.string.reader_delete_page), { confirm = true }, style = InkButtonStyle.Danger, icon = painterResource(R.drawable.ic_trash), modifier = Modifier.testTag("insertedDelete"))
        }
        val name = stringResource(R.string.reader_inserted_page, label)
        val repository = session.repository
        val size = session.notebook.sizeOrGuess(after)
        // An editor of the inserted page alone, with the reader's tools as they are now and as
        // they change.
        val paper = insertedTemplate(session, id)
        val controller = remember(id, paper) {
            runCatching {
                org.inkstead.app.ink.EditorController(
                    repository.core,
                    repository.library,
                    org.inkstead.app.document.InsertedPageNotebook(session.doc, id, size, paper),
                    org.inkstead.app.ink.ExecutorSaveScheduler(),
                    context.mainExecutor,
                ).also { it.followTools(session.controller.state) }
            }.getOrNull()
        }
        androidx.compose.runtime.DisposableEffect(controller) {
            val follow: (org.inkstead.app.ink.EditorState) -> Unit = { st -> controller?.followTools(st) }
            session.controller.addStateListener(follow)
            onDispose {
                session.controller.removeStateListener(follow)
                controller?.close()
            }
        }
        Box(
            Modifier
                .weight(1f)
                .fillMaxWidth()
                .clip(RoundedCornerShape(2.dp))
                .semantics { contentDescription = name }
                .testTag("insertedInk"),
        ) {
            if (controller != null) {
                val einkMode = org.inkstead.app.design.LocalEink.current
                androidx.compose.ui.viewinterop.AndroidView(
                    factory = { ctx -> org.inkstead.app.editor.InkSurfaceView(ctx, penSettings).apply { bind(controller) } },
                    update = { v ->
                        v.bind(controller)
                        v.setColors(canvasColors)
                        v.eInk = einkMode
                    },
                    onRelease = { v -> v.bind(null) },
                    modifier = Modifier.fillMaxSize(),
                )
            } else {
                BoxWithConstraints(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    val ratio = (size.width / size.height.coerceAtLeast(1f)).coerceIn(0.3f, 3f)
                    // As large as fits, at the PDF page's shape.
                    InsertedPaper(size, Modifier.width(minOf(maxWidth, maxHeight * ratio)).shadow(4.dp, RoundedCornerShape(2.dp)), paper)
                }
            }
        }
        Text(
            stringResource(R.string.reader_inserted_caption, after + 1),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier.testTag("insertedCaption"),
        )
    }
    if (confirm) {
        InkAlertDialog(
            onDismissRequest = { confirm = false },
            title = { Text(stringResource(R.string.reader_delete_inserted_title)) },
            text = { Text(stringResource(R.string.reader_pdf_stays)) },
            confirmButton = {
                InkButton(stringResource(R.string.reader_delete_page), {
                    confirm = false
                    session.deleteInsertedPage(id) { onMessage(uiResources.getString(R.string.reader_inserted_deleted)) }
                }, style = InkButtonStyle.QuietDanger, modifier = Modifier.testTag("insertedDeleteConfirm"))
            },
            dismissButton = { InkButton(stringResource(R.string.cancel), { confirm = false }, style = InkButtonStyle.Quiet) },
        )
    }
}

/** An inserted page's tile in the page strip and the page grid: its paper and "112 +1"; Delete page in its menu. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun InsertedPageTile(session: PdfSession, entry: ReaderPages.Entry, onMessage: (String) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val id = entry.inserted ?: return
    val on = session.insertedShown == id
    var menu by remember { mutableStateOf(false) }
    val name = stringResource(R.string.reader_page_inserted_after, (entry.after ?: 0) + 1)
    Box(modifier) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            modifier = Modifier
                .combinedClickable(
                    onClick = { session.insertedShown = id },
                    onLongClick = { menu = true },
                    onLongClickLabel = stringResource(R.string.reader_page_menu),
                )
                .semantics(mergeDescendants = true) {
                    contentDescription = name
                    selected = on
                }
                .testTag("insertedTile"),
        ) {
            InsertedPaper(
                session.notebook.sizeOrGuess(entry.after ?: 0),
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(4.dp))
                    .border(BorderStroke(if (on) 2.5.dp else 1.dp, if (on) ink.accent else ink.outline), RoundedCornerShape(4.dp)),
                paper = insertedTemplate(session, id),
            )
            Text(
                entry.label,
                style = MaterialTheme.typography.labelLarge,
                fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal,
                color = if (on) ink.accent else ink.onSurfaceMuted,
                modifier = Modifier.padding(top = 4.dp),
            )
        }
        InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
            DropdownMenuItem(
                text = { Text(stringResource(R.string.reader_delete_page)) },
                leadingIcon = { Icon(painterResource(R.drawable.ic_trash), null) },
                onClick = {
                    menu = false
                    session.deleteInsertedPage(id) { onMessage(uiResources.getString(R.string.reader_inserted_deleted)) }
                },
            )
        }
    }
}

/** The plus at the end of the page strip: a page after the one on screen. */
@Composable
internal fun InsertPageButton(session: PdfSession, onMessage: (String) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val label = stringResource(R.string.reader_insert_after_this)
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .heightIn(min = 56.dp)
            .clip(RoundedCornerShape(6.dp))
            .border(BorderStroke(1.dp, ink.outline), RoundedCornerShape(6.dp))
            .clickable(role = Role.Button, onClickLabel = label) {
                val after = session.insertedShown?.let { ReaderPages.after(session.readingOrder, it) } ?: session.currentPage
                insertPage(session, after, context, onMessage)
            }
            .semantics { contentDescription = label }
            .testTag("insertPage"),
    ) {
        Icon(painterResource(R.drawable.ic_plus), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(20.dp))
    }
}

/** "Insert page after" [page], with what the toast says. */
internal fun insertPage(session: PdfSession, page: Int, context: android.content.Context, onMessage: (String) -> Unit) {
    session.insertPageAfter(page) { ok ->
        onMessage(context.getString(if (ok) R.string.reader_inserted_toast else R.string.toast_action_failed, page + 1))
    }
}

/**
 * "Your outline" (Nav A1) under the book's contents: "Add this page" (or "Add this chapter") asks
 * for a title, the section on screen to start with; each heading opens its place, and its menu
 * renames it, makes it a (sub)heading or removes it.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun OwnOutlineSection(
    entries: List<OwnOutlineEntry>,
    addLabel: String,
    suggestedTitle: () -> String,
    placeLabel: (OwnOutlineEntry) -> String?,
    onAdd: (String) -> Unit,
    onUpdate: (OwnOutlineEntry, String, Int) -> Unit,
    onRemove: (OwnOutlineEntry) -> Unit,
    onShow: (OwnOutlineEntry) -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    // The heading being named: null for none; a null entry inside for a new one.
    var naming by remember { mutableStateOf<Pair<OwnOutlineEntry?, String>?>(null) }
    var menuFor by remember { mutableStateOf<String?>(null) }
    Column(modifier.fillMaxWidth().padding(top = Spacing.s3).testTag("ownOutline")) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4)) {
            Text(
                stringResource(R.string.reader_your_outline).uppercase(),
                style = MaterialTheme.typography.labelSmall,
                fontWeight = FontWeight.SemiBold,
                color = ink.onSurfaceMuted,
                modifier = Modifier.weight(1f).semantics { heading() },
            )
            InkButton(addLabel, { naming = null to suggestedTitle() }, style = InkButtonStyle.Quiet, icon = painterResource(R.drawable.ic_plus), modifier = Modifier.testTag("ownOutlineAdd"))
        }
        entries.forEach { e ->
            Box {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 44.dp)
                        .padding(horizontal = Spacing.s2)
                        .clip(RoundedCornerShape(12.dp))
                        .combinedClickable(
                            onClick = { onShow(e) },
                            onLongClick = { menuFor = e.id },
                            onLongClickLabel = stringResource(R.string.reader_page_menu),
                        )
                        .padding(start = 12.dp + 22.dp * (e.level - 1).coerceIn(0, 4), end = Spacing.s3)
                        .testTag("ownOutlineEntry"),
                ) {
                    Text(
                        e.title,
                        style = if (e.level <= 1) MaterialTheme.typography.titleSmall else MaterialTheme.typography.bodyMedium,
                        color = ink.onSurface,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    placeLabel(e)?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted) }
                }
                InkDropdownMenu(expanded = menuFor == e.id, onDismissRequest = { menuFor = null }) {
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.reader_outline_rename)) },
                        onClick = { menuFor = null; naming = e to e.title },
                    )
                    if (e.level <= 1) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.reader_outline_subheading)) },
                            onClick = { menuFor = null; onUpdate(e, e.title, 2) },
                        )
                    } else {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.reader_outline_heading)) },
                            onClick = { menuFor = null; onUpdate(e, e.title, 1) },
                        )
                    }
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.reader_outline_remove), color = ink.danger) },
                        leadingIcon = { Icon(painterResource(R.drawable.ic_trash), null, tint = ink.danger) },
                        onClick = { menuFor = null; onRemove(e) },
                    )
                }
            }
        }
        Text(
            stringResource(R.string.reader_outline_hint),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
        )
    }
    naming?.let { (entry, start) ->
        var draft by remember(entry?.id) { mutableStateOf(start) }
        InkAlertDialog(
            onDismissRequest = { naming = null },
            title = { Text(stringResource(if (entry == null) R.string.reader_outline_add_title else R.string.reader_outline_rename)) },
            text = {
                InkTextField(draft, { draft = it }, stringResource(R.string.reader_outline_title), modifier = Modifier.fillMaxWidth().testTag("ownOutlineTitle"))
            },
            confirmButton = {
                InkButton(stringResource(R.string.kb_correct_save), {
                        val title = draft.trim()
                        naming = null
                        if (entry == null) onAdd(title) else onUpdate(entry, title, entry.level)
                    }, style = InkButtonStyle.Quiet, enabled = draft.isNotBlank(), modifier = Modifier.testTag("ownOutlineSave"))
            },
            dismissButton = { InkButton(stringResource(R.string.cancel), { naming = null }, style = InkButtonStyle.Quiet) },
        )
    }
}

/** "Your outline" of the PDF reader: by page, "Add this page". */
@Composable
internal fun PdfOwnOutline(session: PdfSession, onMessage: (String) -> Unit) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    OwnOutlineSection(
        entries = session.ownOutline,
        addLabel = stringResource(R.string.reader_outline_add_page),
        suggestedTitle = {
            val page = session.insertedShown?.let { ReaderPages.after(session.readingOrder, it) } ?: session.currentPage
            session.sectionOf(page)?.title ?: uiResources.getString(R.string.doc_page_heading, page + 1)
        },
        placeLabel = { e -> e.page?.let { (it + 1).toString() } },
        onAdd = { title ->
            session.addOwnOutline(title) { ok -> onMessage(uiResources.getString(if (ok) R.string.reader_outline_added else R.string.toast_action_failed)) }
        },
        onUpdate = { e, title, level -> session.updateOwnOutline(e, title, level) },
        onRemove = { e -> session.removeOwnOutline(e) { onMessage(uiResources.getString(R.string.reader_outline_removed)) } },
        onShow = { e -> e.page?.takeIf { it in 0 until session.pageCount }?.let(session::jumpTo) },
    )
}
