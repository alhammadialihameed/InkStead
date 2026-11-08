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
import org.inkstead.app.ink.PagePaper
import org.inkstead.app.ink.PaperColors
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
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

/** What the paper sheet is for. */
enum class PaperMode { Add, Change, Defaults }

/** "cream", "white": a paper color's name in a summary line. */
@Composable
fun paperColorName(color: String): String = when (PaperColors.name(color)) {
    "cream" -> stringResource(R.string.paper_color_cream)
    "gray" -> stringResource(R.string.paper_color_gray)
    "dark" -> stringResource(R.string.paper_color_dark)
    else -> stringResource(R.string.paper_color_white)
}

/** "Lined, cream, A4 portrait" (flow 2, Templates A1). */
@Composable
fun paperSummary(paper: PagePaper): String {
    val size = if (paper.isEndless) {
        stringResource(R.string.paper_size_endless)
    } else {
        "${paper.size} " + stringResource(if (paper.isLandscape) R.string.paper_landscape else R.string.paper_portrait)
    }
    return stringResource(R.string.paper_summary_full, templateName(paper.template), paperColorName(paper.color), size)
}

/**
 * The paper sheet (PAG-02, PAG-03, PAG-04, PAG-07), laid out as flow 2's Templates A1: the close
 * button and the title, the papers in a grid with the options beside them (under them when narrow
 * or with very large text): paper color, size, orientation, where and "Use for new pages"; then the
 * summary with Cancel and Add page at the foot. "Change paper" picks the template and color; the
 * notebook's paper for new pages (Notebook settings) leaves out where.
 */
