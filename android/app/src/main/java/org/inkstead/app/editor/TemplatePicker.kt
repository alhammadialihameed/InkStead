// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.AddPosition
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.Templates

/** Display name of a template; unknown names (newer cores) are shown as they are. */
@Composable
fun templateName(name: String): String = when (name) {
    "blank" -> stringResource(R.string.template_blank)
    "lined" -> stringResource(R.string.template_lined)
    "dotted" -> stringResource(R.string.template_dotted)
    "grid" -> stringResource(R.string.template_grid)
    else -> name.replaceFirstChar { it.uppercase() }
}

/**
 * The paper sheet (PAG-03, PAG-04, PAG-07). For a new page it also asks where the page goes; for
 * "Change paper" it only picks the template.
 */
@Composable
fun TemplatePicker(
    templates: List<String>,
    initial: String,
    forNewPage: Boolean,
    onDismiss: () -> Unit,
    onConfirm: (template: String, position: AddPosition) -> Unit,
) {
    val ink = LocalInkColors.current
    var chosen by remember { mutableStateOf(templates.firstOrNull { it == initial } ?: templates.firstOrNull() ?: "blank") }
    var position by remember { mutableStateOf(AddPosition.AfterCurrent) }
    InkDialog(onDismissRequest = onDismiss) {
        Surface(
            color = ink.surfaceRaised,
            shape = RoundedCornerShape(24.dp),
            modifier = Modifier
                .widthIn(max = 640.dp)
                .testTag("templatePicker"),
        ) {
            Column(Modifier.padding(Spacing.s6), verticalArrangement = Arrangement.spacedBy(Spacing.s4)) {
                Text(
                    stringResource(if (forNewPage) R.string.add_page else R.string.change_paper),
                    style = MaterialTheme.typography.titleLarge,
                    color = ink.onSurface,
                )
                Text(stringResource(R.string.paper), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                LazyVerticalGrid(
                    columns = GridCells.Adaptive(minSize = 96.dp),
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                    verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                    modifier = Modifier.heightIn(max = 360.dp),
                ) {
                    items(templates, key = { it }) { name ->
                        val on = name == chosen
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            modifier = Modifier
                                .clip(RoundedCornerShape(12.dp))
                                .selectable(selected = on, role = Role.RadioButton, onClick = { chosen = name })
                                .padding(Spacing.s1)
                                .testTag("template-$name"),
                        ) {
                            TemplatePreview(
                                name,
                                Modifier
                                    .fillMaxWidth()
                                    .aspectRatio(PenDefaults.A4_WIDTH / PenDefaults.A4_HEIGHT)
                                    .clip(RoundedCornerShape(4.dp))
                                    .border(if (on) 3.dp else 1.dp, if (on) ink.accent else ink.outline, RoundedCornerShape(4.dp)),
                            )
                            Text(
                                templateName(name),
                                style = MaterialTheme.typography.labelLarge,
                                fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal,
                                color = if (on) ink.accent else ink.onSurface,
                                modifier = Modifier.padding(top = Spacing.s1),
                            )
                        }
                    }
                }
                if (forNewPage) {
                    Text(stringResource(R.string.where), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalAlignment = Alignment.CenterVertically) {
                        listOf(
                            AddPosition.AfterCurrent to R.string.position_after,
                            AddPosition.BeforeCurrent to R.string.position_before,
                            AddPosition.AtEnd to R.string.position_end,
                        ).forEach { (pos, label) ->
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(10.dp))
                                    .selectable(selected = position == pos, role = Role.RadioButton, onClick = { position = pos })
                                    .padding(end = Spacing.s2),
                            ) {
                                RadioButton(
                                    selected = position == pos,
                                    onClick = null,
                                    colors = RadioButtonDefaults.colors(selectedColor = ink.accent),
                                )
                                Text(stringResource(label), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
                            }
                        }
                    }
                    Text(stringResource(R.string.paper_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Spacer(Modifier.weight(1f))
                    TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) }
                    Spacer(Modifier.width(Spacing.s2))
                    TextButton(onClick = { onConfirm(chosen, position) }, modifier = Modifier.testTag("templateConfirm")) {
                        Text(stringResource(if (forNewPage) R.string.add_page else R.string.apply))
                    }
                }
            }
        }
    }
}

@Composable
fun TemplatePreview(name: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val pattern = remember(name) { Templates.pattern(name, PenDefaults.A4_WIDTH, PenDefaults.A4_HEIGHT) }
    Canvas(modifier) {
        drawRect(ink.page)
        val k = size.width / PenDefaults.A4_WIDTH
        withTransform({ scale(k, k, pivot = Offset.Zero) }) {
            val w = maxOf(Templates.LINE_WIDTH, 1f / k)
            for (l in pattern.lines) drawLine(ink.templateLine, Offset(l.x1, l.y1), Offset(l.x2, l.y2), strokeWidth = w)
            for ((x, y) in pattern.dots) drawCircle(ink.templateLine, radius = maxOf(pattern.dotRadius * 1.5f, w), center = Offset(x, y))
        }
    }
}
