// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedIconToggleButton
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.CollectionInfo
import androidx.compose.ui.semantics.CollectionItemInfo
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.collectionInfo
import androidx.compose.ui.semantics.collectionItemInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalInkColors
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin

/** A pen or highlighter color to pick: its [name] (read out) and the [color]. */
class InkSwatchColor(val name: String, val color: Color)

/** The default pen swatches (Swatch's element tokens): black, blue, red, green and white. */
fun inkPenSwatches(c: InkTokens.Colors, names: List<String>): List<InkSwatchColor> =
    listOf(SwatchTokens.inkBlack(c), SwatchTokens.inkBlue(c), SwatchTokens.inkRed(c), SwatchTokens.inkGreen(c), SwatchTokens.inkWhite(c))
        .zip(names) { color, name -> InkSwatchColor(name, color) }

/** The default highlighter swatches: yellow, green, pink and blue. */
fun inkHighlighterSwatches(c: InkTokens.Colors, names: List<String>): List<InkSwatchColor> =
    listOf(SwatchTokens.hlYellow(c), SwatchTokens.hlGreen(c), SwatchTokens.hlPink(c), SwatchTokens.hlBlue(c))
        .zip(names) { color, name -> InkSwatchColor(name, color) }

/**
 * Swatch (group 5, `design/elements/swatch.json`): pen or highlighter colors to pick, round for pens and square for
 * highlighters ([highlighter]). Every swatch has its ring, so white and pale yellow show on the panel; the chosen one
 * has the selected ring. Android ladder step: none, our own swatches, radio buttons in a selectable group ("Blue,
 * selected, radio button, 2 of 5"). 48 dp each.
 */
@Composable
fun InkSwatches(swatches: List<InkSwatchColor>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier, highlighter: Boolean = false) {
    val ink = LocalInkColors.current
    val shape = if (highlighter) RoundedCornerShape(8.dp) else CircleShape
    FlowRow(
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        modifier = modifier.selectableGroup().semantics { collectionInfo = CollectionInfo(1, swatches.size) },
    ) {
        swatches.forEachIndexed { i, swatch ->
            val chosen = i == selected
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(48.dp)
                    .selectable(selected = chosen, role = Role.RadioButton, onClick = { onSelect(i) })
                    .semantics {
                        contentDescription = swatch.name
                        collectionItemInfo = CollectionItemInfo(0, 1, i, 1)
                    },
            ) {
                Box(
                    Modifier
                        .size(if (chosen) 40.dp else 32.dp)
                        .border(if (chosen) 2.5.dp else 0.dp, if (chosen) SwatchTokens.selected(ink) else Color.Transparent, shape)
                        .padding(if (chosen) 4.dp else 0.dp)
                        .background(swatch.color, shape)
                        .border(1.dp, SwatchTokens.ring(ink), shape),
                )
            }
        }
    }
}

/**
 * Width picker (group 5, `design/elements/width-picker.json`): three quick widths for the pen in hand, each a dot at its
 * real relative size ([dots], in dp), the chosen one marked. [names] are read ("0.5 millimeters"). Android ladder step:
 * native, a Material 3 SingleChoiceSegmentedButtonRow with the dot as each segment's icon. A long press opens the Width
 * slider ([onMore]).
 */
@Composable
fun InkWidthPicker(names: List<String>, dots: List<Dp>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    SingleChoiceSegmentedButtonRow(modifier) {
        names.forEachIndexed { i, name ->
            SegmentedButton(
                selected = i == selected,
                onClick = { onSelect(i) },
                shape = SegmentedButtonDefaults.itemShape(i, names.size),
                colors = SegmentedButtonDefaults.colors(
                    activeContainerColor = WidthPickerTokens.selectedFill(ink),
                    activeBorderColor = WidthPickerTokens.selectedEdge(ink),
                    inactiveContainerColor = Color.Transparent,
                    inactiveBorderColor = WidthPickerTokens.edge(ink),
                ),
                icon = {},
                modifier = Modifier.heightIn(min = 48.dp).semantics { contentDescription = name },
            ) {
                Box(Modifier.size(dots[i]).background(if (i == selected) WidthPickerTokens.dotOnFill(ink) else WidthPickerTokens.dot(ink), CircleShape))
            }
        }
    }
}

