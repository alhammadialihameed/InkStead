// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.CollectionInfo
import androidx.compose.ui.semantics.CollectionItemInfo
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.collectionInfo
import androidx.compose.ui.semantics.collectionItemInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/** A shape to draw: its [name] and [icon]. */
class InkShapeOption(val name: String, val icon: Painter)

/**
 * Shape picker (group 5, `design/elements/shape-picker.json`): the shapes the shape tool draws, in named [groups]
 * (Shapes, Lines and curves, Marks), one chosen ([selected] counts across the groups). Each is a radio button read with
 * its place in all shapes ("Pie, selected, radio button, 17 of 20"). Android ladder step: none, our own grid; put it in
 * an [InkPopover].
 */
@Composable
fun InkShapePicker(groups: List<Pair<String, List<InkShapeOption>>>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val total = groups.sumOf { it.second.size }
    var index = 0
    Column(modifier.selectableGroup().semantics { collectionInfo = CollectionInfo(total, 1) }, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        for ((name, shapes) in groups) {
            Text(name, style = MaterialTheme.typography.labelMedium, color = ShapePickerTokens.label(ink))
            FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                for (shape in shapes) {
                    val i = index++
                    val chosen = i == selected
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .size(48.dp)
                            .background(if (chosen) ShapePickerTokens.selected(ink) else Color.Transparent, RoundedCornerShape(10.dp))
                            .border(if (chosen) 1.5.dp else 0.dp, if (chosen) ShapePickerTokens.selectedEdge(ink) else Color.Transparent, RoundedCornerShape(10.dp))
                            .selectable(selected = chosen, role = Role.RadioButton, onClick = { onSelect(i) })
                            .semantics {
                                contentDescription = shape.name
                                collectionItemInfo = CollectionItemInfo(i, 1, 0, 1)
                            },
                    ) { Icon(shape.icon, contentDescription = null, tint = if (chosen) ShapePickerTokens.selectedIcon(ink) else ShapePickerTokens.icon(ink)) }
                }
            }
        }
    }
}

/**
 * Layers panel (group 5, `design/elements/layers-panel.json`), one row: a layer of the notebook, [selected] when it is
 * the one new ink goes to, its eye ([visible], read "Show, switch") and its [actions] (Hide, Lock, Move up, Move down)
 * as TalkBack's custom actions. [spoken] places it ("layer 2 of 4"). Android ladder step: native, a ListItem-like row.
 */
@Composable
fun InkLayerRow(
    name: String,
    spoken: String,
    selected: Boolean,
    onSelect: () -> Unit,
    visible: Boolean,
    onVisible: (Boolean) -> Unit,
    showLabel: String,
    modifier: Modifier = Modifier,
    actions: List<CustomAccessibilityAction> = emptyList(),
) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .background(if (selected) LayersPanelTokens.selected(ink) else Color.Transparent, RoundedCornerShape(10.dp))
            .border(if (selected) 1.5.dp else 0.dp, if (selected) LayersPanelTokens.selectedEdge(ink) else Color.Transparent, RoundedCornerShape(10.dp))
            .padding(start = 12.dp),
    ) {
        Text(
            name,
            style = MaterialTheme.typography.bodyLarge,
            color = if (selected) LayersPanelTokens.selectedText(ink) else LayersPanelTokens.text(ink),
            modifier = Modifier
                .weight(1f)
                .heightIn(min = 48.dp)
                .selectable(selected = selected, role = Role.RadioButton, onClick = onSelect)
                .semantics {
                    stateDescription = spoken
                    if (actions.isNotEmpty()) customActions = actions
                }
                .padding(vertical = 12.dp),
        )
        InkSwitch(checked = visible, onCheckedChange = onVisible, modifier = Modifier.semantics { contentDescription = showLabel })
    }
}

/**
 * Add page options (group 5, `design/elements/add-page-options.json`): the paper choices of the Add page sheet beside the
 * template tiles: paper color ([colors], radio swatches), [sizes] (a segmented control), Use for new pages (a switch)
 * and Add page. Android ladder step: native parts in our layout.
 */
@Composable
fun InkAddPageOptions(
    colorLabel: String,
    colors: List<InkSwatchColor>,
    color: Int,
    onColor: (Int) -> Unit,
    sizes: List<String>,
    size: Int,
    onSize: (Int) -> Unit,
    useForNewLabel: String,
    useForNew: Boolean,
    onUseForNew: (Boolean) -> Unit,
    addLabel: String,
    onAdd: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(colorLabel, style = MaterialTheme.typography.labelLarge, color = AddPageOptionsTokens.label(ink))
        InkSwatches(colors, color, onColor, highlighter = true)
        InkSegmented(sizes, size, onSize)
        InkSwitchRow(useForNewLabel, useForNew, onUseForNew)
        InkButton(addLabel, onAdd, modifier = Modifier.fillMaxWidth())
    }
}

