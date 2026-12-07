// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import androidx.compose.ui.draw.drawBehind
import org.inkstead.inkdesign.CalendarTokens
import org.inkstead.inkdesign.TaskRowTokens
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.OffsetMapping
import androidx.compose.ui.text.input.TransformedText
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.CalendarDay
import org.inkstead.app.knowledge.KbChip
import org.inkstead.app.knowledge.KbEmpty
import org.inkstead.app.knowledge.KbIconButton
import org.inkstead.app.knowledge.KbSectionHeader
import org.inkstead.app.knowledge.KbTopBar
import org.inkstead.app.knowledge.KnowledgeBridge
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.knowledge.TxtSpan
import org.inkstead.app.knowledge.isolate
import org.inkstead.app.knowledge.know
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.NoteHandle
import org.inkstead.app.library.SortOrder
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.temporal.WeekFields
import java.util.Locale
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonRow
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkTextField

/*
 * todo.txt (LRN-13) and calendar.txt (LRN-14): plain text files with a list view and a text
 * view. Both write through the core, so another device's edits merge.
 */

/** The colours of todo.txt and calendar.txt highlighting. */
@Composable
fun txtStyle(kind: String, level: Int): SpanStyle? {
    val ink = LocalInkColors.current
    return when (kind) {
        "priority" -> SpanStyle(color = if (level <= 1) ink.danger else if (level == 2) ink.warning else ink.accent, fontWeight = FontWeight.SemiBold)
        "project" -> SpanStyle(color = ink.accent)
        "context" -> SpanStyle(color = ink.success)
        "keyvalue", "date", "week", "past" -> SpanStyle(color = ink.onSurfaceMuted)
        "due", "time" -> SpanStyle(color = ink.accent, fontWeight = FontWeight.Medium)
        "overdue" -> SpanStyle(color = ink.danger, fontWeight = FontWeight.Medium)
        "done" -> SpanStyle(color = ink.onSurfaceMuted, textDecoration = TextDecoration.LineThrough)
        "place" -> SpanStyle(color = ink.success)
        "tag" -> SpanStyle(color = ink.onAccentContainer, background = ink.accentContainer)
        "today" -> SpanStyle(background = ink.accentContainer, fontWeight = FontWeight.SemiBold)
        "weekend" -> SpanStyle(color = ink.onSurfaceMuted)
        else -> null
    }
}

@Composable
private fun styled(text: String, spans: List<TxtSpan>): AnnotatedString {
    val styles = spans.map { txtStyle(it.kind, it.level) }
    return remember(text, spans, styles) {
        buildAnnotatedString {
            append(text)
            spans.forEachIndexed { i, s ->
                val style = styles[i] ?: return@forEachIndexed
                if (s.start in 0..s.end && s.end <= text.length) addStyle(style, s.start, s.end)
            }
        }
    }
}

private class StyledTransformation(private val styled: AnnotatedString) : VisualTransformation {
    override fun filter(text: AnnotatedString): TransformedText =
        TransformedText(if (styled.text == text.text) styled else text, OffsetMapping.Identity)

    override fun equals(other: Any?) = other is StyledTransformation && other.styled == styled
    override fun hashCode() = styled.hashCode()
}

/**
 * The text view of a .txt file: the whole file, highlighted, saved a second after the last
 * keystroke. Lines stay left to right; the files are written in Latin syntax.
 */
@Composable
private fun TxtTextView(repository: InkRepository, path: String, spansOf: (String) -> List<TxtSpan>, onChanged: () -> Unit) {
    val ink = LocalInkColors.current
    var typed by remember(path) { mutableStateOf<TextFiles.TypedText?>(null) }
    var text by remember(path) { mutableStateOf<String?>(null) }
    var unreadable by remember(path) { mutableStateOf(false) }
    var notSaved by remember(path) { mutableStateOf(false) }
    // After a refusal: what the file has now, for "Show the file's text" and "Replace with mine".
    var fileNow by remember(path) { mutableStateOf<String?>(null) }
    var attempt by remember(path) { mutableIntStateOf(0) }
    val main = remember { android.os.Handler(android.os.Looper.getMainLooper()) }
    LaunchedEffect(path, attempt) {
        val h = withContext(Dispatchers.IO) { runCatching { TextFiles.openForEditing(repository, path) }.getOrNull() }
        val opened = withContext(Dispatchers.IO) { h?.let { runCatching { it.text() }.getOrNull() } }
        unreadable = opened == null
        if (h == null || opened == null) {
            // No field until the file is open: a file that couldn't be opened is never shown as empty.
            typed = null
            text = null
            return@LaunchedEffect
        }
        // Typing that wasn't saved last time, in this library, is offered again next to the file's text. Its base is
        // the text it was refused against, never the file as it is now, so a keystroke can't write it over another
        // device's change: that is only Replace with mine.
        val key = TextFiles.keyOf(repository.libraryRoot, path)
        val shown = TextFiles.reopen(key, opened)
        typed = TextFiles.TypedText(key, h, shown.base)
        text = shown.text
        notSaved = shown.fileNow != null
        fileNow = shown.fileNow
    }

    fun result(r: TextFiles.SaveResult) {
        main.post {
            when (r) {
                TextFiles.SaveResult.Saved -> {
                    notSaved = false
                    fileNow = null
                    onChanged()
                }
                is TextFiles.SaveResult.Refused -> {
                    notSaved = true
                    fileNow = r.fileNow
                }
            }
        }
    }

    /** Saves [t] a second after the last keystroke, on the one save thread, so an older save never wins. */
    fun save(t: String, delayMs: Long) {
        typed?.save(t, delayMs, ::result)
    }
    DisposableEffect(path) {
        // A waiting save runs now, on the save thread; this doesn't wait for it. A refused one keeps the text.
        onDispose { TextFiles.saves.flush() }
    }
    if (unreadable) {
        TxtUnreadable(Modifier.fillMaxSize()) { attempt++ }
        return
    }
    val t = text ?: return
    val spans = remember(t) { runCatching { spansOf(t) }.getOrDefault(emptyList()) }
    val shown = styled(t, spans)
    Column(Modifier.fillMaxSize()) {
        if (notSaved) {
            TxtNotSaved(
                mine = t,
                fileNow = fileNow,
                onShowFile = { file ->
                    typed?.takeFile(file)
                    text = file
                    notSaved = false
                    fileNow = null
                },
                onReplace = { file -> typed?.replace(file, t, ::result) },
            )
        }
        Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).horizontalScroll(rememberScrollState())) {
            BasicTextField(
                value = t,
                onValueChange = {
                    text = it
                    save(it, 1000)
                },
                textStyle = TextStyle(fontFamily = FontFamily.Monospace, fontSize = InkTokens.TypeSize.code, color = ink.onSurface, textDirection = TextDirection.Ltr),
                cursorBrush = SolidColor(ink.accent),
                visualTransformation = StyledTransformation(shown),
                modifier = Modifier.widthIn(min = 360.dp).padding(Spacing.s4).testTag("txtText"),
            )
        }
    }
}

