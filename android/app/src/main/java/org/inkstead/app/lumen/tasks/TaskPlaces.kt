// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import java.text.NumberFormat
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.KbIconButton
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.knowledge.isolate
import org.inkstead.app.lumen.library.lumenSegment
import org.inkstead.app.tasks.TaskFilters
import org.inkstead.app.tasks.TaskGroups
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkFilterChip
import org.inkstead.inkdesign.bleedHorizontal
import org.inkstead.inkdesign.lumen.tasks.TaskColors
import org.inkstead.inkdesign.lumen.tasks.TaskFilterChip

@Composable
internal fun TaskListBar(subtitle: String?, onBack: () -> Unit, onSearch: () -> Unit, actions: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    Row(Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(horizontal = 4.dp).testTag("taskListBar"),
        verticalAlignment = Alignment.CenterVertically) {
        KbIconButton(R.drawable.ic_back, stringResource(R.string.back), tag = "taskListBack", onClick = onBack)
        Column(Modifier.weight(1f).padding(horizontal = 8.dp)) {
            Text(stringResource(R.string.tasks), Modifier.semantics { heading() }, style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
            if (subtitle != null) Text(subtitle, Modifier.testTag("tasksSubtitle"),
                style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted,
                maxLines = 2, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
        }
        actions()
        KbIconButton(R.drawable.ic_search, stringResource(R.string.search), tag = "tasksSearch", onClick = onSearch)
    }
}

@Composable
internal fun TaskListHeading(
    title: String, count: Int, state: String, folded: Boolean, accent: Color?, onToggle: () -> Unit,
    trailing: @Composable () -> Unit,
) {
    val ink = LocalInkColors.current
    val number = NumberFormat.getIntegerInstance(LocalConfiguration.current.locales[0]).format(count)
    FlowRow(Modifier.fillMaxWidth().padding(top = 4.dp, bottom = 4.dp),
        horizontalArrangement = Arrangement.SpaceBetween, itemVerticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.heightIn(min = 48.dp).clickable(role = Role.Button, onClick = onToggle)
            .semantics(mergeDescendants = true) { heading(); stateDescription = "$state, $number" },
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(title, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, color = accent ?: ink.onSurface)
            if (folded) Icon(painterResource(R.drawable.ic_chevron_right), null, Modifier.size(20.dp), tint = ink.onSurfaceMuted)
        }
        trailing()
    }
}

@Composable
internal fun TaskScope.label(): String? = when (shortcut) {
    TaskShortcut.Reminders -> stringResource(R.string.lumen_tasks_reminders)
    is TaskShortcut.Day -> shortcut.date.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)
        .withLocale(LocalConfiguration.current.locales[0]))
    null -> summary?.let { stringResource(it.label) }
}

@Composable
internal fun TaskListChips(tasks: List<TaskItem>, today: LocalDate, scope: TaskScope, select: (TaskScope) -> Unit) {
    val counts = remember(tasks, today) { taskCounts(tasks, today) }
    val numbers = NumberFormat.getIntegerInstance(LocalConfiguration.current.locales[0])
    var week by rememberSaveable(scope.key) { mutableStateOf(false) }
    val selectedIndex = scope.summary?.ordinal ?: 0
    val scroll = rememberLazyListState()
    LaunchedEffect(scope.key) {
        val layout = scroll.layoutInfo
        val chip = layout.visibleItemsInfo.firstOrNull { it.index == selectedIndex }
        if (chip == null || chip.offset < 0 || chip.offset + chip.size > layout.viewportEndOffset) {
            // The parent list may still be measuring this row during subcomposition.
            scroll.requestScrollToItem(selectedIndex)
        }
    }
    LazyRow(
        Modifier.bleedHorizontal(16.dp).fillMaxWidth().testTag("taskScopes"),
        state = scroll,
        contentPadding = PaddingValues(horizontal = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        if (scope.shortcut != null) item("shortcut") {
            InkFilterChip(scope.label().orEmpty(), true, { select(TaskScope(TaskSummary.All)) },
                count = numbers.format(tasks.count { scope.shortcut.includes(it) }), soft = true, modifier = Modifier.testTag("taskActiveShortcut"))
        }
        for (tile in TaskSummary.entries) item(tile.name) {
            val label = stringResource(tile.label) + " " + numbers.format(counts.getValue(tile))
            TaskFilterChip(label, painterResource(tile.icon), scope.summary == tile, { select(TaskScope(tile)) },
                modifier = Modifier.testTag("taskChip${tile.name}"))
        }
    }
    if (scope.summary == TaskSummary.Upcoming || scope.shortcut is TaskShortcut.Day) {
        InkFilterChip(stringResource(R.string.lumen_tasks_week), week, { week = it }, Modifier.testTag("taskWeekToggle"), soft = true)
        if (week) TaskWeek(today, tasks, scope.shortcut) {
            week = false
            select(TaskScope(shortcut = it))
        }
    }
}

@Composable
internal fun TaskNotice(onSettings: () -> Unit, onClose: () -> Unit) {
    val colors = TaskColors.current()
    val message = stringResource(R.string.lumen_tasks_muted_notice)
    val action: @Composable () -> Unit = {
        InkButton(stringResource(R.string.lumen_tasks_turn_on), onSettings, style = InkButtonStyle.Quiet,
            modifier = Modifier.testTag("openNotificationSettings"))
    }
    BoxWithConstraints(Modifier.fillMaxWidth().padding(top = 4.dp).background(colors.notice, RoundedCornerShape(16.dp))
        .padding(start = 16.dp, end = 4.dp, top = 4.dp, bottom = 4.dp).testTag("notificationsOff")) {
        val stacked = maxWidth < 308.dp * LocalDensity.current.fontScale
        Column {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(painterResource(R.drawable.ic_kb_bell_off), null, Modifier.size(22.dp), tint = colors.onNotice)
                Text(message, Modifier.weight(1f).padding(start = 12.dp), style = MaterialTheme.typography.bodyMedium, color = colors.onNotice)
                if (!stacked) action()
                KbIconButton(R.drawable.ic_close, stringResource(R.string.close), tag = "closeNotificationsOff", onClick = onClose)
            }
            if (stacked) Box(Modifier.align(Alignment.End)) { action() }
        }
    }
}

