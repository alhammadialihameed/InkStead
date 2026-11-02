// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import android.graphics.BitmapFactory
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.LibraryPaths
import kotlin.math.roundToInt

/*
 * Bases (MD-19): a `.base` file or a `base` block as a table, kanban, list or cards. The core
 * runs the query; the app pages through the rows and writes property changes back to the notes.
 */

private const val PAGE = 200

/** What one view of a base shows, page by page. */
private class BaseState(val source: String) {
    var result by mutableStateOf<BaseResult?>(null)
    var rows by mutableStateOf<List<BaseRow>>(emptyList())
    var view by mutableStateOf("")
    var loading by mutableStateOf(false)
    var end by mutableStateOf(false)
    var failed by mutableStateOf(false)
}

@Composable
private fun rememberBaseState(repository: InkRepository, source: String, revision: Int): BaseState {
    val state = remember(source) { BaseState(source) }
    LaunchedEffect(source, state.view, revision, repository.revision) {
        state.loading = true
        val r = runCatching { repository.know { baseQuery(source, state.view, 0, PAGE) } }.getOrNull()
        state.failed = r == null
        state.result = r
        state.rows = r?.rows.orEmpty()
        state.end = (r?.rows?.size ?: 0) < PAGE
        state.loading = false
    }
    return state
}

private suspend fun loadMore(repository: InkRepository, state: BaseState) {
    if (state.loading || state.end) return
    state.loading = true
    val more = runCatching { repository.know { baseQuery(state.source, state.view, state.rows.size, PAGE) } }.getOrNull()
    state.rows = state.rows + more?.rows.orEmpty()
    state.end = (more?.rows?.size ?: 0) < PAGE
    state.loading = false
}

/** A `.base` file, full screen. */
@Composable
fun BaseScreen(repository: InkRepository, path: String, onBack: () -> Unit, onOpen: (String) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    var revision by remember { mutableIntStateOf(0) }
    val state = rememberBaseState(repository, path, revision)
    val snackbar = remember { SnackbarHostState() }
    Box(modifier.fillMaxSize().background(ink.surface).testTag("baseScreen")) {
        Column(Modifier.fillMaxSize()) {
            KbTopBar(
                title = LibraryPaths.fileName(path).removeSuffix(".base"),
                subtitle = stringResource(R.string.kb_base_subtitle),
                onBack = onBack,
            )
            HorizontalDivider(color = ink.outline)
            BaseBody(repository, state, compact = false, onOpen = onOpen, onChanged = { revision++ }, snackbar = snackbar, modifier = Modifier.weight(1f))
        }
        SnackbarHost(snackbar, Modifier.align(Alignment.BottomCenter))
    }
}

/**
 * A `base` block in a note: the same views at a fixed height, with a way to its source. [source]
 * is "note.md#<block index>".
 */
@Composable
fun BaseEmbed(repository: InkRepository, source: String, onOpen: (String) -> Unit, onEditSource: (() -> Unit)?, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    var revision by remember { mutableIntStateOf(0) }
    val state = rememberBaseState(repository, source, revision)
    val snackbar = remember { SnackbarHostState() }
    Column(
        modifier
            .fillMaxWidth()
            .border(1.dp, ink.outline, RoundedCornerShape(InkTokens.Radius.m))
            .clip(RoundedCornerShape(InkTokens.Radius.m))
            .testTag("baseEmbed"),
    ) {
        BaseBody(
            repository, state, compact = true, onOpen = onOpen, onChanged = { revision++ }, snackbar = snackbar,
            onEditSource = onEditSource,
            modifier = Modifier.heightIn(max = 420.dp),
        )
    }
}

