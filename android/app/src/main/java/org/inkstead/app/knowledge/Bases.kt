// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.inkdesign.lumenCard
import org.inkstead.app.lumen.knowledge.knowledgeCard
import org.inkstead.app.lumen.knowledge.knowledgeOn
import android.graphics.BitmapFactory
import androidx.compose.animation.AnimatedVisibility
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
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfo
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
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import androidx.window.core.layout.WindowSizeClass
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkEdge
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.design.inkSlideIn
import org.inkstead.app.design.inkSlideOut
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.tasks.TextFiles
import org.inkstead.app.ui.FabClearance
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.NewFab
import org.inkstead.app.ui.NewFabItem
import org.inkstead.app.ui.TipId
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkRadio
import org.inkstead.inkdesign.InkTextField

/*
 * Bases (MD-19): a `.base` file or a `base` block as a table, kanban, list or cards. The core
 * runs the query; the app pages through the rows and writes property changes back to the notes.
 */

private const val PAGE = 200

/** What one view of a base shows. */
private class BaseState(val source: String) {
    var result by mutableStateOf<BaseResult?>(null)
    var rows by mutableStateOf<List<BaseRow>>(emptyList())
    var view by mutableStateOf("")
    var loading by mutableStateOf(false)
    var end by mutableStateOf(false)
    var failed by mutableStateOf(false)
}

/**
 * Every row at once: the summary row, filters and sort of flow 3 need them all, and the core runs
 * the whole query for any page anyway.
 */
