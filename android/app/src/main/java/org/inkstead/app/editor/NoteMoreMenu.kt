// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkSwitch

/** A group of the note's More: its rows, each a composable that emits zero or more rows. */
typealias MoreGroup = List<@Composable () -> Unit>

/**
 * One row of the note's More (flow 2, `e2-more`): 48 dp, the icon, the words, and a shortcut or a
 * switch at the end. A row closes the menu before it acts; a switch acts and leaves it open.
 */
@Composable
fun MoreItem(
    icon: Int,
    label: String,
    tag: String,
    close: () -> Unit,
    danger: Boolean = false,
    shortcut: String? = null,
    switch: Boolean? = null,
    /** False dims the row (Material 3 menus: disabled, not removed). */
    enabled: Boolean = true,
    onClick: () -> Unit,
) {
    val ink = LocalInkColors.current
    DropdownMenuItem(
        text = { Text(label, color = if (danger) ink.danger else ink.onSurface) },
        leadingIcon = { Icon(painterResource(icon), contentDescription = null, tint = if (danger) ink.danger else ink.onSurfaceMuted, modifier = Modifier.size(22.dp)) },
        trailingIcon = when {
            switch != null -> ({ InkSwitch(checked = switch, onCheckedChange = null) })
            shortcut != null -> ({ Text(shortcut, style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted) })
            else -> null
        },
        onClick = {
            if (switch == null) close()
            onClick()
        },
        enabled = enabled,
        // The row's own colors don't dim, so the whole row does.
        modifier = Modifier.testTag(tag).then(if (enabled) Modifier else Modifier.alpha(DIMMED)),
    )
}

/** How much a dimmed row shows (Material 3: disabled content at 38 %). */
internal const val DIMMED = 0.38f

/**
 * The note's More (#174, flow 2): the page, how you work, the notebook, and Delete page last in the
 * danger color. On a tablet a menu from the More button, in two columns when the window is wide
 * (`e2-more`); on a phone a bottom sheet of grouped cards with More and Done on top
 * (`e2-phone-more`; Material 3: a bottom sheet instead of a long menu on compact screens).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun NoteMoreMenu(open: Boolean, compact: Boolean, wide: Boolean, onDismiss: () -> Unit, groups: List<MoreGroup>) {
    val ink = LocalInkColors.current
    if (compact) {
        if (!open) return
        // Tall at once, as `e2-phone-more` draws it: the title and Done stay on top and the cards scroll.
        InkBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
            Column(Modifier.fillMaxWidth().testTag("moreSheet")) {
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4)) {
                    Text(stringResource(R.string.more), style = MaterialTheme.typography.titleMedium, color = ink.onSurface, modifier = Modifier.weight(1f))
                    InkButton(stringResource(R.string.done), onDismiss, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("moreDone"))
                }
                Column(
                    verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                    modifier = Modifier
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = Spacing.s4)
                        .padding(bottom = Spacing.s4)
                        .navigationBarsPadding(),
                ) {
                    for (group in groups) {
                        Column(
                            Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(16.dp))
                                .background(ink.surfaceRaised),
                        ) {
                            for (row in group) row()
                        }
                    }
                }
            }
        }
    } else {
        InkDropdownMenu(expanded = open, onDismissRequest = onDismiss) {
            if (wide) {
                // The rows fill the first column, then the second, so Delete page ends the second.
                TwoColumns(Modifier.testTag("moreMenu")) {
                    for (group in groups) for (row in group) row()
                }
            } else {
                Column(Modifier.testTag("moreMenu")) {
                    groups.forEachIndexed { i, group ->
                        if (i > 0) HorizontalDivider()
                        for (row in group) row()
                    }
                }
            }
        }
    }
}

/** Lays its children out in two columns of [columnWidth], the first half on the leading side. */
@Composable
private fun TwoColumns(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Layout(content, modifier) { measurables, _ ->
        val width = 270.dp.roundToPx()
        val placeables = measurables.map { it.measure(Constraints(minWidth = width, maxWidth = width)) }
        val half = placeables.size / 2
        val first = placeables.take(half)
        val second = placeables.drop(half)
        layout(width * 2, maxOf(first.sumOf { it.height }, second.sumOf { it.height })) {
            var y = 0
            first.forEach { it.placeRelative(0, y); y += it.height }
            y = 0
            second.forEach { it.placeRelative(width, y); y += it.height }
        }
    }
}
