// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.knowledge.KnowledgeLibrary
import org.inkstead.app.knowledge.TaskFilter
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.knowledge.know
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/**
 * The reminder the app was opened from (flow 9, Notify A4): the bar over the opened task says
 * which reminder it was and where, with Done, Later and Tasks. Set when a reminder's notification
 * is tapped; the bar goes when one of them is used or it is closed.
 */
object ArrivedReminder {
    /**
     * [page] is set for a handwritten task once its notebook opened at the task's page: "Opened at
     * the task on page 3".
     */
    data class Arrival(val task: String, val title: String, val path: String, val line: Int?, val atMs: Long, val page: Int? = null) {
        /** A handwritten task: its reminder opens a notebook page, not a line. */
        val inNotebook: Boolean get() = NotebookTasks.isNotebook(path)
    }

    var current by mutableStateOf<Arrival?>(null)

    /** Which reminder an open intent says it is from. Any app can send one, so this is only looked up, never shown. */
    internal data class Asked(val task: String, val atMs: Long)

    private var asked: Asked? = null

    /** What [find] found for a reminder that was asked for. [arrival] is null when the library has no such task there. */
    class Found internal constructor(internal val asked: Asked, val arrival: Arrival?)

    /** Takes which reminder the open intent is from; [find] looks it up. */
    fun take(intent: Intent?) {
        asked = intent?.getStringExtra(Reminders.EXTRA_TASK)?.let { Asked(it, intent.getLongExtra(Reminders.EXTRA_AT, 0L)) }
    }

    /**
     * Looks up the reminder that was asked for, as the library knows it, for the item at [path]. It shows nothing, and
     * the reminder keeps waiting until [show]. Null when no reminder was asked for.
     */
    suspend fun find(repository: InkRepository, path: String): Found? {
        val from = asked ?: return null
        val arrival = runCatching { repository.know { arrivalFor(this, from, path) } }.getOrNull()
        // Not a lookup that was cancelled because the app locked or another link came.
        currentCoroutineContext().ensureActive()
        return Found(from, arrival)
    }

    /**
     * Shows the bar for [found] as its item opens, with [arrival] as it is now (a notebook's page is known by then).
     * Only right after the app lock was checked. A reminder that was asked for since then keeps waiting.
     */
    fun show(found: Found?, arrival: Arrival?) {
        if (found == null) return
        if (asked == found.asked) asked = null
        current = arrival
    }

    /** The arrival for [from], all from [library]; null unless its task is in the item at [path]. Blocks. */
    internal fun arrivalFor(library: KnowledgeLibrary, from: Asked, path: String): Arrival? {
        val task = task(library, from.task)?.takeIf { it.path.isNotEmpty() && it.path == path } ?: return null
        // The time is shown only when the library has a reminder of this task then.
        val at = library.reminders(from.atMs, Reminders.MAX_SCHEDULED).firstOrNull { it.taskId == task.id && it.fireAtMs == from.atMs }?.fireAtMs
        return Arrival(task.id, TaskDisplay.text(task), task.path, task.line.takeIf { it >= 0 }, at ?: 0L)
    }

    private fun task(library: KnowledgeLibrary, id: String): TaskItem? =
        library.tasks(TaskFilter(includeDone = true)).firstOrNull { it.id == id }

    /** Whether Done or Later may still write for [arrival]: the app isn't locked and its task is still there. */
    internal fun mayWrite(library: KnowledgeLibrary, arrival: Arrival, appLocked: Boolean): Boolean =
        !appLocked && task(library, arrival.task)?.path == arrival.path
}

