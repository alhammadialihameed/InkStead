// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.whiteboard

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.InkBottomSheet
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.sheetSurface
import org.inkstead.app.ink.CanvasObject
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.Json
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.ViewTransform
import org.inkstead.inkdesign.*

internal fun frameJson(view: InkRect, title: String): String {
    val rect = view.inset(minOf(view.width, view.height) * 0.1f)
    return Json.write(linkedMapOf(
        "type" to "frame", "title" to title, "rot" to 0,
        "x" to rect.x, "y" to rect.y, "w" to rect.width, "h" to rect.height,
    ))
}

internal fun orderedFrames(objects: List<CanvasObject>) = objects
    .filter { it.kind == ObjectKind.Frame && it.w > 0 && it.h > 0 }
    .sortedWith(compareBy({ it.z }, { it.id }))

@Composable
internal fun FrameControls(
    compact: Boolean,
    menu: Boolean,
    onMenu: (Boolean) -> Unit,
    writable: Boolean,
    transform: ViewTransform,
    frames: () -> List<CanvasObject>,
    onAdd: (String) -> Unit,
    onShow: (InkRect) -> Unit,
    onRestore: (ViewTransform) -> Unit,
    onExport: () -> Unit,
) {
    var slides by remember { mutableStateOf(emptyList<CanvasObject>()) }
    var index by remember { mutableIntStateOf(0) }
    var original by remember { mutableStateOf(transform) }
    val ink = LocalInkColors.current
    fun finish() {
        slides = emptyList()
        onRestore(original)
    }
    BackHandler(slides.isNotEmpty()) { finish() }
    if (slides.isEmpty()) {
        if (!compact) InkIconButton(painterResource(R.drawable.ic_grid), stringResource(R.string.canvas_frames), { onMenu(true) },
            modifier = Modifier.testTag("whiteboard.frames"), tint = ink.onSurface)
    } else {
        fun go(to: Int) {
            index = to
            onShow(slides[to].visualBounds)
        }
        InkIconButton(painterResource(R.drawable.ic_chevron_left), stringResource(R.string.doc_form_previous),
            { go(index - 1) }, enabled = index > 0, tint = ink.onSurface, modifier = Modifier.testTag("whiteboard.previous"))
        Text(stringResource(R.string.lumen_nb_page_of, index + 1, slides.size), color = ink.onSurface)
        InkIconButton(painterResource(R.drawable.ic_chevron_right), stringResource(R.string.doc_form_next),
            { go(index + 1) }, enabled = index < slides.lastIndex, tint = ink.onSurface, modifier = Modifier.testTag("whiteboard.next"))
        InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.close), ::finish,
            modifier = Modifier.testTag("whiteboard.end"), tint = ink.onSurface)
    }
    if (menu) {
        val available = remember { frames() }
        val name = stringResource(R.string.canvas_frame_name, available.size + 1)
        InkSheet(title = stringResource(R.string.canvas_frames), cancelLabel = stringResource(R.string.cancel),
            onCancel = { onMenu(false) }, shape = InkSheetShape.Bottom) {
            Column(Modifier.fillMaxWidth().padding(Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                if (writable) InkButton(stringResource(R.string.canvas_add_frame), {
                    onMenu(false)
                    onAdd(name)
                }, Modifier.fillMaxWidth().testTag("whiteboard.add"))
                InkButton(stringResource(R.string.canvas_present), {
                    original = transform
                    slides = available
                    index = 0
                    onMenu(false)
                    onShow(available.first().visualBounds)
                }, Modifier.fillMaxWidth().testTag("whiteboard.present"), enabled = available.isNotEmpty(), style = InkButtonStyle.Secondary)
                InkButton(stringResource(R.string.more_export), {
                    onMenu(false)
                    onExport()
                }, Modifier.fillMaxWidth().testTag("whiteboard.export"), style = InkButtonStyle.Quiet)
            }
        }
    }
}

