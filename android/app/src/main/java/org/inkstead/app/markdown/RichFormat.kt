// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.BlockInsert
import org.inkstead.app.knowledge.Callouts
import org.inkstead.app.library.TextEdit

/**
 * The M6 part of the formatting bar: callout, formula, diagram, columns, code, a handwriting
 * block (when the ink side registered one) and the task date picker on a task line.
 */
@Composable
fun RichFormatButtons(
    env: BlockEnv?,
    notePath: String,
    onAction: ((TextEdit) -> TextEdit) -> Unit,
    onTaskDate: (() -> Unit)?,
) {
    val ink = LocalInkColors.current
    var callouts by remember { mutableStateOf(false) }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.width(1.dp).heightIn(min = 24.dp).background(ink.outline))
        if (onTaskDate != null) {
            RichButton(R.drawable.ic_kb_clock, stringResource(R.string.kb_task_date), "taskDate", onClick = onTaskDate)
        }
        Box {
            RichButton(R.drawable.ic_callout_pencil, stringResource(R.string.kb_insert_callout), "insertCallout") { callouts = true }
            InkDropdownMenu(expanded = callouts, onDismissRequest = { callouts = false }) {
                calloutChoices(env).forEach { type ->
                    val (resolved, _) = Callouts.resolve(type.name, calloutChoices(env))
                    val color = Callouts.parseColor(resolved.color)?.let { Color(it) } ?: ink.accent
                    DropdownMenuItem(
                        leadingIcon = {
                            Icon(painterResource(calloutIcon(resolved.icon)), contentDescription = null, tint = color, modifier = Modifier.size(20.dp))
                        },
                        text = { Text(Callouts.defaultTitle(type.name)) },
                        onClick = {
                            callouts = false
                            onAction { BlockInsert.callout(it, type.name) }
                        },
                        modifier = Modifier.testTag("callout-${type.name}"),
                    )
                }
            }
        }
        RichButton(R.drawable.ic_kb_math, stringResource(R.string.kb_insert_math), "insertMath") { onAction(BlockInsert::math) }
        RichButton(R.drawable.ic_kb_diagram, stringResource(R.string.kb_insert_diagram), "insertDiagram") { onAction(BlockInsert::mermaid) }
        RichButton(R.drawable.ic_kb_columns, stringResource(R.string.kb_insert_columns), "insertColumns") { onAction { BlockInsert.columns(it, 2) } }
        RichButton(R.drawable.ic_code, stringResource(R.string.kb_insert_code), "insertCode") { onAction { BlockInsert.code(it, "") } }
        InkBlockHost.create?.let { create ->
            RichButton(R.drawable.ic_kb_pen, stringResource(R.string.kb_handwriting), "insertInk") {
                val embed = runCatching { create(notePath) }.getOrNull()
                if (embed != null) onAction { BlockInsert.inkBlock(it, embed) }
            }
        }
    }
}

@Composable
private fun RichButton(icon: Int, label: String, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .heightIn(min = 44.dp)
            .widthIn(min = 44.dp)
            .clickable(role = Role.Button, onClickLabel = label, onClick = onClick)
            .padding(horizontal = Spacing.s2)
            .testTag(tag),
    ) {
        Icon(painterResource(icon), contentDescription = label, tint = ink.onSurface, modifier = Modifier.size(22.dp))
    }
}

/** "Due Fri 30 Oct, 9:00": tapping it turns the words into the task's date (LRN-02). */
@Composable
fun NaturalDateChip(date: org.inkstead.app.knowledge.NaturalDate, onApply: () -> Unit) {
    val ink = LocalInkColors.current
    val locale = java.util.Locale.getDefault()
    val day = runCatching {
        java.time.LocalDate.parse(date.date).format(java.time.format.DateTimeFormatter.ofPattern("EEE d MMM", locale))
    }.getOrDefault(date.date)
    val label = stringResource(R.string.kb_natural_due, day + (date.time?.let { ", $it" } ?: ""))
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .padding(end = Spacing.s2)
            .background(ink.accentContainer, androidx.compose.foundation.shape.RoundedCornerShape(50))
            .clickable(role = Role.Button, onClick = onApply)
            .padding(horizontal = Spacing.s3, vertical = Spacing.s2)
            .testTag("naturalDate"),
    ) {
        Icon(painterResource(if (date.recurrence != null) R.drawable.ic_kb_repeat else R.drawable.ic_kb_calendar), contentDescription = null, tint = ink.onAccentContainer, modifier = Modifier.size(16.dp))
        Text(label, color = ink.onAccentContainer, modifier = Modifier.padding(start = Spacing.s1))
    }
}

/**
 * The note's "more" menu: Insert template, Present, Export slides as PDF (MD-11, MD-20), and
 * the M5 Summarize and Ask items in [aiItems].
 */
@Composable
fun NoteMoreMenu(
    onInsertTemplate: (() -> Unit)?,
    onPresent: () -> Unit,
    onExportPdf: () -> Unit,
    aiItems: (@Composable (close: () -> Unit) -> Unit)? = null,
    onHistory: (() -> Unit)? = null,
) {
    var open by remember { mutableStateOf(false) }
    Box {
        RichButton(R.drawable.ic_more, stringResource(R.string.more), "noteMore") { open = true }
        InkDropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            if (onInsertTemplate != null) {
                DropdownMenuItem(
                    leadingIcon = { Icon(painterResource(R.drawable.ic_kb_template), contentDescription = null) },
                    text = { Text(stringResource(R.string.kb_insert_template)) },
                    onClick = {
                        open = false
                        onInsertTemplate()
                    },
                    modifier = Modifier.testTag("insertTemplate"),
                )
            }
            DropdownMenuItem(
                leadingIcon = { Icon(painterResource(R.drawable.ic_kb_present), contentDescription = null) },
                text = { Text(stringResource(R.string.kb_present)) },
                onClick = {
                    open = false
                    onPresent()
                },
                modifier = Modifier.testTag("present"),
            )
            DropdownMenuItem(
                leadingIcon = { Icon(painterResource(R.drawable.ic_kb_export), contentDescription = null) },
                text = { Text(stringResource(R.string.kb_export_slides)) },
                onClick = {
                    open = false
                    onExportPdf()
                },
                modifier = Modifier.testTag("exportSlides"),
            )
            if (onHistory != null) {
                DropdownMenuItem(
                    leadingIcon = { Icon(painterResource(R.drawable.ic_history), contentDescription = null) },
                    text = { Text(stringResource(R.string.history_menu)) },
                    onClick = {
                        open = false
                        onHistory()
                    },
                    modifier = Modifier.testTag("versionHistory"),
                )
            }
            aiItems?.invoke { open = false }
        }
    }
}