/**
 * Width slider (group 5, `design/elements/width-slider.json`): any width for the pen in hand ([mm], from 0.1 to 20),
 * with its [label] and value ([valueText], "0.7 mm") above and a live preview stroke ([previewColor]) beside.
 * Android ladder step: own style, the Material 3 Slider in the element's colors. TalkBack: "Width, 0.7 millimeters,
 * slider" ([spoken]). [onValueEnd] comes when the finger lifts.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InkWidthSlider(
    label: String,
    mm: Float,
    onValue: (Float) -> Unit,
    valueText: String,
    spoken: String,
    previewColor: Color,
    modifier: Modifier = Modifier,
    range: ClosedFloatingPointRange<Float> = 0.1f..20f,
    onValueEnd: ((Float) -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(Modifier.fillMaxWidth().clearAndSetSemantics {}, verticalAlignment = Alignment.CenterVertically) {
            Text(label, style = MaterialTheme.typography.bodyLarge, color = WidthSliderTokens.label(ink), modifier = Modifier.weight(1f))
            Text(valueText, style = MaterialTheme.typography.bodyLarge, color = WidthSliderTokens.value(ink))
        }
        Canvas(Modifier.fillMaxWidth().height(24.dp).clearAndSetSemantics {}) {
            val w = (mm.coerceIn(range.start, range.endInclusive) * 2f).dp.toPx().coerceIn(1f, size.height)
            drawLine(previewColor, Offset(8.dp.toPx(), size.height / 2), Offset(size.width - 8.dp.toPx(), size.height / 2), strokeWidth = w, cap = StrokeCap.Round)
        }
        Slider(
            value = mm,
            onValueChange = onValue,
            onValueChangeFinished = { onValueEnd?.invoke(mm) },
            valueRange = range,
            colors = SliderDefaults.colors(
                thumbColor = WidthSliderTokens.thumb(ink),
                activeTrackColor = WidthSliderTokens.thumb(ink),
                inactiveTrackColor = WidthSliderTokens.track(ink),
            ),
            modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).semantics {
                contentDescription = label
                stateDescription = spoken
            },
        )
    }
}

/**
 * Tool button (group 5, `design/elements/tool-button.json`): one canvas tool as an icon button, the chosen one on the
 * selected fill with its edge; a drawing tool shows its [color] as a dot. Android ladder step: native, the Material 3
 * OutlinedIconToggleButton. TalkBack: "Pen, blue, selected. Double-tap for pen settings" ([label]).
 */
@Composable
fun InkToolButton(icon: Painter, label: String, selected: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier, color: Color? = null, enabled: Boolean = true) {
    val ink = LocalInkColors.current
    val needsEdge = needsSelectedEdge(ink, org.inkstead.app.design.LocalEink.current, LocalLumenSelection.current)
    OutlinedIconToggleButton(
        checked = selected,
        onCheckedChange = { onClick() },
        enabled = enabled,
        colors = IconButtonDefaults.outlinedIconToggleButtonColors(
            contentColor = ToolButtonTokens.icon(ink),
            checkedContainerColor = ToolButtonTokens.selectedFill(ink),
            checkedContentColor = ToolButtonTokens.selectedIcon(ink),
            disabledContentColor = ToolButtonTokens.disabled(ink),
        ),
        border = if (selected && needsEdge) BorderStroke(1.5.dp, ToolButtonTokens.selectedEdge(ink)) else null,
        modifier = modifier.size(48.dp).semantics { contentDescription = label },
    ) {
        Box(contentAlignment = Alignment.BottomEnd) {
            Icon(icon, contentDescription = null)
            if (color != null) {
                Box(Modifier.offset(x = 4.dp, y = 4.dp).size(10.dp).background(color, CircleShape).border(1.dp, ToolButtonTokens.inkEdge(ink), CircleShape))
            }
        }
    }
}

/**
 * Tool tray (group 5, `design/elements/tool-tray.json`): where the writing tools live in the editor: a full-round
 * floating bar with a 3 dp shadow (Material 3 Expressive's floating toolbar), its [InkToolButton]s side by side, read
 * as the pane "[name]" (Tools). Android ladder step: none, our own tray; the side rail and docked bar are the same
 * buttons in a column or a plain row.
 */
@Composable
fun InkToolTray(name: String, modifier: Modifier = Modifier, tools: @Composable RowScope.() -> Unit) {
    val ink = LocalInkColors.current
    Surface(
        shape = RoundedCornerShape(50),
        color = ToolTrayTokens.fill(ink),
        border = BorderStroke(1.dp, ToolTrayTokens.edge(ink)),
        shadowElevation = 3.dp,
        modifier = modifier.semantics { paneTitle = name },
    ) {
        Row(Modifier.padding(horizontal = 8.dp, vertical = 4.dp), horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically, content = tools)
    }
}

/** A saved pen: its [name] (Blue), [kind] (fountain pen), width in words, [color]. */
class InkPen(val name: String, val kind: String, val width: String, val color: Color)

/**
 * Pen box (group 5, `design/elements/pen-box.json`): your saved pens in a named [group] (Ink, Sketch), each a tile with
 * its stroke and name, one chosen. Android ladder step: none, our own tiles, radio buttons ("Blue, fountain pen, 0.7
 * millimeters, selected, Ink") with [actions] (move, edit) as custom actions.
 */
