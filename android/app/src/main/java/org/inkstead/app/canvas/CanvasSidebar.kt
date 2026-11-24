// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.LayerInfo
import java.util.concurrent.TimeUnit
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/** The tabs of the editor's sidebar once the canvas is there (PEN-20, PAG-11). */
/** A pill in the Style A look: accent container when on, raised surface otherwise. */
@Composable
fun CvChip(label: String, selected: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Text(
        text = label,
        style = MaterialTheme.typography.labelLarge,
        color = if (selected) ink.onAccentContainer else ink.onSurface,
        maxLines = 1,
        modifier = modifier
            .clip(RoundedCornerShape(999.dp))
            .background(if (selected) ink.accentContainer else ink.surfaceRaised)
            .border(1.dp, if (selected) ink.accentContainer else ink.outline, RoundedCornerShape(999.dp))
            .clickable(onClick = onClick)
            .semantics { role = Role.Button; this.selected = selected }
            .padding(horizontal = 12.dp, vertical = 7.dp),
    )
}

/** A floating card like the pen box and the lasso bar. */
@Composable
fun CvCard(modifier: Modifier = Modifier, radius: Dp = 20.dp, content: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(radius),
        border = BorderStroke(1.dp, ink.outline),
        shadowElevation = 6.dp,
        modifier = modifier,
        content = content,
    )
}

@Composable
fun SegmentedTabs(tabs: List<String>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .background(ink.surfaceSunken)
            .padding(3.dp),
    ) {
        tabs.forEachIndexed { i, label ->
            val on = i == selected
            Text(
                text = label,
                // 13 sp as in the prototype's tabs, so four of them fit the 300 dp panel.
                style = MaterialTheme.typography.labelLarge.copy(fontSize = 13.sp),
                fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium,
                color = if (on) ink.accent else ink.onSurface,
                textAlign = TextAlign.Center,
                maxLines = 1,
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(10.dp))
                    .background(if (on) ink.surfaceRaised else ink.surfaceSunken)
                    .clickable { onSelect(i) }
                    .semantics { role = Role.Tab; this.selected = on }
                    .padding(vertical = 8.dp),
            )
        }
    }
}

/** Layers of the notebook, top first as in drawing apps (PEN-20). */
@Composable
fun LayersPanel(canvas: CanvasController, state: CanvasState) {
    val ink = LocalInkColors.current
    var renaming by remember { mutableStateOf<LayerInfo?>(null) }
    val live = state.layers.filter { !it.isDeleted }.sortedByDescending { it.order }
    val deleted = state.layers.filter { it.isDeleted }
    val defaultName = stringResource(R.string.cv_layer_default_name, live.size + 1)
    Column(Modifier.padding(Spacing.s3)) {
        LazyColumn(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            items(live, key = { it.id }) { layer ->
                LayerRow(canvas, layer, active = layer.id == state.activeLayer, count = live.size, onRename = { renaming = layer })
            }
            if (deleted.isNotEmpty()) {
                item {
                    Text(
                        stringResource(R.string.cv_deleted_layers),
                        style = MaterialTheme.typography.labelLarge,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(top = Spacing.s4),
                    )
                }
                items(deleted, key = { "d-" + it.id }) { layer ->
                    val days = layer.deletedAtMs?.let { 30 - TimeUnit.MILLISECONDS.toDays(System.currentTimeMillis() - it).toInt() }?.coerceAtLeast(0) ?: 30
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(layer.name, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
                            Text(stringResource(R.string.cv_days_left, days), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                        }
                        InkButton(stringResource(R.string.cv_restore), { canvas.restoreLayer(layer.id) }, style = InkButtonStyle.Quiet, enabled = live.size < MAX_LAYERS)
                    }
                }
            }
        }
        if (live.size >= MAX_LAYERS) {
            Text(
                stringResource(R.string.cv_layers_full, MAX_LAYERS),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(horizontal = Spacing.s2, vertical = Spacing.s1),
            )
        }
        TextButton(
            onClick = { canvas.addLayer(defaultName) },
            enabled = live.size < MAX_LAYERS,
            modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).testTag("addLayer"),
        ) {
            Icon(painterResource(R.drawable.ic_plus), contentDescription = null)
            Text(stringResource(R.string.cv_add_layer), modifier = Modifier.padding(start = Spacing.s2))
        }
    }
    renaming?.let { layer ->
        TextPrompt(
            title = stringResource(R.string.cv_rename_layer),
            initial = layer.name,
            onDismiss = { renaming = null },
            onConfirm = { canvas.renameLayer(layer.id, it); renaming = null },
        )
    }
}

