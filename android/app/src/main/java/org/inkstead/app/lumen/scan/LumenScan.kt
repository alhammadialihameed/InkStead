// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.scan

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.scan.ScanDestination
import org.inkstead.app.scan.ScanFilter
import org.inkstead.app.scan.ScanFlow
import org.inkstead.app.scan.ScanMode
import org.inkstead.app.scan.ScanPage
import org.inkstead.app.scan.ToolButton
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkSheet
import org.inkstead.inkdesign.LumenMotionMode
import org.inkstead.inkdesign.LumenSettingsTile
import org.inkstead.inkdesign.LumenTileHue
import org.inkstead.inkdesign.lumenMotionMode
import org.inkstead.inkdesign.lumenSelected
import sh.calvin.reorderable.ReorderableItem
import sh.calvin.reorderable.rememberReorderableLazyListState

@Composable
internal fun lumenScan() = LocalAppSettings.current?.lumen?.scan == true

// Join the date and extension for display. The name that goes to Save keeps its original characters.
private val marks = Regex("[\u200e\u200f\u2066-\u2069]")
private val runs = Regex("""[\p{IsLatin}\p{Nd}](?:[\p{IsLatin}\p{Nd}._ /-]*[\p{IsLatin}\p{Nd}])?""")

internal fun scanPath(value: String): String = runs.replace(marks.replace(value, "")) { "\u2066${it.value}\u2069" }

/** Keep space for the document in short landscape windows. */
@Composable
internal fun ScanFooter(actions: @Composable () -> Unit, strip: @Composable () -> Unit) {
    if (LocalConfiguration.current.screenHeightDp < 500) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(3f)) { actions() }
            Box(Modifier.weight(2f)) { strip() }
        }
    } else {
        actions()
        strip()
    }
}

@Composable
internal fun ScanStrip(
    pages: List<ScanPage>,
    current: Int,
    onMove: (Int, Int) -> Unit,
    onSelect: (Int) -> Unit,
    onAdd: () -> Unit,
    thumbnail: @Composable (ScanPage) -> ImageBitmap?,
) {
    val ink = LocalInkColors.current
    val list = rememberLazyListState()
    val latest by rememberUpdatedState(pages)
    val reorder = rememberReorderableLazyListState(list) { from, to ->
        val start = latest.indexOfFirst { it.id == from.key }
        val end = latest.indexOfFirst { it.id == to.key }
        if (start >= 0 && end >= 0) onMove(start, end)
    }
    val motion = lumenMotionMode()
    LaunchedEffect(current, motion) {
        if (current in pages.indices) {
            val first = maxOf(0, current - 1)
            if (motion == LumenMotionMode.Full) list.animateScrollToItem(first) else list.scrollToItem(first)
        }
    }
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val earlier = stringResource(if (rtl) R.string.scan_move_right else R.string.scan_move_left)
    val later = stringResource(if (rtl) R.string.scan_move_left else R.string.scan_move_right)
    val shape = RoundedCornerShape(10.dp)
    Row(
        Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s2),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2, Alignment.CenterHorizontally),
    ) {
        LazyRow(
            state = list,
            modifier = Modifier.weight(1f, fill = false).testTag("scanStrip"),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            itemsIndexed(pages, key = { _, page -> page.id }) { index, page ->
                ReorderableItem(reorder, key = page.id) { dragging ->
                    val on = index == current
                    val label = stringResource(R.string.scan_scanned_page, index + 1)
                    Box(
                        Modifier.longPressDraggableHandle().size(56.dp, 76.dp).clip(shape).background(ink.page)
                            .border(if (on || dragging) 2.dp else 1.dp, if (on || dragging) ink.accent else ink.outline, shape)
                            .clickable(role = Role.Tab) { onSelect(index) }
                            .semantics(mergeDescendants = true) {
                                contentDescription = label
                                selected = on
                                customActions = buildList {
                                    if (index > 0) add(CustomAccessibilityAction(earlier) { onMove(index, index - 1); true })
                                    if (index < pages.lastIndex) add(CustomAccessibilityAction(later) { onMove(index, index + 1); true })
                                }
                            }.testTag("scanStripPage-$index"),
                    ) {
                        thumbnail(page)?.let { Image(it, null, Modifier.matchParentSize(), contentScale = ContentScale.Fit) }
                        Text(
                            String.format(LocalConfiguration.current.locales[0], "%d", index + 1),
                            style = MaterialTheme.typography.labelSmall,
                            color = if (on) ink.onAccent else ink.onSurface,
                            modifier = Modifier.align(Alignment.BottomStart).padding(Spacing.s1)
                                .background(if (on) ink.accent else ink.surfaceRaised, RoundedCornerShape(6.dp))
                                .padding(horizontal = Spacing.s1),
                        )
                    }
                }
            }
        }
        InkIconButton(
            painterResource(R.drawable.ic_plus), stringResource(R.string.scan_add_pages), onAdd,
            modifier = Modifier.size(56.dp, 76.dp).background(ink.surfaceSunken, shape).testTag("scanAddPages"),
            tint = ink.onSurface,
        )
    }
}

