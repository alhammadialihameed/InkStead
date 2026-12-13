// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.sp
import androidx.activity.compose.BackHandler
import org.inkstead.app.lumen.library.lumenSegment
import org.inkstead.app.ui.LocalAppSettings
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkSettingsValueRow
import org.inkstead.inkdesign.InkSwitch
import org.inkstead.inkdesign.LumenCard
import java.time.LocalDate

/**
 * The task inspector (flow 9, Ali 2026-11-27 T2): a tap on a task shows it whole. A side panel on tablets and a bottom
 * sheet on phones: the box and its text (for handwriting the ink with "Read as" and Correct the reading), Date, Remind
 * me, Repeat and Priority (each opens the date and reminder picker), the tags and projects, the line in todo.txt, where
 * the date is kept, and Open page / Open note / Show in todo.txt with Mark as done.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun TaskInspector(
    repository: InkRepository,
    task: TaskItem,
    today: LocalDate,
    wide: Boolean,
    onClose: () -> Unit,
    onToggle: () -> Unit,
    onDate: () -> Unit,
    onCorrect: () -> Unit,
    onOpenPath: (String, Int?) -> Unit,
    modifier: Modifier = Modifier,
    onPriority: (Int) -> Unit = {},
    steps: @Composable () -> Unit = {},
) {
    val ink = LocalInkColors.current
    val lumen = LocalAppSettings.current?.lumen?.tasks == true
    var rememberedPriority by remember(task.id) { mutableIntStateOf(task.priority) }
    if (task.priority > 0) rememberedPriority = task.priority
    val onFlagged: (Boolean) -> Unit = { flagged ->
        onPriority(toggledFlagPriority(task.priority, flagged, rememberedPriority))
    }
    if (wide) {
        Surface(
            color = if (lumen) ink.surfaceSunken else ink.surfaceRaised,
            shape = if (lumen) RoundedCornerShape(topStart = 28.dp) else RoundedCornerShape(0.dp),
            shadowElevation = if (lumen || org.inkstead.app.design.LocalEink.current) 0.dp else 8.dp,
            modifier = modifier.width(360.dp).fillMaxHeight().testTag("taskInspector"),
        ) {
            Column(Modifier.fillMaxHeight()) {
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(start = Spacing.s4, end = Spacing.s1, top = Spacing.s2)) {
                    Text(
                        if (lumen) stringResource(R.string.lumen_nb_inspector).uppercase() else stringResource(R.string.kb_task),
                        style = if (lumen) MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Bold, letterSpacing = 0.6.sp) else MaterialTheme.typography.titleMedium,
                        color = if (lumen) ink.onSurfaceMuted else ink.onSurface,
                        modifier = Modifier.weight(1f).semantics { heading() },
                    )
                    InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.close), onClose, modifier = Modifier.testTag("taskInspectorClose"), tint = ink.onSurface)
                }
                if (!lumen) HorizontalDivider(color = ink.outline)
                InspectorBody(repository, task, today, onClose, onToggle, onDate, onFlagged, onCorrect, onOpenPath, steps)
            }
        }
    } else if (lumen) {
        // Phone-Tasks board: the inspector is the task's own page over the list, with Back and "Task" on top;
        // the navigation bar stays. Back (and predictive back) returns to the list.
        BackHandler(onBack = onClose)
        val title = stringResource(R.string.kb_task)
        Surface(
            color = ink.surfaceGrouped,
            modifier = modifier.fillMaxSize().testTag("taskInspector").semantics { paneTitle = title },
        ) {
            Column(Modifier.fillMaxSize()) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
                    modifier = Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(start = Spacing.s1, end = Spacing.s4),
                ) {
                    InkIconButton(painterResource(R.drawable.ic_back), stringResource(R.string.back), onClose,
                        modifier = Modifier.testTag("taskInspectorClose"), tint = ink.onSurface)
                    Text(title, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface,
                        modifier = Modifier.semantics { heading() })
                }
                InspectorBody(repository, task, today, onClose, onToggle, onDate, onFlagged, onCorrect, onOpenPath, steps)
            }
        }
    } else {
        // The half-height anchor can leave the task actions below the phone viewport.
        InkBottomSheet(
            onDismissRequest = onClose,
            modifier = Modifier.testTag("taskInspector"),
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = lumen),
        ) {
            Text(
                stringResource(R.string.kb_task),
                style = MaterialTheme.typography.titleMedium,
                color = ink.onSurface,
                modifier = Modifier.padding(horizontal = Spacing.s4).semantics { heading() },
            )
            InspectorBody(repository, task, today, onClose, onToggle, onDate, onFlagged, onCorrect, onOpenPath, steps)
        }
    }
}

@Composable
private fun ColumnScope.InspectorBody(
    repository: InkRepository,
    task: TaskItem,
    today: LocalDate,
    onClose: () -> Unit,
    onToggle: () -> Unit,
    onDate: () -> Unit,
    onFlagged: (Boolean) -> Unit,
    onCorrect: () -> Unit,
    onOpenPath: (String, Int?) -> Unit,
    steps: @Composable () -> Unit,
) {
    val ink = LocalInkColors.current
    val lumen = LocalAppSettings.current?.lumen?.tasks == true
    val notebook = task.source == "notebook"
    val todo = task.source == "todotxt"
    val text = TaskDisplay.text(task)
    // A handwritten task's ink, cut from its page.
    val heightPx = with(LocalDensity.current) { 40.dp.roundToPx() }
    val darkInk = if (ink.surface.luminance() < 0.5f) ink.onSurface.toArgb() else null
    var crop by remember(task.id) { mutableStateOf<TaskInk.Crop?>(null) }
    // The line as todo.txt has it.
    var raw by remember(task.id) { mutableStateOf<String?>(null) }
    LaunchedEffect(task.id, repository.revision, darkInk) {
        if (notebook) {
            crop = withContext(Dispatchers.IO) { runCatching { TaskInk.crop(repository, task, repository.revision, heightPx, false, darkInk) }.getOrNull() }
        } else if (todo) {
            raw = withContext(Dispatchers.IO) {
                runCatching { TextFiles.textOrNull(repository, task.path)?.split('\n')?.getOrNull(task.line)?.removeSuffix("\r") }.getOrNull()
            }
        }
    }
    val due = TaskGroups.dateOf(task)
    val none = stringResource(R.string.kb_none)
    val page = if (notebook) (crop?.page ?: TaskInk.pageOf(task)) else null
    val openLabel = when {
        notebook && page != null -> stringResource(R.string.kb_open_page, page)
        notebook -> stringResource(R.string.kb_open_notebook)
        todo -> stringResource(R.string.kb_show_in_todo)
        lumen -> stringResource(R.string.lumen_tasks_open_note)
        else -> stringResource(R.string.kb_open_note)
    }
    val openAction = {
        onClose()
        onOpenPath(task.path, task.line)
    }
    val header: @Composable ColumnScope.() -> Unit = {
        val bitmap = crop?.bitmap
        if (notebook && bitmap != null) {
            Image(bitmap.asImageBitmap(), contentDescription = stringResource(R.string.kb_correct_ink), modifier = Modifier.heightIn(max = 48.dp).testTag("taskInspectorInk"))
            Text(stringResource(R.string.kb_read_as, text), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            InkButton(stringResource(R.string.kb_correct_title), onCorrect, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("taskInspectorCorrect"))
        } else {
            Text(text, style = if (lumen) MaterialTheme.typography.titleLarge else MaterialTheme.typography.bodyLarge,
                color = ink.onSurface, modifier = Modifier.testTag("taskInspectorText"))
        }
        if (lumen) {
            Text(whereLabel(task, crop, true), style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted, modifier = Modifier.testTag("taskInspectorSource"))
        }
    }
    val legacyRows: @Composable ColumnScope.() -> Unit = {
        InkSettingsValueRow(
            stringResource(R.string.kb_date),
            due?.let { TaskDisplay.due(LocalResources.current, it, today) } ?: none,
            onDate,
            modifier = Modifier.testTag("taskInspectorDate"),
        )
        InkSettingsValueRow(
            stringResource(R.string.kb_remind_me),
            TaskDates.reminderLabel(task.reminder, due) { TaskDisplay.weekday(it) } ?: none,
            onDate,
        )
        InkSettingsValueRow(
            stringResource(R.string.kb_repeat),
            task.recurrence?.takeIf { it.isNotBlank() }?.let { repeatLabel(task.source, it) } ?: none,
            onDate,
        )
        InkSettingsValueRow(stringResource(R.string.kb_priority), priorityName(task.priority) ?: none, onDate)
    }
    Column(
        verticalArrangement = Arrangement.spacedBy(if (lumen) Spacing.s3 else Spacing.s2),
        modifier = Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()).padding(vertical = Spacing.s3),
    ) {
        if (lumen) {
            LumenCard(Modifier.fillMaxWidth().padding(horizontal = Spacing.s4)) {
                Column(Modifier.padding(horizontal = 18.dp, vertical = Spacing.s4), verticalArrangement = Arrangement.spacedBy(Spacing.s1), content = header)
            }
            val dueText = due?.let { TaskDisplay.due(LocalResources.current, it, today) } ?: none
            val remindText = TaskDates.reminderLabel(task.reminder, due) { TaskDisplay.weekday(it) } ?: none
            val repeatText = task.recurrence?.takeIf { it.isNotBlank() }?.let { repeatLabel(task.source, it) } ?: stringResource(R.string.lumen_tasks_never)
            val flagged = task.priority > 0
            val openIcon = when {
                notebook -> R.drawable.ic_notebook
                todo -> R.drawable.ic_kb_checklist
                else -> R.drawable.ic_note
            }
            Column(
                Modifier.fillMaxWidth().padding(horizontal = Spacing.s4),
                verticalArrangement = Arrangement.spacedBy(2.dp),
            ) {
                LumenInspectorValueRow(
                    icon = R.drawable.ic_kb_calendar,
                    title = stringResource(R.string.lumen_tasks_due),
                    value = dueText,
                    index = 0,
                    count = 5,
                    onClick = onDate,
                    modifier = Modifier.testTag("taskInspectorDate"),
                )
                LumenInspectorValueRow(
                    icon = R.drawable.ic_kb_bell,
                    title = stringResource(R.string.kb_remind_me),
                    value = remindText,
                    index = 1,
                    count = 5,
                    onClick = onDate,
                    modifier = Modifier.testTag("taskInspectorRemind"),
                )
                LumenInspectorValueRow(
                    icon = R.drawable.ic_kb_repeat,
                    title = stringResource(R.string.kb_repeat),
                    value = repeatText,
                    index = 2,
                    count = 5,
                    onClick = onDate,
                    modifier = Modifier.testTag("taskInspectorRepeat"),
                )
                LumenInspectorSwitchRow(
                    icon = R.drawable.ic_kb_flag,
                    title = stringResource(R.string.lumen_tasks_flagged),
                    checked = flagged,
                    index = 3,
                    count = 5,
                    onCheckedChange = onFlagged,
                    modifier = Modifier.testTag("taskInspectorFlagged"),
                )
                LumenInspectorValueRow(
                    icon = openIcon,
                    title = openLabel,
                    value = null,
                    index = 4,
                    count = 5,
                    onClick = openAction,
                    modifier = Modifier.testTag("taskInspectorOpen"),
                )
            }
            steps()
        } else {
            Column(Modifier.padding(horizontal = Spacing.s4), verticalArrangement = Arrangement.spacedBy(Spacing.s1), content = header)
            HorizontalDivider(color = ink.outline)
            legacyRows()
            steps()
        }
        val tags = task.tags.map { "#$it" } + TaskDisplay.extras(task)
        if (tags.isNotEmpty()) {
            Column(Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2)) {
                Text(stringResource(R.string.kb_tags_and_projects), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                Text(tags.joinToString(" "), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
            }
        }
        if (todo) {
            Column(Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2)) {
                Text(stringResource(R.string.kb_in_file_line, TaskDisplay.lineNumber(task.line)), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                raw?.let {
                    Text(
                        it,
                        style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace),
                        color = ink.onSurface,
                        modifier = Modifier.fillMaxWidth().background(ink.surfaceSunken).padding(Spacing.s2).testTag("taskInspectorRaw"),
                    )
                }
            }
        }
        val note = when {
            notebook -> stringResource(R.string.kb_inspector_note_notebook)
            todo -> stringResource(R.string.kb_inspector_note_todo)
            else -> null
        }
        note?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, modifier = Modifier.padding(horizontal = Spacing.s4)) }
    }
    HorizontalDivider(color = ink.outline)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s3),
    ) {
        if (!lumen) {
            InkButton(openLabel, openAction, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("taskInspectorOpen"))
        }
        Spacer(Modifier.weight(1f))
        InkButton(stringResource(if (task.done) R.string.kb_mark_open else R.string.kb_mark_done), onToggle, modifier = Modifier.testTag("taskInspectorDone"))
    }
}

@Composable
private fun LumenInspectorValueRow(
    icon: Int,
    title: String,
    value: String?,
    index: Int,
    count: Int,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .lumenSegment(index, count)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s2),
    ) {
        Box(Modifier.size(40.dp), contentAlignment = Alignment.Center) {
            Icon(painterResource(icon), contentDescription = null, modifier = Modifier.size(22.dp), tint = ink.onSurface)
        }
        Text(
            title,
            style = MaterialTheme.typography.bodyLarge,
            color = ink.onSurface,
            modifier = Modifier.weight(1f),
        )
        if (value != null) {
            Text(
                value,
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        Icon(painterResource(R.drawable.ic_chevron_right), contentDescription = null, modifier = Modifier.size(22.dp), tint = ink.onSurfaceMuted)
    }
}

@Composable
private fun LumenInspectorSwitchRow(
    icon: Int,
    title: String,
    checked: Boolean,
    index: Int,
    count: Int,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val haptics = LocalHapticFeedback.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .lumenSegment(index, count)
            .toggleable(value = checked, role = Role.Switch) { next ->
                haptics.performHapticFeedback(if (next) HapticFeedbackType.ToggleOn else HapticFeedbackType.ToggleOff)
                onCheckedChange(next)
            }
            .padding(horizontal = Spacing.s4, vertical = Spacing.s2),
    ) {
        Box(Modifier.size(40.dp), contentAlignment = Alignment.Center) {
            Icon(painterResource(icon), contentDescription = null, modifier = Modifier.size(22.dp), tint = ink.onSurface)
        }
        Text(
            title,
            style = MaterialTheme.typography.bodyLarge,
            color = ink.onSurface,
            modifier = Modifier.weight(1f),
        )
        InkSwitch(checked = checked, onCheckedChange = null)
    }
}

/** Turning Flagged off clears priority; turning it back on restores the last priority above 0 while the inspector stays open. */
internal fun toggledFlagPriority(current: Int, flagged: Boolean, remembered: Int): Int = when {
    !flagged -> 0
    current > 0 -> current
    remembered > 0 -> remembered
    else -> 1
}
