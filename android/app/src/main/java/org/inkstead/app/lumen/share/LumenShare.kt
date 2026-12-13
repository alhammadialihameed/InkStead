// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.share

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.sheetSurface
import org.inkstead.app.reader.ReaderSheetOrDialog
import org.inkstead.app.ui.currentWidthClass
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkRadio
import org.inkstead.inkdesign.LumenCard
import org.inkstead.inkdesign.LumenSettingsTile
import org.inkstead.inkdesign.LumenSurfaces
import org.inkstead.inkdesign.LumenTileHue
import org.inkstead.inkdesign.SelectionPillTokens
import org.inkstead.inkdesign.lumenCard
import org.inkstead.inkdesign.lumenSelected

internal fun isolatedSize(size: String) = "\u2066$size\u2069"

internal data class FormatTile(val name: Int, val icon: Int, val hue: LumenTileHue, val hint: Int)

internal val notebookTiles = listOf(
    FormatTile(R.string.nb_export_format_pdf, R.drawable.ic_pdf, LumenTileHue.Red, R.string.lumen_share_pdf),
    FormatTile(R.string.nb_export_format_images, R.drawable.ic_image, LumenTileHue.Green, R.string.lumen_share_images),
    FormatTile(R.string.lumen_share_ink, R.drawable.ic_notebook, LumenTileHue.Blue, R.string.nb_export_format_notebook),
)

internal val pdfTiles = listOf(
    FormatTile(R.string.doc_export_flattened, R.drawable.ic_pdf, LumenTileHue.Red, R.string.doc_export_flattened_hint),
    FormatTile(R.string.lumen_share_layers, R.drawable.ic_note, LumenTileHue.Blue, R.string.doc_export_layers_hint),
    FormatTile(R.string.lumen_share_original, R.drawable.ic_file, LumenTileHue.Slate, R.string.doc_export_original_hint),
)

/** Keep the action outside the scrolling options and open fully even on a short phone. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun LumenExportSheet(
    tag: String,
    title: String,
    tiles: List<FormatTile>,
    selected: Int,
    onSelect: (Int) -> Unit,
    estimate: String,
    enabled: Boolean,
    actionTag: String,
    onExport: () -> Unit,
    onDismiss: () -> Unit,
    content: @Composable () -> Unit,
) {
    val body: @Composable () -> Unit = {
        val ink = LocalInkColors.current
        // One surface from the title to the Export button, as the boards draw it: the cards carry the contrast,
        // not a lighter strip above and below the options.
        Column(Modifier.fillMaxWidth().background(ink.sheetSurface).testTag("lumenExport")) {
            Row(Modifier.padding(horizontal = Spacing.s4), verticalAlignment = Alignment.CenterVertically) {
                Text(title, Modifier.weight(1f).semantics { heading() }, style = MaterialTheme.typography.titleLarge, color = ink.onSurface)
                InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.cancel), onDismiss, Modifier.testTag("exportCancel"))
            }
            Column(
                Modifier.weight(1f, fill = false)
                    .verticalScroll(rememberScrollState()).padding(Spacing.s4),
                verticalArrangement = Arrangement.spacedBy(Spacing.s3),
            ) {
                FormatCards(tiles, selected, onSelect)
                LumenCard(Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                        content()
                    }
                }
            }
            InkButton(
                stringResource(R.string.export_action_with_size, isolatedSize(estimate)),
                onExport,
                Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3).fillMaxWidth().heightIn(min = 48.dp).testTag(actionTag),
                enabled = enabled,
                icon = painterResource(R.drawable.ic_kb_export),
            )
        }
    }
    if (currentWidthClass().isCompact) {
        InkBottomSheet(
            onDismiss, Modifier.testTag(tag), rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = LocalInkColors.current.sheetSurface,
        ) { body() }
    } else {
        ReaderSheetOrDialog(onDismiss, tag) { body() }
    }
}

@Composable
private fun FormatCards(tiles: List<FormatTile>, selected: Int, onSelect: (Int) -> Unit) {
    val ink = LocalInkColors.current
    Text(stringResource(R.string.nb_export_format), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
    BoxWithConstraints(Modifier.fillMaxWidth().selectableGroup()) {
        val stack = maxWidth < 288.dp * LocalDensity.current.fontScale
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            tiles.indices.chunked(if (stack) 1 else tiles.size).forEach { group ->
                Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    group.forEach { index ->
                        val tile = tiles[index]
                        val chosen = selected == index
                        Column(
                            Modifier.weight(1f).fillMaxHeight().lumenCard().lumenSelected(chosen, LumenSurfaces.cardRadius)
                                .selectable(chosen, role = Role.RadioButton) { onSelect(index) }
                                .testTag("exportFormat$index").padding(horizontal = Spacing.s1, vertical = Spacing.s3),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                        ) {
                            LumenSettingsTile(painterResource(if (chosen) R.drawable.ic_check else tile.icon), tile.hue)
                            Text(
                                stringResource(tile.name), textAlign = TextAlign.Center, style = MaterialTheme.typography.labelLarge,
                                color = if (chosen) SelectionPillTokens.labelSelected(ink) else ink.onSurface,
                            )
                        }
                    }
                }
            }
        }
    }
    Text(stringResource(tiles[selected].hint), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
}

/** Only completed exports supply a byte count. Never fall back to an estimate here. */
internal fun resultText(context: android.content.Context, message: String, bytes: Long): String {
    if (bytes <= 0L) return message
    val size = android.text.format.Formatter.formatFileSize(context, bytes)
    return context.getString(R.string.lumen_share_result, message, isolatedSize(size))
}

@Composable
internal fun LumenExportResult(title: String) {
    Row(
        Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.testTag("lumenExportResult"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
    ) {
        LumenSettingsTile(painterResource(R.drawable.ic_check), LumenTileHue.Green)
        Text(title, style = MaterialTheme.typography.titleLarge)
    }
}

@Composable
internal fun LumenPageChoice(label: String, selected: Boolean, tag: String, enabled: Boolean = true, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Row(
        Modifier.fillMaxWidth().heightIn(min = 48.dp).lumenSelected(selected, 16.dp)
            .selectable(selected, enabled = enabled, role = Role.RadioButton, onClick = onClick)
            // The selection bar ends 9 dp in; this keeps the radio clear of it.
            .testTag(tag).padding(start = Spacing.s4, end = Spacing.s2),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
    ) {
        InkRadio(selected, onClick = null, enabled = enabled)
        Text(
            label,
            style = MaterialTheme.typography.bodyMedium,
            color = when {
                !enabled -> ink.onSurfaceMuted
                selected -> SelectionPillTokens.labelSelected(ink)
                else -> ink.onSurface
            },
        )
    }
}

@Composable
internal fun LumenSharePreview(text: String, files: Boolean) {
    Row(
        Modifier.fillMaxWidth().lumenCard().padding(Spacing.s3),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
    ) {
        LumenSettingsTile(painterResource(if (files) R.drawable.ic_file else R.drawable.ic_note), LumenTileHue.Blue)
        Text(text, style = MaterialTheme.typography.bodyLarge, color = LocalInkColors.current.onSurface,
            maxLines = 3, overflow = TextOverflow.Ellipsis)
    }
}