/** The bar of [ArrivedReminder], at the top of the frame over the opened note or file. */
@Composable
fun ArrivedReminderBar(onTasks: () -> Unit, modifier: Modifier = Modifier) {
    val arrival = ArrivedReminder.current ?: return
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    var state by remember(arrival) { mutableStateOf<String?>(null) }
    var laterOpen by remember { mutableStateOf(false) }
    // T7: "Pick a date…" at the end of Later, in the app only (the notification keeps its three choices).
    var pickOpen by remember { mutableStateOf(false) }

    /** Runs [write] when the task is checked to be there still; otherwise the bar goes, and nothing is written. */
    fun act(write: suspend () -> Unit) {
        scope.launch {
            val repository = InkRepository.sharedOrNull() ?: InkRepository.shared(context)
            val locked = AppLockController.of(context).locked
            val may = runCatching { repository.know { ArrivedReminder.mayWrite(this, arrival, locked) } }.getOrDefault(false)
            if (may) write() else if (ArrivedReminder.current == arrival) ArrivedReminder.current = null
        }
    }
    val at = Instant.ofEpochMilli(arrival.atMs).atZone(ZoneId.systemDefault())
    val clock = TaskDates.clock(at.toLocalTime())
    val title = when {
        arrival.atMs <= 0L -> stringResource(R.string.kb_reminder)
        at.toLocalDate() == LocalDate.now() -> stringResource(R.string.kb_reminder_today, clock)
        else -> stringResource(R.string.kb_reminder_at, TaskDisplay.weekday(at.toLocalDate()) + " " + clock)
    }
    val where = when {
        arrival.inNotebook -> arrival.page?.let { stringResource(R.string.kb_opened_at_page, it) } ?: stringResource(R.string.kb_opened_at_task)
        else -> arrival.line?.let { stringResource(R.string.kb_opened_at_line, it + 1) } ?: stringResource(R.string.kb_opened_at_task)
    }
    // After Done a handwritten task's box is ticked on its page, which every device shows.
    val doneWhere = if (arrival.inNotebook) stringResource(R.string.kb_ticked_on_page) else arrival.title
    val shape = RoundedCornerShape(InkTokens.Radius.l)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = modifier
            .widthIn(max = 640.dp)
            .shadow(6.dp, shape)
            .background(ink.surfaceRaised, shape)
            .border(1.dp, ink.outline, shape)
            .padding(start = Spacing.s3, end = Spacing.s2, top = Spacing.s1, bottom = Spacing.s1)
            .semantics { liveRegion = LiveRegionMode.Polite }
            .testTag("arrivedReminder"),
    ) {
        Box(Modifier.size(32.dp).background(ink.accentContainer, CircleShape), contentAlignment = Alignment.Center) {
            Icon(painterResource(if (state == null) R.drawable.ic_kb_bell else R.drawable.ic_check), contentDescription = null, tint = ink.onAccentContainer, modifier = Modifier.size(18.dp))
        }
        Column(Modifier.widthIn(min = 120.dp).padding(end = Spacing.s2)) {
            Text(state ?: title, style = MaterialTheme.typography.labelLarge, color = ink.onSurface, maxLines = 2)
            Text(if (state == null) where else doneWhere, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
        }
        val doneText = stringResource(R.string.kb_task_done)
        if (state == null) {
            BarAction(doneText, R.drawable.ic_check, filled = true, tag = "arrivedDone") {
                act {
                    val ok = Reminders.done(context, arrival.task)
                    state = uiResources.getString(if (ok) R.string.kb_checked_off else R.string.kb_action_failed)
                }
            }
            Box {
                BarAction(stringResource(R.string.kb_later), R.drawable.ic_kb_clock, filled = false, tag = "arrivedLater") { laterOpen = true }
                InkDropdownMenu(expanded = laterOpen, onDismissRequest = { laterOpen = false }) {
                    laterChoices().forEach { (later, label) ->
                        val text = stringResource(label)
                        DropdownMenuItem(text = { Text(text) }, onClick = {
                            laterOpen = false
                            act {
                                Reminders.snooze(context, arrival.task, later)
                                state = uiResources.getString(R.string.kb_reminder_moved, TaskDisplay.laterLabel(context, later))
                            }
                        })
                    }
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.kb_pick_a_date)) },
                        onClick = {
                            laterOpen = false
                            pickOpen = true
                        },
                        modifier = Modifier.testTag("arrivedPickDate"),
                    )
                }
            }
        }
        if (pickOpen) {
            PickDateDialog(onDismiss = { pickOpen = false }) { day ->
                pickOpen = false
                act {
                    val at = day.atTime(9, 0).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
                    Reminders.snoozeAt(context, arrival.task, at)
                    state = uiResources.getString(
                        R.string.kb_reminder_moved,
                        java.time.format.DateTimeFormatter.ofLocalizedDateTime(java.time.format.FormatStyle.MEDIUM, java.time.format.FormatStyle.SHORT)
                            .format(day.atTime(9, 0)),
                    )
                }
            }
        }
        BarAction(stringResource(R.string.tasks), R.drawable.ic_chevron_left, filled = false, tag = "arrivedTasks") {
            ArrivedReminder.current = null
            onTasks()
        }
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(InkTokens.Size.hitTarget)
                .clip(CircleShape)
                .clickable(role = Role.Button, onClickLabel = stringResource(R.string.close)) { ArrivedReminder.current = null },
        ) {
            Icon(painterResource(R.drawable.ic_close), contentDescription = stringResource(R.string.close), tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
        }
    }
}

