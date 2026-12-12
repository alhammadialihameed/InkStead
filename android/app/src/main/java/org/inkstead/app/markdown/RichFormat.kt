// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.selected
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.lumen.markdown.MarkdownGlyph
import org.inkstead.app.lumen.markdown.painter
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.BlockInsert
import org.inkstead.app.knowledge.Callouts
import org.inkstead.app.library.TextEdit

/**
 * The block group of the formatting bar (flow 3): callout, code block, math and table, then the
 * handwriting block, and the task's date and reminder while the cursor is on a task. With [tiles]
 * (the Lumen phone's More sheet) each is a named tile in a wrapping row, without the rules.
 */
@OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
fun RichFormatButtons(
    env: BlockEnv?,
    notePath: String,
    onAction: ((TextEdit) -> TextEdit) -> Unit,
    onTaskDate: (() -> Unit)?,
    onImage: (() -> Unit)? = null,
    tiles: Boolean = false,
) {
    var callouts by remember { mutableStateOf(false) }
    val button: @Composable (Int, String, String, () -> Unit) -> Unit = { icon, label, tag, onClick ->
        if (tiles) org.inkstead.app.lumen.markdown.LumenSheetAction(icon, label, tag, onClick) else RichButton(icon, label, tag, onClick = onClick)
    }
    val rule: @Composable () -> Unit = { if (!tiles) BarDivider() }
    val buttons: @Composable () -> Unit = {
        rule()
        Box {
            button(R.drawable.ic_info, stringResource(R.string.kb_insert_callout), "insertCallout") { callouts = true }
            CalloutMenu(env, callouts, onDismiss = { callouts = false }) { type, folded ->
                onAction { BlockInsert.callout(it, type, folded) }
            }
        }
        button(R.drawable.ic_code, stringResource(R.string.kb_insert_code), "insertCode") { onAction { BlockInsert.code(it, "") } }
        button(R.drawable.ic_kb_math, stringResource(R.string.format_math), "insertMath") { onAction(BlockInsert::math) }
        button(R.drawable.ic_kb_table, stringResource(R.string.cv_insert_table), "insertTable") { onAction(BlockInsert::table) }
        InkBlockHost.create?.let { create ->
            rule()
            button(R.drawable.ic_kb_pen, stringResource(R.string.cv_inkblock_label), "insertInk") {
                val embed = runCatching { create(notePath) }.getOrNull()
                if (embed != null) onAction { BlockInsert.inkBlock(it, embed) }
            }
        }
        // Flow 3: an image from the photo picker, copied next to the note and embedded.
        if (onImage != null) {
            if (InkBlockHost.create == null) rule()
            button(R.drawable.ic_image, stringResource(R.string.f3_insert_image), "insertImage", onImage)
        }
        if (onTaskDate != null) {
            rule()
            button(R.drawable.ic_kb_clock, stringResource(R.string.kb_task_date), "taskDate", onTaskDate)
        }
    }
    if (tiles) {
        androidx.compose.foundation.layout.FlowRow { buttons() }
    } else {
        Row(verticalAlignment = Alignment.CenterVertically) { buttons() }
    }
}

/** A thin rule between the formatting bar's groups. */
@Composable
fun BarDivider() {
    Box(Modifier.padding(horizontal = 4.dp).width(1.dp).height(24.dp).background(LocalInkColors.current.outline))
}