@Composable
private fun rememberBaseState(repository: InkRepository, source: String, revision: Int, initialView: String = ""): BaseState {
    val state = remember(source, initialView) { BaseState(source).apply { view = initialView } }
    LaunchedEffect(source, state.view, revision, repository.revision) {
        state.loading = true
        val r = runCatching { repository.know { baseQuery(source, state.view, 0, 0) } }.getOrNull()
        state.failed = r == null
        state.result = r
        state.rows = r?.rows.orEmpty()
        state.end = true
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

/**
 * What the open view adds to the base (flow 3, Views A3): filters, sort, grouping and hidden
 * columns. A `.base` file keeps them in the view's own keys ([FileChoices]); a `base` block in a
 * note keeps them while the view is open ([MemoryChoices]).
 */
private abstract class ViewChoices {
    /** True when the core applies them (they are in the file), false when the app does. */
    abstract val persisted: Boolean
    abstract val filters: List<BaseFilterChip>

    /** False when the view's filters use `or`, `not` or nesting, which these screens leave alone. */
    abstract val canFilter: Boolean
    abstract val sort: BaseSort?
    abstract val group: Int?
    abstract val hidden: Set<Int>

    /** Columns the view does not show that can be shown again: property keys. */
    open val more: List<String> = emptyList()

    abstract fun addFilter(chip: BaseFilterChip)
    abstract fun removeFilter(chip: BaseFilterChip)
    abstract fun replaceFilter(old: BaseFilterChip, new: BaseFilterChip)
    abstract fun sortBy(sort: BaseSort?)
    abstract fun groupBy(column: Int?)
    abstract fun hide(column: Int)
    abstract fun show(column: Int)
    open fun showKey(key: String) = Unit
}

private class MemoryChoices : ViewChoices() {
    override val persisted = false
    override var filters by mutableStateOf<List<BaseFilterChip>>(emptyList())
    override val canFilter = true
    override var sort by mutableStateOf<BaseSort?>(null)
    override var group by mutableStateOf<Int?>(null)
    override var hidden by mutableStateOf<Set<Int>>(emptySet())

    override fun addFilter(chip: BaseFilterChip) {
        if (chip !in filters) filters = filters + chip
    }

    override fun removeFilter(chip: BaseFilterChip) {
        filters = filters - chip
    }

    override fun replaceFilter(old: BaseFilterChip, new: BaseFilterChip) {
        filters = filters.map { if (it == old) new else it }
    }

    override fun sortBy(sort: BaseSort?) {
        this.sort = sort
    }

    override fun groupBy(column: Int?) {
        group = column
    }

    override fun hide(column: Int) {
        hidden = hidden + column
        if (group == column) group = null
    }

    override fun show(column: Int) {
        hidden = hidden - column
    }
}

/**
 * The view's settings in the `.base` file (as on the iPad): filters joined by "and", the first
 * sort, `groupBy` and the columns in `order`. Each change rewrites only that key's lines through
 * [edit]; the core then runs the query with them.
 */
private class FileChoices(
    private val file: BaseFile,
    private val view: Int,
    private val columns: List<String>,
    properties: List<String>,
    private val edit: ((BaseFile) -> Unit) -> Unit,
) : ViewChoices() {
    override val persisted = true
    private val expressions = file.filterExpressions(view)
    override val canFilter = expressions != null

    /** Expressions the chips cannot show stay in the file as they are; only these are edited. */
    override val filters: List<BaseFilterChip> = expressions.orEmpty().mapNotNull { BaseFilterChip.parse(it) }

    override val sort: BaseSort? = file.sort(view)?.let { (property, descending) ->
        indexOf(property)?.let { BaseSort(it, descending) }
    }
    override val group: Int? = file.groupBy(view)?.let { indexOf(it) }
    override val hidden: Set<Int> = emptySet()
    override val more: List<String> = (listOf("file.name") + properties)
        .filter { key -> indexOf(key) == null && BaseFilterChip.canFilter(key) }
        .distinct()

    private fun indexOf(property: String): Int? =
        columns.indexOfFirst { it == property || BaseLook.key(it) == BaseLook.key(property) }.takeIf { it >= 0 }

    private fun setFilters(change: (List<String>) -> List<String>) = edit { f ->
        f.filterExpressions(view)?.let { now -> f.setFilterExpressions(view, change(now)) }
    }

    override fun addFilter(chip: BaseFilterChip) = setFilters { if (chip.expression in it) it else it + chip.expression }

    override fun removeFilter(chip: BaseFilterChip) = setFilters { list -> list.filter { it != chip.expression } }

    override fun replaceFilter(old: BaseFilterChip, new: BaseFilterChip) =
        setFilters { list -> list.map { if (it == old.expression) new.expression else it } }

    override fun sortBy(sort: BaseSort?) = edit { it.setSort(view, sort?.let { s -> columns.getOrNull(s.column) }, sort?.descending == true) }

    override fun groupBy(column: Int?) = edit { it.setGroupBy(view, column?.let { c -> columns.getOrNull(c)?.let(BaseLook::key) }) }

    private fun setOrder(change: (List<String>) -> List<String>) = edit { f ->
        val order = f.order(view).ifEmpty { columns }
        f.setOrder(view, change(order))
    }

    override fun hide(column: Int) {
        val key = columns.getOrNull(column) ?: return
        setOrder { order -> order.filter { it != key } }
    }

    override fun show(column: Int) = Unit

    override fun showKey(key: String) = setOrder { order -> if (key in order) order else order + key }
}

/** A `.base` file, full screen (flow 3, Views A1): the folder over the base's name, search and share. */
@Composable
fun BaseScreen(
    repository: InkRepository,
    path: String,
    onBack: () -> Unit,
    onOpen: (String) -> Unit,
    modifier: Modifier = Modifier,
    initialView: String = "",
    // On a phone New is a FAB (P3 A, #312; design `base-phone`).
    newAsFab: Boolean = !currentWindowAdaptiveInfo().windowSizeClass.isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_MEDIUM_LOWER_BOUND),
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    var revision by remember { mutableIntStateOf(0) }
    val state = rememberBaseState(repository, path, revision, initialView)
    val snackbar = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()
    var searching by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    val file = remember(path) { repository.fileOf(path) }
    val folder = LibraryPaths.parentOf(path)
    Box(modifier.fillMaxSize().background(if (knowledgeOn) ink.surfaceGrouped else ink.surface).testTag("baseScreen")) {
        Column(Modifier.fillMaxSize()) {
            KbTopBar(
                title = LibraryPaths.fileName(path).removeSuffix(".base"),
                subtitle = if (folder.isEmpty()) stringResource(R.string.kb_base_subtitle) else isolate(folder.replace("/", " / ")),
                onBack = onBack,
            ) {
                if (searching) {
                    InkTextField(query, { query = it }, stringResource(R.string.search), modifier = Modifier.widthIn(max = 260.dp).heightIn(min = 48.dp).testTag("baseSearchField"), showLabel = false, textStyle = MaterialTheme.typography.bodyMedium)
                }
                KbIconButton(R.drawable.ic_search, stringResource(R.string.search), pressed = searching, tag = "baseSearch") {
                    searching = !searching
                    if (!searching) query = ""
                }
                if (file != null) {
                    KbIconButton(R.drawable.ic_share, stringResource(R.string.f3_base_share), tag = "baseShare") {
                        scope.launch {
                            val text = withContext(Dispatchers.IO) { runCatching { file.readText() }.getOrNull() }
                            if (text == null) {
                                snackbar.showSnackbar(uiResources.getString(R.string.kb_action_failed))
                            } else {
                                org.inkstead.app.markdown.shareText(context, text, LibraryPaths.fileName(path), "text/plain")
                            }
                        }
                    }
                }
            }
            HorizontalDivider(color = ink.outline)
            BaseBody(
                repository, state, compact = false, onOpen = onOpen, onChanged = { revision++ }, snackbar = snackbar,
                query = query, fileName = LibraryPaths.fileName(path),
                newAsFab = newAsFab,
                modifier = Modifier.weight(1f),
            )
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
    query: String = "",
    fileName: String? = null,
    onEditSource: (() -> Unit)? = null,
    newAsFab: Boolean = false,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    val result = state.result
    var newIn by remember { mutableStateOf<String?>(null) }
    var editing by remember { mutableStateOf<Pair<BaseRow, Int>?>(null) }
    val current = result?.views?.firstOrNull { it.name == state.view } ?: result?.views?.firstOrNull()
    val failed = stringResource(R.string.kb_action_failed)
    val columns = result?.columns.orEmpty()
    // A `.base` file keeps the view's filters, sort, grouping and columns in its own keys.
    val isFile = state.source.endsWith(".base", ignoreCase = true) && '#' !in state.source
    var file by remember(state.source) { mutableStateOf<BaseFile?>(null) }
    // The file's text as it was read or last saved: a write is refused when the file changed since.
    var savedText by remember(state.source) { mutableStateOf<String?>(null) }
    var properties by remember(state.source) { mutableStateOf<List<String>>(emptyList()) }
    // A refused write: the choices stay on screen, and this is the file's text then (null when it couldn't be read).
    var notSaved by remember(state.source) { mutableStateOf(false) }
    var fileNow by remember(state.source) { mutableStateOf<String?>(null) }
    LaunchedEffect(state.source, state.result) {
        if (!isFile) return@LaunchedEffect
        // While choices aren't saved, a new read never replaces them: only the person's own choice below does.
        if (notSaved) return@LaunchedEffect
        // A file that can't be read is never shown or saved as empty: its choices stay in memory only.
        val read = runCatching { repository.io { TextFiles.read(repository, state.source) } }.getOrElse { TextFiles.Read.Unreadable(it) }
        val text = when (read) {
            is TextFiles.Read.Text -> read.text
            TextFiles.Read.Missing -> ""
            is TextFiles.Read.Unreadable -> null
        }
        savedText = text
        file = text?.let { BaseFile(it) }
        val paths = state.rows.take(200).map { it.path }
        properties = runCatching {
            repository.io { paths.flatMap { p -> runCatching { repository.core.noteProperties(openNote(p).text()).map { it.key } }.getOrDefault(emptyList()) } }
        }.getOrDefault(emptyList()).distinct()
    }
    /** Writes [next] over [expected]; a refusal keeps the choices on screen, marked "Not saved", with the file's text. */
    fun saveChoices(expected: String?, next: BaseFile) {
        scope.launch {
            when (val r = repository.io { TextFiles.saveOver(repository, state.source, expected, next.text) }) {
                TextFiles.SaveResult.Saved -> {
                    savedText = next.text
                    notSaved = false
                    fileNow = null
                    repository.changed()
                    onChanged()
                }
                is TextFiles.SaveResult.Refused -> {
                    notSaved = true
                    fileNow = r.fileNow
                }
            }
        }
    }
    val memory = remember(state.source, current?.name) { MemoryChoices() }
    val viewIndex = current?.let { file?.viewIndex(it.name) }
    val choices: ViewChoices = file?.let { f ->
        viewIndex?.let { index ->
            FileChoices(f, index, columns, properties) { change ->
                scope.launch {
                    val next = f.copy().also(change)
                    if (next.text == f.text) return@launch
                    file = next
                    saveChoices(savedText, next)
                }
            }
        }
    } ?: memory
    val kinds = remember(result, state.rows) { BaseLook.kinds(columns, state.rows) }
    val shown = remember(state.rows, choices.persisted, choices.filters, choices.sort, query, kinds, columns) {
        if (choices.persisted) {
            BaseLook.filter(state.rows, columns, emptyList(), query)
        } else {
            BaseLook.sort(BaseLook.filter(state.rows, columns, choices.filters, query), choices.sort, kinds)
        }
    }
    val writable = result != null && !result.readOnly && result.unsupported == null
    val tips = LocalAppSettings.current?.tips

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

    fun edit(row: BaseRow, col: Int) {
        if (tips?.showing == TipId.BaseCellEdit) tips.dismiss()
        val column = columns.getOrNull(col).orEmpty()
        if (!writable || !editable(column)) return
        if (kinds.getOrNull(col) == ColumnKind.Status) {
            // As Main's table: a tap moves the status on (Planned, Draft, In review, Done).
            val next = BaseLook.nextStatus(row.cells.getOrNull(col).orEmpty())
            write { setNoteProperty(row.path, BaseLook.key(column), next) }
            scope.launch { snackbar.showSnackbar(uiResources.getString(R.string.f3_status_set, row.cells.firstOrNull().orEmpty(), next)) }
            return
        }
        editing = row to col
    }

    // Flow 11 tips: "Tap a cell to change the property in the note itself", once.
    val tableShown = !compact && writable && current?.kind == "table" && state.rows.isNotEmpty()
    LaunchedEffect(tableShown) {
        if (tableShown && tips?.offer(TipId.BaseCellEdit) == true) {
            delay(8_000)
            if (tips.showing == TipId.BaseCellEdit) tips.dismiss()
        }
    }

    val export: @Composable () -> Unit = {
        if (knowledgeOn && result != null && result.unsupported == null) {
            CsvAction(!state.loading && !notSaved) {
                val visible = columns.indices.filter { it !in choices.hidden }
                val group = choices.group?.takeIf { it in columns.indices }
                val ordered = when {
                    current?.kind == "kanban" -> BaseLook.orderGroups(
                        result.groups.ifEmpty { shown.map { it.group }.distinct() }, current.groupBy,
                    ).flatMap { name -> shown.filter { BaseLook.inGroup(it.group, name) } }
                    current?.kind == "table" && group != null ->
                        BaseLook.group(shown, group, kinds.getOrElse(group) { ColumnKind.Text }).flatMap { it.second }
                    else -> shown
                }
                BaseCsv(result.titles, visible, ordered)
            }
        }
    }
    Box(modifier.fillMaxWidth()) {
        Column(Modifier.fillMaxWidth()) {
            if (isFile && notSaved) {
                BaseNotSaved(
                    fileNow = fileNow,
                    onShowFile = { text ->
                        file = BaseFile(text)
                        savedText = text
                        notSaved = false
                        fileNow = null
                    },
                    onReplace = { text -> file?.let { saveChoices(text, it) } },
                    onTryAgain = { file?.let { saveChoices(savedText, it) } },
                )
            }
            if (compact) {
                // The views of the base, and "New note" for writable ones.
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(ink.surfaceSunken)
                        .horizontalScroll(rememberScrollState())
                        .padding(horizontal = Spacing.s3, vertical = Spacing.s2),
                ) {
                    export()
                    result?.views.orEmpty().forEach { v ->
                        KbChip(v.name, selected = v == current, icon = viewIcon(v.kind), tag = "baseView-${v.name}") { state.view = v.name }
                    }
                    if (writable) {
                        KbChip(stringResource(R.string.kb_base_new_note), icon = R.drawable.ic_plus, tag = "baseNewNote") { newIn = "" }
                    }
                    if (onEditSource != null) {
                        KbChip(stringResource(R.string.kb_base_edit_source), icon = R.drawable.ic_code, tag = "baseEditSource", onClick = onEditSource)
                    }
                }
                HorizontalDivider(color = ink.outline)
            } else if (result != null) {
                BaseToolbar(
                    result = result,
                    current = current,
                    kinds = kinds,
                    rows = state.rows,
                    choices = choices,
                    writable = writable,
                    showNew = !newAsFab,
                    export = export,
                    onView = { state.view = it },
                    onNew = { newIn = "" },
                )
                if (choices.filters.isNotEmpty()) {
                    FiltersLine(result, kinds, state.rows, choices, fileName)
                }
                HorizontalDivider(color = ink.outline)
            }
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
                            result, shown, current, kinds,
                            onOpen = onOpen,
                            onMove = { row, group -> current.groupBy?.let { key -> write { setNoteProperty(row.path, BaseLook.key(key), group) } } },
                            onNew = { newIn = it },
                            readOnly = !writable,
                        )
                        "list" -> BaseList(result, shown, onOpen, more)
                        "cards" -> BaseCards(repository, result, shown, onOpen, more)
                        else -> BaseTable(
                            result, shown, state.rows, kinds, choices,
                            readOnly = !writable,
                            onOpen = onOpen,
                            onEdit = ::edit,
                            onNew = { newIn = "" },
                        )
                    }
                }
            }
        }
        AnimatedVisibility(
            visible = tips?.showing == TipId.BaseCellEdit && current?.kind == "table",
            enter = inkSlideIn(InkEdge.Bottom, Motion.toast),
            exit = inkSlideOut(InkEdge.Bottom, Motion.toast),
            modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = if (newAsFab && writable) Spacing.s6 + FabClearance else Spacing.s6),
        ) {
            BasePill(stringResource(R.string.f3_base_tip), icon = R.drawable.ic_info, tag = "baseTip") { tips?.dismiss() }
        }
        if (newAsFab && writable) {
            NewFab(listOf(NewFabItem(R.drawable.ic_plus, stringResource(R.string.kb_base_new_note), "new-Note") { newIn = "" }))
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
                        .onFailure { snackbar.showSnackbar(uiResources.getString(R.string.kb_action_failed)) }
                }
            },
        )
    }
    editing?.let { (row, col) ->
        val key = result?.columns?.getOrNull(col) ?: return@let
        val kind = kinds.getOrNull(col) ?: ColumnKind.Text
        val title = result.titles.getOrNull(col) ?: key
        val cell = row.cells.getOrNull(col).orEmpty()
        fun save(value: String) {
            editing = null
            // A list column takes "a, b" and writes a list.
            val v = if (kind == ColumnKind.List) {
                val items = value.split(',').map { it.trim().removePrefix("#") }.filter { it.isNotEmpty() }
                if (items.isEmpty()) "" else items.joinToString(",", "[", "]") { "\"" + it.replace("\\", "\\\\").replace("\"", "\\\"") + "\"" }
            } else {
                value
            }
            write { setNoteProperty(row.path, BaseLook.key(key), v) }
        }
        if (kind == ColumnKind.Category) {
            val options = BaseLook.choices(state.rows, col)
            ChoiceDialog(title, cell, options, onDismiss = { editing = null }, onPick = ::save)
        } else {
            TextPromptDialog(
                title = title,
                label = key,
                initial = cellText(cell),
                confirm = stringResource(R.string.done),
                onDismiss = { editing = null },
                onConfirm = ::save,
            )
        }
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

private fun kindIcon(kind: ColumnKind): Int = when (kind) {
    ColumnKind.Name -> R.drawable.ic_note
    ColumnKind.Status -> R.drawable.ic_check
    ColumnKind.Date -> R.drawable.ic_kb_calendar
    ColumnKind.Progress -> R.drawable.ic_tasks
    ColumnKind.List -> R.drawable.ic_tag
    else -> R.drawable.ic_text
}

/** "Oct 25", with the year when it is not this year. */
internal fun shortDate(date: LocalDate, locale: Locale = Locale.getDefault()): String {
    val pattern = if (date.year == LocalDate.now().year) "MMM d" else "MMM d, yyyy"
    return date.format(DateTimeFormatter.ofPattern(pattern, locale))
}

/**
 * The bar under the title (Views A1): the views on a sunken track, then "Grouped by" on a
 * kanban, filter, sort, visible columns and "New note" in the accent.
 */
@Composable
private fun BaseToolbar(
    result: BaseResult,
    current: BaseView?,
    kinds: List<ColumnKind>,
    rows: List<BaseRow>,
    choices: ViewChoices,
    writable: Boolean,
    showNew: Boolean,
    export: @Composable () -> Unit,
    onView: (String) -> Unit,
    onNew: () -> Unit,
) {
    val ink = LocalInkColors.current
    val table = current?.kind == "table"
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
        modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s3, vertical = Spacing.s2),
    ) {
        Box(Modifier.weight(1f)) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .background(ink.surfaceSunken, RoundedCornerShape(if (knowledgeOn) 28.dp else 10.dp))
                    .padding(3.dp)
                    .horizontalScroll(rememberScrollState())
                    .testTag("baseViews"),
            ) {
                export()
                result.views.forEach { v ->
                    val selected = v == current
                    val shape = RoundedCornerShape(if (knowledgeOn) 24.dp else 8.dp)
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        modifier = Modifier
                            .heightIn(min = if (knowledgeOn) 48.dp else 36.dp)
                            .then(if (selected && knowledgeOn) Modifier.background(ink.accentContainer, shape) else if (selected) Modifier.shadow(1.dp, shape).background(ink.surfaceRaised, shape) else Modifier)
                            // Phase 5 (M3 sizes, 5.5): the accent edge carries the chosen view.
                            .then(if (selected) Modifier.border(1.5.dp, org.inkstead.inkdesign.SegmentedControlTokens.pill(ink), shape) else Modifier)
                            .clip(shape)
                            .selectable(selected = selected, role = Role.Tab) { onView(v.name) }
                            .padding(horizontal = Spacing.s3)
                            .testTag("baseView-${v.name}"),
                    ) {
                        Icon(painterResource(viewIcon(v.kind)), contentDescription = null, tint = if (selected) ink.accent else ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
                        Text(
                            v.name,
                            style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                            color = if (selected) ink.accent else ink.onSurface,
                            maxLines = 1,
                        )
                    }
                }
            }
        }
        val groupBy = current?.groupBy
        if (current?.kind == "kanban" && groupBy != null) {
            val title = groupTitle(result, groupBy)
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier
                    .border(1.dp, ink.outline, RoundedCornerShape(8.dp))
                    .padding(horizontal = 10.dp, vertical = 6.dp)
                    .testTag("baseGroupedBy"),
            ) {
                Icon(painterResource(R.drawable.ic_kb_kanban), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(14.dp))
                Text(stringResource(R.string.f3_base_grouped_by, title), style = MaterialTheme.typography.labelMedium, color = ink.onSurface, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
            }
        }
        if (table || current?.kind == "kanban") {
            if (choices.canFilter) {
                Box {
                    var open by remember { mutableStateOf(false) }
                    KbIconButton(R.drawable.ic_filter, stringResource(R.string.f3_base_filter), pressed = choices.filters.isNotEmpty(), tag = "baseFilter") { open = true }
                    FilterMenu(open, result, kinds, rows, choices, column = null) { open = false }
                }
            }
            Box {
                var open by remember { mutableStateOf(false) }
                KbIconButton(R.drawable.ic_sort_order, stringResource(R.string.f3_base_sort), pressed = choices.sort != null, tag = "baseSort") { open = true }
                InkDropdownMenu(expanded = open, onDismissRequest = { open = false }) {
                    result.titles.forEachIndexed { i, title ->
                        if (i in choices.hidden) return@forEachIndexed
                        val on = choices.sort?.column == i
                        DropdownMenuItem(
                            text = { Text(title) },
                            leadingIcon = { Icon(painterResource(kindIcon(kinds.getOrElse(i) { ColumnKind.Text })), contentDescription = null) },
                            trailingIcon = if (on) ({ Text(stringResource(if (choices.sort?.descending == true) R.string.f3_col_za_short else R.string.f3_col_az_short), color = ink.accent) }) else null,
                            onClick = {
                                choices.sortBy(if (on) choices.sort?.copy(descending = choices.sort?.descending != true) else BaseSort(i))
                                open = false
                            },
                            modifier = Modifier.testTag("baseSort-$title"),
                        )
                    }
                    if (choices.sort != null) {
                        HorizontalDivider(color = ink.outline)
                        DropdownMenuItem(text = { Text(stringResource(R.string.f3_base_sort_clear)) }, onClick = { choices.sortBy(null); open = false })
                    }
                }
            }
        }
        if (table) {
            Box {
                var open by remember { mutableStateOf(false) }
                KbIconButton(R.drawable.ic_eye, stringResource(R.string.f3_base_columns), pressed = choices.hidden.isNotEmpty(), tag = "baseColumns") { open = true }
                InkDropdownMenu(expanded = open, onDismissRequest = { open = false }) {
                    result.titles.forEachIndexed { i, title ->
                        if (i == 0) return@forEachIndexed
                        val visible = i !in choices.hidden
                        DropdownMenuItem(
                            text = { Text(title) },
                            leadingIcon = { Icon(painterResource(if (visible) R.drawable.ic_eye else R.drawable.ic_cv_eye_off), contentDescription = null) },
                            trailingIcon = if (visible) ({ Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.accent) }) else null,
                            onClick = { if (visible) choices.hide(i) else choices.show(i) },
                            modifier = Modifier.testTag("baseColumn-$title"),
                        )
                    }
                    // Columns a `.base` file's view does not show yet: they go back into its order.
                    choices.more.forEach { key ->
                        DropdownMenuItem(
                            text = { Text(BaseLook.key(key).replaceFirstChar { it.uppercase() }) },
                            leadingIcon = { Icon(painterResource(R.drawable.ic_cv_eye_off), contentDescription = null) },
                            onClick = {
                                choices.showKey(key)
                                open = false
                            },
                            modifier = Modifier.testTag("baseColumn-$key"),
                        )
                    }
                }
            }
        }
        if (writable && showNew) {
            InkButton(stringResource(R.string.kb_base_new_note), onNew, icon = painterResource(R.drawable.ic_plus), modifier = Modifier.padding(start = Spacing.s1).heightIn(min = 40.dp).testTag("baseNewNote"))
        }
    }
}