@Composable
private fun ScanFilters(
    current: ScanFilter,
    names: Map<ScanFilter, String>,
    onPick: (ScanFilter) -> Unit,
    onAll: () -> Unit,
) {
    val ink = LocalInkColors.current
    Row(
        Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = Spacing.s2),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
    ) {
        Row(Modifier.selectableGroup(), horizontalArrangement = Arrangement.spacedBy(Spacing.s1)) {
            ScanFilter.entries.forEach { filter ->
                val on = current == filter
                val label = names.getValue(filter)
                val short = when (filter) {
                    ScanFilter.Original, ScanFilter.Colour -> label
                    ScanFilter.Greyscale -> stringResource(R.string.lumen_scan_gray)
                    ScanFilter.BlackAndWhite -> stringResource(R.string.lumen_scan_bw)
                }
                Row(
                    Modifier.clip(RoundedCornerShape(50)).background(if (on) ink.accentContainer else ink.surfaceSunken)
                        .lumenSelected(on).selectable(on, role = Role.RadioButton) { onPick(filter) }
                        .semantics { contentDescription = label }.heightIn(min = 48.dp)
                        .padding(horizontal = Spacing.s3).testTag("scanFilter-${filter.name}"),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
                ) {
                    if (on) Icon(painterResource(R.drawable.ic_check), null, Modifier.size(16.dp), tint = ink.onAccentContainer)
                    Text(short, color = if (on) ink.onAccentContainer else ink.onSurface, style = MaterialTheme.typography.labelLarge)
                }
            }
        }
        val all = stringResource(R.string.scan_use_for_all)
        InkButton(
            stringResource(R.string.lumen_scan_all), onAll, style = InkButtonStyle.Quiet,
            modifier = Modifier.heightIn(min = 48.dp).semantics { contentDescription = all }.testTag("scanFilterAll"),
        )
    }
}