/** A text file that couldn't be opened: never an empty, editable view. [onRetry] reads it again. */
@Composable
private fun TxtUnreadable(modifier: Modifier, onRetry: () -> Unit) {
    val ink = LocalInkColors.current
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
        modifier = modifier.padding(Spacing.s6).testTag("txtUnreadable"),
    ) {
        Text(stringResource(R.string.kb_txt_unreadable), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
        InkButton(stringResource(R.string.kb_try_again), onRetry, style = InkButtonStyle.Quiet, modifier = Modifier.padding(top = Spacing.s3).testTag("txtRetry"))
    }
}

/**
 * The text on screen isn't in the file yet; it stays here, also after leaving. Copy my text puts it on the clipboard.
 * When the file changed elsewhere ([fileNow] read), the person picks: the file's text (asked first, as their typing
 * goes) or theirs over it, which is refused again if the file changed once more.
 */
@Composable
private fun TxtNotSaved(mine: String, fileNow: String?, onShowFile: (String) -> Unit, onReplace: (String) -> Unit) {
    val ink = LocalInkColors.current
    val clipboard = androidx.compose.ui.platform.LocalClipboardManager.current
    var asking by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s1).testTag("txtNotSaved")) {
        Text(
            stringResource(if (fileNow != null) R.string.kb_txt_changed else R.string.kb_not_saved),
            style = MaterialTheme.typography.bodySmall,
            color = ink.danger,
        )
        InkButtonRow {
            InkButton(
                stringResource(R.string.kb_copy_my_text),
                { clipboard.setText(androidx.compose.ui.text.AnnotatedString(mine)) },
                style = InkButtonStyle.Quiet,
                modifier = Modifier.testTag("txtCopyMine"),
            )
            if (fileNow != null) {
                InkButton(stringResource(R.string.kb_show_file_text), { asking = true }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("txtShowFile"))
                InkButton(stringResource(R.string.kb_replace_with_mine), { onReplace(fileNow) }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("txtReplace"))
            }
        }
    }
    if (asking && fileNow != null) {
        InkAlertDialog(
            onDismissRequest = { asking = false },
            text = { Text(stringResource(R.string.kb_show_file_text_ask)) },
            confirmButton = {
                InkButton(
                    stringResource(R.string.kb_show_file_text),
                    {
                        asking = false
                        onShowFile(fileNow)
                    },
                    style = InkButtonStyle.QuietDanger,
                    modifier = Modifier.testTag("txtShowFileConfirm"),
                )
            },
            dismissButton = { InkButton(stringResource(R.string.cancel), { asking = false }, style = InkButtonStyle.Quiet) },
        )
    }
}

/** A view switch for the title bar: list or text. */
@Composable
private fun ViewToggle(text: Boolean, onToggle: () -> Unit) {
    KbIconButton(
        if (text) R.drawable.ic_list else R.drawable.ic_text,
        stringResource(if (text) R.string.kb_list_view else R.string.kb_text_view),
        tag = "txtView",
        onClick = onToggle,
    )
}

// todo.txt

/**
 * todo.txt (LRN-13): open tasks by priority, with project and context filters, an input bar
 * that completes +projects and @contexts, Archive to done.txt, and the plain text.
 */
