// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.library.LibraryPaths

/*
 * Select in the library (#313, design f1 "Select", Android tablet `f1_select`): "Select" in the
 * toolbar starts it; the bar then says how many are picked, with Select all and Done; every cover
 * gets a check at its top start; a floating bar holds Move, Pin, Color, Export and Delete.
 */

/** What is picked in a folder; paths, so a picked item survives a reload of the listing. */
data class LibrarySelection(val active: Boolean = false, val picked: Set<String> = emptySet()) {
    fun toggle(path: String) = copy(picked = if (path in picked) picked - path else picked + path)

    /** A folder carries its contents with it, so each move covers a different part of the tree. */
    fun toggleForMove(path: String): LibrarySelection {
        if (path in picked) return toggle(path)
        val remaining = picked.filterNot { LibraryPaths.isInside(it, path) || LibraryPaths.isInside(path, it) }
        return copy(picked = remaining.toSet() + path)
    }
}

/** "Select" at the end of the folder's toolbar: a quiet text button. */
@Composable
fun SelectButton(onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Text(
        stringResource(R.string.select_action),
        style = MaterialTheme.typography.labelLarge,
        fontWeight = FontWeight.SemiBold,
        color = ink.accent,
        modifier = Modifier
            .clip(RoundedCornerShape(12.dp))
            .clickable(role = Role.Button, onClick = onClick)
            .heightIn(min = 48.dp)
            .padding(horizontal = Spacing.s3, vertical = 14.dp)
            .testTag("selectButton"),
    )
}

/**
 * The toolbar while selecting: "3 selected" over the folder's name, then Select all and Done (a
 * 64 dp small top app bar). On a phone Select all sits first and Done last, with the count between.
 */