/** A sticker: its [name] (read out) and its [art], drawn by the app. */
class InkSticker(val name: String, val art: @Composable () -> Unit)

/**
 * Sticker picker (group 5, `design/elements/sticker-picker.json`): stickers by group ([groups] as segments), a tap places
 * one ("Star, button, double-tap to place"). Android ladder step: none, our own grid with the groups as a segmented row.
 */
@Composable
fun InkStickerPicker(groups: List<String>, group: Int, onGroup: (Int) -> Unit, stickers: List<InkSticker>, onPlace: (Int) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        InkSegmented(groups, group, onGroup)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            stickers.forEachIndexed { i, sticker ->
                Surface(
                    onClick = { onPlace(i) },
                    shape = RoundedCornerShape(12.dp),
                    color = StickerPickerTokens.tile(ink),
                    border = BorderStroke(1.dp, StickerPickerTokens.tileEdge(ink)),
                    modifier = Modifier.size(64.dp).semantics { contentDescription = sticker.name },
                ) { Box(contentAlignment = Alignment.Center) { sticker.art() } }
            }
        }
    }
}

/**
 * Lock badge (group 5, `design/elements/lock-badge.json`): a lock with the word ([word], "Locked"), never the icon
 * alone, in the top trailing corner of a locked notebook or page. Android ladder step: none, our own badge; its item
 * reads it as part of its description ("Journal, locked").
 */
@Composable
fun InkLockBadge(word: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Surface(shape = RoundedCornerShape(8.dp), color = LockBadgeTokens.plate(ink), modifier = modifier) {
        Row(Modifier.padding(horizontal = 6.dp, vertical = 2.dp), horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(painterResource(InkIcon.Lock.res), contentDescription = null, tint = LockBadgeTokens.icon(ink), modifier = Modifier.size(14.dp))
            Text(word, style = MaterialTheme.typography.labelSmall, color = LockBadgeTokens.word(ink))
        }
    }
}

/**
 * Page thumbnail (group 5, `design/elements/page-thumbnail.json`): a page shown small, its [art] drawn by the app in
 * the page frame, its [number] under it; the [current] one ringed, a [bookmarked] one with the ribbon. A tap opens it,
 * a long press its menu. [spoken]: "Page 47, current page, bookmarked". Android ladder step: none, our own thumbnail.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun InkPageThumbnail(
    number: String,
    spoken: String,
    onOpen: () -> Unit,
    modifier: Modifier = Modifier,
    current: Boolean = false,
    bookmarked: Boolean = false,
    onLongPress: (() -> Unit)? = null,
    art: @Composable BoxScope.() -> Unit = {},
) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(6.dp)
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp),
        modifier = modifier
            .combinedClickable(onClick = onOpen, onLongClick = onLongPress, role = Role.Button)
            .semantics(mergeDescendants = true) {
                contentDescription = spoken
                selected = current
            },
    ) {
        Box(
            Modifier
                .size(width = 72.dp, height = 96.dp)
                .background(PageThumbnailTokens.page(ink), shape)
                .border(if (current) 2.5.dp else 1.dp, if (current) PageThumbnailTokens.ring(ink) else PageThumbnailTokens.edge(ink), shape),
        ) {
            art()
            if (bookmarked) Box(Modifier.align(Alignment.TopEnd).padding(end = 8.dp).size(width = 10.dp, height = 16.dp).background(PageThumbnailTokens.ribbon(ink)))
        }
        Text(number, style = MaterialTheme.typography.labelMedium, color = if (current) PageThumbnailTokens.numberCurrent(ink) else PageThumbnailTokens.number(ink))
    }
}

/**
 * Page strip (group 5, `design/elements/page-strip.json`): the pages along the leading edge on tablets ([vertical]) or
 * along the bottom on phones, [count] pages drawn by [page], Add page ([addLabel]) at the end. Android ladder step:
 * none, our own LazyColumn or LazyRow.
 */