@Composable
fun InkPenBox(group: String, pens: List<InkPen>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier, actions: List<InkTabAction> = emptyList()) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(group, style = MaterialTheme.typography.labelLarge, color = PenBoxTokens.label(ink))
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.selectableGroup()) {
            pens.forEachIndexed { i, pen ->
                val chosen = i == selected
                Surface(
                    shape = RoundedCornerShape(12.dp),
                    color = if (chosen) PenBoxTokens.selectedFill(ink) else PenBoxTokens.tile(ink),
                    border = BorderStroke(if (chosen) 1.5.dp else 1.dp, if (chosen) PenBoxTokens.selectedEdge(ink) else PenBoxTokens.tileEdge(ink)),
                    modifier = Modifier
                        .widthIn(min = 72.dp)
                        .heightIn(min = 56.dp)
                        .selectable(selected = chosen, role = Role.RadioButton, onClick = { onSelect(i) })
                        .semantics(mergeDescendants = true) {
                            contentDescription = "${pen.name}, ${pen.kind}, ${pen.width}, $group"
                            if (actions.isNotEmpty()) customActions = actions.map { a -> CustomAccessibilityAction(a.label) { a.onClick(i); true } }
                        },
                ) {
                    Column(Modifier.padding(8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                        Canvas(Modifier.size(width = 48.dp, height = 12.dp)) {
                            drawLine(pen.color, Offset(4f, size.height / 2), Offset(size.width - 4f, size.height / 2), strokeWidth = 4.dp.toPx(), cap = StrokeCap.Round)
                        }
                        Text(pen.name, style = MaterialTheme.typography.labelMedium, color = if (chosen) PenBoxTokens.selectedText(ink) else PenBoxTokens.name(ink))
                    }
                }
            }
        }
    }
}

/**
 * Color picker (group 5, `design/elements/color-picker.json`): the full choice of color for the pen in hand: the
 * eyedropper ([eyedropperLabel]), the palette ([palette]) and the opacity slider. Android ladder step: none, our own
 * picker; put it in an [InkPopover] above the tray on tablets and an [InkSheet] on phones.
 */
@Composable
fun InkColorPicker(
    palette: List<InkSwatchColor>,
    selected: Int,
    onSelect: (Int) -> Unit,
    opacity: Float,
    onOpacity: (Float) -> Unit,
    opacityLabel: String,
    opacityText: String,
    eyedropperLabel: String,
    onEyedropper: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        InkButton(eyedropperLabel, onEyedropper, style = InkButtonStyle.Secondary)
        InkSwatches(palette, selected, onSelect)
        InkSlider(opacityLabel, opacity, onOpacity, valueText = opacityText)
    }
}

/** One item on the quick palette ring: its [icon] or [color], and its [label]. */
class InkPaletteItem(val label: String, val onClick: () -> Unit, val icon: Painter? = null, val color: Color? = null)

/**
 * Quick palette (group 5, `design/elements/quick-palette.json`): a ring of tools around the pen tip, opened by the
 * stylus button. The [current] item has its ring. Android ladder step: none, our own ring in a Popup at the stylus
 * position ([at], the ring's centre in px). Each item is a button, 48 dp; Back and a tap outside close it.
 */
@Composable
fun InkQuickPalette(items: List<InkPaletteItem>, current: Int, at: IntOffset, onDismiss: () -> Unit, name: String, radius: Dp = 72.dp) {
    val ink = LocalInkColors.current
    Popup(offset = at, onDismissRequest = onDismiss, properties = PopupProperties(focusable = true)) {
        Box(Modifier.size(radius * 2 + 48.dp).semantics { paneTitle = name }) {
            items.forEachIndexed { i, item ->
                val angle = 2 * Math.PI * i / items.size - Math.PI / 2
                val x = (radius.value * cos(angle)).roundToInt()
                val y = (radius.value * sin(angle)).roundToInt()
                Surface(
                    onClick = item.onClick,
                    shape = CircleShape,
                    color = QuickPaletteTokens.item(ink),
                    border = BorderStroke(if (i == current) 2.5.dp else 1.dp, if (i == current) QuickPaletteTokens.currentRing(ink) else QuickPaletteTokens.edge(ink)),
                    modifier = Modifier
                        .align(Alignment.Center)
                        .offset(x.dp, y.dp)
                        .size(48.dp)
                        .semantics { contentDescription = item.label },
                ) {
                    Box(contentAlignment = Alignment.Center) {
                        when {
                            item.icon != null -> Icon(item.icon, contentDescription = null, tint = QuickPaletteTokens.icon(ink))
                            item.color != null -> Box(Modifier.size(24.dp).background(item.color, CircleShape).border(1.dp, QuickPaletteTokens.inkEdge(ink), CircleShape))
                        }
                    }
                }
            }
        }
    }
}

/**
 * Tool options panel (group 5, `design/elements/tool-options-panel.json`): the options of the chosen tool ([title],
 * "Eraser options"), opened by tapping the tool again; its [content] holds choices, switches, sliders and a danger
 * action (Clear page). Android ladder step: own control, a panel with the 1 dp edge; put it in an [InkPopover] above
 * the tray on tablets and an [InkSheet] on phones.
 */
@Composable
fun InkToolOptions(title: String, modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    val ink = LocalInkColors.current
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = ToolOptionsPanelTokens.fill(ink),
        border = BorderStroke(1.dp, ToolOptionsPanelTokens.edge(ink)),
        modifier = modifier.widthIn(max = 360.dp).semantics { paneTitle = title },
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(title, style = MaterialTheme.typography.titleSmall, color = ToolOptionsPanelTokens.title(ink))
            content()
        }
    }
}
