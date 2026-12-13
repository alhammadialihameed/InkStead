// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.IconToggleButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedCard
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

// Writing (group 6, `design/elements/editor-blocks.json`, `format-bar.json`, `link-suggestions.json`,
// `backlinks.json`, `note-info.json`, `highlight-colors.json`). The same names and scope as HarmonyOS's
// InkEditorPieces.

/** The kinds of callout. */
enum class InkCalloutKind { Note, Tip, Warning, Danger }

/**
 * A callout block in a typed note (editor-blocks.json): a tinted box with its kind's [icon] and [title], and [content]
 * (the editor's own text). Android ladder step: none, a block decoration of our editor. Its title is read first.
 */
@Composable
fun InkCallout(kind: InkCalloutKind, title: String, icon: Painter, modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit = {}) {
    val ink = LocalInkColors.current
    val (fill, tint) = when (kind) {
        InkCalloutKind.Note -> EditorBlocksTokens.noteFill(ink) to EditorBlocksTokens.noteIcon(ink)
        InkCalloutKind.Tip -> EditorBlocksTokens.tipFill(ink) to EditorBlocksTokens.tipIcon(ink)
        InkCalloutKind.Warning -> EditorBlocksTokens.warningFill(ink) to EditorBlocksTokens.warningIcon(ink)
        InkCalloutKind.Danger -> EditorBlocksTokens.dangerFill(ink) to EditorBlocksTokens.dangerIcon(ink)
    }
    Column(modifier.fillMaxWidth().background(fill, RoundedCornerShape(10.dp)).padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(18.dp))
            Text(title, style = MaterialTheme.typography.titleSmall, color = EditorBlocksTokens.calloutText(ink))
        }
        content()
    }
}

/** A quote block: the bar at its leading edge and the quote in its color. */
@Composable
fun InkQuote(text: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
        Box(Modifier.width(3.dp).fillMaxHeight().background(EditorBlocksTokens.quoteBar(ink)))
        Text(text, style = MaterialTheme.typography.bodyLarge, color = EditorBlocksTokens.quoteText(ink), modifier = Modifier.padding(start = 12.dp))
    }
}

/**
 * A task line in a typed note: the box (a checkbox, read with the task) and the text, struck through in the muted color
 * when [done]. The box is 48 dp to touch.
 */
@Composable
fun InkTaskLine(text: String, done: Boolean, onDone: (Boolean) -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier.fillMaxWidth().heightIn(min = 48.dp).toggleable(value = done, enabled = enabled, role = Role.Checkbox, onValueChange = onDone),
    ) {
        Box(contentAlignment = Alignment.Center, modifier = Modifier.size(48.dp)) {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(20.dp)
                    .background(if (done) EditorBlocksTokens.boxOn(ink) else Color.Transparent, RoundedCornerShape(5.dp))
                    .border(1.5.dp, if (!enabled) EditorBlocksTokens.disabled(ink) else if (done) EditorBlocksTokens.boxOn(ink) else EditorBlocksTokens.box(ink), RoundedCornerShape(5.dp)),
            ) {
                if (done) Icon(painterResource(InkIcon.Check.res), contentDescription = null, tint = if (enabled) EditorBlocksTokens.check(ink) else EditorBlocksTokens.checkDisabled(ink), modifier = Modifier.size(16.dp))
            }
        }
        Text(
            text,
            style = MaterialTheme.typography.bodyLarge,
            textDecoration = if (done) TextDecoration.LineThrough else null,
            color = when { !enabled -> EditorBlocksTokens.disabled(ink); done -> EditorBlocksTokens.doneText(ink); else -> EditorBlocksTokens.body(ink) },
        )
    }
}

/** A code block: the sunken box with its [language] and Copy ([copyLabel]). */
@Composable
fun InkCodeBlock(code: String, language: String, copyLabel: String, onCopy: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxWidth().background(EditorBlocksTokens.codeFill(ink), RoundedCornerShape(10.dp)).padding(12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(language, style = MaterialTheme.typography.labelMedium, color = EditorBlocksTokens.codeMeta(ink), modifier = Modifier.weight(1f))
            TextButton(onClick = onCopy, colors = ButtonDefaults.textButtonColors(contentColor = EditorBlocksTokens.copy(ink))) { Text(copyLabel) }
        }
        Text(code, style = MaterialTheme.typography.bodyMedium.copy(fontFamily = FontFamily.Monospace), color = EditorBlocksTokens.code(ink), modifier = Modifier.horizontalScroll(rememberScrollState()))
    }
}