@Composable
private fun LayerRow(canvas: CanvasController, layer: LayerInfo, active: Boolean, count: Int, onRename: () -> Unit) {
    val ink = LocalInkColors.current
    var menu by remember { mutableStateOf(false) }
    Surface(
        color = if (active) ink.accentContainer else ink.surfaceRaised,
        shape = RoundedCornerShape(12.dp),
        border = BorderStroke(1.dp, if (active) ink.accentContainer else ink.outline),
        modifier = Modifier
            .fillMaxWidth()
            .clickable { canvas.setActiveLayer(layer.id) }
            .semantics { selected = active },
    ) {
        Column(Modifier.padding(horizontal = Spacing.s2, vertical = Spacing.s1)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = { canvas.setLayerVisible(layer.id, !layer.visible) }) {
                    Icon(
                        painterResource(if (layer.visible) R.drawable.ic_eye else R.drawable.ic_cv_eye_off),
                        contentDescription = stringResource(if (layer.visible) R.string.cv_hide_layer else R.string.cv_show_layer),
                        tint = if (layer.visible) ink.onSurface else ink.onSurfaceMuted,
                    )
                }
                Column(Modifier.weight(1f)) {
                    Text(
                        layer.name,
                        style = MaterialTheme.typography.bodyLarge,
                        color = if (active) ink.onAccentContainer else ink.onSurface,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    if (layer.hiddenOnPage) {
                        Text(stringResource(R.string.cv_hidden_on_page), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    }
                }
                IconButton(onClick = { canvas.setLayerLocked(layer.id, !layer.locked) }) {
                    Icon(
                        painterResource(if (layer.locked) R.drawable.ic_lock else R.drawable.ic_cv_unlock),
                        contentDescription = stringResource(if (layer.locked) R.string.cv_unlock_layer else R.string.cv_lock_layer),
                        tint = if (layer.locked) ink.onSurface else ink.onSurfaceMuted,
                    )
                }
                Box {
                    IconButton(onClick = { menu = true }) { Icon(painterResource(R.drawable.ic_more), contentDescription = stringResource(R.string.more)) }
                    InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                        DropdownMenuItem(text = { Text(stringResource(R.string.cv_rename)) }, onClick = { menu = false; onRename() })
                        DropdownMenuItem(
                            text = { Text(stringResource(if (layer.hiddenOnPage) R.string.cv_show_on_page else R.string.cv_hide_on_page)) },
                            onClick = { menu = false; canvas.setLayerHiddenOnPage(layer.id, !layer.hiddenOnPage) },
                        )
                        DropdownMenuItem(text = { Text(stringResource(R.string.cv_duplicate)) }, enabled = count < MAX_LAYERS, onClick = { menu = false; canvas.duplicateLayer(layer.id) })
                        if (layer.order > 0) {
                            DropdownMenuItem(text = { Text(stringResource(R.string.cv_merge_down)) }, onClick = { menu = false; canvas.mergeLayerDown(layer.id) })
                        }
                        if (layer.order < count - 1) {
                            DropdownMenuItem(text = { Text(stringResource(R.string.cv_move_up)) }, onClick = { menu = false; canvas.moveLayer(layer.id, layer.order + 1) })
                        }
                        if (layer.order > 0) {
                            DropdownMenuItem(text = { Text(stringResource(R.string.cv_move_down)) }, onClick = { menu = false; canvas.moveLayer(layer.id, layer.order - 1) })
                        }
                        if (count > 1) {
                            DropdownMenuItem(text = { Text(stringResource(R.string.cv_delete)) }, onClick = { menu = false; canvas.deleteLayer(layer.id) })
                        }
                    }
                }
            }
            if (active) {
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = Spacing.s3, end = Spacing.s3)) {
                    Text(stringResource(R.string.cv_opacity), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    var opacity by remember(layer.id, layer.opacity) { mutableStateOf(layer.opacity) }
                    Slider(
                        value = opacity,
                        onValueChange = { opacity = it },
                        onValueChangeFinished = { canvas.setLayerOpacity(layer.id, opacity) },
                        valueRange = 0.1f..1f,
                        modifier = Modifier.weight(1f).padding(start = Spacing.s2),
                    )
                }
            }
        }
    }
}

