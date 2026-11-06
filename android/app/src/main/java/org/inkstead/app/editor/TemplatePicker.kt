// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedButton
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.style.TextAlign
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
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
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
import androidx.compose.ui.window.DialogProperties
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
 * The paper sheet (PAG-03, PAG-04, PAG-07), laid out as flow 2's Templates A1: the close button and
 * the title, the papers in a grid with the options beside them (under them when narrow or with very
 * large text), and the summary with Cancel and Add page at the foot. For "Change paper" it only
 * picks the template.
 */
@Composable
fun TemplatePicker(
    templates: List<String>,
    initial: String,
    forNewPage: Boolean,
    onDismiss: () -> Unit,
    onConfirm: (template: String, position: AddPosition) -> Unit,
    /** The page the new one takes its size from (the core copies its neighbor's), for the summary. */
    pageWidth: Float = PenDefaults.A4_WIDTH,
    pageHeight: Float = PenDefaults.A4_HEIGHT,
) {
    val ink = LocalInkColors.current
    // The prototype's order: Blank, Lined, Grid, Dotted, then any paper a newer core adds.
    val ordered = remember(templates) { TemplateOrder.sort(templates) }
    var chosen by remember { mutableStateOf(templates.firstOrNull { it == initial } ?: templates.firstOrNull() ?: "blank") }
    var position by remember { mutableStateOf(AddPosition.AfterCurrent) }
    // As wide as the prototype's sheet (840), not the platform's narrow dialog.
    InkDialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            color = ink.surfaceRaised,
            shape = RoundedCornerShape(22.dp),
            modifier = Modifier
                .padding(Spacing.s6)
                .widthIn(max = 840.dp)
                .testTag("templatePicker"),
        ) {
            BoxWithConstraints {
                val stacked = maxWidth < 600.dp || LocalDensity.current.fontScale > 1.4f
                Column {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                        modifier = Modifier.heightIn(min = 64.dp).padding(horizontal = Spacing.s4),
                    ) {
                        val close = stringResource(R.string.close)
                        Box(
                            contentAlignment = Alignment.Center,
                            modifier = Modifier
                                .size(44.dp)
                                .clip(RoundedCornerShape(12.dp))
                                .background(ink.surface)
                                .clickable(onClick = onDismiss)
                                .semantics { contentDescription = close; role = Role.Button },
                        ) {
                            Icon(painterResource(R.drawable.ic_close), contentDescription = null, tint = ink.onSurface)
                        }
                        Text(
                            stringResource(if (forNewPage) R.string.add_page else R.string.change_paper),
                            style = MaterialTheme.typography.titleMedium,
                            color = ink.onSurface,
                            textAlign = TextAlign.Center,
                            modifier = Modifier.weight(1f).semantics { heading() },
                        )
                        Spacer(Modifier.width(44.dp))
                    }
                    HorizontalDivider(color = ink.surfaceSunken)
                    // The categories with papers: only Paper so far (Planners, Study, Music and
                    // My templates wait for templates of their own).
                    if (forNewPage) {
                        Row(Modifier.padding(start = Spacing.s6, end = Spacing.s6, top = Spacing.s4)) {
                            Text(
                                stringResource(R.string.paper_category),
                                style = MaterialTheme.typography.labelLarge,
                                color = ink.surface,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(999.dp))
                                    .background(ink.onSurface)
                                    .semantics { selected = true }
                                    .padding(horizontal = 14.dp, vertical = 7.dp)
                                    .testTag("paperCategory"),
                            )
                        }
                    }
                    if (stacked) {
                        Column(
                            verticalArrangement = Arrangement.spacedBy(Spacing.s4),
                            modifier = Modifier
                                .weight(1f, fill = false)
                                .verticalScroll(rememberScrollState())
                                .padding(horizontal = Spacing.s6, vertical = Spacing.s4),
                        ) {
                            PaperGrid(ordered, chosen, columns = 3) { chosen = it }
                            PaperOptions(forNewPage, position) { position = it }
                        }
                    } else {
                        Row(Modifier.weight(1f, fill = false).height(IntrinsicSize.Min)) {
                            Box(Modifier.weight(1f).padding(horizontal = Spacing.s6, vertical = Spacing.s4)) {
                                PaperGrid(ordered, chosen, columns = 5) { chosen = it }
                            }
                            Box(Modifier.width(1.dp).fillMaxHeight().background(ink.surfaceSunken))
                            Box(Modifier.width(240.dp).padding(horizontal = 20.dp, vertical = Spacing.s4)) {
                                PaperOptions(forNewPage, position) { position = it }
                            }
                        }
                    }
                    HorizontalDivider(color = ink.surfaceSunken)
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                        modifier = Modifier.padding(horizontal = Spacing.s6, vertical = 14.dp),
                    ) {
                        val (size, portrait) = PaperSize.of(pageWidth, pageHeight)
                        val orientation = stringResource(if (portrait) R.string.paper_portrait else R.string.paper_landscape)
                        val summary = if (size != null) {
                            stringResource(R.string.paper_summary, templateName(chosen), size.label, orientation)
                        } else {
                            stringResource(R.string.paper_summary_no_size, templateName(chosen), orientation)
                        }
                        Text(summary, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, modifier = Modifier.weight(1f).testTag("paperSummary"))
                        OutlinedButton(
                            onClick = onDismiss,
                            shape = RoundedCornerShape(14.dp),
                            border = BorderStroke(1.dp, ink.outline),
                            colors = ButtonDefaults.outlinedButtonColors(contentColor = ink.onSurface),
                            modifier = Modifier.heightIn(min = 52.dp),
                        ) { Text(stringResource(R.string.cancel), style = MaterialTheme.typography.titleSmall) }
                        Button(
                            onClick = { onConfirm(chosen, position) },
                            shape = RoundedCornerShape(14.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                            modifier = Modifier.heightIn(min = 52.dp).testTag("templateConfirm"),
                        ) { Text(stringResource(if (forNewPage) R.string.add_page else R.string.apply), style = MaterialTheme.typography.titleMedium) }
                    }
                }
            }
        }
    }
}