/** An embed in a note (another note, a PDF page): its edge and [title], [content] the embed itself. */
@Composable
fun InkEmbedBox(title: String, onOpen: () -> Unit, modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit = {}) {
    val ink = LocalInkColors.current
    Column(
        modifier
            .fillMaxWidth()
            .border(1.dp, EditorBlocksTokens.embedEdge(ink), RoundedCornerShape(10.dp))
            .clickable(role = Role.Button, onClick = onOpen)
            .padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Text(title, style = MaterialTheme.typography.titleSmall, color = EditorBlocksTokens.embedTitle(ink))
        content()
    }
}

/**
 * Format bar (`format-bar.json`): the formatting tools above the keyboard while typing, read as the pane [name].
 * Android ladder step: native in shape, Material 3 Expressive's floating toolbar; put [InkFormatTool]s and
 * [InkFormatSeparator]s in it. It scrolls sideways when the tools don't fit.
 */
@Composable
fun InkFormatBar(name: String, modifier: Modifier = Modifier, tools: @Composable RowScope.() -> Unit) {
    val ink = LocalInkColors.current
    Surface(shape = RoundedCornerShape(50), color = FormatBarTokens.bar(ink), border = BorderStroke(1.dp, FormatBarTokens.edge(ink)), shadowElevation = 3.dp, modifier = modifier.semantics { paneTitle = name }) {
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 6.dp), verticalAlignment = Alignment.CenterVertically, content = tools)
    }
}

/** A tool in the format bar (Bold, a heading): a toggle when it can be on ([on] not null), read by its [label]. */
@Composable
fun InkFormatTool(icon: Painter, label: String, onClick: () -> Unit, modifier: Modifier = Modifier, on: Boolean? = null, enabled: Boolean = true) {
    val ink = LocalInkColors.current
    val needsEdge = needsSelectedEdge(ink, org.inkstead.app.design.LocalEink.current, LocalLumenSelection.current)
    if (on != null) {
        IconToggleButton(
            checked = on,
            onCheckedChange = { onClick() },
            enabled = enabled,
            colors = IconButtonDefaults.iconToggleButtonColors(contentColor = FormatBarTokens.tool(ink), checkedContainerColor = FormatBarTokens.onFill(ink), checkedContentColor = FormatBarTokens.onTool(ink), disabledContentColor = FormatBarTokens.disabled(ink)),
            modifier = modifier.size(48.dp).let { if (on && needsEdge) it.border(1.dp, FormatBarTokens.onEdge(ink), CircleShape) else it }.semantics { contentDescription = label },
        ) { Icon(icon, contentDescription = null) }
    } else {
        InkToolbarButton(icon, label, onClick, modifier = modifier, enabled = enabled)
    }
}

/** The thin line between groups of tools in the format bar. */
@Composable
fun InkFormatSeparator() {
    Box(Modifier.padding(horizontal = 4.dp).size(width = 1.dp, height = 24.dp).background(FormatBarTokens.separator(LocalInkColors.current)))
}

/** Where a query matches in a name: [start] and [end] in its characters. */
class InkMatch(val start: Int, val end: Int)

/** [name] with each [matches] part in the match color. */
fun inkMatched(name: String, matches: List<InkMatch>, color: Color): AnnotatedString = buildAnnotatedString {
    var at = 0
    for (m in matches.sortedBy { it.start }) {
        if (m.start < at || m.end > name.length) continue
        append(name.substring(at, m.start))
        withStyle(SpanStyle(color = color)) { append(name.substring(m.start, m.end)) }
        at = m.end
    }
    append(name.substring(at))
}

/**
 * Link suggestions (`link-suggestions.json`), one row: a note to link to while typing [[, its [name] with the typed
 * part marked, its [folder]; the [ready] row (Enter takes it) has its fill and edge. Android ladder step: native, a row
 * of Material 3's DropdownMenu that doesn't take focus.
 */