/** The title of the column a kanban groups by, or the property itself. */
private fun groupTitle(result: BaseResult, groupBy: String): String {
    val i = result.columns.indexOfFirst { BaseLook.key(it) == BaseLook.key(groupBy) }
    return result.titles.getOrNull(i) ?: BaseLook.key(groupBy).replaceFirstChar { it.uppercase() }
}

/**
 * The filter menu: first which column, then which value. [column] starts at the values of one
 * column, as "Filter by Status" in a column's menu does.
 */
@Composable
private fun FilterMenu(
    expanded: Boolean,
    result: BaseResult,
    kinds: List<ColumnKind>,
    rows: List<BaseRow>,
    choices: ViewChoices,
    column: Int?,
    onClose: () -> Unit,
) {
    var picking by remember(expanded, column) { mutableStateOf(column) }
    InkDropdownMenu(expanded = expanded, onDismissRequest = onClose, modifier = Modifier.heightIn(max = 420.dp)) {
        val col = picking
        if (col == null) {
            result.titles.forEachIndexed { i, title ->
                val kind = kinds.getOrElse(i) { ColumnKind.Text }
                if (kind == ColumnKind.Name || kind == ColumnKind.Progress) return@forEachIndexed
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.f3_col_filter, title)) },
                    leadingIcon = { Icon(painterResource(kindIcon(kind)), contentDescription = null) },
                    onClick = { picking = i },
                    modifier = Modifier.testTag("baseFilterBy-$title"),
                )
            }
        } else {
            val values = BaseLook.choices(rows, col)
            if (values.isEmpty()) {
                DropdownMenuItem(text = { Text(stringResource(R.string.f3_base_no_values)) }, enabled = false, onClick = {})
            }
            values.forEach { value ->
                DropdownMenuItem(
                    text = { Text(isolate(value)) },
                    onClick = {
                        val property = result.columns.getOrNull(col)
                        if (property != null) {
                            val op = if (kinds.getOrNull(col) == ColumnKind.List) BaseFilterChip.Operation.Contains else BaseFilterChip.Operation.Equals
                            choices.addFilter(BaseFilterChip(property, op, value))
                        }
                        onClose()
                    },
                    modifier = Modifier.testTag("baseFilterValue-$value"),
                )
            }
        }
    }
}