/**
 * The outline (PAG-11): headings that point to places in the notebook. It indents from the start
 * side, so from the right in Arabic; Compose mirrors the padding for right-to-left layouts.
 */
@Composable
fun OutlinePanel(
    canvas: CanvasController,
    state: CanvasState,
    onAddHere: () -> Unit,
    /** Headings found in the handwriting (flow 2, Pages A4), under the outline's own. */
    found: List<org.inkstead.app.ink.HandwritingHeading> = emptyList(),
    currentPageId: String? = null,
    onFound: (org.inkstead.app.ink.HandwritingHeading) -> Unit = {},
) {
    val ink = LocalInkColors.current
    var collapsed by rememberSaveable { mutableStateOf(setOf<String>()) }
    var opened by rememberSaveable { mutableStateOf(setOf<String>()) }
    var renaming by remember { mutableStateOf<org.inkstead.app.ink.OutlineItem?>(null) }
    val rows = OutlineTree.rows(state.outline, collapsed, opened, state.prefs.outlineLevels)
    Column(Modifier.padding(Spacing.s3)) {
        if (rows.isEmpty() && found.isEmpty()) {
            Text(
                stringResource(R.string.cv_outline_empty),
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                modifier = Modifier.weight(1f).padding(Spacing.s2),
            )
        } else {
            LazyColumn(Modifier.weight(1f).testTag("outlineList")) {
                items(rows, key = { it.item.id }) { row ->
                    var menu by remember { mutableStateOf(false) }
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 44.dp)
                            .clickable(enabled = !row.item.pageDeleted) { canvas.openOutline(row.item) }
                            .padding(start = (row.depth * 16).dp),
                    ) {
                        if (row.hasChildren) {
                            IconButton(onClick = {
                                if (row.expanded) { collapsed = collapsed + row.item.id; opened = opened - row.item.id } else { opened = opened + row.item.id; collapsed = collapsed - row.item.id }
                            }) {
                                Icon(
                                    painterResource(if (row.expanded) R.drawable.ic_chevron_down else R.drawable.ic_chevron_right),
                                    contentDescription = stringResource(if (row.expanded) R.string.collapse else R.string.expand),
                                )
                            }
                        } else {
                            Spacer(Modifier.width(48.dp))
                        }
                        Column(Modifier.weight(1f)) {
                            Text(
                                row.item.title,
                                style = if (row.depth == 0) MaterialTheme.typography.titleSmall else MaterialTheme.typography.bodyMedium,
                                color = if (row.item.pageDeleted) ink.onSurfaceMuted else ink.onSurface,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                            if (row.item.pageDeleted) {
                                Text(stringResource(R.string.cv_page_deleted), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                            }
                        }
                        Box {
                            IconButton(onClick = { menu = true }) { Icon(painterResource(R.drawable.ic_more), contentDescription = stringResource(R.string.more)) }
                            InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                                DropdownMenuItem(text = { Text(stringResource(R.string.cv_rename)) }, onClick = { menu = false; renaming = row.item })
                                DropdownMenuItem(text = { Text(stringResource(R.string.cv_indent)) }, onClick = { menu = false; canvas.indentOutline(row.item.id) })
                                DropdownMenuItem(text = { Text(stringResource(R.string.cv_outdent)) }, onClick = { menu = false; canvas.outdentOutline(row.item.id) })
                                DropdownMenuItem(text = { Text(stringResource(R.string.cv_move_up)) }, onClick = { menu = false; canvas.moveOutline(row.item.id, up = true) })
                                DropdownMenuItem(text = { Text(stringResource(R.string.cv_move_down)) }, onClick = { menu = false; canvas.moveOutline(row.item.id, up = false) })
                                DropdownMenuItem(text = { Text(stringResource(R.string.cv_delete)) }, onClick = { menu = false; canvas.deleteOutline(row.item.id) })
                            }
                        }
                    }
                }
                if (found.isNotEmpty()) {
                    if (rows.isNotEmpty()) {
                        item(key = "found-title") {
                            Text(
                                stringResource(R.string.outline_in_handwriting),
                                style = MaterialTheme.typography.labelLarge,
                                color = ink.onSurfaceMuted,
                                modifier = Modifier.padding(top = Spacing.s4, bottom = Spacing.s2).semantics { heading() },
                            )
                        }
                    }
                    item(key = "found-hint") { FoundHint() }
                    items(found, key = { "found-${it.pageId}-${it.y}" }) { h -> FoundRow(h, current = h.level == 0 && h.pageId == currentPageId) { onFound(h) } }
                }
            }
        }
        HorizontalDivider(color = ink.outline)
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.padding(top = Spacing.s2)) {
            TextButton(onClick = onAddHere, modifier = Modifier.weight(1f).testTag("addOutline")) {
                Icon(painterResource(R.drawable.ic_plus), contentDescription = null)
                Text(stringResource(R.string.cv_add_heading), modifier = Modifier.padding(start = Spacing.s2))
            }
            InkButton(stringResource(R.string.cv_sort_by_page), { canvas.sortOutline() }, style = InkButtonStyle.Quiet)
        }
    }
    renaming?.let { item ->
        TextPrompt(
            title = stringResource(R.string.cv_rename),
            initial = item.title,
            onDismiss = { renaming = null },
            onConfirm = { canvas.renameOutline(item.id, it); renaming = null },
        )
    }
}