@Composable
fun TemplatePicker(
    templates: List<String>,
    initial: PagePaper,
    mode: PaperMode,
    onDismiss: () -> Unit,
    onConfirm: (paper: PagePaper, position: AddPosition, useForNewPages: Boolean) -> Unit,
    /** The page whose paper changes keeps its size, for the summary. */
    pageWidth: Float = PenDefaults.A4_WIDTH,
    pageHeight: Float = PenDefaults.A4_HEIGHT,
    /** The paper a new page gets at a place, to follow the Where choice until a paper is picked. */
    initialPosition: (AddPosition) -> PagePaper = { initial },
) {
    val ink = LocalInkColors.current
    val forNewPage = mode == PaperMode.Add
    val choosesSize = mode != PaperMode.Change
    // The prototype's order: Blank, Lined, Grid, Dotted, then any paper a newer core adds.
    val ordered = remember(templates) { TemplateOrder.sort(templates) }
    var chosen by remember { mutableStateOf(initial.copy(template = templates.firstOrNull { it == initial.template } ?: templates.firstOrNull() ?: "blank")) }
    var touched by remember { mutableStateOf(false) }
    var position by remember { mutableStateOf(AddPosition.AfterCurrent) }
    var useForNew by remember { mutableStateOf(false) }
    val pick: (PagePaper) -> Unit = { chosen = it; touched = true }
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
                val options: @Composable () -> Unit = {
                    PaperOptions(
                        mode = mode,
                        paper = chosen,
                        choosesSize = choosesSize,
                        position = position,
                        useForNew = useForNew,
                        onPaper = pick,
                        onPosition = {
                            position = it
                            if (!touched) chosen = initialPosition(it)
                        },
                        onUseForNew = { useForNew = it },
                    )
                }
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
                            stringResource(
                                when (mode) {
                                    PaperMode.Add -> R.string.add_page
                                    PaperMode.Change -> R.string.change_paper
                                    PaperMode.Defaults -> R.string.paper_for_new_pages
                                },
                            ),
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
                            PaperGrid(ordered, chosen, columns = 3) { pick(chosen.copy(template = it)) }
                            options()
                        }
                    } else {
                        Row(Modifier.weight(1f, fill = false).height(IntrinsicSize.Min)) {
                            Box(Modifier.weight(1f).padding(horizontal = Spacing.s6, vertical = Spacing.s4)) {
                                PaperGrid(ordered, chosen, columns = 5) { pick(chosen.copy(template = it)) }
                            }
                            Box(Modifier.width(1.dp).fillMaxHeight().background(ink.surfaceSunken))
                            Box(
                                Modifier
                                    .width(260.dp)
                                    .verticalScroll(rememberScrollState())
                                    .padding(horizontal = 20.dp, vertical = Spacing.s4),
                            ) { options() }
                        }
                    }
                    HorizontalDivider(color = ink.surfaceSunken)
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                        modifier = Modifier.padding(horizontal = Spacing.s6, vertical = 14.dp),
                    ) {
                        // A page whose paper changes keeps its size and orientation.
                        val shown = if (choosesSize) {
                            chosen
                        } else {
                            val (size, portrait) = PaperSize.of(pageWidth, pageHeight)
                            chosen.copy(size = size?.label ?: chosen.size, orientation = if (portrait) PagePaper.PORTRAIT else PagePaper.LANDSCAPE)
                        }
                        Text(paperSummary(shown), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, modifier = Modifier.weight(1f).testTag("paperSummary"))
                        OutlinedButton(
                            onClick = onDismiss,
                            shape = RoundedCornerShape(14.dp),
                            border = BorderStroke(1.dp, ink.outline),
                            colors = ButtonDefaults.outlinedButtonColors(contentColor = ink.onSurface),
                            modifier = Modifier.heightIn(min = 52.dp),
                        ) { Text(stringResource(R.string.cancel), style = MaterialTheme.typography.titleSmall) }
                        Button(
                            onClick = { onConfirm(chosen, position, useForNew) },
                            shape = RoundedCornerShape(14.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                            modifier = Modifier.heightIn(min = 52.dp).testTag("templateConfirm"),
                        ) {
                            Text(
                                stringResource(
                                    when (mode) {
                                        PaperMode.Add -> R.string.add_page
                                        PaperMode.Change -> R.string.apply
                                        PaperMode.Defaults -> R.string.paper_save
                                    },
                                ),
                                style = MaterialTheme.typography.titleMedium,
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun PaperGrid(templates: List<String>, paper: PagePaper, columns: Int, onPick: (String) -> Unit) {
    val chosen = paper.template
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
                                .aspectRatio(paper.pointSize.first / paper.pointSize.second)
                                .border(if (on) 3.dp else 1.dp, if (on) ink.accent else ink.outline, RoundedCornerShape(6.dp))
                                .padding(if (on) 3.dp else 1.dp)
                                .clip(RoundedCornerShape(4.dp)),
                            paperColor = paper.color,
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
private fun PaperOptions(
    mode: PaperMode,
    paper: PagePaper,
    choosesSize: Boolean,
    position: AddPosition,
    useForNew: Boolean,
    onPaper: (PagePaper) -> Unit,
    onPosition: (AddPosition) -> Unit,
    onUseForNew: (Boolean) -> Unit,
) {
    val ink = LocalInkColors.current
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s4)) {
        OptionGroup(R.string.paper_color) {
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s1)) {
                PaperColors.PRESETS.forEach { (name, hex) ->
                    val on = (PaperColors.name(paper.color) ?: "white") == name
                    val label = stringResource(
                        when (name) {
                            "cream" -> R.string.paper_cream
                            "gray" -> R.string.paper_gray
                            "dark" -> R.string.paper_dark
                            else -> R.string.paper_white
                        },
                    )
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .size(44.dp)
                            .clip(CircleShape)
                            .selectable(selected = on, role = Role.RadioButton, onClick = { onPaper(paper.copy(color = PaperColors.normalized(name))) })
                            .semantics { contentDescription = label }
                            .testTag("paperColor-$name"),
                    ) {
                        Box(
                            Modifier
                                .size(38.dp)
                                .border(2.dp, if (on) ink.accent else Color.Transparent, CircleShape)
                                .padding(4.dp)
                                .clip(CircleShape)
                                .background(Color(PaperColors.argb(hex)))
                                .border(1.dp, if (on) Color.Transparent else ink.outlineStrong.copy(alpha = 0.6f), CircleShape),
                        )
                    }
                }
            }
        }
        if (choosesSize) {
            OptionGroup(R.string.paper_size) {
                Chips(
                    items = PagePaper.SIZES,
                    selected = paper.size,
                    label = { if (it == PagePaper.ENDLESS) stringResource(R.string.paper_size_endless) else it },
                    tag = { "paperSize-$it" },
                ) { size ->
                    onPaper(paper.copy(size = size, orientation = if (size == PagePaper.ENDLESS) PagePaper.PORTRAIT else paper.orientation))
                }
            }
            if (!paper.isEndless) {
                OptionGroup(R.string.paper_orientation) {
                    Chips(
                        items = listOf(PagePaper.PORTRAIT, PagePaper.LANDSCAPE),
                        selected = paper.orientation,
                        label = { stringResource(if (it == PagePaper.LANDSCAPE) R.string.paper_landscape_chip else R.string.paper_portrait_chip) },
                        tag = { "paperOrientation-$it" },
                    ) { onPaper(paper.copy(orientation = it)) }
                }
            }
        }
        if (mode == PaperMode.Add) {
            OptionGroup(R.string.where) {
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
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 44.dp)
                    .toggleable(value = useForNew, role = Role.Switch, onValueChange = onUseForNew)
                    .testTag("useForNewPages"),
            ) {
                Text(stringResource(R.string.use_for_new_pages), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, modifier = Modifier.weight(1f))
                Switch(checked = useForNew, onCheckedChange = null, colors = SwitchDefaults.colors(checkedTrackColor = ink.accent))
            }
        }
        Text(
            stringResource(
                when {
                    mode == PaperMode.Defaults -> R.string.paper_defaults_hint
                    paper.isEndless && choosesSize -> R.string.paper_endless_hint
                    else -> R.string.paper_hint
                },
            ),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
        )
    }
}