/**
 * The Filters line (Views A3): each filter as a chip ("Course is Physics 2 ×"; tap the chip to
 * switch "is" and "is not"), "+ Add filter", and the base's file name in the code face.
 */
@Composable
private fun FiltersLine(result: BaseResult, kinds: List<ColumnKind>, rows: List<BaseRow>, choices: ViewChoices, fileName: String?) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier.fillMaxWidth().padding(start = Spacing.s4, end = Spacing.s4, bottom = Spacing.s2).testTag("baseFilters"),
    ) {
        Text(stringResource(R.string.f3_base_filters), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            modifier = Modifier.weight(1f).horizontalScroll(rememberScrollState()),
        ) {
            choices.filters.forEach { f ->
                val column = result.columns.indexOfFirst { it == f.property || BaseLook.key(it) == BaseLook.key(f.property) }
                val title = result.titles.getOrNull(column) ?: BaseLook.key(f.property)
                val label = stringResource(
                    when (f.operation) {
                        BaseFilterChip.Operation.Equals -> R.string.f3_filter_is
                        BaseFilterChip.Operation.NotEquals -> R.string.f3_filter_is_not
                        BaseFilterChip.Operation.Contains -> R.string.f3_filter_has
                    },
                    title,
                )
                val removeLabel = stringResource(R.string.f3_filter_remove)
                val shape = RoundedCornerShape(8.dp)
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .heightIn(min = 32.dp)
                        .background(ink.surfaceRaised, shape)
                        .border(1.dp, ink.outline, shape)
                        .testTag("baseFilterChip-$title"),
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier
                            .clickable(
                                enabled = f.operation != BaseFilterChip.Operation.Contains,
                                role = Role.Button,
                                onClickLabel = stringResource(R.string.f3_filter_switch),
                            ) {
                                val other = if (f.operation == BaseFilterChip.Operation.Equals) BaseFilterChip.Operation.NotEquals else BaseFilterChip.Operation.Equals
                                choices.replaceFilter(f, f.copy(operation = other))
                            }
                            .padding(start = 10.dp, top = 4.dp, bottom = 4.dp),
                    ) {
                        Text("$label ", style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                        Text(isolate(f.value), style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold), color = ink.accent)
                    }
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .size(32.dp)
                            .clickable(role = Role.Button) { choices.removeFilter(f) }
                            .semantics { contentDescription = "$removeLabel: $label ${f.value}" },
                    ) {
                        Icon(painterResource(R.drawable.ic_close), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(12.dp))
                    }
                }
            }
            Box {
                var open by remember { mutableStateOf(false) }
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                    modifier = Modifier
                        .heightIn(min = 32.dp)
                        .clip(RoundedCornerShape(8.dp))
                        .clickable(role = Role.Button) { open = true }
                        .padding(horizontal = 8.dp)
                        .testTag("baseAddFilter"),
                ) {
                    Icon(painterResource(R.drawable.ic_plus), contentDescription = null, tint = ink.accent, modifier = Modifier.size(14.dp))
                    Text(stringResource(R.string.f3_base_add_filter), style = MaterialTheme.typography.labelMedium, color = ink.accent)
                }
                FilterMenu(open, result, kinds, rows, choices, column = null) { open = false }
            }
        }
        if (fileName != null) {
            Text(
                isolate(fileName),
                style = MaterialTheme.typography.labelSmall.copy(fontFamily = FontFamily.Monospace),
                color = ink.onSurfaceMuted,
                maxLines = 1,
            )
        }
    }
}