@Composable
private fun PaperGrid(templates: List<String>, chosen: String, columns: Int, onPick: (String) -> Unit) {
    val ink = LocalInkColors.current
    // A plain grid of rows: the dialog scrolls as a whole when it has to.
    Column(verticalArrangement = Arrangement.spacedBy(20.dp)) {
        templates.chunked(columns).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                row.forEach { name ->
                    val on = name == chosen
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(10.dp))
                            .selectable(selected = on, role = Role.RadioButton, onClick = { onPick(name) })
                            .testTag("template-$name"),
                    ) {
                        TemplatePreview(
                            name,
                            Modifier
                                .widthIn(max = 104.dp)
                                .fillMaxWidth()
                                .aspectRatio(PenDefaults.A4_WIDTH / PenDefaults.A4_HEIGHT)
                                .border(if (on) 3.dp else 1.dp, if (on) ink.accent else ink.outline, RoundedCornerShape(6.dp))
                                .padding(if (on) 3.dp else 1.dp)
                                .clip(RoundedCornerShape(4.dp)),
                        )
                        Text(
                            templateName(name),
                            style = MaterialTheme.typography.labelLarge,
                            fontWeight = FontWeight.Medium,
                            color = if (on) ink.accent else ink.onSurface,
                            textAlign = TextAlign.Center,
                            modifier = Modifier.padding(top = Spacing.s2),
                        )
                    }
                }
                repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

@Composable
private fun PaperOptions(forNewPage: Boolean, position: AddPosition, onPosition: (AddPosition) -> Unit) {
    val ink = LocalInkColors.current
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s4)) {
        if (forNewPage) {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
                Text(
                    stringResource(R.string.where),
                    style = MaterialTheme.typography.labelLarge,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.semantics { heading() },
                )
                listOf(
                    AddPosition.AfterCurrent to R.string.position_after,
                    AddPosition.BeforeCurrent to R.string.position_before,
                    AddPosition.AtEnd to R.string.position_end,
                ).forEach { (pos, label) ->
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(10.dp))
                            .selectable(selected = position == pos, role = Role.RadioButton, onClick = { onPosition(pos) }),
                    ) {
                        RadioButton(
                            selected = position == pos,
                            onClick = null,
                            colors = RadioButtonDefaults.colors(selectedColor = ink.accent),
                        )
                        Text(stringResource(label), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, modifier = Modifier.padding(start = Spacing.s2))
                    }
                }
            }
        }
        Text(stringResource(R.string.paper_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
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

/** The papers in the prototype's order; unknown ones keep their place after them. */
object TemplateOrder {
    private val order = listOf("blank", "lined", "narrow", "grid", "dotted")

    fun sort(templates: List<String>): List<String> =
        templates.sortedBy { t -> order.indexOf(t).let { if (it < 0) order.size else it } }
}
