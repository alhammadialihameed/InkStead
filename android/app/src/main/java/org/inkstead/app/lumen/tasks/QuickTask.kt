// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.tasks

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.KnowledgeBridge
import org.inkstead.app.knowledge.KnowledgeCore

internal data class QuickTask(
    val line: String,
    val date: String?,
    val reminder: String?,
    val priority: Int,
    val tags: List<String>,
    val inferred: Boolean,
    val conflict: Boolean,
)

internal fun quickTask(
    input: String, fallback: String?, today: String, language: String, now: Long, core: KnowledgeCore,
): QuickTask {
    val text = input.trim()
    val spans = core.todoSpans(text, today)
    val words = text.split(Regex("\\s+"))
    val due = words.filter { it.startsWith("due:") }.map { it.removePrefix("due:") }
    val reminders = words.filter { it.startsWith("rem:") }.map { it.removePrefix("rem:") }
    val tags = spans.filter { it.kind in setOf("project", "context", "tag") }.map { text.substring(it.start, it.end) } +
        words.filter { it.startsWith("#") && it.length > 1 }
    // A project called +Tomorrow is not a date. Never remove the enclosing match from the
    // stored text, since it can also contain the entire title between a day and a time.
    val prose = words.filterNot { it in tags || it.startsWith("due:") || it.startsWith("rem:") }.joinToString(" ")
    val match = core.parseNaturalDate(prose, language, now)
    val second = match?.let { core.parseNaturalDate(prose.substring(it.end), language, now) }
    // The core returns the first date and time together. Check for a second date
    // inside that range too, e.g. "tomorrow Friday at 9:00".
    val ambiguous = if (match?.time == null) false else {
        val phrase = prose.substring(match.start, match.end)
        val beforeTime = phrase.substringBeforeLast(' ', "")
        val first = core.parseNaturalDate(beforeTime, language, now)
        first != null && first.time == null &&
            core.parseNaturalDate(beforeTime.substring(first.end), language, now) != null
    }
    val date = due.firstOrNull() ?: match?.date ?: reminders.firstOrNull()?.substringBefore('T') ?: fallback
    val time = match?.time
    val reminder = reminders.firstOrNull() ?: time?.let { "${date}T$it" }
    val priority = spans.firstOrNull { it.kind == "priority" }?.level ?: 0
    val flag = priority == 0 && "!" in words
    val conflict = ambiguous || due.size > 1 || reminders.size > 1 || second != null ||
        (date != null && runCatching { LocalDate.parse(date) }.isFailure) ||
        (match != null && match.date != date) || (time != null && reminder != "${date}T$time") ||
        '\n' in text || '\r' in text
    val line = buildString {
        if (flag) append("(A) ")
        append(text)
        if (due.isEmpty() && date != null) append(" due:$date")
        if (reminders.isEmpty() && reminder != null) append(" rem:$reminder")
    }
    return QuickTask(line, date, reminder, if (flag) 1 else priority, tags.distinct(),
        match != null || due.isNotEmpty() || reminders.isNotEmpty(), conflict)
}

@Composable
internal fun rememberTask(text: String, fallback: LocalDate?): QuickTask? {
    val language = LocalConfiguration.current.locales[0].language
    val today = LocalDate.now()
    return remember(text, language, today, fallback) {
        if (text.isBlank()) null else runCatching {
            quickTask(text, fallback?.toString(), today.toString(), language, System.currentTimeMillis(), KnowledgeBridge.core)
        }.getOrNull()
    }
}

@Composable
internal fun TaskPreview(task: QuickTask?, destination: String? = null) {
    val label = when {
        task == null -> stringResource(R.string.kb_action_failed)
        task.conflict -> stringResource(R.string.daily_check_date)
        else -> {
            val priority = task.priority.takeIf { it in 1..26 }?.let {
                if (destination != null && it == 1) stringResource(R.string.lumen_tasks_flagged)
                else stringResource(R.string.kb_priority_named, ('A' + (it - 1)).toString())
            }
            val time = task.reminder?.let { if (it.startsWith("${task.date}T")) it.substringAfter('T') else it }
            (listOfNotNull(task.date, time, priority) + task.tags).joinToString(" · ") { "\u2068$it\u2069" }
        }
    }
    if (destination != null && task != null && !task.conflict) {
        val ink = LocalInkColors.current
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            if (task.date != null) Icon(painterResource(R.drawable.ic_kb_calendar), null, Modifier.size(16.dp), tint = ink.onSurfaceMuted)
            if (task.priority > 0) Icon(painterResource(R.drawable.ic_kb_flag), stringResource(R.string.lumen_tasks_flagged),
                Modifier.size(16.dp), tint = ink.onSurfaceMuted)
            val saved = stringResource(R.string.lumen_tasks_destination, org.inkstead.app.knowledge.isolate(destination))
            Text(listOf(label, saved).filter { it.isNotBlank() }.joinToString(" · "), Modifier.testTag("quickTaskPreview"),
                style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
    } else if (label.isNotEmpty()) Row {
        if (task != null && !task.conflict && task.priority > 0) {
            Icon(painterResource(R.drawable.ic_kb_flag), stringResource(R.string.kb_icon_flag))
        }
        Text(label, Modifier.testTag("quickTaskPreview"))
    }
}
