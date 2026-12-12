// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxColors
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalInkColors
import kotlin.math.roundToInt

/**
 * Checkbox (group 1, `design/elements/checkbox.json`): marks a task done, or picks several choices that apply
 * together. Android ladder step: native, the Material 3 Checkbox in the element's colors (no alpha). For one setting
 * that applies at once, use [InkSwitchRow]. Standing alone it needs a label next to it for TalkBack; use
 * [InkCheckboxRow] or [InkTaskRow].
 */
@Composable
fun InkCheckbox(
    checked: Boolean,
    onCheckedChange: ((Boolean) -> Unit)?,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    val ink = LocalInkColors.current
    val interactions = remember { MutableInteractionSource() }
    Checkbox(
        checked = checked,
        onCheckedChange = onCheckedChange,
        enabled = enabled,
        colors = inkCheckboxColors(ink, enabled),
        interactionSource = interactions,
        modifier = modifier.inkFocusRing(interactions, CheckboxTokens.focus(ink), corner = 12.dp),
    )
}

/**
 * A settings choice (the variant "Settings choice"): the box at the leading end and the [label] after it; the whole
 * row is the tap target and TalkBack reads it as one checkbox ("Not checked, Lines, checkbox"). The box is centered on
 * the label's first line.
 */
@Composable
fun InkCheckboxRow(
    label: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    val ink = LocalInkColors.current
    val interactions = remember { MutableInteractionSource() }
    val density = LocalDensity.current
    // The measured line, not the style's line height: a script such as Arabic can make the line taller.
    val firstLine = remember { FirstLine() }
    Row(
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .inkFocusRing(interactions, CheckboxTokens.focus(ink), corner = 12.dp)
            .toggleable(
                value = checked,
                enabled = enabled,
                role = Role.Checkbox,
                interactionSource = interactions,
                indication = ripple(),
                onValueChange = onCheckedChange,
            )
            .padding(end = 16.dp),
    ) {
        Checkbox(
            checked = checked,
            onCheckedChange = null,
            enabled = enabled,
            colors = inkCheckboxColors(ink, enabled),
            // Without its own click the box is only as big as it looks, not 48 dp.
            modifier = Modifier.alignBy { it.measuredHeight / 2 }.testTag("checkboxRowBox"),
        )
        Text(
            label,
            style = MaterialTheme.typography.bodyLarge,
            color = if (enabled) CheckboxTokens.label(ink) else CheckboxTokens.labelDisabled(ink),
            onTextLayout = { firstLine.center = (it.getLineTop(0) + it.getLineBottom(0)) / 2 },
            modifier = Modifier
                .weight(1f)
                .alignBy { with(density) { 12.dp.roundToPx() } + firstLine.center.roundToInt() }
                .padding(top = 12.dp, bottom = 12.dp),
        )
    }
}

/** Set while the label is measured and read when the row places it, so it needs no second frame. */
private class FirstLine {
    var center = 0f
}

/**
 * A task in a list or a note (the variant "Task in a list or a note"): the box, the [text] and its [meta] (due date,
 * the note it comes from) are separate targets: the box marks it done, the text opens it ([onOpen]). A done task is
 * struck through in the muted color and stays in place. TalkBack reads the box with the task: "Not checked, Hand in
 * the lab report, Friday, Chemistry, checkbox".
 */
@Composable
fun InkTaskRow(
    text: String,
    done: Boolean,
    onDoneChange: (Boolean) -> Unit,
    onOpen: () -> Unit,
    modifier: Modifier = Modifier,
    meta: String? = null,
    enabled: Boolean = true,
    /** Task row (group 7, `task-row.json`): "Overdue, yesterday", shown in the overdue color before the meta. */
    overdue: String? = null,
    /** Task row: the priority ("priority A"). */
    priority: String? = null,
) {
    val ink = LocalInkColors.current
    val style = MaterialTheme.typography.bodyLarge
    val spoken = listOfNotNull(text, overdue, meta, priority).joinToString(", ")
    Row(
        verticalAlignment = Alignment.Top,
        modifier = modifier.fillMaxWidth().heightIn(min = 48.dp),
    ) {
        Box(Modifier.padding(top = boxTop(style.lineHeight))) {
            InkCheckbox(
                checked = done,
                onCheckedChange = onDoneChange,
                enabled = enabled,
                modifier = Modifier.semantics { contentDescription = spoken },
            )
        }
        Column(
            verticalArrangement = Arrangement.spacedBy(2.dp),
            modifier = Modifier
                .weight(1f)
                .clickable(enabled = enabled, onClick = onOpen)
                .padding(top = 12.dp, bottom = 12.dp, end = 16.dp),
        ) {
            Text(
                text,
                style = style,
                textDecoration = if (done) TextDecoration.LineThrough else null,
                color = when {
                    !enabled -> CheckboxTokens.labelDisabled(ink)
                    done -> CheckboxTokens.labelDone(ink)
                    else -> CheckboxTokens.label(ink)
                },
            )
            if (meta != null || overdue != null || priority != null) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    if (overdue != null) Text(overdue, style = MaterialTheme.typography.bodyMedium, color = if (enabled) TaskRowTokens.overdue(ink) else CheckboxTokens.labelDisabled(ink))
                    if (meta != null) Text(meta, style = MaterialTheme.typography.bodyMedium, color = if (enabled) CheckboxTokens.meta(ink) else CheckboxTokens.labelDisabled(ink))
                    if (priority != null) Text(priority, style = MaterialTheme.typography.bodyMedium, color = if (enabled) TaskRowTokens.priority(ink) else CheckboxTokens.labelDisabled(ink))
                }
            }
        }
    }
}

/** The box on the label's first line: the line grows with the text size, the 48 dp box doesn't. */
@Composable
private fun boxTop(lineHeight: androidx.compose.ui.unit.TextUnit): Dp {
    val line = with(LocalDensity.current) { lineHeight.toDp() }
    // The text starts 12 dp down; the box (48 dp) is centered on the first line.
    return (12.dp + line / 2 - 24.dp).coerceAtLeast(0.dp)
}

/**
 * checkbox.json's tokens on Material's slots, no alpha. Material draws a disabled box's check in the checked check
 * color, so a disabled checkbox gets checkbox-check-disabled there.
 */
@Composable
private fun inkCheckboxColors(ink: InkTokens.Colors, enabled: Boolean): CheckboxColors = CheckboxDefaults.colors().copy(
    checkedBoxColor = CheckboxTokens.boxOn(ink),
    checkedBorderColor = CheckboxTokens.boxOn(ink),
    checkedCheckmarkColor = if (enabled) CheckboxTokens.check(ink) else CheckboxTokens.checkDisabled(ink),
    uncheckedBoxColor = Color.Transparent,
    uncheckedBorderColor = CheckboxTokens.edge(ink),
    uncheckedCheckmarkColor = Color.Transparent,
    disabledCheckedBoxColor = CheckboxTokens.boxDisabledOn(ink),
    disabledBorderColor = CheckboxTokens.boxDisabledOn(ink),
    disabledUncheckedBorderColor = CheckboxTokens.edgeDisabled(ink),
    disabledUncheckedBoxColor = Color.Transparent,
    disabledIndeterminateBorderColor = CheckboxTokens.edgeDisabled(ink),
    disabledIndeterminateBoxColor = CheckboxTokens.boxDisabledOn(ink),
)