@Composable
private fun CalloutMenu(env: BlockEnv?, expanded: Boolean, onDismiss: () -> Unit, onPick: (String, Boolean) -> Unit) {
    val ink = LocalInkColors.current
    // The design's six first, each with its syntax; the rest under "More types…" (Ali 2026-11-26, M6).
    val choices = calloutChoices(env)
    val firstSix = MAIN_CALLOUTS.mapNotNull { name -> choices.firstOrNull { it.name.equals(name, ignoreCase = true) } }
    var all by remember(expanded) { mutableStateOf(false) }
    var folded by remember(expanded) { mutableStateOf(false) }
    val shown = if (all) firstSix + choices.filter { it !in firstSix } else firstSix
    InkDropdownMenu(expanded = expanded, onDismissRequest = onDismiss) {
        DropdownMenuItem(
            text = { Text(stringResource(R.string.md_callout_foldable)) },
            trailingIcon = { org.inkstead.inkdesign.InkSwitch(checked = folded, onCheckedChange = null) },
            onClick = { folded = !folded },
            modifier = Modifier.testTag("calloutFoldable").semantics { selected = folded },
        )
        shown.forEach { type ->
            val (resolved, _) = Callouts.resolve(type.name, calloutChoices(env))
            val color = Callouts.parseColor(resolved.color)?.let { Color(it) } ?: ink.accent
            DropdownMenuItem(
                leadingIcon = {
                    Icon(painterResource(calloutIcon(resolved.icon)), contentDescription = null, tint = color, modifier = Modifier.size(20.dp))
                },
                text = {
                    androidx.compose.foundation.layout.Column {
                        Text(Callouts.defaultTitle(type.name))
                        Text(
                            "> [!${type.name.lowercase()}]${if (folded) "-" else ""}",
                            style = androidx.compose.material3.MaterialTheme.typography.bodySmall.copy(fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace),
                            color = ink.onSurfaceMuted,
                        )
                    }
                },
                onClick = {
                    onDismiss()
                    onPick(type.name, folded)
                },
                modifier = Modifier.testTag("callout-${type.name}"),
            )
        }
        if (!all && firstSix.size < choices.size) {
            DropdownMenuItem(
                text = { Text(stringResource(R.string.md_callout_more_types)) },
                onClick = { all = true },
                modifier = Modifier.testTag("calloutMoreTypes"),
            )
        }
    }
}

/** The callouts the menu shows first (`f3_md_callout_types`). */
private val MAIN_CALLOUTS = listOf("note", "tip", "warning", "danger", "example", "quote")

/**
 * The "+" button of the title bar (flow 3): handwriting block, table, callout, math block, code
 * block, diagram, columns and a template.
 */
@Composable
fun InsertMenuButton(
    env: BlockEnv?,
    notePath: String,
    onAction: ((TextEdit) -> TextEdit) -> Unit,
    onTemplate: () -> Unit,
    onEmbed: () -> Unit,
    /** Opens the menu as if tapped ("/" at the start of a line, M9); [onOpened] clears the request. */
    openNow: Boolean = false,
    onOpened: () -> Unit = {},
) {
    var open by remember { mutableStateOf(false) }
    var callouts by remember { mutableStateOf(false) }
    androidx.compose.runtime.LaunchedEffect(openNow) {
        if (openNow) {
            open = true
            onOpened()
        }
    }
    Box {
        RichButton(R.drawable.ic_plus, stringResource(R.string.insert_menu), "insertMenu") { open = true }
        InkDropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            @Composable
            fun item(icon: Int, label: Int, tag: String, action: () -> Unit) {
                DropdownMenuItem(
                    leadingIcon = { Icon(painterResource(icon), contentDescription = null) },
                    text = { Text(stringResource(label)) },
                    onClick = {
                        open = false
                        action()
                    },
                    modifier = Modifier.testTag(tag),
                )
            }
            InkBlockHost.create?.let { create ->
                item(R.drawable.ic_kb_pen, R.string.cv_inkblock_label, "menuInk") {
                    val embed = runCatching { create(notePath) }.getOrNull()
                    if (embed != null) onAction { BlockInsert.inkBlock(it, embed) }
                }
            }
            item(R.drawable.ic_kb_table, R.string.cv_insert_table, "menuTable") { onAction(BlockInsert::table) }
            item(R.drawable.ic_info, R.string.kb_insert_callout, "menuCallout") { callouts = true }
            item(R.drawable.ic_kb_math, R.string.insert_math_block, "menuMath") { onAction(BlockInsert::math) }
            item(R.drawable.ic_code, R.string.kb_insert_code, "menuCode") { onAction { BlockInsert.code(it, "") } }
            item(R.drawable.ic_kb_diagram, R.string.kb_insert_diagram, "menuDiagram") { onAction(BlockInsert::mermaid) }
            item(R.drawable.ic_kb_columns, R.string.kb_insert_columns, "menuColumns") { onAction { BlockInsert.columns(it, 2) } }
            item(R.drawable.ic_link, R.string.md_insert_embed, "menuEmbed", onEmbed)
            item(R.drawable.ic_kb_template, R.string.kb_insert_template, "menuTemplate", onTemplate)
        }
        CalloutMenu(env, callouts, onDismiss = { callouts = false }) { type, folded ->
            onAction { BlockInsert.callout(it, type, folded) }
        }
    }
}