@Composable
fun TodoTxtScreen(repository: InkRepository, path: String, onBack: (() -> Unit)?, onOpenPath: (String, Int?) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    val settings = remember { KnowledgeSettings.forApp(context) }
    val snackbar = remember { SnackbarHostState() }
    var activePath by remember(path) { mutableStateOf(path) }
    var textView by remember { mutableStateOf(settings[KnowledgeSettings.TODO_VIEW] == "text") }
    var text by remember(activePath) { mutableStateOf<String?>(null) }
    var missing by remember(activePath) { mutableStateOf(false) }
    var revision by remember { mutableIntStateOf(0) }
    var project by remember { mutableStateOf<String?>(null) }
    var contextFilter by remember { mutableStateOf<String?>(null) }
    var sort by remember { mutableStateOf(TodoSort.Priority) }
    var groupBy by remember { mutableStateOf(TodoGroupBy.None) }
    var sortMenu by remember { mutableStateOf(false) }
    var groupMenu by remember { mutableStateOf(false) }
    var showDone by remember { mutableStateOf(false) }
    var choosingFile by remember { mutableStateOf(false) }
    var editing by remember { mutableStateOf<TodoTask?>(null) }
    // The edit dialog stays open with what was typed until the write worked.
    var editNotSaved by remember { mutableStateOf(false) }
    var unreadable by remember(activePath) { mutableStateOf(false) }
    var menu by remember { mutableStateOf(false) }
    val today = LocalDate.now()
    val failed = stringResource(R.string.kb_action_failed)
    LaunchedEffect(activePath, revision, repository.revision, textView) {
        if (textView && !missing) return@LaunchedEffect
        // Distinguish a certainly missing todo.txt (Create / Use another folder) from an unreadable file.
        when (val r = withContext(Dispatchers.IO) { runCatching { TextFiles.read(repository, activePath) }.getOrElse { TextFiles.Read.Unreadable(it) } }) {
            is TextFiles.Read.Text -> {
                missing = false
                unreadable = false
                text = r.text
            }
            TextFiles.Read.Missing -> {
                missing = true
                unreadable = false
                text = null
            }
            is TextFiles.Read.Unreadable -> {
                missing = false
                unreadable = true
                text = null
            }
        }
    }
    val all = remember(text) { TodoTxt.parse(text.orEmpty()) }
    val hideFuture = settings.bool(KnowledgeSettings.TODO_HIDE_FUTURE)
    val sections = remember(all, sort, groupBy, project, contextFilter, showDone, hideFuture, today) {
        TodoTxt.organize(
            tasks = all,
            sort = sort,
            groupBy = groupBy,
            project = project,
            context = contextFilter,
            showDone = showDone,
            hideFuture = hideFuture,
            today = today,
        )
    }

    /** Runs [block]; [onResult] says whether it worked. A refused write changed nothing. */
    fun change(onResult: (Boolean) -> Unit = {}, block: suspend () -> Unit) {
        scope.launch {
            val ok = runCatching { block() }.isSuccess
            onResult(ok)
            if (!ok) launch { snackbar.showSnackbar(failed) }
            repository.changed()
            revision++
            Reminders.reschedule(context)
        }
    }

    fun selectPath(newPath: String) {
        activePath = newPath
        settings.set(KnowledgeSettings.TODO_PATH, newPath)
        project = null
        contextFilter = null
        revision++
    }

    Box(modifier.fillMaxSize().background(ink.surface).testTag("todoScreen")) {
        Column(Modifier.fillMaxSize()) {
            if (onBack != null) {
                KbTopBar(LibraryPaths.fileName(activePath), stringResource(R.string.kb_todo_subtitle), onBack = onBack) {
                    if (!missing) ViewToggle(textView) { textView = !textView }
                    TodoMenu(
                        open = menu,
                        onOpen = { menu = it },
                        canArchive = !missing && !unreadable,
                        onArchive = {
                            change {
                                withContext(Dispatchers.IO) { TextFiles.requireReadable(repository, activePath) }
                                val n = repository.know { todoArchive(activePath, settings[KnowledgeSettings.TODO_DONE_PATH]) }
                                snackbar.showSnackbar(uiResources.getString(R.string.kb_archived, n))
                            }
                        },
                        onChangeFile = { choosingFile = true },
                    )
                }
                HorizontalDivider(color = ink.outline)
            } else {
                Row(Modifier.fillMaxWidth().padding(horizontal = Spacing.s2), horizontalArrangement = Arrangement.End) {
                    if (!missing) ViewToggle(textView) { textView = !textView }
                    TodoMenu(
                        open = menu,
                        onOpen = { menu = it },
                        canArchive = !missing && !unreadable,
                        onArchive = {
                            change {
                                withContext(Dispatchers.IO) { TextFiles.requireReadable(repository, activePath) }
                                val n = repository.know { todoArchive(activePath, settings[KnowledgeSettings.TODO_DONE_PATH]) }
                                snackbar.showSnackbar(uiResources.getString(R.string.kb_archived, n))
                            }
                        },
                        onChangeFile = { choosingFile = true },
                    )
                }
            }
            if (missing) {
                TodoMissingState(
                    path = activePath,
                    onCreate = {
                        change {
                            withContext(Dispatchers.IO) { TextFiles.openForEditing(repository, activePath) }
                        }
                    },
                    onUseFolder = { choosingFile = true },
                    modifier = Modifier.weight(1f).fillMaxWidth(),
                )
            } else if (textView) {
                Box(Modifier.weight(1f)) {
                    TxtTextView(repository, activePath, { KnowledgeBridge.core.todoSpans(it, today.toString()) }) { repository.changed() }
                }
            } else {
                val projects = all.flatMap { it.projects }.distinct().sorted()
                val contexts = all.flatMap { it.contexts }.distinct().sorted()
                val sortLabel = when (sort) {
                    TodoSort.Priority -> stringResource(R.string.kb_todo_sort_priority)
                    TodoSort.DueDate -> stringResource(R.string.kb_todo_sort_due)
                    TodoSort.FileOrder -> stringResource(R.string.kb_todo_sort_file)
                }
                val groupLabel = when (groupBy) {
                    TodoGroupBy.None -> stringResource(R.string.kb_todo_group_none)
                    TodoGroupBy.Priority -> stringResource(R.string.kb_todo_group_priority)
                    TodoGroupBy.Project -> stringResource(R.string.kb_todo_group_project)
                    TodoGroupBy.Context -> stringResource(R.string.kb_todo_group_context)
                    TodoGroupBy.DueDate -> stringResource(R.string.kb_todo_group_due)
                }
                Row(
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                    modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = Spacing.s4, vertical = Spacing.s2),
                ) {
                    Box {
                        KbChip(stringResource(R.string.kb_todo_sort_chip, sortLabel), selected = sort != TodoSort.Priority, tag = "todoSort") { sortMenu = true }
                        InkDropdownMenu(expanded = sortMenu, onDismissRequest = { sortMenu = false }) {
                            listOf(
                                TodoSort.Priority to R.string.kb_todo_sort_priority,
                                TodoSort.DueDate to R.string.kb_todo_sort_due,
                                TodoSort.FileOrder to R.string.kb_todo_sort_file,
                            ).forEach { (mode, res) ->
                                DropdownMenuItem(
                                    text = { Text(stringResource(res)) },
                                    trailingIcon = { if (sort == mode) Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
                                    onClick = {
                                        sortMenu = false
                                        sort = mode
                                    },
                                    modifier = Modifier.testTag("todoSort:${mode.name}"),
                                )
                            }
                        }
                    }
                    Box {
                        KbChip(stringResource(R.string.kb_todo_group_chip, groupLabel), selected = groupBy != TodoGroupBy.None, tag = "todoGroup") { groupMenu = true }
                        InkDropdownMenu(expanded = groupMenu, onDismissRequest = { groupMenu = false }) {
                            listOf(
                                TodoGroupBy.None to R.string.kb_todo_group_none,
                                TodoGroupBy.Priority to R.string.kb_todo_group_priority,
                                TodoGroupBy.Project to R.string.kb_todo_group_project,
                                TodoGroupBy.Context to R.string.kb_todo_group_context,
                                TodoGroupBy.DueDate to R.string.kb_todo_group_due,
                            ).forEach { (mode, res) ->
                                DropdownMenuItem(
                                    text = { Text(stringResource(res)) },
                                    trailingIcon = { if (groupBy == mode) Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
                                    onClick = {
                                        groupMenu = false
                                        groupBy = mode
                                    },
                                    modifier = Modifier.testTag("todoGroup:${mode.name}"),
                                )
                            }
                        }
                    }
                    projects.forEach { p -> KbChip(isolate("+$p"), selected = project == p) { project = if (project == p) null else p } }
                    contexts.forEach { c -> KbChip(isolate("@$c"), selected = contextFilter == c) { contextFilter = if (contextFilter == c) null else c } }
                    KbChip(stringResource(R.string.kb_show_done), selected = showDone) { showDone = !showDone }
                }
                if (unreadable) {
                    TxtUnreadable(Modifier.weight(1f).fillMaxWidth()) { revision++ }
                } else if (text != null && sections.isEmpty()) {
                    KbEmpty(stringResource(R.string.kb_todo_empty), stringResource(R.string.kb_todo_empty_body), Modifier.weight(1f))
                } else {
                    LazyColumn(Modifier.weight(1f).testTag("todoList")) {
                        sections.forEach { section ->
                            if (groupBy != TodoGroupBy.None) {
                                item(key = "header:${section.key}") {
                                    val headerTitle = section.key.ifEmpty {
                                        when (groupBy) {
                                            TodoGroupBy.Priority -> stringResource(R.string.kb_todo_no_priority)
                                            TodoGroupBy.Project -> stringResource(R.string.kb_todo_no_project)
                                            TodoGroupBy.Context -> stringResource(R.string.kb_todo_no_context)
                                            TodoGroupBy.DueDate -> stringResource(R.string.kb_todo_no_due)
                                            TodoGroupBy.None -> ""
                                        }
                                    }
                                    KbSectionHeader(headerTitle, section.tasks.size)
                                }
                            }
                            items(section.tasks, key = { "${section.key}:${it.line}:${it.raw}" }) { task ->
                                TodoRow(
                                    task = task,
                                    today = today,
                                    onToggle = {
                                        change {
                                            if (task.done) {
                                                // Reopening: the line loses its "x" and completion date.
                                                withContext(Dispatchers.IO) { TextFiles.setLine(repository, activePath, task.line, task.raw, task.raw.removePrefix("x ").replace(Regex("^\\d{4}-\\d{2}-\\d{2} "), "")) }
                                            } else {
                                                repository.know { todoComplete(activePath, task.line) }
                                            }
                                        }
                                    },
                                    onEdit = { editing = task },
                                )
                                HorizontalDivider(color = TaskRowTokens.divider(ink))
                            }
                        }
                    }
                }
                // Only on a file that was read, or that is certainly not there yet: never one that couldn't be read.
                TodoInputBar(projects, contexts, enabled = text != null && !unreadable) { line, done ->
                    change(onResult = done) {
                        withContext(Dispatchers.IO) { TextFiles.requireReadable(repository, activePath) }
                        repository.know { todoAdd(activePath, line) }
                    }
                }
            }
        }
        SnackbarHost(snackbar, Modifier.align(Alignment.BottomCenter).padding(bottom = 72.dp))
    }
    if (choosingFile) {
        TodoFilePickerDialog(
            repository = repository,
            initialFolder = LibraryPaths.parentOf(activePath),
            onDismiss = { choosingFile = false },
            onSelectPath = { chosen ->
                choosingFile = false
                selectPath(chosen)
            },
        )
    }
    editing?.let { task ->
        // The dialog closes only after the write worked; a refused one keeps what was typed, marked "Not saved".
        fun closeIfSaved(ok: Boolean) {
            if (ok) {
                editing = null
                editNotSaved = false
            } else {
                editNotSaved = true
            }
        }
        LineEditDialog(
            title = stringResource(R.string.kb_edit_task),
            initial = task.raw,
            line = task.line,
            notSaved = editNotSaved,
            onDismiss = {
                editing = null
                editNotSaved = false
            },
            onDelete = { at, from ->
                change(onResult = ::closeIfSaved) { withContext(Dispatchers.IO) { TextFiles.setLine(repository, activePath, at, from, null) } }
            },
            onSave = { at, from, line ->
                change(onResult = ::closeIfSaved) { withContext(Dispatchers.IO) { TextFiles.setLine(repository, activePath, at, from, line) } }
            },
            reload = { at, from -> withContext(Dispatchers.IO) { TextFiles.locateLine(repository, activePath, at, from) } },
        )
    }
}

/** Empty state when no todo.txt exists at [path] yet (`9:todotxt-create`). */
@Composable
private fun TodoMissingState(
    path: String,
    onCreate: () -> Unit,
    onUseFolder: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
        modifier = modifier.padding(Spacing.s6).testTag("todoMissing"),
    ) {
        Text(stringResource(R.string.kb_todo_missing), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
        Text(
            stringResource(R.string.kb_todo_missing_body, path),
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(top = Spacing.s2, bottom = Spacing.s4),
        )
        InkButtonRow {
            InkButton(
                stringResource(R.string.kb_create_todo),
                onCreate,
                style = InkButtonStyle.Primary,
                modifier = Modifier.testTag("todoCreate"),
            )
            InkButton(
                stringResource(R.string.kb_use_another_folder),
                onUseFolder,
                style = InkButtonStyle.Secondary,
                modifier = Modifier.testTag("todoUseFolder"),
            )
        }
    }
}

/** Library folder and .txt file picker for `Change file…` and `Use another folder`. */
@Composable
private fun TodoFilePickerDialog(
    repository: InkRepository,
    initialFolder: String,
    onDismiss: () -> Unit,
    onSelectPath: (String) -> Unit,
) {
    val ink = LocalInkColors.current
    var folder by remember(initialFolder) { mutableStateOf(initialFolder) }
    var items by remember { mutableStateOf<List<LibraryItem>>(emptyList()) }

    LaunchedEffect(folder) {
        items = withContext(Dispatchers.IO) {
            runCatching { repository.io { listFolder(folder, SortOrder.Default) } }.getOrDefault(emptyList())
                .filter { !it.name.startsWith(".") && (it.kind == ItemKind.Folder || it.path.endsWith(".txt", ignoreCase = true)) }
        }
    }

    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Text(folder.ifEmpty { stringResource(R.string.kb_all_notes) })
        },
        text = {
            Column(
                verticalArrangement = Arrangement.spacedBy(Spacing.s1),
                modifier = Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).testTag("todoFilePicker"),
            ) {
                if (folder.isNotEmpty()) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable(role = Role.Button) { folder = LibraryPaths.parentOf(folder) }
                            .padding(vertical = Spacing.s2),
                    ) {
                        Icon(painterResource(R.drawable.ic_chevron_left), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
                        Text(stringResource(R.string.kb_parent_folder), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
                    }
                }
                for (item in items) {
                    val isFolder = item.kind == ItemKind.Folder
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable(role = Role.Button) {
                                if (isFolder) folder = item.path else onSelectPath(item.path)
                            }
                            .padding(vertical = Spacing.s2),
                    ) {
                        Icon(
                            painterResource(if (isFolder) R.drawable.ic_folder else R.drawable.ic_text),
                            contentDescription = null,
                            tint = if (isFolder) ink.onSurfaceMuted else ink.accent,
                            modifier = Modifier.size(18.dp),
                        )
                        Text(item.name, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
                    }
                }
            }
        },
        confirmButton = {
            InkButton(
                stringResource(R.string.kb_use_this_folder),
                { onSelectPath(TodoTxt.pathInFolder(folder)) },
                style = InkButtonStyle.Primary,
                modifier = Modifier.testTag("todoUseThisFolder"),
            )
        },
        dismissButton = {
            InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet)
        },
    )
}