@Composable
private fun BaseBody(
    repository: InkRepository,
    state: BaseState,
    compact: Boolean,
    onOpen: (String) -> Unit,
    onChanged: () -> Unit,
    snackbar: SnackbarHostState,
    modifier: Modifier = Modifier,
    onEditSource: (() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val result = state.result
    var newIn by remember { mutableStateOf<String?>(null) }
    var editing by remember { mutableStateOf<Pair<BaseRow, Int>?>(null) }
    val current = result?.views?.firstOrNull { it.name == state.view } ?: result?.views?.firstOrNull()
    val failed = stringResource(R.string.kb_action_failed)

    fun write(block: KnowledgeLibrary.() -> Unit) {
        scope.launch {
            runCatching { repository.know(block) }
                .onSuccess {
                    repository.changed()
                    onChanged()
                }
                .onFailure { snackbar.showSnackbar(failed) }
        }
    }

    Column(modifier.fillMaxWidth()) {
        // The views of the base, and "New note" for writable ones.
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier
                .fillMaxWidth()
                .background(if (compact) ink.surfaceSunken else ink.surface)
                .horizontalScroll(rememberScrollState())
                .padding(horizontal = Spacing.s3, vertical = Spacing.s2),
        ) {
            result?.views.orEmpty().forEach { v ->
                KbChip(v.name, selected = v == current, icon = viewIcon(v.kind), tag = "baseView-${v.name}") { state.view = v.name }
            }
            if (result != null && !result.readOnly && result.unsupported == null) {
                KbChip(stringResource(R.string.kb_base_new_note), icon = R.drawable.ic_plus, tag = "baseNewNote") { newIn = "" }
            }
            if (onEditSource != null) {
                KbChip(stringResource(R.string.kb_base_edit_source), icon = R.drawable.ic_code, tag = "baseEditSource", onClick = onEditSource)
            }
        }
        HorizontalDivider(color = ink.outline)
        when {
            result == null && state.failed -> KbNotice(stringResource(R.string.kb_base_failed), Modifier.padding(Spacing.s3), warning = true)
            result == null -> Box(Modifier.fillMaxWidth().height(80.dp))
            result.unsupported != null -> KbNotice(stringResource(R.string.kb_base_unsupported, result.unsupported), Modifier.padding(Spacing.s3), warning = true)
            state.rows.isEmpty() -> KbEmpty(stringResource(R.string.kb_base_empty), stringResource(R.string.kb_base_empty_body), Modifier.heightIn(max = 220.dp))
            else -> {
                if (result.readOnly && !compact) KbNotice(stringResource(R.string.kb_base_read_only), Modifier.padding(Spacing.s3))
                val more: () -> Unit = { scope.launch { loadMore(repository, state) } }
                when (current?.kind) {
                    "kanban" -> BaseKanban(
                        result, state.rows, current,
                        onOpen = onOpen,
                        onMove = { row, group -> current.groupBy?.let { key -> write { setNoteProperty(row.path, key, group) } } },
                        onNew = { newIn = it },
                        readOnly = result.readOnly,
                    )
                    "list" -> BaseList(result, state.rows, onOpen, more)
                    "cards" -> BaseCards(repository, result, state.rows, onOpen, more)
                    else -> BaseTable(result, state.rows, onOpen, onEdit = { row, col -> if (!result.readOnly) editing = row to col }, onMore = more)
                }
            }
        }
    }

    newIn?.let { group ->
        TextPromptDialog(
            title = stringResource(R.string.kb_base_new_note),
            label = stringResource(R.string.kb_title),
            initial = "",
            confirm = stringResource(R.string.create),
            onDismiss = { newIn = null },
            onConfirm = { title ->
                newIn = null
                val name = LibraryPaths.cleanName(title) ?: return@TextPromptDialog
                scope.launch {
                    runCatching { repository.know { createNoteInGroup(state.source, current?.name.orEmpty(), group, name) } }
                        .onSuccess {
                            repository.changed()
                            onChanged()
                            onOpen(it.path)
                        }
                        .onFailure { snackbar.showSnackbar(context.getString(R.string.kb_action_failed)) }
                }
            },
        )
    }
    editing?.let { (row, col) ->
        val key = result?.columns?.getOrNull(col) ?: return@let
        TextPromptDialog(
            title = result.titles.getOrNull(col) ?: key,
            label = key,
            initial = row.cells.getOrNull(col).orEmpty(),
            confirm = stringResource(R.string.done),
            onDismiss = { editing = null },
            onConfirm = { value ->
                editing = null
                write { setNoteProperty(row.path, key, value) }
            },
        )
    }
}