@Composable
internal fun ScanChoice(value: ScanDestination, on: Boolean, icon: Int, title: Int, sub: Int, onPick: () -> Unit) {
    val ink = LocalInkColors.current
    val hue = when (value) {
        ScanDestination.Pdf -> LumenTileHue.Red
        ScanDestination.NotebookPages -> LumenTileHue.Orange
        ScanDestination.NoteAttachment -> LumenTileHue.Blue
    }
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(if (on) ink.accentContainer else ink.surfaceSunken)
            .lumenSelected(on, 20.dp).selectable(on, role = Role.RadioButton, onClick = onPick)
            .padding(Spacing.s3).testTag("scanDest-${value.name}"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
    ) {
        LumenSettingsTile(painterResource(icon), hue)
        Column(Modifier.weight(1f)) {
            Text(stringResource(title), style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
            Text(stringResource(sub), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        if (on) Icon(painterResource(R.drawable.ic_check), null, tint = ink.onAccentContainer)
    }
}

@Composable
internal fun ScanActions(
    filter: ScanFilter,
    names: Map<ScanFilter, String>,
    onPick: (ScanFilter) -> Unit,
    onAll: () -> Unit,
    onCrop: () -> Unit,
    onRotate: () -> Unit,
    onRetake: () -> Unit,
    onDelete: () -> Unit,
) {
    val ink = LocalInkColors.current
    Column(
        Modifier.fillMaxWidth().padding(top = Spacing.s2).testTag("scanTools"),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(Spacing.s1),
    ) {
        Row(
            Modifier.testTag("lumen.scan.actions").horizontalScroll(rememberScrollState()).background(ink.surfaceRaised, RoundedCornerShape(26.dp))
                .padding(horizontal = Spacing.s2),
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        ) {
            ToolButton(R.drawable.ic_crop, R.string.scan_crop, "scanCrop", onClick = onCrop)
            ToolButton(R.drawable.ic_rotate, R.string.scan_rotate, "scanRotate", onClick = onRotate)
            ToolButton(R.drawable.ic_camera, R.string.scan_retake, "scanRetake", onClick = onRetake)
            ToolButton(R.drawable.ic_trash, R.string.scan_delete, "scanDelete", tint = ink.danger, onClick = onDelete)
        }
        ScanFilters(filter, names, onPick, onAll)
    }
}

@Composable
internal fun Modifier.scanBanner(): Modifier =
    if (lumenScan()) padding(horizontal = Spacing.s3, vertical = Spacing.s1).clip(RoundedCornerShape(20.dp)) else this

@Composable
internal fun DiscardScan(count: Int, onKeep: () -> Unit, onDiscard: () -> Unit) {
    InkSheet(
        title = pluralStringResource(R.plurals.scan_discard_title, count, count),
        cancelLabel = stringResource(R.string.scan_keep),
        onCancel = onKeep,
        modifier = Modifier.testTag("scanDiscardDialog"),
    ) {
        Column(Modifier.padding(Spacing.s4), verticalArrangement = Arrangement.spacedBy(Spacing.s4)) {
            Text(stringResource(R.string.scan_discard_body), color = LocalInkColors.current.onSurface)
            InkButton(
                stringResource(R.string.scan_discard), onDiscard, style = InkButtonStyle.Danger,
                modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).testTag("scanDiscardConfirm"),
            )
        }
    }
}

@Composable
internal fun ScanModes(flow: ScanFlow, busy: Boolean) {
    val ink = org.inkstead.app.design.InkTokens.Theme.DARK.colors
    if (flow.retake < 0) {
        Row(
            Modifier.horizontalScroll(rememberScrollState()).selectableGroup(),
            horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
        ) {
            ScanMode.entries.forEach { mode ->
                val selected = flow.mode == mode
                val label = when (mode) {
                    ScanMode.Document -> R.string.lumen_scan_document
                    ScanMode.Whiteboard -> R.string.lumen_scan_board
                    ScanMode.Book -> R.string.lumen_scan_book
                }
                Row(
                    Modifier.clip(RoundedCornerShape(50))
                        .background(if (selected) ink.accentContainer else ink.surfaceSunken)
                        .lumenSelected(selected)
                        .selectable(selected, enabled = !busy, role = Role.RadioButton) { flow.chooseMode(mode) }
                        .heightIn(min = 48.dp).padding(horizontal = Spacing.s3).testTag("scanMode-$mode"),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (selected) Icon(painterResource(R.drawable.ic_check), null, Modifier.size(16.dp), tint = ink.onAccentContainer)
                    Text(stringResource(label), color = if (selected) ink.onAccentContainer else ink.onSurface,
                        style = MaterialTheme.typography.labelLarge)
                }
            }
        }
    }
    val hint = when {
        flow.retake >= 0 -> R.string.scan_hint
        flow.mode == ScanMode.Book -> R.string.lumen_scan_fold
        flow.mode == ScanMode.Whiteboard -> R.string.lumen_scan_ink
        else -> R.string.scan_hint
    }
    Text(stringResource(hint), color = ink.onSurface, style = MaterialTheme.typography.bodySmall)
}