@Composable
private fun TodoMenu(
    open: Boolean,
    onOpen: (Boolean) -> Unit,
    canArchive: Boolean,
    onArchive: () -> Unit,
    onChangeFile: () -> Unit,
) {
    Box {
        KbIconButton(R.drawable.ic_more, stringResource(R.string.more), tag = "todoMenu") { onOpen(true) }
        InkDropdownMenu(expanded = open, onDismissRequest = { onOpen(false) }) {
            DropdownMenuItem(
                text = { Text(stringResource(R.string.kb_change_file)) },
                onClick = {
                    onOpen(false)
                    onChangeFile()
                },
                modifier = Modifier.testTag("todoChangeFile"),
            )
            if (canArchive) {
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.kb_archive_done)) },
                    onClick = {
                        onOpen(false)
                        onArchive()
                    },
                    modifier = Modifier.testTag("todoArchive"),
                )
            }
        }
    }
}

@Composable
private fun TodoRow(task: TodoTask, today: LocalDate, onToggle: () -> Unit, onEdit: () -> Unit) {
    val ink = LocalInkColors.current
    val spans = remember(task.title) { runCatching { KnowledgeBridge.core.todoSpans(task.title, today.toString()) }.getOrDefault(emptyList()) }
    val title = styled(task.title, spans)
    val overdue = !task.done && task.due != null && task.due!! < today.toString()
    val state = stringResource(if (task.done) R.string.kb_task_done else R.string.kb_task_open)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onEdit)
            .padding(horizontal = Spacing.s3, vertical = Spacing.s1),
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(44.dp)
                .clickable(role = Role.Checkbox, onClick = onToggle)
                .semantics {
                    contentDescription = task.body
                    stateDescription = state
                },
        ) {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(22.dp)
                    .background(if (task.done) ink.accent else Color.Transparent, CircleShape)
                    .border(2.dp, if (task.done) ink.accent else ink.outlineStrong, CircleShape),
            ) {
                if (task.done) Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.onAccent, modifier = Modifier.size(14.dp))
            }
        }
        task.priority?.let { p ->
            Text(
                "($p)",
                style = MaterialTheme.typography.labelLarge,
                color = if (p == 'A') ink.danger else if (p == 'B') ink.warning else ink.accent,
            )
        }
        Column(Modifier.weight(1f)) {
            Text(
                title,
                style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont),
                color = if (task.done) ink.onSurfaceMuted else ink.onSurface,
                textDecoration = if (task.done) TextDecoration.LineThrough else null,
            )
            task.due?.let {
                Text(
                    stringResource(R.string.kb_natural_due, it),
                    style = MaterialTheme.typography.bodySmall,
                    color = if (overdue) ink.danger else ink.onSurfaceMuted,
                )
            }
        }
    }
}