internal data class BoardExport(val area: InkRect?, val paper: Boolean, val png: Boolean) {
    val format get() = if (png) "png" else "pdf"
    val mime get() = if (png) "image/png" else "application/pdf"
}

internal fun exportAreas(view: InkRect, frames: List<CanvasObject>): List<InkRect?> =
    listOf(null, view) + frames.map { it.visualBounds }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun BoardExportSheet(
    areas: List<InkRect?>,
    busy: Boolean,
    failed: Boolean,
    onExport: (BoardExport, Boolean) -> Unit,
    onNotebook: () -> Unit,
    onClose: () -> Unit,
    frameNames: List<String?> = emptyList(),
) {
    var area by remember { mutableIntStateOf(0) }
    var png by remember { mutableStateOf(false) }
    var paper by remember { mutableStateOf(true) }
    val choice = BoardExport(areas[area], paper, png)
    val ink = LocalInkColors.current
    val card = RoundedCornerShape(20.dp)
    InkBottomSheet(
        onClose, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = ink.sheetSurface,
    ) {
        Column(Modifier.fillMaxWidth().background(ink.sheetSurface).verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(stringResource(R.string.lumen_board_export), style = MaterialTheme.typography.titleLarge, color = ink.onSurface)
            Row(Modifier.fillMaxWidth().selectableGroup(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                listOf("PDF", "PNG").forEachIndexed { index, format ->
                    val active = png == (index == 1)
                    Box(
                        Modifier.weight(1f).heightIn(min = 48.dp).clip(RoundedCornerShape(50))
                            .background(if (active) ink.accent else ink.accentContainer)
                            .testTag("whiteboard.${format.lowercase()}")
                            .selectable(active, enabled = !busy, role = Role.RadioButton) { png = index == 1 },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(format, color = if (active) ink.onAccent else ink.onAccentContainer, style = MaterialTheme.typography.labelLarge)
                    }
                }
            }
            Column(Modifier.selectableGroup().clip(card).background(ink.surfaceRaised)) {
                areas.indices.forEach { index ->
                    val (label, tag) = when (index) {
                        0 -> stringResource(R.string.lumen_board_all) to "whole"
                        1 -> stringResource(R.string.lumen_board_view) to "view"
                        else -> (frameNames.getOrNull(index - 2) ?: stringResource(R.string.canvas_frame_name, index - 1)) to
                            "frame.${index - 1}"
                    }
                    Row(
                        Modifier.fillMaxWidth().heightIn(min = 52.dp).testTag("whiteboard.$tag")
                            .background(if (area == index) ink.accentContainer else ink.surfaceRaised)
                            .selectable(area == index, enabled = !busy, role = Role.RadioButton) { area = index }
                            .padding(horizontal = 16.dp, vertical = Spacing.s2),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                    ) {
                        InkRadio(area == index, null, enabled = !busy)
                        Text(label, color = if (area == index) ink.onAccentContainer else ink.onSurface)
                    }
                }
            }
            InkSwitchRow(stringResource(R.string.lumen_board_paper), paper, { paper = it },
                modifier = Modifier.background(ink.surfaceRaised, card).padding(horizontal = 12.dp).testTag("whiteboard.paper"), enabled = !busy)
            if (failed) Text(stringResource(R.string.ex_export_failed), Modifier.testTag("whiteboard.failed"))
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                InkButton(stringResource(R.string.save), { onExport(choice, true) },
                    Modifier.weight(1f).testTag("whiteboard.save"), enabled = !busy)
                InkButton(stringResource(R.string.nb_share), { onExport(choice, false) },
                    Modifier.weight(1f).background(ink.accentContainer, RoundedCornerShape(50)).testTag("whiteboard.share"),
                    enabled = !busy, style = InkButtonStyle.Quiet)
            }
            InkButton(stringResource(R.string.canvas_notebook_export), onNotebook, Modifier.fillMaxWidth().testTag("whiteboard.notebook"),
                enabled = !busy, style = InkButtonStyle.Quiet)
        }
    }
}
