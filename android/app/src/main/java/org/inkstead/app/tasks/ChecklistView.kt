// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.knowledge.KbIconButton
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.library.TextEdit
import sh.calvin.reorderable.ReorderableItem
import sh.calvin.reorderable.rememberReorderableLazyListState

/**
 * True for a note whose front matter says `type: checklist` (LRN-01) or `checklist: true` (what
 * the core's `newChecklist` writes, docs/formats/tasks-format.md).
 */
fun isChecklist(text: String): Boolean {
    if (!text.startsWith("---")) return false
    val end = text.indexOf("\n---", 3).takeIf { it > 0 } ?: return false
    return Regex("(?m)^(?:type:\\s*\"?checklist\"?|checklist:\\s*\"?true\"?)\\s*$").containsMatchIn(text.substring(0, end))
}

/**
 * A checklist note, Keep style (LRN-01): open items to drag by their handle, checked items
 * below, struck through and folded away if wanted. Each change is a text edit, so the file
 * stays an ordinary Markdown task list and undo works. [onText] gets the new note text.
 */
@Composable
fun ChecklistView(text: String, onText: (TextEdit) -> Unit, onShowText: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    val settings = remember { KnowledgeSettings.forApp(context) }
    val moveChecked = settings.bool(KnowledgeSettings.CHECKLIST_MOVE_CHECKED)
    val strike = settings.bool(KnowledgeSettings.CHECKLIST_STRIKE)
    var collapsed by remember { mutableStateOf(settings.bool(KnowledgeSettings.CHECKLIST_COLLAPSE_CHECKED)) }
    var menu by remember { mutableStateOf(false) }
    var focusLine by remember { mutableStateOf<Int?>(null) }
    val items = remember(text) { ChecklistModel.items(text) }
    val minDepth = items.minOfOrNull { it.depth } ?: 0
    val open = items.filter { !topOf(items, it).checked }
    val checked = items.filter { topOf(items, it).checked }
    // The order while a drag runs; written to the text when it ends.
    var dragOrder by remember(text) { mutableStateOf(open.filter { it.depth == minDepth }.map { it.line }) }
    val listState = rememberLazyListState()
    val reorder = rememberReorderableLazyListState(listState) { from, to ->
        val f = dragOrder.indexOf(from.key as? Int ?: return@rememberReorderableLazyListState)
        val t = dragOrder.indexOf(to.key as? Int ?: return@rememberReorderableLazyListState)
        if (f >= 0 && t >= 0) dragOrder = dragOrder.toMutableList().apply { add(t, removeAt(f)) }
    }

    fun edit(newText: String, cursorLine: Int? = null) {
        val at = cursorLine?.let { l -> newText.split('\n').take(l + 1).sumOf { it.length + 1 } - 1 } ?: 0
        onText(TextEdit(newText, at.coerceIn(0, newText.length)))
    }

    LazyColumn(state = listState, modifier = modifier.fillMaxSize().testTag("checklist")) {
        item(key = "menu") {
            Row(Modifier.fillMaxWidth().padding(horizontal = Spacing.s2), horizontalArrangement = Arrangement.End) {
                Box {
                    KbIconButton(R.drawable.ic_more, stringResource(R.string.more), tag = "checklistMenu") { menu = true }
                    InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                        DropdownMenuItem(text = { Text(stringResource(R.string.kb_uncheck_all)) }, onClick = {
                            menu = false
                            edit(ChecklistModel.uncheckAll(text))
                        })
                        DropdownMenuItem(text = { Text(stringResource(R.string.kb_delete_checked)) }, onClick = {
                            menu = false
                            edit(ChecklistModel.deleteChecked(text))
                        })
                        DropdownMenuItem(text = { Text(stringResource(R.string.kb_copy_as_text)) }, onClick = {
                            menu = false
                            clipboard.setText(AnnotatedString(ChecklistModel.asPlainText(text)))
                        })
                        DropdownMenuItem(text = { Text(stringResource(R.string.kb_show_markdown)) }, onClick = {
                            menu = false
                            onShowText()
                        })
                    }
                }
            }
        }
        val byLine = open.associateBy { it.line }
        val tops = dragOrder.mapNotNull { byLine[it] }
        tops.forEach { top ->
            item(key = top.line) {
                ReorderableItem(reorder, key = top.line) { dragging ->
                    val subs = open.filter { it.line in (top.line + 1) until top.endLine }
                    androidx.compose.foundation.layout.Column(
                        Modifier
                            .fillMaxWidth()
                            .then(if (dragging) Modifier.shadow(8.dp, RoundedCornerShape(InkTokens.Radius.s)) else Modifier)
                            .background(ink.surface),
                    ) {
                        ItemRow(
                            item = top,
                            minDepth = minDepth,
                            strike = strike,
                            handle = Modifier.draggableHandle(onDragStopped = {
                                val order = dragOrder
                                if (order != open.filter { it.depth == minDepth }.map { it.line }) edit(ChecklistModel.reorder(text, order))
                            }),
                            focus = focusLine == top.line,
                            onFocused = { focusLine = null },
                            onToggle = { edit(ChecklistModel.toggle(text, top.line, moveChecked)) },
                            onChange = { edit(ChecklistModel.setItemText(text, top.line, it), top.line) },
                            onEnter = {
                                val (t, l) = ChecklistModel.insertAfter(text, top.line)
                                focusLine = l
                                edit(t, l)
                            },
                            onDeleteEmpty = { edit(ChecklistModel.delete(text, top.line)) },
                            onIndent = { out -> edit(ChecklistModel.indent(text, top.line, out)) },
                        )
                        subs.forEach { sub ->
                            ItemRow(
                                item = sub,
                                minDepth = minDepth,
                                strike = strike,
                                handle = null,
                                focus = focusLine == sub.line,
                                onFocused = { focusLine = null },
                                onToggle = { edit(ChecklistModel.toggle(text, sub.line, moveChecked)) },
                                onChange = { edit(ChecklistModel.setItemText(text, sub.line, it), sub.line) },
                                onEnter = {
                                    val (t, l) = ChecklistModel.insertAfter(text, sub.line)
                                    focusLine = l
                                    edit(t, l)
                                },
                                onDeleteEmpty = { edit(ChecklistModel.delete(text, sub.line)) },
                                onIndent = { out -> edit(ChecklistModel.indent(text, sub.line, out)) },
                            )
                        }
                    }
                }
            }
        }
        item(key = "add") {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable(role = Role.Button) {
                        val after = open.lastOrNull()?.line ?: items.lastOrNull()?.line ?: -1
                        val (t, l) = ChecklistModel.insertAfter(text, after)
                        focusLine = l
                        edit(t, l)
                    }
                    .heightIn(min = 48.dp)
                    .padding(horizontal = Spacing.s4)
                    .testTag("checklistAdd"),
            ) {
                Icon(painterResource(R.drawable.ic_plus), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.padding(start = 36.dp).size(20.dp))
                Text(stringResource(R.string.kb_list_item), style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted)
            }
        }
        if (checked.isNotEmpty()) {
            item(key = "checkedHeader") {
                HorizontalDivider(color = ink.outline)
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable(role = Role.Button) { collapsed = !collapsed }
                        .heightIn(min = 48.dp)
                        .padding(horizontal = Spacing.s4)
                        .testTag("checkedHeader"),
                ) {
                    Icon(
                        painterResource(if (collapsed) R.drawable.ic_chevron_right else R.drawable.ic_chevron_down),
                        contentDescription = null,
                        tint = ink.onSurfaceMuted,
                    )
                    Text(
                        context.resources.getQuantityString(R.plurals.kb_checked_items, checked.count { it.depth == minDepth }, checked.count { it.depth == minDepth }),
                        style = MaterialTheme.typography.labelLarge,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(start = Spacing.s2),
                    )
                }
            }
            if (!collapsed) {
                items(checked, key = { "c${it.line}" }) { item ->
                    ItemRow(
                        item = item,
                        minDepth = minDepth,
                        strike = strike,
                        handle = null,
                        focus = false,
                        onFocused = {},
                        onToggle = { edit(ChecklistModel.toggle(text, item.line, moveChecked)) },
                        onChange = { edit(ChecklistModel.setItemText(text, item.line, it), item.line) },
                        onEnter = {},
                        onDeleteEmpty = { edit(ChecklistModel.delete(text, item.line)) },
                        onIndent = {},
                    )
                }
            }
        }
    }
}

