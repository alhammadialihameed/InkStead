// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.math

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.lumen.reader.ReaderButtonGroup
import org.inkstead.app.lumen.reader.ReaderChip
import org.inkstead.app.lumen.reader.ReaderSheet
import org.inkstead.app.lumen.reader.needsEdge
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkTextField
import org.inkstead.inkdesign.LumenTonalAction
import org.inkstead.inkdesign.LumenTones
import org.inkstead.inkdesign.lumenCard

/** One thing the math engine can do with the formula as it stands. */
internal class MathTile(val label: String, val icon: Int, val tag: String, val run: () -> Unit)

/** What came out: the answers as [lines], or a [failure] in words. [note] says how it was found. */
internal class MathResult(
    val title: String,
    val lines: List<String>,
    val failure: String? = null,
    val note: String? = null,
    val onInsert: (() -> Unit)? = null,
    val onCopy: (() -> Unit)? = null,
)

/**
 * The Math sheet (board notebook/math.js, `formula`): the handwriting, what it is read as, what can be done with it, the
 * answer and this device's math settings. Only actions that work for the formula as it stands are there. The sheet knows
 * nothing about the engine; the editor's math sheet hands it the words and the actions.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun LumenMathSheet(
    formula: String,
    onFormula: (String) -> Unit,
    /** The formula as it reads on paper; null while it is empty or cannot be read. */
    display: String?,
    problem: String?,
    reading: Boolean,
    notes: List<String>,
    /** The words of each other reading, and what it puts in the field. */
    others: List<Pair<String, () -> Unit>>,
    tiles: List<MathTile>,
    result: MathResult?,
    symbolsOpen: Boolean,
    handwriting: (@Composable ColumnScope.() -> Unit)?,
    settings: @Composable ColumnScope.() -> Unit,
    insertLabel: String,
    onCopy: () -> Unit,
    onInsert: () -> Unit,
    onClose: () -> Unit,
) {
    val ink = LocalInkColors.current
    val focus = LocalFocusManager.current
    val keyboard = LocalSoftwareKeyboardController.current
    val sheetFocus = remember { FocusRequester() }
    LaunchedEffect(Unit) {
        if (handwriting != null) {
            sheetFocus.requestFocus()
            focus.clearFocus(force = true)
            keyboard?.hide()
        }
    }
    var symbols by remember { mutableStateOf(symbolsOpen) }
    var field by remember { mutableStateOf(TextFieldValue(formula, TextRange(formula.length))) }
    // A reading that arrives or is picked replaces what stands in the field.
    val current = if (field.text == formula) field else TextFieldValue(formula, TextRange(formula.length))
    fun edit(value: TextFieldValue) {
        field = value
        if (value.text != formula) onFormula(value.text)
    }
    ReaderSheet(stringResource(R.string.math_math), "mathSheet", onClose, panelWidth = 560.dp, spacing = 12.dp) {
        if (handwriting != null) {
            Column(Modifier.fillMaxWidth().focusRequester(sheetFocus).focusable().lumenCard().padding(horizontal = 16.dp, vertical = 12.dp)) {
                Text(stringResource(R.string.lumen_math_ink), color = ink.onSurfaceMuted, style = MaterialTheme.typography.labelMedium)
                handwriting()
            }
            Heading(stringResource(R.string.lumen_math_read_as))
        }
        if (reading) {
            Row(
                Modifier.semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp)
                Text(stringResource(R.string.math_reading), color = ink.onSurfaceMuted, style = MaterialTheme.typography.bodyMedium)
            }
        }
        notes.forEach { Text(it, color = ink.onSurfaceMuted, style = MaterialTheme.typography.bodyMedium) }
        Column(Modifier.fillMaxWidth().lumenCard().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            LeftToRight {
                Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (display != null) {
                        Text(
                            isolatedFormula(display), Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).testTag("mathDisplay"), color = ink.onSurface,
                            style = MaterialTheme.typography.headlineSmall.copy(fontFamily = ReadingFont, fontStyle = FontStyle.Italic, fontSize = 24.sp),
                        )
                    }
                    InkTextField(
                        current, ::edit, stringResource(R.string.math_type_formula), Modifier.fillMaxWidth().testTag("mathFormula"),
                        textStyle = MaterialTheme.typography.bodyMedium.copy(fontFamily = FontFamily.Monospace),
                        keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, capitalization = KeyboardCapitalization.None),
                    )
                }
            }
            if (problem != null) Text(problem, color = ink.danger, style = MaterialTheme.typography.bodyMedium)
            if (symbols && !reading) FormulaSymbols { edit(current.insertSymbol(it)) }
        }
        if (others.isNotEmpty()) {
            FlowRow(
                Modifier.fillMaxWidth().testTag("mathOthers"),
                horizontalArrangement = Arrangement.spacedBy(8.dp), itemVerticalAlignment = Alignment.CenterVertically,
            ) {
                Text(stringResource(R.string.math_other_readings), color = ink.onSurfaceMuted, style = MaterialTheme.typography.labelMedium)
                others.forEach { (words, pick) -> ReaderChip(isolatedFormula(words), selected = false, role = Role.Button, onClick = pick) }
            }
        }
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min).testTag("mathActions"), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            tiles.forEach { tile ->
                Tile(tile.label, tile.icon, tile.tag, chosen = false) {
                    focus.clearFocus()
                    tile.run()
                }
            }
            Tile(stringResource(R.string.lumen_math_symbols), R.drawable.ic_kb_keyboard, "mathSymbols", chosen = symbols) { symbols = !symbols }
        }
        if (result != null) ResultCard(result)
        Heading(stringResource(R.string.settings))
        Column(Modifier.fillMaxWidth()) { settings() }
        FlowRow(
            Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.End),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (display != null) LumenTonalAction(stringResource(R.string.math_copy_latex), onCopy, Modifier.testTag("mathCopy"), painterResource(R.drawable.ic_copy))
            InkButton(insertLabel, onInsert, Modifier.testTag("mathInsert"), enabled = display != null)
        }
    }
}

