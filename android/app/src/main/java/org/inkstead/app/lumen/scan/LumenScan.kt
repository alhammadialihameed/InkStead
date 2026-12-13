// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.scan

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.FlowRow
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
import org.inkstead.app.scan.ScanFilter
import org.inkstead.app.scan.ScanFlow
import org.inkstead.app.scan.ScanMode
import org.inkstead.app.scan.ScanPage
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkSheet
import org.inkstead.inkdesign.LumenMotionMode
import org.inkstead.inkdesign.lumenMotionMode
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
    onSave: () -> Unit,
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
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        LazyRow(
            state = list,
            modifier = Modifier.weight(1f).testTag("scanStrip"),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            itemsIndexed(pages, key = { _, page -> page.id }) { index, page ->
                ReorderableItem(reorder, key = page.id) { dragging ->
                    val on = index == current
                    val label = stringResource(R.string.scan_scanned_page, index + 1)
                    Box(
                        Modifier.longPressDraggableHandle().size(56.dp, 76.dp).clip(shape).background(ink.page)
                            .border(2.dp, if (on || dragging) ink.accentFill else androidx.compose.ui.graphics.Color.Transparent, shape)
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
                            color = ink.onAccentFill,
                            modifier = Modifier.align(Alignment.BottomStart).padding(Spacing.s1)
                                .background(ink.accentFill, RoundedCornerShape(50))
                                .padding(horizontal = Spacing.s1),
                        )
                    }
                }
            }
            item(key = "add") {
                InkIconButton(
                    painterResource(R.drawable.ic_plus), stringResource(R.string.scan_add_pages), onAdd,
                    modifier = Modifier.size(56.dp, 76.dp).background(ink.surfaceSunken, shape).testTag("scanAddPages"),
                    tint = ink.onSurface,
                )
            }
        }
        InkButton(stringResource(R.string.save), onSave,
            modifier = Modifier.testTag("scanSaveOpen"), icon = painterResource(R.drawable.ic_check))
    }
}

@Composable
private fun CameraModeChip(label: String, on: Boolean, tag: String, enabled: Boolean, pick: () -> Unit) {
    val ink = org.inkstead.app.design.InkTokens.Theme.DARK.colors
    val shape = RoundedCornerShape(8.dp)
    val color = if (on) ink.surface else ink.onSurface
    val fill = if (on) ink.onSurface else ink.scrim
    Row(
        Modifier.clip(shape).selectable(on, enabled = enabled, role = Role.RadioButton, onClick = pick)
            .testTag(tag).heightIn(min = 48.dp).padding(vertical = 8.dp)
            .background(fill, shape).then(if (on) Modifier else Modifier.border(1.dp, ink.outline, shape))
            .padding(start = if (on) 8.dp else 16.dp, end = 16.dp, top = 6.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        if (on) Icon(painterResource(R.drawable.ic_check), null, Modifier.size(18.dp), tint = color)
        Text(label, color = color, style = MaterialTheme.typography.labelLarge, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold)
    }
}

@Composable
internal fun ScanActions(
    filter: ScanFilter,
    names: Map<ScanFilter, String>,
    onPick: (ScanFilter) -> Unit,
    onCrop: () -> Unit,
    onRotate: () -> Unit,
    onRetake: () -> Unit,
    onDelete: () -> Unit,
) {
    val ink = LocalInkColors.current
    val config = LocalConfiguration.current
    val scroll = config.screenHeightDp < 600 || androidx.compose.ui.platform.LocalDensity.current.fontScale > 1.3f
    Column(
        Modifier.fillMaxWidth().padding(top = Spacing.s2).testTag("scanTools"),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        val gap = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally)
        FlowRow(
            Modifier.testTag("lumen.scan.actions").then(if (scroll) Modifier.horizontalScroll(rememberScrollState()) else Modifier)
                .padding(horizontal = 16.dp), horizontalArrangement = gap,
        ) {
            @Composable
            fun Action(icon: Int, label: Int, tag: String, click: () -> Unit) {
                InkButton(
                    onClick = click, style = InkButtonStyle.Quiet,
                    modifier = Modifier.testTag(tag).background(ink.accentContainer, RoundedCornerShape(50)),
                ) {
                    Icon(painterResource(icon), null, Modifier.size(18.dp), tint = ink.onAccentContainer)
                    androidx.compose.foundation.layout.Spacer(Modifier.size(8.dp))
                    Text(stringResource(label), style = MaterialTheme.typography.labelLarge, color = ink.onAccentContainer)
                }
            }
            Action(R.drawable.ic_crop, R.string.scan_crop, "scanCrop", onCrop)
            Action(R.drawable.ic_rotate, R.string.scan_rotate, "scanRotate", onRotate)
            Action(R.drawable.ic_undo, R.string.scan_retake, "scanRetake", onRetake)
            if (config.screenWidthDp < 600) {
                InkIconButton(painterResource(R.drawable.ic_trash), stringResource(R.string.scan_delete), onDelete,
                    modifier = Modifier.testTag("scanDelete"), tint = ink.onSurface)
            }
        }
        FlowRow(
            Modifier.then(if (scroll) Modifier.horizontalScroll(rememberScrollState()) else Modifier)
                .padding(horizontal = 16.dp).selectableGroup(), horizontalArrangement = gap,
        ) {
            ScanFilter.entries.forEach { choice ->
                org.inkstead.inkdesign.InkFilterChip(
                    names.getValue(choice), choice == filter, { onPick(choice) },
                    modifier = Modifier.testTag("scanFilter-${choice.name}").semantics { selected = choice == filter },
                )
            }
        }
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
    if (flow.retake >= 0) return
    Row(Modifier.horizontalScroll(rememberScrollState()).selectableGroup(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        ScanMode.entries.forEach { mode ->
            val label = when (mode) {
                ScanMode.Document -> R.string.lumen_scan_document
                ScanMode.Whiteboard -> R.string.lumen_scan_board
                ScanMode.Book -> R.string.lumen_scan_book
            }
            CameraModeChip(stringResource(label), flow.mode == mode, "scanMode-$mode", enabled = !busy) {
                flow.chooseMode(mode)
            }
        }
    }
}