/** A dark pill at the foot: the one-time tip, and the kanban's "Drop to set …". */
@Composable
private fun BasePill(text: String, icon: Int? = null, tag: String, modifier: Modifier = Modifier, onClick: (() -> Unit)? = null) {
    val ink = LocalInkColors.current
    val dark = ink.onSurface
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = modifier
            .shadow(6.dp, RoundedCornerShape(InkTokens.Radius.full))
            .background(dark, RoundedCornerShape(InkTokens.Radius.full))
            .then(if (onClick != null) Modifier.clickable(role = Role.Button, onClick = onClick) else Modifier)
            .padding(horizontal = 14.dp, vertical = 8.dp)
            .semantics { liveRegion = LiveRegionMode.Polite }
            .testTag(tag),
    ) {
        if (icon != null) Icon(painterResource(icon), contentDescription = null, tint = ink.surface, modifier = Modifier.size(14.dp))
        Text(text, style = MaterialTheme.typography.labelMedium, color = ink.surface)
    }
}

/** A property value picked from the values the column has, or typed. */
@Composable
private fun ChoiceDialog(title: String, current: String, options: List<String>, onDismiss: () -> Unit, onPick: (String) -> Unit) {
    val ink = LocalInkColors.current
    var typed by remember { mutableStateOf("") }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            Column {
                options.forEach { option ->
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier
                            .fillMaxWidth()
                            .selectable(selected = option.equals(current.trim(), ignoreCase = true), role = Role.RadioButton) { onPick(option) }
                            .heightIn(min = 44.dp)
                            .testTag("baseChoice-$option"),
                    ) {
                        InkRadio(selected = option.equals(current.trim(), ignoreCase = true), onClick = null)
                        Spacer(Modifier.width(Spacing.s2))
                        Text(isolate(option), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
                    }
                }
                InkTextField(typed, { typed = it }, stringResource(R.string.f3_base_other_value), modifier = Modifier.fillMaxWidth().padding(top = Spacing.s2).testTag("promptField"))
            }
        },
        confirmButton = {
            InkButton(stringResource(R.string.done), { onPick(typed.trim()) }, style = InkButtonStyle.Quiet, enabled = typed.isNotBlank(), modifier = Modifier.testTag("promptConfirm"))
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

private val NameWidth = 220.dp

/** A column's width; wider with larger text, up to 1.6 times. */
@Composable
private fun widthOf(kind: ColumnKind): Dp = when (kind) {
    ColumnKind.Name -> NameWidth
    ColumnKind.Progress, ColumnKind.List -> 160.dp
    ColumnKind.Date -> 130.dp
    else -> 150.dp
} * LocalDensity.current.fontScale.coerceIn(1f, 1.6f)

/**
 * The table (Views A1, A3): a type icon before each column's name and its menu, chips for
 * statuses, categories and tags, a bar for task counts, "Empty" for no value, a "New note" row
 * and the summary row at the foot. A tap on a cell edits that property in the note.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun BaseTable(
    result: BaseResult,
    rows: List<BaseRow>,
    allRows: List<BaseRow>,
    kinds: List<ColumnKind>,
    choices: ViewChoices,
    readOnly: Boolean,
    onOpen: (String) -> Unit,
    onEdit: (BaseRow, Int) -> Unit,
    onNew: () -> Unit,
) {
    val ink = LocalInkColors.current
    val horizontal = rememberScrollState()
    val visible = result.columns.indices.filter { it !in choices.hidden }
    val group = choices.group?.takeIf { it in result.columns.indices }
    val grouped = remember(rows, group, kinds) { group?.let { BaseLook.group(rows, it, kinds.getOrElse(it) { ColumnKind.Text }) } }
    LazyColumn(modifier = Modifier.fillMaxWidth().knowledgeCard().testTag("baseTable")) {
        stickyHeader {
            TableRow(horizontal, Modifier.background(ink.surface)) {
                visible.forEach { i -> HeaderCell(result, i, kinds, choices, allRows) }
            }
            HorizontalDivider(color = ink.outline)
        }
        fun rowItems(list: List<BaseRow>) {
            items(list, key = { it.path }) { row ->
                TableRow(horizontal, Modifier.background(ink.surface)) {
                    visible.forEach { i ->
                        val kind = kinds.getOrElse(i) { ColumnKind.Text }
                        val column = result.columns.getOrNull(i).orEmpty()
                        val click = when {
                            i == 0 -> Modifier.clickable(role = Role.Button) { onOpen(row.path) }
                            !readOnly && editable(column) -> Modifier.clickable(role = Role.Button, onClickLabel = stringResource(R.string.f3_base_edit_cell, result.titles.getOrNull(i).orEmpty())) { onEdit(row, i) }
                            else -> Modifier
                        }
                        Cell(widthOf(kind), click) { CellValue(kind, column, row.cells.getOrNull(i).orEmpty()) }
                    }
                }
                HorizontalDivider(color = ink.outline)
            }
        }
        if (grouped == null) {
            rowItems(rows)
        } else {
            grouped.forEach { (value, list) ->
                item(key = "group:$value") {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(ink.surfaceSunken)
                            .padding(horizontal = Spacing.s3, vertical = Spacing.s2)
                            .semantics(mergeDescendants = true) { heading() },
                    ) {
                        val kind = kinds.getOrElse(group!!) { ColumnKind.Text }
                        if (value.isEmpty()) {
                            Text(stringResource(R.string.kb_base_no_value), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
                        } else {
                            CellValue(kind, result.columns.getOrNull(group).orEmpty(), value)
                        }
                        Text(list.size.toString(), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                    }
                }
                rowItems(list)
            }
        }
        if (!readOnly) {
            item(key = "new") {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable(role = Role.Button, onClick = onNew)
                        .heightIn(min = 44.dp)
                        .padding(horizontal = Spacing.s3)
                        .testTag("baseNewRow"),
                ) {
                    Icon(painterResource(R.drawable.ic_plus), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
                    Text(stringResource(R.string.kb_base_new_note), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                }
                HorizontalDivider(color = ink.outline)
            }
        }
        item(key = "summary") {
            TableRow(horizontal, Modifier.background(ink.surfaceSunken).testTag("baseSummary")) {
                visible.forEach { i ->
                    val kind = kinds.getOrElse(i) { ColumnKind.Text }
                    val summary = BaseLook.summary(kind, rows.map { it.cells.getOrNull(i).orEmpty() })
                    Cell(widthOf(kind)) {
                        Text(summaryText(summary), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
        }
    }
}

@Composable
private fun summaryText(summary: BaseSummary?): String = when (summary) {
    null -> ""
    is BaseSummary.Count -> pluralStringResource(R.plurals.f3_sum_notes, summary.n, summary.n)
    is BaseSummary.Distinct -> pluralStringResource(R.plurals.f3_sum_values, summary.n, summary.n)
    is BaseSummary.Done -> stringResource(R.string.f3_sum_done, summary.done, summary.total)
    is BaseSummary.DateRange -> stringResource(R.string.f3_sum_dates, shortDate(summary.from), shortDate(summary.to))
    is BaseSummary.Tasks -> stringResource(R.string.f3_sum_tasks, summary.done, summary.total)
}

/** A column's header: its type icon and name, and its menu (Views A3). */
@Composable
private fun HeaderCell(result: BaseResult, i: Int, kinds: List<ColumnKind>, choices: ViewChoices, allRows: List<BaseRow>) {
    val ink = LocalInkColors.current
    val kind = kinds.getOrElse(i) { ColumnKind.Text }
    val title = result.titles.getOrNull(i).orEmpty()
    var open by remember { mutableStateOf(false) }
    var filtering by remember { mutableStateOf(false) }
    Box {
        Cell(widthOf(kind), Modifier.clickable(role = Role.Button, onClickLabel = stringResource(R.string.f3_col_menu)) { open = true }.testTag("baseHeader-$title")) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Icon(painterResource(kindIcon(kind)), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(14.dp))
                Text(
                    title,
                    style = MaterialTheme.typography.labelLarge,
                    color = if (open || choices.sort?.column == i) ink.accent else ink.onSurfaceMuted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false),
                )
                if (choices.sort?.column == i) {
                    Icon(painterResource(if (choices.sort?.descending == true) R.drawable.ic_chevron_down else R.drawable.ic_chevron_up), contentDescription = null, tint = ink.accent, modifier = Modifier.size(12.dp))
                }
            }
        }
        InkDropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            @Composable
            fun item(text: String, icon: Int, tag: String, trailing: String? = null, onClick: () -> Unit) = DropdownMenuItem(
                text = { Text(text) },
                leadingIcon = { Icon(painterResource(icon), contentDescription = null) },
                trailingIcon = trailing?.let { { Text(it, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted) } },
                onClick = onClick,
                modifier = Modifier.testTag(tag),
            )
            item(stringResource(R.string.f3_col_sort_az), R.drawable.ic_sort_order, "colSortAz") { choices.sortBy(BaseSort(i)); open = false }
            item(stringResource(R.string.f3_col_sort_za), R.drawable.ic_sort_order, "colSortZa") { choices.sortBy(BaseSort(i, descending = true)); open = false }
            if (kind != ColumnKind.Name && kind != ColumnKind.Progress) {
                item(stringResource(R.string.f3_col_filter, title), R.drawable.ic_filter, "colFilter") { open = false; filtering = true }
            }
            if (kind != ColumnKind.Name) {
                if (choices.group == i) {
                    item(stringResource(R.string.f3_col_ungroup), R.drawable.ic_kb_kanban, "colUngroup") { choices.groupBy(null); open = false }
                } else {
                    item(stringResource(R.string.f3_col_group, title), R.drawable.ic_kb_kanban, "colGroup") { choices.groupBy(i); open = false }
                }
                HorizontalDivider(color = ink.outline)
                item(stringResource(R.string.f3_col_hide), R.drawable.ic_cv_eye_off, "colHide") {
                    choices.hide(i)
                    open = false
                }
            }
        }
        FilterMenu(filtering, result, kinds, allRows, choices, column = i) { filtering = false }
    }
}