@Composable
fun RichButton(icon: Int, label: String, tag: String, pressed: Boolean = false, role: Role = Role.Button, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val shape = androidx.compose.foundation.shape.RoundedCornerShape(11.dp)
    val lumen = org.inkstead.app.lumen.markdown.LocalLumenMarkdown.current != null
    val target = if (lumen) 48.dp else 44.dp
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .heightIn(min = target)
            .widthIn(min = target)
            .clip(shape)
            .background(if (pressed) ink.accentContainer else Color.Transparent, shape)
            .clickable(role = role, onClickLabel = label, onClick = onClick)
            .then(if (role == Role.RadioButton) Modifier.semantics { selected = pressed } else Modifier)
            .padding(horizontal = 6.dp)
            .testTag(tag),
    ) {
        val tint = if (pressed) ink.onAccentContainer else if (lumen) ink.onSurfaceMuted else ink.onSurface
        val glyph = when {
            lumen && icon == R.drawable.ic_plus -> MarkdownGlyph.Insert.painter()
            lumen && icon == R.drawable.ic_link -> MarkdownGlyph.AddLink.painter()
            lumen && tag == "noteMore" -> painterResource(R.drawable.ic_lumen_more_vert)
            else -> painterResource(icon)
        }
        Icon(glyph, contentDescription = label, tint = tint, modifier = Modifier.size(if (lumen) 24.dp else 22.dp))
    }
}

/** "Due Fri 30 Oct, 9:00": tapping it turns the words into the task's date (LRN-02). */
@Composable
fun NaturalDateChip(date: org.inkstead.app.knowledge.NaturalDate, onApply: () -> Unit) {
    val ink = LocalInkColors.current
    val locale = androidx.compose.ui.platform.LocalConfiguration.current.locales[0]
    val day = runCatching {
        java.time.LocalDate.parse(date.date).format(java.time.format.DateTimeFormatter.ofPattern("EEE d MMM", locale))
    }.getOrDefault(date.date)
    val label = stringResource(R.string.kb_natural_due, day + (date.time?.let { ", $it" } ?: ""))
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .padding(end = Spacing.s2)
            .background(ink.accentContainer, androidx.compose.foundation.shape.RoundedCornerShape(50))
            .clickable(role = Role.Button, onClick = onApply)
            .padding(horizontal = Spacing.s3, vertical = Spacing.s2)
            .testTag("naturalDate"),
    ) {
        Icon(painterResource(if (date.recurrence != null) R.drawable.ic_kb_repeat else R.drawable.ic_kb_calendar), contentDescription = null, tint = ink.onAccentContainer, modifier = Modifier.size(16.dp))
        Text(label, color = ink.onAccentContainer, modifier = Modifier.padding(start = Spacing.s1))
    }
}

/**
 * The note's "more" menu: Insert template, Present, Export slides as PDF (MD-11, MD-20), and
 * the M5 Summarize and Ask items in [aiItems].
 */