@Composable
fun InkSuggestionRow(name: String, folder: String, onPick: () -> Unit, modifier: Modifier = Modifier, matches: List<InkMatch> = emptyList(), ready: Boolean = false, icon: Painter? = null) {
    val ink = LocalInkColors.current
    Row(
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .background(if (ready) LinkSuggestionsTokens.readyFill(ink) else Color.Transparent, RoundedCornerShape(8.dp))
            .let { if (ready) it.border(1.dp, LinkSuggestionsTokens.readyEdge(ink), RoundedCornerShape(8.dp)) else it }
            .selectable(selected = ready, role = Role.Button, onClick = onPick)
            .semantics(mergeDescendants = true) {}
            .padding(horizontal = 12.dp),
    ) {
        if (icon != null) Icon(icon, contentDescription = null, tint = LinkSuggestionsTokens.icon(ink), modifier = Modifier.size(18.dp))
        Column(Modifier.weight(1f)) {
            Text(inkMatched(name, matches, LinkSuggestionsTokens.match(ink)), style = MaterialTheme.typography.bodyLarge, color = if (ready) LinkSuggestionsTokens.readyText(ink) else LinkSuggestionsTokens.name(ink))
            Text(folder, style = MaterialTheme.typography.bodySmall, color = LinkSuggestionsTokens.folder(ink))
        }
    }
}

/**
 * Backlinks (`backlinks.json`), one card: a note that links here ([note]) with the [snippet] around the link; an
 * unlinked mention gets Link ([linkLabel]). Android ladder step: native, an OutlinedCard(onClick) with a TextButton.
 */
@Composable
fun InkBacklinkCard(note: String, snippet: String, onOpen: () -> Unit, modifier: Modifier = Modifier, linkLabel: String? = null, onLink: () -> Unit = {}) {
    val ink = LocalInkColors.current
    OutlinedCard(
        onClick = onOpen,
        colors = CardDefaults.outlinedCardColors(containerColor = BacklinksTokens.card(ink)),
        border = BorderStroke(1.dp, BacklinksTokens.cardEdge(ink)),
        modifier = modifier.fillMaxWidth(),
    ) {
        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(note, style = MaterialTheme.typography.titleSmall, color = BacklinksTokens.note(ink))
            Text(snippet, style = MaterialTheme.typography.bodyMedium, color = BacklinksTokens.snippet(ink))
            if (linkLabel != null) TextButton(onClick = onLink, colors = ButtonDefaults.textButtonColors(contentColor = BacklinksTokens.action(ink))) { Text(linkLabel) }
        }
    }
}

/**
 * Note info (`note-info.json`), one row: a property's [key] and its [value] (the value under the key when it doesn't
 * fit); with [onClick] the row edits it. Android ladder step: native, a ListItem-like row.
 */
@Composable
fun InkNoteInfoRow(key: String, value: String, modifier: Modifier = Modifier, onClick: (() -> Unit)? = null) {
    val ink = LocalInkColors.current
    SideOrUnder(
        modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .let { if (onClick != null) it.clickable(role = Role.Button, onClick = onClick) else it }
            .semantics(mergeDescendants = true) {}
            .padding(horizontal = 16.dp, vertical = 10.dp),
    ) {
        Text(key, style = MaterialTheme.typography.bodyMedium, color = NoteInfoTokens.key(ink))
        Text(value, style = MaterialTheme.typography.bodyLarge, color = NoteInfoTokens.value(ink))
    }
}

/**
 * Highlight colors (`highlight-colors.json`): the highlight colors to choose, each a row with its [colors] swatch and
 * name, the chosen one checked; radio buttons in a selectable group.
 */
@Composable
fun InkHighlightColorRow(colors: List<InkSwatchColor>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(modifier.selectableGroup()) {
        colors.forEachIndexed { i, c ->
            Row(
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).selectable(selected = i == selected, role = Role.RadioButton, onClick = { onSelect(i) }).padding(horizontal = 16.dp),
            ) {
                Box(Modifier.size(20.dp).background(c.color, RoundedCornerShape(5.dp)).border(1.dp, HighlightColorsTokens.edge(ink), RoundedCornerShape(5.dp)))
                Text(c.name, style = MaterialTheme.typography.bodyLarge, color = HighlightColorsTokens.name(ink), modifier = Modifier.weight(1f))
                if (i == selected) Icon(painterResource(InkIcon.Check.res), contentDescription = null, tint = HighlightColorsTokens.check(ink))
            }
        }
    }
}