/** The bar that adds a line to todo.txt, completing +projects and @contexts. */
@Composable
private fun TodoInputBar(projects: List<String>, contexts: List<String>, enabled: Boolean = true, onAdd: (String, (Boolean) -> Unit) -> Unit) {
    val ink = LocalInkColors.current
    var input by remember { mutableStateOf("") }
    val word = input.substringAfterLast(' ')
    val suggestions = when {
        word.startsWith("+") -> projects.filter { it.startsWith(word.drop(1), ignoreCase = true) && it != word.drop(1) }.map { "+$it" }
        word.startsWith("@") -> contexts.filter { it.startsWith(word.drop(1), ignoreCase = true) && it != word.drop(1) }.map { "@$it" }
        else -> emptyList()
    }.take(8)
    // What was typed stays until the task was added; a failed add keeps it for another try.
    fun add() {
        val line = input.trim()
        if (line.isEmpty() || !enabled) return
        onAdd(line) { ok -> if (ok && input.trim() == line) input = "" }
    }
    Surface(color = ink.surfaceRaised, modifier = Modifier.fillMaxWidth().imePadding()) {
        Column {
            HorizontalDivider(color = ink.outline)
            if (suggestions.isNotEmpty()) {
                Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = Spacing.s3, vertical = Spacing.s1), horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    suggestions.forEach { s ->
                        KbChip(isolate(s)) { input = input.dropLast(word.length) + s + " " }
                    }
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = Spacing.s3, vertical = Spacing.s2)) {
                InkTextField(input, { input = it }, stringResource(R.string.kb_todo_input), modifier = Modifier.weight(1f).testTag("todoInput"), showLabel = false, keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done), keyboardActions = KeyboardActions(onDone = { add() }))
                KbIconButton(R.drawable.ic_plus, stringResource(R.string.kb_add_task), enabled = enabled && input.isNotBlank(), tag = "todoAdd") { add() }
            }
        }
    }
}

/**
 * Edits one raw line ([initial], at [line]) of a .txt file. When [notSaved], the last Done or Delete was refused: the
 * typed text stays, with Copy my text and Show the file's line. That finds the line again by its exact text
 * ([reload]); when it can't be found for certain, it says so, and only Copy is left. Done then tries again on the line
 * found. Cancel asks once before it throws the text away. [onSave] and [onDelete] get the line's place and text.
 */