/** One cell's value, drawn by what its column holds. */
@Composable
private fun CellValue(kind: ColumnKind, column: String, cell: String) {
    val ink = LocalInkColors.current
    val t = cell.trim()
    if (kind != ColumnKind.Name && (t.isEmpty() || t == "[]")) {
        Text(stringResource(R.string.f3_base_empty), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
        return
    }
    when (kind) {
        ColumnKind.Name -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            Icon(painterResource(R.drawable.ic_note), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
            Text(
                t,
                style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont, fontWeight = FontWeight.SemiBold),
                color = ink.onSurface,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }
        ColumnKind.Status -> StatusChip(t)
        ColumnKind.Category -> categoryColors(t).let { (bg, fg) -> ValueChip(isolate(t), bg, fg) }
        ColumnKind.Progress -> BaseLook.parseProgress(t)?.let { (d, n) -> ProgressCell(d, n) } ?: Text(t)
        ColumnKind.Date -> Text(
            BaseLook.parseDate(t)?.let { shortDate(it) } ?: t,
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurface,
        )
        ColumnKind.List -> Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            val tags = BaseLook.key(column).lowercase().let { it == "tags" || it == "file.tags" }
            BaseLook.values(t).take(3).forEach { v -> if (tags) TagChip(v) else PlainChip(v) }
        }
        else -> Text(t, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, maxLines = 2, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun TableRow(horizontal: ScrollState, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier.fillMaxWidth().horizontalScroll(horizontal).heightIn(min = 48.dp),
    ) { content() }
}

@Composable
private fun Cell(width: Dp, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Box(
        contentAlignment = Alignment.CenterStart,
        modifier = Modifier.width(width).heightIn(min = 48.dp).then(modifier).padding(horizontal = Spacing.s3, vertical = Spacing.s2),
    ) { content() }
}

/**
 * The kanban (Views A2, A4): a column per group with its dot, name, count and "+"; a long press
 * lifts a card, which tilts while a dashed place stays behind, the column under it is outlined
 * and "Drop to set Status to In review" shows. TalkBack has "Move to <column>" on every card.
 */
@Composable
private fun BaseKanban(
    result: BaseResult,
    rows: List<BaseRow>,
    view: BaseView,
    kinds: List<ColumnKind>,
    onOpen: (String) -> Unit,
    onMove: (BaseRow, String) -> Unit,
    onNew: (String) -> Unit,
    readOnly: Boolean,
) {
    val ink = LocalInkColors.current
    val groups = BaseLook.orderGroups(result.groups.ifEmpty { rows.map { it.group }.distinct() }, view.groupBy)
    val noValue = stringResource(R.string.kb_base_no_value)
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val density = LocalDensity.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val columnWidth = 272.dp
    val step = with(density) { (columnWidth + Spacing.s3).toPx() }
    var dragging by remember { mutableStateOf<BaseRow?>(null) }
    var dragFrom by remember { mutableIntStateOf(-1) }
    var drag by remember { mutableStateOf(Offset.Zero) }
    val canMove = !readOnly && view.groupBy != null
    val fields = remember(kinds, result.columns, view.groupBy) { BaseLook.cardFields(kinds, result.columns, view.groupBy) }
    val statusGroups = view.groupBy?.let { BaseLook.isStatusKey(it) } == true
    fun targetOf(from: Int): Int {
        val columns = (drag.x / step).roundToInt() * (if (rtl) -1 else 1)
        return (from + columns).coerceIn(0, groups.lastIndex)
    }
    val target = if (dragging != null && dragFrom >= 0) targetOf(dragFrom) else -1
    Box(Modifier.fillMaxSize()) {
        LazyRow(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
            contentPadding = PaddingValues(Spacing.s3),
            modifier = Modifier.fillMaxWidth().testTag("baseKanban"),
        ) {
            itemsIndexed(groups, key = { _, g -> "g:$g" }) { gi, group ->
                val cards = rows.filter { BaseLook.inGroup(it.group, group) }
                val over = target == gi && dragFrom != gi
                val name = group.ifEmpty { noValue }
                Column(
                    verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                    modifier = Modifier
                        .zIndex(if (dragFrom == gi) 1f else 0f)
                        .width(columnWidth)
                        .background(if (over) ink.accentContainer else ink.surfaceSunken, RoundedCornerShape(14.dp))
                        .then(if (over) Modifier.border(2.dp, ink.accent, RoundedCornerShape(14.dp)) else Modifier)
                        .padding(Spacing.s2)
                        .testTag("kanbanColumn-$name"),
                ) {
                    // The column's dot, name, count and "+".
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                        modifier = Modifier.fillMaxWidth().heightIn(min = 40.dp).padding(start = Spacing.s2),
                    ) {
                        Box(Modifier.size(8.dp).background(if (statusGroups) statusDot(group) else ink.outlineStrong, CircleShape))
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                            modifier = Modifier.weight(1f).semantics(mergeDescendants = true) { heading() },
                        ) {
                            Text(name, style = MaterialTheme.typography.titleSmall, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(cards.size.toString(), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                        }
                        if (!readOnly) {
                            KbIconButton(R.drawable.ic_plus, stringResource(R.string.f3_kanban_new_in, name), tag = "kanbanNew-$name", tint = ink.onSurfaceMuted) { onNew(group) }
                        }
                    }
                    cards.forEach { row ->
                        val lifted = dragging == row
                        val moves = if (canMove) {
                            groups.filter { !BaseLook.inGroup(it, group) }.map { to ->
                                CustomAccessibilityAction(uiResources.getString(R.string.kb_base_move_to, to.ifEmpty { noValue })) {
                                    onMove(row, to)
                                    true
                                }
                            }
                        } else {
                            emptyList()
                        }
                        Box {
                            if (lifted) {
                                // The dashed place the card came from.
                                val outline = ink.outlineStrong
                                Box(
                                    Modifier.matchParentSize().drawBehind {
                                        drawRoundRect(
                                            color = outline,
                                            cornerRadius = CornerRadius(12.dp.toPx()),
                                            style = Stroke(width = 1.5.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(10f, 8f))),
                                        )
                                    },
                                )
                            }
                            KanbanCard(
                                row, result, kinds, fields,
                                modifier = Modifier
                                    .graphicsLayer {
                                        if (lifted) {
                                            translationX = drag.x
                                            translationY = drag.y
                                            shadowElevation = 18f
                                            rotationZ = if (rtl) -2.5f else 2.5f
                                            scaleX = 1.03f
                                            scaleY = 1.03f
                                        }
                                    }
                                    .semantics { if (moves.isNotEmpty()) customActions = moves }
                                    .then(
                                        if (canMove) {
                                            Modifier.pointerInput(row.path, gi) {
                                                detectDragGesturesAfterLongPress(
                                                    onDragStart = { dragging = row; dragFrom = gi; drag = Offset.Zero },
                                                    onDrag = { change, amount -> change.consume(); drag += amount },
                                                    onDragEnd = {
                                                        val to = groups.getOrNull(targetOf(gi))
                                                        if (to != null && !BaseLook.inGroup(row.group, to)) onMove(row, to)
                                                        dragging = null
                                                        dragFrom = -1
                                                        drag = Offset.Zero
                                                    },
                                                    onDragCancel = { dragging = null; dragFrom = -1; drag = Offset.Zero },
                                                )
                                            }
                                        } else {
                                            Modifier
                                        },
                                    ),
                                onClick = { onOpen(row.path) },
                            )
                        }
                    }
                }
            }
        }
        val to = groups.getOrNull(target)
        if (dragging != null && to != null && target != dragFrom) {
            BasePill(
                stringResource(R.string.f3_kanban_drop, groupTitle(result, view.groupBy.orEmpty()), to.ifEmpty { noValue }),
                tag = "kanbanDrop",
                modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = Spacing.s6),
            )
        }
    }
}