@Composable
fun InkPageStrip(count: Int, addLabel: String, onAdd: () -> Unit, modifier: Modifier = Modifier, vertical: Boolean = true, addEnabled: Boolean = true, page: @Composable (Int) -> Unit) {
    val ink = LocalInkColors.current
    val add: @Composable () -> Unit = {
        Surface(
            onClick = onAdd,
            enabled = addEnabled,
            shape = RoundedCornerShape(6.dp),
            color = Color.Transparent,
            border = BorderStroke(1.dp, if (addEnabled) PageStripTokens.addEdge(ink) else PageStripTokens.disabled(ink)),
            modifier = Modifier.size(width = 72.dp, height = 96.dp).semantics { contentDescription = addLabel },
        ) { Box(contentAlignment = Alignment.Center) { Icon(painterResource(InkIcon.Plus.res), contentDescription = null, tint = if (addEnabled) PageStripTokens.addIcon(ink) else PageStripTokens.disabled(ink)) } }
    }
    Surface(color = PageStripTokens.fill(ink), modifier = modifier) {
        if (vertical) {
            LazyColumn(Modifier.width(104.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                items(count) { page(it) }
                item { add() }
            }
        } else {
            LazyRow(Modifier.height(140.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                items(count) { page(it) }
                item { add() }
            }
        }
    }
}

/** A heading in an outline: its [title], its [page] in words, its [level] (0 or 1), and whether it has children. */
class InkOutlineItem(val title: String, val page: String?, val level: Int, val hasChildren: Boolean = false)

/**
 * Outline (group 5, `design/elements/outline.json`): the headings of what you are reading, nested one level, the one
 * you are in ([current]) marked; a heading with children folds ([expanded]). Android ladder step: own style, rows with
 * our disclosure and indent ("Lab 3: springs, page 41, collapsed").
 */
@Composable
fun InkOutline(
    items: List<InkOutlineItem>,
    current: Int,
    expanded: Set<Int>,
    onOpen: (Int) -> Unit,
    onToggle: (Int) -> Unit,
    expandedLabel: String,
    collapsedLabel: String,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    Column(modifier.fillMaxWidth()) {
        var hiddenUnder = -1
        items.forEachIndexed { i, item ->
            if (item.level == 0) hiddenUnder = if (item.hasChildren && i !in expanded) i else -1
            if (item.level > 0 && hiddenUnder >= 0) return@forEachIndexed
            val on = i == current
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .background(if (on) OutlineTokens.currentFill(ink) else Color.Transparent, RoundedCornerShape(10.dp))
                    .clickable(enabled = item.page != null, role = Role.Button) { onOpen(i) }
                    .semantics(mergeDescendants = true) {
                        selected = on
                        if (item.hasChildren) stateDescription = if (i in expanded) expandedLabel else collapsedLabel
                    }
                    .padding(start = (12 + item.level * 20).dp, end = 4.dp),
            ) {
                Column(Modifier.weight(1f).padding(vertical = 8.dp)) {
                    Text(item.title, style = MaterialTheme.typography.bodyLarge, color = when { item.page == null -> OutlineTokens.disabled(ink); on -> OutlineTokens.currentText(ink); else -> OutlineTokens.heading(ink) }, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    if (item.page != null) Text(item.page, style = MaterialTheme.typography.bodySmall, color = OutlineTokens.page(ink))
                }
                if (item.hasChildren) {
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier.size(48.dp).toggleable(value = i in expanded, role = Role.Button, onValueChange = { onToggle(i) }),
                    ) {
                        Icon(painterResource(InkIcon.ChevronDown.res), contentDescription = null, tint = OutlineTokens.disclosure(ink), modifier = Modifier.rotate(if (i in expanded) 0f else if (rtl) 90f else -90f))
                    }
                }
            }
        }
    }
}

/**
 * Zoom window (group 5, `design/elements/zoom-window.json`): for small handwriting on tablets: a large writing area
 * ([area], the app's canvas) docked at the bottom with its [buttons]. The dashed box on the page is the canvas's own.
 * Android ladder step: none, our own panel; read as "[name], writing area".
 */
@Composable
fun InkZoomWindow(name: String, modifier: Modifier = Modifier, buttons: @Composable RowScope.() -> Unit = {}, area: @Composable BoxScope.() -> Unit) {
    val ink = LocalInkColors.current
    Surface(color = ZoomWindowTokens.panel(ink), border = BorderStroke(1.dp, ZoomWindowTokens.edge(ink)), modifier = modifier.fillMaxWidth().semantics { paneTitle = name }) {
        Column {
            Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), horizontalArrangement = Arrangement.End, content = buttons)
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(200.dp)
                    .padding(8.dp)
                    .background(ZoomWindowTokens.area(ink), RoundedCornerShape(10.dp))
                    .border(1.dp, ZoomWindowTokens.areaEdge(ink), RoundedCornerShape(10.dp)),
                content = area,
            )
        }
    }
}