@Composable
fun NoteMoreMenu(
    onInsertTemplate: (() -> Unit)?,
    onPresent: () -> Unit,
    onExportPdf: (() -> Unit)? = null,
    aiItems: (@Composable (close: () -> Unit) -> Unit)? = null,
    onHistory: (() -> Unit)? = null,
    editorLabel: String? = null,
    onEditor: () -> Unit = {},
    /** A phone's items at the top: the views and the outline (Ali 2026-11-26, M2). */
    phoneItems: (@Composable (close: () -> Unit) -> Unit)? = null,
    /** `f3_md_more`: Rename, Move to…, Local graph and Move to trash; null hides each. */
    onRename: (() -> Unit)? = null,
    onMove: (() -> Unit)? = null,
    onGraph: (() -> Unit)? = null,
    onTrash: (() -> Unit)? = null,
) {
    var open by remember { mutableStateOf(false) }
    Box {
        RichButton(R.drawable.ic_more, stringResource(R.string.more), "noteMore") { open = true }
        InkDropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            org.inkstead.app.workspace.SingleDocumentMenuItems { open = false }
            phoneItems?.invoke { open = false }
            // #184: "Editor: Simple" or "Editor: Advanced" opens the mode sheet.
            if (editorLabel != null) {
                DropdownMenuItem(
                    leadingIcon = { Icon(painterResource(R.drawable.ic_text), contentDescription = null) },
                    text = { Text(editorLabel) },
                    onClick = {
                        open = false
                        onEditor()
                    },
                    modifier = Modifier.testTag("editorMode"),
                )
                HorizontalDivider()
            }
            @Composable
            fun plain(label: Int, tag: String, icon: Int, danger: Boolean = false, action: () -> Unit) = DropdownMenuItem(
                leadingIcon = { Icon(painterResource(icon), contentDescription = null, tint = if (danger) LocalInkColors.current.danger else androidx.compose.ui.graphics.Color.Unspecified) },
                text = { Text(stringResource(label), color = if (danger) LocalInkColors.current.danger else androidx.compose.ui.graphics.Color.Unspecified) },
                onClick = {
                    open = false
                    action()
                },
                modifier = Modifier.testTag(tag),
            )
            // `f3_md_more`: Rename and Move to… after the editor choice.
            onRename?.let { plain(R.string.action_rename, "noteRename", R.drawable.ic_pencil, action = it) }
            onMove?.let { plain(R.string.action_move, "noteMove", R.drawable.ic_folder, action = it) }
            if (onInsertTemplate != null) {
                DropdownMenuItem(
                    leadingIcon = { Icon(painterResource(R.drawable.ic_kb_template), contentDescription = null) },
                    text = { Text(stringResource(R.string.kb_insert_template)) },
                    onClick = {
                        open = false
                        onInsertTemplate()
                    },
                    modifier = Modifier.testTag("insertTemplate"),
                )
            }
            DropdownMenuItem(
                leadingIcon = { Icon(painterResource(R.drawable.ic_kb_present), contentDescription = null) },
                text = { Text(stringResource(R.string.kb_present)) },
                onClick = {
                    open = false
                    onPresent()
                },
                modifier = Modifier.testTag("present"),
            )
            // Export as PDF lives in Present (Ali 2026-11-26, M8).
            onExportPdf?.let { export ->
                DropdownMenuItem(
                    leadingIcon = { Icon(painterResource(R.drawable.ic_kb_export), contentDescription = null) },
                    text = { Text(stringResource(R.string.kb_export_slides)) },
                    onClick = {
                        open = false
                        export()
                    },
                    modifier = Modifier.testTag("exportSlides"),
                )
            }
            onGraph?.let { plain(R.string.md_local_graph, "noteGraph", R.drawable.ic_graph, action = it) }
            if (onHistory != null) {
                DropdownMenuItem(
                    leadingIcon = { Icon(painterResource(R.drawable.ic_history), contentDescription = null) },
                    text = { Text(stringResource(R.string.history_menu)) },
                    onClick = {
                        open = false
                        onHistory()
                    },
                    modifier = Modifier.testTag("versionHistory"),
                )
            }
            aiItems?.invoke { open = false }
            // Move to trash last, in the danger color.
            onTrash?.let {
                androidx.compose.material3.HorizontalDivider()
                plain(R.string.action_trash, "noteTrash", R.drawable.ic_trash, danger = true, action = it)
            }
        }
    }
}