/** Later's choices, in Notify A1's order. */
fun laterChoices(): List<Pair<TaskDates.Later, Int>> = listOf(
    TaskDates.Later.Minutes10 to R.string.kb_in_10_minutes,
    TaskDates.Later.Hour1 to R.string.kb_in_1_hour,
    TaskDates.Later.Tomorrow9 to R.string.kb_tomorrow_9,
)

@Composable
private fun BarAction(text: String, icon: Int, filled: Boolean, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(InkTokens.Radius.m)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        modifier = Modifier
            .heightIn(min = InkTokens.Size.hitTarget)
            .clip(shape)
            .background(if (filled) ink.accent else ink.surfaceRaised, shape)
            .then(if (filled) Modifier else Modifier.border(1.dp, ink.outline, shape))
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = Spacing.s3)
            .testTag(tag),
    ) {
        val color = if (filled) ink.onAccent else ink.onSurface
        Icon(
            painterResource(icon),
            contentDescription = null,
            tint = if (filled) color else ink.accent,
            modifier = Modifier.size(16.dp),
        )
        Text(text, style = MaterialTheme.typography.labelLarge, color = if (filled) color else ink.accent, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
    }
}

/** A month to pick the day a reminder moves to (9:00 that day), with the months before and after (T7). */
@Composable
private fun PickDateDialog(onDismiss: () -> Unit, onPick: (LocalDate) -> Unit) {
    val ink = LocalInkColors.current
    val today = remember { LocalDate.now() }
    val locale = androidx.compose.ui.platform.LocalConfiguration.current.locales[0]
    var month by remember { mutableStateOf(java.time.YearMonth.from(today)) }
    var picked by remember { mutableStateOf<LocalDate?>(null) }
    org.inkstead.app.design.InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.kb_pick_a_date)) },
        text = {
            androidx.compose.foundation.layout.Column {
                androidx.compose.foundation.layout.Row(verticalAlignment = Alignment.CenterVertically) {
                    org.inkstead.inkdesign.InkIconButton(painterResource(R.drawable.ic_chevron_left), stringResource(R.string.kb_previous_month), { month = month.minusMonths(1) }, tint = ink.onSurface)
                    Text(
                        java.time.format.DateTimeFormatter.ofPattern("LLLL yyyy", locale).format(month),
                        style = MaterialTheme.typography.titleSmall,
                        color = ink.onSurface,
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                        modifier = Modifier.weight(1f),
                    )
                    org.inkstead.inkdesign.InkIconButton(painterResource(R.drawable.ic_chevron_right), stringResource(R.string.kb_next_month), { month = month.plusMonths(1) }, tint = ink.onSurface)
                }
                MonthGrid(
                    month = month,
                    firstDay = java.time.temporal.WeekFields.of(locale).firstDayOfWeek,
                    locale = locale,
                    selected = picked,
                    today = today,
                    marked = emptySet(),
                    onPick = { if (!it.isBefore(today)) picked = it },
                )
            }
        },
        confirmButton = {
            org.inkstead.inkdesign.InkButton(stringResource(R.string.done), { picked?.let(onPick) }, enabled = picked != null, modifier = Modifier.testTag("pickDateDone"))
        },
        dismissButton = { org.inkstead.inkdesign.InkButton(stringResource(R.string.cancel), onDismiss, style = org.inkstead.inkdesign.InkButtonStyle.Quiet) },
    )
}