/** A setting of the sheet: its name and a connected group, with a hair line under it. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun MathSettingRow(title: String, options: List<String>, selected: Int, tags: List<String>, onSelect: (Int) -> Unit) {
    val ink = LocalInkColors.current
    FlowRow(
        Modifier.fillMaxWidth().padding(vertical = 4.dp),
        horizontalArrangement = Arrangement.SpaceBetween, itemVerticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, Modifier.padding(start = 4.dp, end = 12.dp), color = ink.onSurface, style = MaterialTheme.typography.bodyLarge)
        ReaderButtonGroup(options, selected, tags, onSelect = onSelect)
    }
    HorizontalDivider(color = ink.outline)
}

@Composable
private fun Heading(text: String) = Text(
    text, Modifier.padding(start = 4.dp, top = 4.dp).semantics { heading() }, color = LocalInkColors.current.onSurface,
    style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
)

@Composable
private fun RowScope.Tile(label: String, icon: Int, tag: String, chosen: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(20.dp)
    val color = if (chosen) LumenTones.onSecondary(ink) else ink.onSurface
    Column(
        Modifier.weight(1f).fillMaxHeight().heightIn(min = 72.dp).clip(shape)
            .background(if (chosen) LumenTones.secondary(ink) else LumenTones.searchSurface(ink))
            .then(if (needsEdge()) Modifier.border(if (chosen) 2.dp else 1.dp, ink.onSurface, shape) else Modifier)
            .clickable(role = Role.Button, onClick = onClick).padding(horizontal = 6.dp, vertical = 10.dp).testTag(tag),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
    ) {
        Icon(painterResource(icon), null, Modifier.size(24.dp), tint = color)
        Text(label, color = color, textAlign = TextAlign.Center, style = MaterialTheme.typography.labelMedium)
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ResultCard(result: MathResult) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(20.dp)
    Column(
        Modifier.fillMaxWidth().clip(shape).background(if (result.failure == null) ink.accentContainer else LumenTones.searchSurface(ink))
            .then(if (needsEdge()) Modifier.border(1.dp, ink.onSurface, shape) else Modifier)
            .padding(16.dp).semantics { liveRegion = LiveRegionMode.Polite }.testTag("lumenMathResult"),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        if (result.failure != null) {
            Text(result.failure, color = ink.onSurface, style = MaterialTheme.typography.bodyLarge)
            return@Column
        }
        Text(result.title, color = ink.onAccentContainer, style = MaterialTheme.typography.labelMedium)
        LeftToRight {
            SelectionContainer {
                Text(
                    // Few answers read as one sentence, as on the board; a long list stays a list.
                    if (result.lines.size <= 3) joined(result.lines) else result.lines.joinToString("\n", transform = ::isolatedFormula),
                    Modifier.fillMaxWidth(), color = ink.onAccentContainer,
                    style = MaterialTheme.typography.headlineSmall.copy(fontFamily = ReadingFont, fontSize = 24.sp),
                )
            }
        }
        result.note?.let { Text(it, color = ink.onAccentContainer, style = MaterialTheme.typography.bodySmall) }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            result.onInsert?.let { InkButton(stringResource(R.string.math_insert_result), it, Modifier.testTag("mathInsertResult")) }
            result.onCopy?.let { InkButton(stringResource(R.string.lumen_math_copy_text), it, Modifier.testTag("mathCopyResult"), InkButtonStyle.Quiet) }
        }
    }
}

@Composable
private fun joined(lines: List<String>): String {
    var all = isolatedFormula(lines.first())
    for (line in lines.drop(1)) all = stringResource(R.string.lumen_math_or, all, isolatedFormula(line))
    return all
}

/** Formulas are read left to right in every language (AUD-18). */
@Composable
private fun LeftToRight(content: @Composable () -> Unit) =
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr, content = content)
