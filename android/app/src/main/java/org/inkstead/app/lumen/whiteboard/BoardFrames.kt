// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.whiteboard

import androidx.activity.compose.BackHandler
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
    writable: Boolean,
    transform: ViewTransform,
    frames: () -> List<CanvasObject>,
    onAdd: (String) -> Unit,
    onShow: (InkRect) -> Unit,
    onRestore: (ViewTransform) -> Unit,
    onExport: () -> Unit,
) {
    var menu by remember { mutableStateOf(false) }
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
        InkIconButton(painterResource(R.drawable.ic_grid), stringResource(R.string.canvas_frames), { menu = true },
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
            onCancel = { menu = false }, shape = InkSheetShape.Bottom) {
            Column(Modifier.fillMaxWidth().padding(Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                if (writable) InkButton(stringResource(R.string.canvas_add_frame), {
                    menu = false
                    onAdd(name)
                }, Modifier.fillMaxWidth().testTag("whiteboard.add"))
                InkButton(stringResource(R.string.canvas_present), {
                    original = transform
                    slides = available
                    index = 0
                    menu = false
                    onShow(available.first().visualBounds)
                }, Modifier.fillMaxWidth().testTag("whiteboard.present"), enabled = available.isNotEmpty(), style = InkButtonStyle.Secondary)
                InkButton(stringResource(R.string.more_export), {
                    menu = false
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

@Composable
internal fun BoardExportSheet(
    areas: List<InkRect?>,
    busy: Boolean,
    failed: Boolean,
    onExport: (BoardExport, Boolean) -> Unit,
    onNotebook: () -> Unit,
    onClose: () -> Unit,
) {
    var area by remember { mutableIntStateOf(0) }
    var png by remember { mutableStateOf(false) }
    var paper by remember { mutableStateOf(true) }
    val choice = BoardExport(areas[area], paper, png)
    InkSheet(title = stringResource(R.string.lumen_board_export), cancelLabel = stringResource(R.string.cancel),
        onCancel = onClose, modifier = Modifier.navigationBarsPadding(), skipPartiallyExpanded = true) {
        Column(Modifier.fillMaxWidth().padding(Spacing.s3),
            verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            InkSegmented(
                listOf("PDF", "PNG"), if (png) 1 else 0, { png = it == 1 },
                enabled = !busy, tags = listOf("whiteboard.pdf", "whiteboard.png"),
            )
            Column(Modifier.selectableGroup()) {
                areas.indices.forEach { index ->
                    val (label, tag) = when (index) {
                        0 -> stringResource(R.string.lumen_board_all) to "whole"
                        1 -> stringResource(R.string.lumen_board_view) to "view"
                        else -> stringResource(R.string.canvas_frame_name, index - 1) to "frame.${index - 1}"
                    }
                    Row(
                        Modifier.fillMaxWidth().testTag("whiteboard.$tag")
                            .selectable(area == index, enabled = !busy, role = Role.RadioButton) { area = index }
                            .padding(vertical = Spacing.s3),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                    ) {
                        InkRadio(area == index, null, enabled = !busy)
                        Text(label, color = LocalInkColors.current.onSurface)
                    }
                }
            }
            InkSwitchRow(stringResource(R.string.lumen_board_paper), paper, { paper = it },
                modifier = Modifier.testTag("whiteboard.paper"), enabled = !busy)
            if (failed) Text(stringResource(R.string.ex_export_failed), Modifier.testTag("whiteboard.failed"))
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                InkButton(stringResource(R.string.save), { onExport(choice, true) },
                    Modifier.weight(1f).testTag("whiteboard.save"), enabled = !busy)
                InkButton(stringResource(R.string.nb_share), { onExport(choice, false) },
                    Modifier.weight(1f).testTag("whiteboard.share"), enabled = !busy, style = InkButtonStyle.Secondary)
            }
            InkButton(stringResource(R.string.canvas_notebook_export), onNotebook, Modifier.fillMaxWidth().testTag("whiteboard.notebook"),
                enabled = !busy, style = InkButtonStyle.Quiet)
        }
    }
}