/** A one-line text prompt (names, link targets, alt text). */
@Composable
fun TextPrompt(title: String, initial: String, onDismiss: () -> Unit, onConfirm: (String) -> Unit, hint: String? = null) {
    var text by remember { mutableStateOf(initial) }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            OutlinedTextField(
                value = text,
                onValueChange = { text = it },
                singleLine = true,
                placeholder = hint?.let { h -> { Text(h) } },
                modifier = Modifier.fillMaxWidth().testTag("textPrompt"),
            )
        },
        confirmButton = { InkButton(stringResource(R.string.done), { onConfirm(text.trim()) }, style = InkButtonStyle.Quiet, enabled = text.isNotBlank()) },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

/** A small round swatch for fills, tape and text colors. */
@Composable
fun CvSwatch(argb: Int?, selected: Boolean, label: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(36.dp)
            .clip(RoundedCornerShape(999.dp))
            .clickable(onClick = onClick)
            .semantics { role = Role.Button; this.selected = selected; contentDescription = label },
    ) {
        Box(
            Modifier
                .size(26.dp)
                .then(if (selected) Modifier.border(2.dp, ink.accent, RoundedCornerShape(999.dp)).padding(3.dp) else Modifier)
                .clip(RoundedCornerShape(999.dp))
                .background(if (argb != null) androidx.compose.ui.graphics.Color(argb) else ink.surface)
                .border(1.dp, ink.outline, RoundedCornerShape(999.dp)),
        )
    }
}

/** "Headings found in your handwriting. Tap one to jump there." on the accent container (flow 2, Pages A4). */
@Composable
private fun FoundHint() {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier
            .fillMaxWidth()
            .padding(bottom = Spacing.s2)
            .clip(androidx.compose.foundation.shape.RoundedCornerShape(10.dp))
            .background(ink.accentContainer)
            .padding(horizontal = 10.dp, vertical = Spacing.s2)
            .testTag("foundHint"),
    ) {
        Icon(painterResource(R.drawable.ic_sym_pencil), contentDescription = null, tint = ink.onAccentContainer, modifier = Modifier.size(16.dp))
        Text(stringResource(R.string.outline_found_hint), style = MaterialTheme.typography.bodySmall, color = ink.onAccentContainer)
    }
}

/** A heading found in the handwriting, in Caveat as on the board, indented by level, with its page. */
@Composable
private fun FoundRow(h: org.inkstead.app.ink.HandwritingHeading, current: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val label = stringResource(R.string.outline_found_row, h.title, h.pageIndex + 1)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 44.dp)
            .clip(androidx.compose.foundation.shape.RoundedCornerShape(10.dp))
            .background(if (current) ink.surfaceRaised else androidx.compose.ui.graphics.Color.Transparent)
            .clickable(onClick = onClick)
            .semantics(mergeDescendants = true) { contentDescription = label; heading() }
            .padding(start = (12 + h.level * 20).dp, end = 12.dp)
            .testTag("foundHeading"),
    ) {
        Text(
            h.title,
            style = MaterialTheme.typography.titleMedium.copy(
                fontFamily = androidx.compose.ui.text.font.FontFamily(androidx.compose.ui.text.font.Font(R.font.caveat_medium)),
                fontSize = if (h.level == 0) 22.sp else 20.sp,
                lineHeight = 24.sp,
            ),
            color = if (current) ink.accent else ink.onSurface,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        Text("${h.pageIndex + 1}", style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
    }
}