@Composable
internal fun LineEditDialog(
    title: String,
    initial: String,
    line: Int,
    onDismiss: () -> Unit,
    onDelete: ((Int, String) -> Unit)?,
    onSave: (Int, String, String) -> Unit,
    notSaved: Boolean = false,
    reload: (suspend (Int, String) -> Int?)? = null,
) {
    val ink = LocalInkColors.current
    val clipboard = androidx.compose.ui.platform.LocalClipboardManager.current
    val scope = rememberCoroutineScope()
    var text by remember { mutableStateOf(initial) }
    // The line this edit is made from, and where it is: as first shown, or as found again by Show the file's line.
    val base = initial
    var at by remember { mutableStateOf(line) }
    var fileShown by remember { mutableStateOf(false) }
    var gone by remember { mutableStateOf(false) }
    var discardAsked by remember { mutableStateOf(false) }
    val dismiss: () -> Unit = {
        if (notSaved && text != base && !discardAsked) {
            discardAsked = true
        } else {
            onDismiss()
        }
    }
    InkAlertDialog(
        onDismissRequest = dismiss,
        title = { Text(title) },
        text = {
            Column {
                InkTextField(
                    text,
                    { text = it.replace("\n", " ") },
                    title,
                    modifier = Modifier.fillMaxWidth().testTag("lineEdit"),
                    showLabel = false,
                    textStyle = TextStyle(fontFamily = FontFamily.Monospace, textDirection = TextDirection.Ltr),
                )
                if (notSaved) {
                    Text(
                        stringResource(
                            when {
                                discardAsked -> R.string.kb_discard_typed
                                gone -> R.string.kb_line_gone
                                else -> R.string.kb_not_saved
                            },
                        ),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.danger,
                        modifier = Modifier.padding(top = Spacing.s2).testTag("lineNotSaved"),
                    )
                    if (fileShown) {
                        Text(stringResource(R.string.kb_file_line_now), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, modifier = Modifier.padding(top = Spacing.s2))
                        Text(
                            base,
                            style = TextStyle(fontFamily = FontFamily.Monospace, textDirection = TextDirection.Ltr),
                            color = ink.onSurface,
                            modifier = Modifier.testTag("lineInFile"),
                        )
                    }
                    InkButtonRow(Modifier.padding(top = Spacing.s2)) {
                        InkButton(
                            stringResource(R.string.kb_copy_my_text),
                            { clipboard.setText(androidx.compose.ui.text.AnnotatedString(text)) },
                            style = InkButtonStyle.Quiet,
                            modifier = Modifier.testTag("lineCopyMine"),
                        )
                        if (reload != null) {
                            InkButton(
                                stringResource(R.string.kb_show_file_line),
                                {
                                    scope.launch {
                                        val found = runCatching { reload(at, base) }.getOrNull()
                                        gone = found == null
                                        fileShown = found != null
                                        if (found != null) at = found
                                    }
                                },
                                style = InkButtonStyle.Quiet,
                                modifier = Modifier.testTag("lineShowFile"),
                            )
                        }
                    }
                }
            }
        },
        confirmButton = {
            InkButton(
                stringResource(if (notSaved) R.string.kb_try_again else R.string.done),
                { onSave(at, base, text) },
                enabled = !gone,
                style = InkButtonStyle.Quiet,
                modifier = Modifier.testTag("lineSave"),
            )
        },
        dismissButton = {
            Row {
                if (onDelete != null) InkButton(stringResource(R.string.delete), { onDelete(at, base) }, enabled = !gone, style = InkButtonStyle.Quiet)
                InkButton(stringResource(R.string.cancel), dismiss, style = InkButtonStyle.Quiet)
            }
        },
    )
}

// calendar.txt

/**
 * calendar.txt (LRN-14): one line per day. A list from last week on, a week, or a month, with
 * an input bar that adds to the chosen day, "Add the days of a year", and "Sort and merge".
 */