@Composable
fun SelectToolbar(count: Int, folderTitle: String, compact: Boolean, onSelectAll: () -> Unit, onDone: () -> Unit) {
    val ink = LocalInkColors.current
    val title: @Composable (Modifier) -> Unit = { modifier ->
        Column(modifier) {
            Text(
                pluralStringResource(R.plurals.select_count, count, count),
                style = MaterialTheme.typography.titleLarge.copy(fontSize = 22.sp),
                color = ink.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.semantics { heading() }.testTag("selectCount"),
            )
            if (!compact) {
                Text(folderTitle, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 64.dp)
            .padding(horizontal = Spacing.s4)
            .testTag("selectToolbar"),
    ) {
        if (compact) {
            QuietAction(stringResource(R.string.select_all), "selectAll", onSelectAll)
            Box(Modifier.weight(1f), contentAlignment = Alignment.Center) { title(Modifier) }
        } else {
            title(Modifier.weight(1f))
            QuietAction(stringResource(R.string.select_all), "selectAll", onSelectAll)
        }
        Surface(
            onClick = onDone,
            shape = RoundedCornerShape(12.dp),
            color = ink.accent,
            contentColor = ink.onAccent,
            modifier = Modifier.heightIn(min = 44.dp).testTag("selectDone"),
        ) {
            Box(contentAlignment = Alignment.Center, modifier = Modifier.padding(horizontal = Spacing.s4, vertical = 10.dp)) {
                Text(stringResource(R.string.done), style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

/**
 * The toolbar while selecting in Lumen (board `lb-selbar`): Done selecting as a close at the start, how many are
 * picked, and Select all at the end. The actions are in the floating bar below.
 */
@Composable
fun LumenSelectToolbar(count: Int, onSelectAll: () -> Unit, onDone: () -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 64.dp)
            .padding(horizontal = Spacing.s1)
            .testTag("selectToolbar"),
    ) {
        org.inkstead.inkdesign.InkIconButton(
            painterResource(R.drawable.ic_close),
            stringResource(R.string.lumen_lib_done_selecting),
            onDone,
            modifier = Modifier.testTag("selectDone"),
            tint = ink.onSurface,
        )
        Text(
            pluralStringResource(R.plurals.select_count, count, count),
            style = MaterialTheme.typography.titleLarge,
            color = ink.onSurface,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f).semantics { heading() }.testTag("selectCount"),
        )
        QuietAction(stringResource(R.string.select_all), "selectAll", onSelectAll)
    }
}

@Composable
private fun QuietAction(label: String, tag: String, onClick: () -> Unit) {
    Text(
        label,
        style = MaterialTheme.typography.labelLarge,
        fontWeight = FontWeight.SemiBold,
        color = LocalInkColors.current.accent,
        maxLines = 1,
        modifier = Modifier
            .clip(RoundedCornerShape(12.dp))
            .clickable(role = Role.Button, onClick = onClick)
            .heightIn(min = 48.dp)
            .padding(horizontal = Spacing.s3, vertical = 14.dp)
            .testTag(tag),
    )
}

/**
 * The check on a cover while selecting: a 28 dp circle, ringed in the lasso color when not
 * picked, filled with it and a check when picked.
 */
@Composable
fun SelectCheck(picked: Boolean, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val state = stringResource(if (picked) R.string.select_picked else R.string.select_not_picked)
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .size(28.dp)
            .clip(CircleShape)
            .background(if (picked) ink.lasso else ink.page)
            .border(2.dp, ink.lasso, CircleShape)
            .semantics { stateDescription = state }
            .testTag(if (picked) "selectCheck-on" else "selectCheck-off"),
    ) {
        if (picked) Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.onAccent, modifier = Modifier.size(18.dp))
    }
}

/** The border of a picked cover: a 3 dp ring in the accent. */
@Composable
fun pickedBorder(): BorderStroke = BorderStroke(3.dp, LocalInkColors.current.accent)

/** One action of the selection bar. */
class SelectAction(@DrawableRes val icon: Int, val label: String, val tag: String, val enabled: Boolean, val danger: Boolean = false, val onClick: () -> Unit)

/**
 * The actions for what is picked: a floating bar at the bottom of the content on a tablet
 * (surface raised, elevation 3, 28 dp corners), a full-width bar on a phone. Icons over labels.
 */
@Composable
fun SelectionBar(actions: List<SelectAction>, compact: Boolean, modifier: Modifier = Modifier, lumen: Boolean = false) {
    val ink = LocalInkColors.current
    // Lumen (LumenFlags library): the bar floats on a phone too, inset from the edges; e-ink has no shadow, an edge.
    val eink = org.inkstead.app.design.LocalEink.current
    val floating = !compact || lumen
    Surface(
        shape = if (floating) RoundedCornerShape(28.dp) else RoundedCornerShape(0.dp),
        color = ink.surfaceRaised,
        shadowElevation = if (lumen && eink) 0.dp else 3.dp,
        tonalElevation = if (lumen) 0.dp else 3.dp,
        border = if (lumen && eink) BorderStroke(1.dp, ink.outlineStrong) else null,
        modifier = modifier
            .then(if (compact && lumen) Modifier.padding(horizontal = Spacing.s3) else Modifier)
            .then(if (compact) Modifier.fillMaxWidth() else Modifier)
            .testTag("selectionBar"),
    ) {
        Row(
            horizontalArrangement = if (compact) Arrangement.SpaceEvenly else Arrangement.spacedBy(Spacing.s1),
            modifier = Modifier.padding(horizontal = Spacing.s2, vertical = Spacing.s1),
        ) {
            actions.forEach { action ->
                val tint = when {
                    !action.enabled -> ink.onSurfaceMuted
                    action.danger -> ink.danger
                    else -> ink.accent
                }
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(2.dp),
                    modifier = Modifier
                        .clip(RoundedCornerShape(16.dp))
                        .clickable(enabled = action.enabled, role = Role.Button, onClick = action.onClick)
                        .widthIn(min = 64.dp)
                        .heightIn(min = 56.dp)
                        .padding(horizontal = Spacing.s2, vertical = Spacing.s1)
                        .testTag(action.tag),
                ) {
                    Icon(painterResource(action.icon), contentDescription = null, tint = tint, modifier = Modifier.size(24.dp))
                    Text(action.label, style = MaterialTheme.typography.labelMedium, color = tint, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                }
            }
        }
    }
}