/** A kanban card: the title in the reading face, a category chip, the date, an initial and the tasks bar. */
@Composable
private fun KanbanCard(row: BaseRow, result: BaseResult, kinds: List<ColumnKind>, fields: CardFields, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    fun cell(i: Int) = if (i < 0) "" else row.cells.getOrNull(i).orEmpty().trim()
    val chip = cell(fields.chip)
    val date = BaseLook.parseDate(cell(fields.date))
    val person = cell(fields.person)
    val progress = BaseLook.parseProgress(cell(fields.progress))
    Column(
        modifier
            .fillMaxWidth()
            .then(if (knowledgeOn) Modifier.lumenCard() else Modifier
                .shadow(1.dp, RoundedCornerShape(12.dp))
                .background(ink.surfaceRaised, RoundedCornerShape(12.dp))
                .border(1.dp, ink.outline, RoundedCornerShape(12.dp))
                .clip(RoundedCornerShape(12.dp))
            )
            .clickable(role = Role.Button, onClick = onClick)
            .padding(Spacing.s3)
            .testTag("kanbanCard-${row.cells.firstOrNull().orEmpty()}"),
        verticalArrangement = Arrangement.spacedBy(Spacing.s2),
    ) {
        Text(
            row.cells.firstOrNull().orEmpty(),
            style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont, fontWeight = FontWeight.SemiBold),
            color = ink.onSurface,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
        if (chip.isNotEmpty() || date != null || person.isNotEmpty()) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                Box(Modifier.weight(1f)) {
                    if (chip.isNotEmpty()) categoryColors(chip).let { (bg, fg) -> ValueChip(isolate(chip), bg, fg) }
                }
                if (date != null) Text(shortDate(date), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                if (person.isNotEmpty()) InitialBadge(person, Modifier.semantics { contentDescription = person })
            }
        }
        if (progress != null) ProgressCell(progress.first, progress.second, Modifier.fillMaxWidth(), barWidth = 196.dp)
        if (fields.chip < 0 && fields.date < 0 && fields.progress < 0) {
            // A base without those columns: its other values as lines, as before.
            row.cells.drop(1).forEachIndexed { i, cell ->
                if (cell.isNotBlank() && kinds.getOrNull(i + 1) != ColumnKind.Status) {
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

/** A list value ("[\"a\",\"b\"]") as "a, b"; other values as they are. */
internal fun cellText(cell: String): String {
    val t = cell.trim()
    if (!t.startsWith("[") || !t.endsWith("]")) return cell
    return runCatching {
        val a = org.json.JSONArray(t)
        (0 until a.length()).joinToString(", ") { a.optString(it) }
    }.getOrDefault(cell)
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun BaseCard(row: BaseRow, result: BaseResult, modifier: Modifier = Modifier, cover: ImageBitmap? = null, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Column(
        modifier
            .fillMaxWidth()
            .then(if (knowledgeOn) Modifier.lumenCard() else Modifier
                .background(ink.surfaceRaised, RoundedCornerShape(InkTokens.Radius.s))
                .border(1.dp, ink.outline, RoundedCornerShape(InkTokens.Radius.s))
                .clip(RoundedCornerShape(InkTokens.Radius.s))
            )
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
    LazyColumn(state = list, modifier = Modifier.fillMaxWidth().knowledgeCard().testTag("baseList")) {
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
            HorizontalDivider(color = ink.outline)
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
                InkTextField(text, { text = it }, label, modifier = Modifier.fillMaxWidth().testTag("promptField"))
            }
        },
        confirmButton = { InkButton(confirm, { onConfirm(text.trim()) }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("promptConfirm")) },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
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
                InkTextField(name, { name = it }, stringResource(R.string.kb_base_name), modifier = Modifier.fillMaxWidth().testTag("baseName"))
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
                        InkRadio(selected = scope == i, onClick = { scope = i })
                        Text(label, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
                    }
                }
                if (scope == 2) {
                    InkTextField(tag, { tag = it.removePrefix("#") }, stringResource(R.string.kb_tag), modifier = Modifier.fillMaxWidth())
                }
            }
        },
        confirmButton = {
            InkButton(stringResource(R.string.create), {
                    val s = when (scope) {
                        1 -> "folder:$folder"
                        2 -> "tag:${tag.trim()}"
                        else -> ""
                    }
                    onCreate(LibraryPaths.cleanName(name) ?: return@InkButton, s)
                }, style = InkButtonStyle.Quiet, enabled = LibraryPaths.cleanName(name) != null && (scope != 2 || tag.isNotBlank()), modifier = Modifier.testTag("baseCreate"))
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

/**
 * The view's choices aren't in the `.base` file: they stay on screen. When the file changed elsewhere ([fileNow] read),
 * the person picks the file's version (asked first) or theirs over it; otherwise Try again.
 */
@Composable
private fun BaseNotSaved(fileNow: String?, onShowFile: (String) -> Unit, onReplace: (String) -> Unit, onTryAgain: () -> Unit) {
    val ink = LocalInkColors.current
    var asking by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s1).testTag("baseNotSaved")) {
        Text(
            stringResource(if (fileNow != null) R.string.kb_base_changed else R.string.kb_not_saved),
            style = MaterialTheme.typography.bodySmall,
            color = ink.danger,
        )
        org.inkstead.inkdesign.InkButtonRow {
            if (fileNow != null) {
                org.inkstead.inkdesign.InkButton(stringResource(R.string.kb_show_file_text), { asking = true }, style = org.inkstead.inkdesign.InkButtonStyle.Quiet, modifier = Modifier.testTag("baseShowFile"))
                org.inkstead.inkdesign.InkButton(stringResource(R.string.kb_replace_with_mine), { onReplace(fileNow) }, style = org.inkstead.inkdesign.InkButtonStyle.Secondary, modifier = Modifier.testTag("baseReplace"))
            } else {
                org.inkstead.inkdesign.InkButton(stringResource(R.string.kb_try_again), onTryAgain, style = org.inkstead.inkdesign.InkButtonStyle.Secondary, modifier = Modifier.testTag("baseTryAgain"))
            }
        }
    }
    if (asking && fileNow != null) {
        org.inkstead.app.design.InkAlertDialog(
            onDismissRequest = { asking = false },
            text = { Text(stringResource(R.string.kb_show_file_text_ask)) },
            confirmButton = {
                org.inkstead.inkdesign.InkButton(
                    stringResource(R.string.kb_show_file_text),
                    {
                        asking = false
                        onShowFile(fileNow)
                    },
                    style = org.inkstead.inkdesign.InkButtonStyle.QuietDanger,
                )
            },
            dismissButton = { org.inkstead.inkdesign.InkButton(stringResource(R.string.cancel), { asking = false }, style = org.inkstead.inkdesign.InkButtonStyle.Quiet) },
        )
    }
}