@Composable
private fun OptionGroup(title: Int, content: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        Text(
            stringResource(title),
            style = MaterialTheme.typography.labelLarge,
            color = ink.onSurfaceMuted,
            modifier = Modifier.semantics { heading() },
        )
        content()
    }
}

/** Pill chips in rows, the chosen one dark (flow 2, Templates A1). */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun Chips(items: List<String>, selected: String, label: @Composable (String) -> String, tag: (String) -> String, onPick: (String) -> Unit) {
    val ink = LocalInkColors.current
    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        items.forEach { item ->
            val on = item == selected
            Text(
                label(item),
                style = MaterialTheme.typography.bodyMedium,
                fontWeight = FontWeight.Medium,
                color = if (on) ink.surface else ink.onSurface,
                maxLines = 1,
                modifier = Modifier
                    .heightIn(min = 36.dp)
                    .clip(RoundedCornerShape(999.dp))
                    .background(if (on) ink.onSurface else ink.surfaceRaised)
                    .border(1.dp, if (on) Color.Transparent else ink.outline, RoundedCornerShape(999.dp))
                    .selectable(selected = on, role = Role.RadioButton, onClick = { onPick(item) })
                    .padding(horizontal = 14.dp, vertical = 8.dp)
                    .testTag(tag(item)),
            )
        }
    }
}

@Composable
fun TemplatePreview(name: String, modifier: Modifier = Modifier, paperColor: String = "") {
    val ink = LocalInkColors.current
    val pattern = remember(name) { Templates.pattern(name, PenDefaults.A4_WIDTH, PenDefaults.A4_HEIGHT) }
    val look = CanvasColors(0, ink.page.toArgb(), 0, ink.templateLine.toArgb(), 0, 0, 0).onPaper(paperColor)
    val line = Color(look.templateLine)
    Canvas(modifier) {
        drawRect(Color(look.page))
        val k = size.width / PenDefaults.A4_WIDTH
        withTransform({ scale(k, k, pivot = Offset.Zero) }) {
            val w = maxOf(Templates.LINE_WIDTH, 1f / k)
            for (l in pattern.lines) drawLine(line, Offset(l.x1, l.y1), Offset(l.x2, l.y2), strokeWidth = w)
            for ((x, y) in pattern.dots) drawCircle(line, radius = maxOf(pattern.dotRadius * 1.5f, w), center = Offset(x, y))
        }
    }
}

/** The papers in the prototype's order; unknown ones keep their place after them. */
object TemplateOrder {
    private val order = listOf("blank", "lined", "narrow", "grid", "dotted")

    fun sort(templates: List<String>): List<String> =
        templates.sortedBy { t -> order.indexOf(t).let { if (it < 0) order.size else it } }
}