@Composable
fun CalendarTxtScreen(repository: InkRepository, path: String, onBack: (() -> Unit)?, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val settings = remember { KnowledgeSettings.forApp(context) }
    val locale = LocalConfiguration.current.locales[0]
    val snackbar = remember { SnackbarHostState() }
    val today = LocalDate.now()
    var view by remember { mutableStateOf(settings[KnowledgeSettings.CALENDAR_VIEW]) }
    var anchor by remember { mutableStateOf(today) }
    var days by remember { mutableStateOf<List<CalendarDay>?>(null) }
    var revision by remember { mutableIntStateOf(0) }
    var needsSort by remember { mutableStateOf(false) }
    var editing by remember { mutableStateOf<CalendarDay?>(null) }
    var editNotSaved by remember { mutableStateOf(false) }
    var picked by remember { mutableStateOf(today) }
    var pickJumpDate by remember { mutableStateOf(false) }
    var menu by remember { mutableStateOf(false) }
    val failed = stringResource(R.string.kb_action_failed)
    val firstDay = WeekFields.of(locale).firstDayOfWeek
    val range = when (view) {
        "week" -> anchor.with(java.time.temporal.TemporalAdjusters.previousOrSame(firstDay)).let { it to it.plusDays(6) }
        "month" -> YearMonth.from(anchor).let { it.atDay(1) to it.atEndOfMonth() }
        else -> anchor.minusDays(7) to anchor.plusDays(90)
    }
    LaunchedEffect(path, range, revision, repository.revision, view) {
        if (view == "text") return@LaunchedEffect
        val (from, to) = range
        // Read first: it applies the core's queued edits to the open file (TextFiles.catchUp), so
        // the days below are not from before the last change.
        needsSort = withContext(Dispatchers.IO) {
            runCatching { TextFiles.textOrNull(repository, path)?.let { CalendarTxt.needsSort(it) } ?: false }.getOrDefault(false)
        }
        days = runCatching { repository.know { calendarDays(path, from.toString(), to.toString()) } }.getOrDefault(emptyList())
    }
    /** Runs [block]; [onResult] says whether it worked. A refused write changed nothing. */
    fun change(onResult: (Boolean) -> Unit = {}, block: suspend () -> Unit) {
        scope.launch {
            val ok = runCatching { block() }.isSuccess
            onResult(ok)
            if (!ok) launch { snackbar.showSnackbar(failed) }
            repository.changed()
            revision++
            Reminders.reschedule(context)
        }
    }
    val actions: @Composable () -> Unit = {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box {
                KbIconButton(R.drawable.ic_more, stringResource(R.string.more), tag = "calendarMenu") { menu = true }
                InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.kb_go_to_today)) },
                        onClick = {
                            menu = false
                            anchor = today
                            picked = today
                            if (view == "text") view = "month"
                        },
                        modifier = Modifier.testTag("calendarGoToToday"),
                    )
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.kb_go_to_date)) },
                        onClick = {
                            menu = false
                            pickJumpDate = true
                        },
                        modifier = Modifier.testTag("calendarGoToDate"),
                    )
                    HorizontalDivider()
                    // T8 (Ali 2026-11-27): List, Week and Month are the segments; the file as text stays a More item.
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.kb_text_view)) },
                        trailingIcon = { if (view == "text") Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
                        onClick = {
                            menu = false
                            view = if (view == "text") "list" else "text"
                        },
                        modifier = Modifier.testTag("calendarTextView"),
                    )
                    HorizontalDivider()
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.kb_generate_year, anchor.year)) },
                        onClick = {
                            menu = false
                            change { withContext(Dispatchers.IO) { TextFiles.requireReadable(repository, path) }; repository.know { calendarGenerateYear(path, anchor.year) } }
                        },
                    )
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.kb_sort_merge)) },
                        onClick = {
                            menu = false
                            change { withContext(Dispatchers.IO) { TextFiles.requireReadable(repository, path) }; repository.know { calendarSortMerge(path) } }
                        },
                    )
                }
            }
        }
    }

    Box(modifier.fillMaxSize().background(ink.surface).testTag("calendarScreen")) {
        Column(Modifier.fillMaxSize()) {
            if (onBack != null) {
                KbTopBar(LibraryPaths.fileName(path), stringResource(R.string.kb_calendar_subtitle), onBack = onBack) { actions() }
                HorizontalDivider(color = ink.outline)
            } else {
                Row(Modifier.fillMaxWidth().padding(horizontal = Spacing.s2), horizontalArrangement = Arrangement.End) { actions() }
            }
            if (view != "text") {
                val views = listOf("list", "week", "month")
                org.inkstead.inkdesign.InkSegmented(
                    options = listOf(stringResource(R.string.kb_list_view), stringResource(R.string.kb_week_view), stringResource(R.string.kb_month_view)),
                    selected = views.indexOf(view).coerceAtLeast(0),
                    onSelect = { view = views[it] },
                    modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
                    tags = views.map { "calView-$it" },
                )
            }
            if (needsSort && view != "text") {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.fillMaxWidth().background(ink.warningContainer).padding(horizontal = Spacing.s4, vertical = Spacing.s2),
                ) {
                    Text(stringResource(R.string.kb_calendar_unsorted), style = MaterialTheme.typography.bodySmall, color = ink.onSurface, modifier = Modifier.weight(1f))
                    InkButton(stringResource(R.string.kb_sort_merge), { change { withContext(Dispatchers.IO) { TextFiles.requireReadable(repository, path) }; repository.know { calendarSortMerge(path) } } }, style = InkButtonStyle.Quiet)
                }
            }
            if (view == "week" || view == "month") {
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = Spacing.s2)) {
                    val label = if (view == "month") {
                        anchor.format(DateTimeFormatter.ofPattern("LLLL yyyy", locale))
                    } else {
                        range.first.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(locale)) + " – " +
                            range.second.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(locale))
                    }
                    Text(label, style = MaterialTheme.typography.titleSmall, color = ink.onSurface, modifier = Modifier.weight(1f).padding(start = Spacing.s2))
                    KbIconButton(R.drawable.ic_chevron_left, stringResource(if (view == "month") R.string.kb_previous_month else R.string.kb_previous_week)) { anchor = if (view == "month") anchor.minusMonths(1) else anchor.minusWeeks(1) }
                    KbChip(stringResource(R.string.kb_today), tag = "calendarTodayChip") { anchor = today; picked = today }
                    KbIconButton(R.drawable.ic_kb_calendar, stringResource(R.string.kb_go_to_date), tag = "calendarPickDateBar") { pickJumpDate = true }
                    KbIconButton(R.drawable.ic_chevron_right, stringResource(if (view == "month") R.string.kb_next_month else R.string.kb_next_week)) { anchor = if (view == "month") anchor.plusMonths(1) else anchor.plusWeeks(1) }
                }
            }
            Box(Modifier.weight(1f)) {
                val list = days
                when {
                    view == "text" -> TxtTextView(repository, path, { KnowledgeBridge.core.calendarSpans(it, today.toString()) }) { repository.changed() }
                    list == null -> Unit
                    view == "month" -> Column(Modifier.verticalScroll(rememberScrollState()).padding(Spacing.s3)) {
                        val marked = list.filter { it.items.isNotEmpty() }.mapNotNull { runCatching { LocalDate.parse(it.date) }.getOrNull() }.toSet()
                        MonthGrid(YearMonth.from(anchor), firstDay, locale, selected = picked, today = today, marked = marked, onPick = { picked = it }, modifier = Modifier.widthIn(max = 480.dp))
                        val day = list.firstOrNull { it.date == picked.toString() }
                        DayBlock(picked, day, today, locale, settings.bool(KnowledgeSettings.CALENDAR_HIJRI)) { if (day != null) editing = day }
                    }
                    list.isEmpty() -> KbEmpty(
                        stringResource(R.string.kb_calendar_empty),
                        stringResource(R.string.kb_calendar_empty_body),
                        action = stringResource(R.string.kb_generate_year, today.year),
                        onAction = { change { withContext(Dispatchers.IO) { TextFiles.requireReadable(repository, path) }; repository.know { calendarGenerateYear(path, today.year) } } },
                    )
                    else -> LazyColumn(Modifier.fillMaxSize().testTag("calendarList")) {
                        val shownDays = if (view == "week") list else list.filter { it.items.isNotEmpty() || it.date == today.toString() }
                        items(shownDays, key = { it.date + ":" + it.line }) { d ->
                            val date = runCatching { LocalDate.parse(d.date) }.getOrNull() ?: return@items
                            DayBlock(date, d, today, locale, settings.bool(KnowledgeSettings.CALENDAR_HIJRI)) {
                                picked = date
                                editing = d
                            }
                        }
                    }
                }
            }
            if (view != "text") {
                CalendarInputBar(picked, today, locale, onPick = { picked = it }) { text ->
                    change {
                        withContext(Dispatchers.IO) { TextFiles.requireReadable(repository, path) }
                        repository.know { calendarAdd(path, picked.toString(), text) }
                    }
                }
            }
        }
        SnackbarHost(snackbar, Modifier.align(Alignment.BottomCenter).padding(bottom = 72.dp))
    }
    if (pickJumpDate) {
        var jumpMonth by remember(anchor) { mutableStateOf(YearMonth.from(anchor)) }
        InkAlertDialog(
            onDismissRequest = { pickJumpDate = false },
            title = {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(jumpMonth.atDay(1).format(DateTimeFormatter.ofPattern("LLLL yyyy", locale)), modifier = Modifier.weight(1f))
                    KbIconButton(R.drawable.ic_chevron_left, stringResource(R.string.kb_previous_month)) { jumpMonth = jumpMonth.minusMonths(1) }
                    KbIconButton(R.drawable.ic_chevron_right, stringResource(R.string.kb_next_month)) { jumpMonth = jumpMonth.plusMonths(1) }
                }
            },
            text = {
                MonthGrid(
                    month = jumpMonth,
                    firstDay = firstDay,
                    locale = locale,
                    selected = picked,
                    today = today,
                    marked = emptySet(),
                    onPick = { chosen ->
                        anchor = chosen
                        picked = chosen
                        if (view == "text") view = "month"
                        pickJumpDate = false
                    },
                )
            },
            confirmButton = {
                InkButton(
                    stringResource(R.string.kb_go_to_today),
                    {
                        anchor = today
                        picked = today
                        if (view == "text") view = "month"
                        pickJumpDate = false
                    },
                    style = InkButtonStyle.Quiet,
                    modifier = Modifier.testTag("calendarJumpToday"),
                )
            },
            dismissButton = {
                InkButton(stringResource(R.string.cancel), { pickJumpDate = false }, style = InkButtonStyle.Quiet)
            },
        )
    }
    editing?.let { day ->
        val raw = remember(day) { mutableStateOf<String?>(null) }
        LaunchedEffect(day) {
            raw.value = withContext(Dispatchers.IO) {
                runCatching { TextFiles.textOrNull(repository, path)?.split('\n')?.getOrNull(day.line) }.getOrNull()
            }
        }
        raw.value?.let { line ->
            LineEditDialog(
                title = stringResource(R.string.kb_edit_day),
                initial = line,
                line = day.line,
                notSaved = editNotSaved,
                onDismiss = {
                    editing = null
                    editNotSaved = false
                },
                onDelete = null,
                onSave = { at, from, newLine ->
                    // Closes only after the write worked; a refused one keeps what was typed.
                    change(onResult = { ok ->
                        if (ok) {
                            editing = null
                            editNotSaved = false
                        } else {
                            editNotSaved = true
                        }
                    }) { withContext(Dispatchers.IO) { TextFiles.setLine(repository, path, at, from, newLine) } }
                },
                reload = { at, from -> withContext(Dispatchers.IO) { TextFiles.locateLine(repository, path, at, from) } },
            )
        }
    }
}