private fun viewIcon(kind: String): Int = when (kind) {
    "kanban" -> R.drawable.ic_kb_kanban
    "list" -> R.drawable.ic_list
    "cards" -> R.drawable.ic_kb_cards
    else -> R.drawable.ic_kb_table
}

/** Columns the table cannot edit: the file's own fields and formulas. */
private fun editable(column: String): Boolean = !column.startsWith("file.") && !column.startsWith("formula.") && !column.startsWith("this.")

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun BaseTable(result: BaseResult, rows: List<BaseRow>, onOpen: (String) -> Unit, onEdit: (BaseRow, Int) -> Unit, onMore: () -> Unit) {
    val ink = LocalInkColors.current
    val horizontal = rememberScrollState()
    val list = rememberLazyListState()
    val nearEnd by remember { derivedStateOf { list.layoutInfo.visibleItemsInfo.lastOrNull()?.index?.let { it >= rows.size - 20 } == true } }
    LaunchedEffect(nearEnd) { if (nearEnd) onMore() }
    LazyColumn(state = list, modifier = Modifier.fillMaxWidth().testTag("baseTable")) {
        stickyHeader {
            TableRow(horizontal, Modifier.background(ink.surfaceSunken)) {
                result.titles.forEachIndexed { i, title ->
                    Cell(columnWidth(i)) {
                        Text(title, style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
            HorizontalDivider(color = ink.outline)
        }
        items(rows, key = { it.path }) { row ->
            TableRow(horizontal) {
                row.cells.forEachIndexed { i, cell ->
                    val column = result.columns.getOrNull(i).orEmpty()
                    val click = when {
                        i == 0 -> Modifier.clickable(role = Role.Button) { onOpen(row.path) }
                        editable(column) -> Modifier.clickable(role = Role.Button) { onEdit(row, i) }
                        else -> Modifier
                    }
                    Cell(columnWidth(i), click) {
                        Text(
                            cellText(cell),
                            style = if (i == 0) MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont) else MaterialTheme.typography.bodyMedium,
                            color = if (i == 0) ink.accent else ink.onSurface,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }
            HorizontalDivider(color = ink.outline.copy(alpha = 0.6f))
        }
    }
}

private fun columnWidth(i: Int): Dp = if (i == 0) 220.dp else 160.dp

/** A list value ("[\"a\",\"b\"]") as "a, b"; other values as they are. */
internal fun cellText(cell: String): String {
    val t = cell.trim()
    if (!t.startsWith("[") || !t.endsWith("]")) return cell
    return runCatching {
        val a = org.json.JSONArray(t)
        (0 until a.length()).joinToString(", ") { a.optString(it) }
    }.getOrDefault(cell)
}

@Composable
private fun TableRow(horizontal: ScrollState, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier.fillMaxWidth().horizontalScroll(horizontal).heightIn(min = 44.dp),
    ) { content() }
}

@Composable
private fun Cell(width: Dp, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Box(
        contentAlignment = Alignment.CenterStart,
        modifier = Modifier.width(width).heightIn(min = 44.dp).then(modifier).padding(horizontal = Spacing.s3, vertical = Spacing.s2),
    ) { content() }
}

/** The kanban (MD-19): a column per group; a long press picks a card up to move it. */
@Composable
private fun BaseKanban(
    result: BaseResult,
    rows: List<BaseRow>,
    view: BaseView,
    onOpen: (String) -> Unit,
    onMove: (BaseRow, String) -> Unit,
    onNew: (String) -> Unit,
    readOnly: Boolean,
) {
    val ink = LocalInkColors.current
    val groups = (result.groups.ifEmpty { rows.map { it.group }.distinct() })
    val noValue = stringResource(R.string.kb_base_no_value)
    val context = LocalContext.current
    val density = LocalDensity.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val columnWidth = 272.dp
    val step = with(density) { (columnWidth + Spacing.s3).toPx() }
    var dragging by remember { mutableStateOf<BaseRow?>(null) }
    var drag by remember { mutableStateOf(Offset.Zero) }
    val canMove = !readOnly && view.groupBy != null
    LazyRow(
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier.fillMaxWidth().padding(Spacing.s3).testTag("baseKanban"),
    ) {
        itemsIndexed(groups, key = { _, g -> "g:$g" }) { gi, group ->
            val cards = rows.filter { it.group == group }
            Column(
                verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier
                    .width(columnWidth)
                    .background(ink.surfaceSunken, RoundedCornerShape(InkTokens.Radius.m))
                    .padding(Spacing.s2),
            ) {
                KbSectionHeader(group.ifEmpty { noValue }, cards.size, Modifier.background(ink.surfaceSunken))
                cards.forEach { row ->
                    val lifted = dragging == row
                    val moves = if (canMove) {
                        groups.filter { it != group }.map { target ->
                            CustomAccessibilityAction(context.getString(R.string.kb_base_move_to, target.ifEmpty { noValue })) {
                                onMove(row, target)
                                true
                            }
                        }
                    } else {
                        emptyList()
                    }
                    BaseCard(
                        row, result,
                        modifier = Modifier
                            .graphicsLayer {
                                if (lifted) {
                                    translationX = drag.x
                                    translationY = drag.y
                                    shadowElevation = 12f
                                    scaleX = 1.03f
                                    scaleY = 1.03f
                                }
                            }
                            .semantics { if (moves.isNotEmpty()) customActions = moves }
                            .then(
                                if (canMove) {
                                    Modifier.pointerInput(row.path, gi) {
                                        detectDragGesturesAfterLongPress(
                                            onDragStart = { dragging = row; drag = Offset.Zero },
                                            onDrag = { change, amount -> change.consume(); drag += amount },
                                            onDragEnd = {
                                                val columns = (drag.x / step).roundToInt() * (if (rtl) -1 else 1)
                                                val target = groups.getOrNull((gi + columns).coerceIn(0, groups.lastIndex))
                                                if (target != null && target != group) onMove(row, target)
                                                dragging = null
                                                drag = Offset.Zero
                                            },
                                            onDragCancel = { dragging = null; drag = Offset.Zero },
                                        )
                                    }
                                } else {
                                    Modifier
                                },
                            ),
                        onClick = { onOpen(row.path) },
                    )
                }
                if (!readOnly) {
                    Text(
                        stringResource(R.string.kb_base_new_note),
                        style = MaterialTheme.typography.labelLarge,
                        color = ink.accent,
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable(role = Role.Button) { onNew(group) }
                            .padding(Spacing.s2),
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun BaseCard(row: BaseRow, result: BaseResult, modifier: Modifier = Modifier, cover: ImageBitmap? = null, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Column(
        modifier
            .fillMaxWidth()
            .background(ink.surfaceRaised, RoundedCornerShape(InkTokens.Radius.s))
            .border(1.dp, ink.outline, RoundedCornerShape(InkTokens.Radius.s))
            .clip(RoundedCornerShape(InkTokens.Radius.s))
            .combinedClickable(role = Role.Button, onClick = onClick),
    ) {
        if (cover != null) {
            Image(cover, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxWidth().aspectRatio(16f / 9f))
        }
        Column(Modifier.padding(Spacing.s3), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                row.cells.firstOrNull().orEmpty(),
                style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont),
                color = ink.onSurface,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            row.cells.drop(1).forEachIndexed { i, cell ->
                if (cell.isNotBlank()) {
                    Text(
                        "${result.titles.getOrNull(i + 1).orEmpty()}: ${cellText(cell)}",
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

@Composable
private fun BaseList(result: BaseResult, rows: List<BaseRow>, onOpen: (String) -> Unit, onMore: () -> Unit) {
    val ink = LocalInkColors.current
    val list = rememberLazyListState()
    val nearEnd by remember { derivedStateOf { list.layoutInfo.visibleItemsInfo.lastOrNull()?.index?.let { it >= rows.size - 20 } == true } }
    LaunchedEffect(nearEnd) { if (nearEnd) onMore() }
    LazyColumn(state = list, modifier = Modifier.fillMaxWidth().testTag("baseList")) {
        items(rows, key = { it.path }) { row ->
            Column(
                Modifier
                    .fillMaxWidth()
                    .clickable(role = Role.Button) { onOpen(row.path) }
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s3),
            ) {
                Text(row.cells.firstOrNull().orEmpty(), style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont), color = ink.onSurface)
                val rest = row.cells.drop(1).filter { it.isNotBlank() }.joinToString(" · ") { cellText(it) }
                if (rest.isNotEmpty()) Text(rest, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            HorizontalDivider(color = ink.outline.copy(alpha = 0.6f))
        }
    }
}

@Composable
private fun BaseCards(repository: InkRepository, result: BaseResult, rows: List<BaseRow>, onOpen: (String) -> Unit, onMore: () -> Unit) {
    LazyVerticalGrid(
        columns = GridCells.Adaptive(180.dp),
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        verticalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier.fillMaxWidth().padding(Spacing.s3).testTag("baseCards"),
    ) {
        items(rows, key = { it.path }) { row ->
            var cover by remember(row.cover) { mutableStateOf<ImageBitmap?>(null) }
            LaunchedEffect(row.cover) {
                val path = row.cover ?: return@LaunchedEffect
                cover = withContext(Dispatchers.IO) {
                    runCatching {
                        val file = repository.fileOf(path) ?: return@runCatching null
                        val opts = BitmapFactory.Options().apply { inSampleSize = 4 }
                        BitmapFactory.decodeFile(file.path, opts)?.asImageBitmap()
                    }.getOrNull()
                }
            }
            if (row == rows.lastOrNull()) LaunchedEffect(rows.size) { onMore() }
            BaseCard(row, result, cover = cover, onClick = { onOpen(row.path) })
        }
    }
}

/** One line of text in a dialog: a new note's title, a property value. [message] explains it. */
@Composable
fun TextPromptDialog(
    title: String,
    label: String,
    initial: String,
    confirm: String,
    onDismiss: () -> Unit,
    message: String? = null,
    onConfirm: (String) -> Unit,
) {
    var text by remember { mutableStateOf(initial) }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                if (message != null) Text(message, style = MaterialTheme.typography.bodyMedium)
                OutlinedTextField(
                    value = text,
                    onValueChange = { text = it },
                    label = { Text(label) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth().testTag("promptField"),
                )
            }
        },
        confirmButton = { TextButton(onClick = { onConfirm(text.trim()) }, modifier = Modifier.testTag("promptConfirm")) { Text(confirm) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}

/**
 * "New database view" (MD-19): a name and what it shows: all notes, the notes of this folder, or
 * the notes with a tag. [onCreate] gets the name and the scope ("", "folder:<path>", "tag:<tag>").
 */
@Composable
fun NewBaseDialog(folder: String, onDismiss: () -> Unit, onCreate: (String, String) -> Unit) {
    val ink = LocalInkColors.current
    var name by remember { mutableStateOf("") }
    var scope by remember { mutableIntStateOf(if (folder.isEmpty()) 0 else 1) }
    var tag by remember { mutableStateOf("") }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.kb_new_base)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    label = { Text(stringResource(R.string.kb_base_name)) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth().testTag("baseName"),
                )
                Text(stringResource(R.string.kb_base_shows), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
                listOf(
                    stringResource(R.string.kb_base_scope_all),
                    stringResource(R.string.kb_base_scope_folder),
                    stringResource(R.string.kb_base_scope_tag),
                ).forEachIndexed { i, label ->
                    if (i == 1 && folder.isEmpty()) return@forEachIndexed
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier.fillMaxWidth().clickable(role = Role.RadioButton) { scope = i },
                    ) {
                        RadioButton(selected = scope == i, onClick = { scope = i })
                        Text(label, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
                    }
                }
                if (scope == 2) {
                    OutlinedTextField(
                        value = tag,
                        onValueChange = { tag = it.removePrefix("#") },
                        label = { Text(stringResource(R.string.kb_tag)) },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
            }
        },
        confirmButton = {
            TextButton(
                enabled = LibraryPaths.cleanName(name) != null && (scope != 2 || tag.isNotBlank()),
                onClick = {
                    val s = when (scope) {
                        1 -> "folder:$folder"
                        2 -> "tag:${tag.trim()}"
                        else -> ""
                    }
                    onCreate(LibraryPaths.cleanName(name) ?: return@TextButton, s)
                },
                modifier = Modifier.testTag("baseCreate"),
            ) { Text(stringResource(R.string.create)) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}