private fun topOf(items: List<ChecklistModel.Item>, item: ChecklistModel.Item): ChecklistModel.Item =
    items.lastOrNull { it.line <= item.line && it.depth == (items.minOfOrNull { m -> m.depth } ?: 0) && item.line < it.endLine } ?: item

@Composable
private fun ItemRow(
    item: ChecklistModel.Item,
    minDepth: Int,
    strike: Boolean,
    handle: Modifier?,
    focus: Boolean,
    onFocused: () -> Unit,
    onToggle: () -> Unit,
    onChange: (String) -> Unit,
    onEnter: () -> Unit,
    onDeleteEmpty: () -> Unit,
    onIndent: (Boolean) -> Unit,
) {
    val ink = LocalInkColors.current
    val requester = remember { FocusRequester() }
    LaunchedEffect(focus) {
        if (focus) {
            runCatching { requester.requestFocus() }
            onFocused()
        }
    }
    val indentLabel = stringResource(R.string.kb_indent)
    val outdentLabel = stringResource(R.string.kb_outdent)
    val state = stringResource(if (item.checked) R.string.kb_task_done else R.string.kb_task_open)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .padding(start = (Spacing.s2.value + (item.depth - minDepth) * 28).dp, end = Spacing.s4)
            .semantics {
                customActions = listOf(
                    CustomAccessibilityAction(indentLabel) { onIndent(false); true },
                    CustomAccessibilityAction(outdentLabel) { onIndent(true); true },
                )
            },
    ) {
        Box(Modifier.size(36.dp), contentAlignment = Alignment.Center) {
            if (handle != null) {
                Icon(
                    painterResource(R.drawable.ic_kb_drag_handle),
                    contentDescription = stringResource(R.string.kb_drag_to_move),
                    tint = ink.onSurfaceMuted,
                    modifier = handle.size(24.dp),
                )
            }
        }
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(44.dp)
                .clickable(role = Role.Checkbox, onClick = onToggle)
                .semantics {
                    contentDescription = item.text
                    stateDescription = state
                },
        ) {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(20.dp)
                    .border(2.dp, if (item.checked) ink.onSurfaceMuted else ink.outlineStrong, RoundedCornerShape(4.dp)),
            ) {
                if (item.checked) Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
            }
        }
        var value by remember(item.line, item.text) { mutableStateOf(item.text) }
        BasicTextField(
            value = value,
            onValueChange = { v ->
                if (v.contains('\n')) {
                    onEnter()
                } else {
                    value = v
                    onChange(v)
                }
            },
            singleLine = true,
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Next),
            keyboardActions = KeyboardActions(onNext = { onEnter() }),
            textStyle = TextStyle(
                fontFamily = ReadingFont,
                fontSize = InkTokens.TypeSize.mdBody,
                color = if (item.checked) ink.onSurfaceMuted else ink.onSurface,
                textDecoration = if (item.checked && strike) TextDecoration.LineThrough else null,
            ),
            cursorBrush = SolidColor(ink.accent),
            modifier = Modifier
                .weight(1f)
                .widthIn(min = 40.dp)
                .focusRequester(requester)
                .onPreviewKeyEvent { e ->
                    if (e.type == KeyEventType.KeyDown && e.key == Key.Backspace && value.isEmpty()) {
                        onDeleteEmpty()
                        true
                    } else if (e.type == KeyEventType.KeyDown && e.key == Key.Tab) {
                        onIndent(e.isShiftPressed)
                        true
                    } else {
                        false
                    }
                }
                .testTag("item-${item.line}"),
        )
    }
}