@Composable
private fun DayBlock(date: LocalDate, day: CalendarDay?, today: LocalDate, locale: Locale, hijri: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val isToday = date == today
    val weekend = date.dayOfWeek.value >= 6
    Column(
        Modifier
            .fillMaxWidth()
            .then(if (isToday) Modifier.drawBehind { drawRect(CalendarTokens.todayRing(ink), alpha = 0.12f) } else Modifier)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s2),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            Text(
                date.format(DateTimeFormatter.ofPattern("EEE d MMM", locale)),
                style = MaterialTheme.typography.titleSmall,
                color = if (isToday) ink.accent else if (weekend) ink.onSurfaceMuted else ink.onSurface,
                modifier = Modifier.semantics { heading() },
            )
            day?.week?.let { Text(it, style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted) }
            if (hijri) day?.hijri?.let { Text(it, style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted) }
        }
        val items = day?.items.orEmpty()
        if (items.isEmpty()) {
            Text("–", style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        items.forEach { item ->
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.padding(top = 2.dp)) {
                val time = listOfNotNull(item.start, item.end).joinToString("–")
                if (time.isNotEmpty()) Text(time, style = MaterialTheme.typography.labelLarge, color = ink.accent, modifier = Modifier.widthIn(min = 88.dp))
                Column(Modifier.weight(1f)) {
                    Text(item.text, style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont), color = ink.onSurface)
                    val extra = listOfNotNull(item.place?.let { "@$it" }) + item.projects.map { "+$it" } + item.tags.map { "#$it" }
                    if (extra.isNotEmpty()) Text(isolate(extra.joinToString(" ")), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                }
            }
        }
    }
    HorizontalDivider(color = TaskRowTokens.divider(ink))
}

@Composable
private fun CalendarInputBar(picked: LocalDate, today: LocalDate, locale: Locale, onPick: (LocalDate) -> Unit, onAdd: (String) -> Unit) {
    val ink = LocalInkColors.current
    var input by remember { mutableStateOf("") }
    var pickDate by remember { mutableStateOf(false) }
    fun add() {
        if (input.isNotBlank()) onAdd(input.trim())
        input = ""
    }
    Surface(color = ink.surfaceRaised, modifier = Modifier.fillMaxWidth().imePadding()) {
        Column {
            HorizontalDivider(color = ink.outline)
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.padding(horizontal = Spacing.s3, vertical = Spacing.s2)) {
                KbChip(
                    if (picked == today) stringResource(R.string.kb_today) else picked.format(DateTimeFormatter.ofPattern("EEE d MMM", locale)),
                    icon = R.drawable.ic_kb_calendar,
                    tag = "calendarDate",
                ) { pickDate = true }
                InkTextField(input, { input = it }, stringResource(R.string.kb_calendar_input), modifier = Modifier.weight(1f).testTag("calendarInput"), showLabel = false, keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done), keyboardActions = KeyboardActions(onDone = { add() }))
                KbIconButton(R.drawable.ic_plus, stringResource(R.string.kb_add_entry), enabled = input.isNotBlank(), tag = "calendarAdd") { add() }
            }
        }
    }
    if (pickDate) {
        var month by remember { mutableStateOf(YearMonth.from(picked)) }
        InkAlertDialog(
            onDismissRequest = { pickDate = false },
            title = {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(month.atDay(1).format(DateTimeFormatter.ofPattern("LLLL yyyy", locale)), modifier = Modifier.weight(1f))
                    KbIconButton(R.drawable.ic_chevron_left, stringResource(R.string.kb_previous_month)) { month = month.minusMonths(1) }
                    KbIconButton(R.drawable.ic_chevron_right, stringResource(R.string.kb_next_month)) { month = month.plusMonths(1) }
                }
            },
            text = {
                MonthGrid(month, WeekFields.of(locale).firstDayOfWeek, locale, selected = picked, today = today, marked = emptySet(), onPick = {
                    onPick(it)
                    pickDate = false
                })
            },
            confirmButton = { InkButton(stringResource(R.string.close), { pickDate = false }, style = InkButtonStyle.Quiet) },
        )
    }
}