internal fun LazyListScope.taskShortcuts(
    views: List<TaskGroups.SavedView>, counts: Map<String, Int>, viewIcon: (String) -> Int,
    todo: String, calendar: String, todoCount: Int, calendarCount: Int?, reminders: Int,
    onView: (TaskGroups.SavedView) -> Unit, onTodo: () -> Unit, onCalendar: () -> Unit, onReminders: () -> Unit,
) {
    if (views.isNotEmpty()) {
        item("views") { ShortcutHeading(R.string.kb_saved_views) }
        itemsIndexed(views, key = { _, view -> "saved:${view.name}" }) { index, view ->
            val filter = view.filter
            val details = listOfNotNull(TaskScope.from(view.scope).label(), filter.query.takeIf { it.isNotBlank() }) +
                TaskFilters.pickedTags(filter) + filter.folders + view.sources.map {
                    stringResource(when (it) {
                        "notebook" -> R.string.kb_source_notebooks
                        "markdown" -> R.string.kb_source_markdown
                        else -> R.string.kb_source_todo
                    })
                } + TaskFilters.bands(filter).map {
                    stringResource(when (it) {
                        TaskFilters.Band.High -> R.string.kb_priority_a
                        TaskFilters.Band.Medium -> R.string.kb_priority_b
                        TaskFilters.Band.Low -> R.string.kb_priority_c
                        TaskFilters.Band.None -> R.string.kb_none
                    })
                }
            Shortcut(index, views.size, view.name, details.joinToString(" ") { isolate(it) }.ifBlank { stringResource(R.string.kb_all_tasks) },
                viewIcon(view.icon), "taskShortcutView", counts[view.name]) { onView(view) }
        }
    }
    item("files") { ShortcutHeading(R.string.lumen_tasks_shortcuts) }
    item("todo") {
        Shortcut(0, 3, isolate(todo.substringAfterLast('/')), todo.substringBeforeLast('/', "").takeIf { it.isNotEmpty() }?.let(::isolate)
            ?: stringResource(R.string.lumen_tasks_root), R.drawable.ic_kb_checklist, "taskShortcutTodo", todoCount, onTodo)
    }
    item("calendar") {
        Shortcut(1, 3, isolate(calendar.substringAfterLast('/')), calendarCount?.let { stringResource(R.string.lumen_tasks_weekly, it) },
            R.drawable.ic_kb_calendar, "taskShortcutCalendar", null, onCalendar)
    }
    item("reminders") {
        Shortcut(2, 3, stringResource(R.string.lumen_tasks_reminders), null, R.drawable.ic_kb_bell,
            "taskShortcutReminders", reminders, onReminders)
    }
}

@Composable
private fun ShortcutHeading(label: Int) {
    Text(stringResource(label), Modifier.padding(start = 16.dp, top = 20.dp, bottom = 8.dp).semantics { heading() },
        style = MaterialTheme.typography.labelLarge, color = LocalInkColors.current.accent)
}

@Composable
private fun Shortcut(index: Int, count: Int, label: String, detail: String?, icon: Int, tag: String, value: Int?, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Column(Modifier.fillMaxWidth().lumenSegment(index, count)) {
        if (index > 0) HorizontalDivider(Modifier.padding(start = 56.dp), color = ink.outline)
        Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onClick)
            .heightIn(min = 60.dp).testTag(tag).padding(horizontal = 16.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Icon(painterResource(icon), null, Modifier.size(22.dp), tint = ink.onSurface)
            Column(Modifier.weight(1f)) {
                Text(label, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
                if (detail != null) Text(detail, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
            if (value != null) Text(NumberFormat.getIntegerInstance(LocalConfiguration.current.locales[0]).format(value),
                style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            Icon(painterResource(R.drawable.ic_chevron_right), null, Modifier.size(20.dp), tint = ink.onSurfaceMuted)
        }
    }
}
