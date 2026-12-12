// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.library.TextEdit
import org.inkstead.app.ui.SettingScope
import org.inkstead.app.ui.SettingsSectionHeader
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkChoice
import org.inkstead.inkdesign.InkChoiceCards
import org.inkstead.inkdesign.InkSegmented
import org.inkstead.inkdesign.InkSwitchRow

// The Simple editor of #184 (flow 3 screens md-simple, md-simple-aa, md-simple-link,
// md-simple-more and md-mode): the bar of worded buttons, the "How do you want to write?" sheet
// and the row in Settings › Markdown.

/**
 * The bar of the Simple editor: Aa, Bold, List, Checklist, Link, Photo and Handwriting. It sits
 * above the keyboard (imePadding from the caller). On a phone, Photo and Handwriting go under
 * More so the row fits; at the largest text sizes it scrolls.
 */
@Composable
fun SimpleBar(
    text: String,
    cursor: Int,
    onAction: ((TextEdit) -> TextEdit) -> Unit,
    onPhoto: () -> Unit,
    onHandwriting: (() -> Unit)?,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val formatting = stringResource(R.string.md_simple_formatting)
    val lumen = org.inkstead.app.lumen.markdown.LocalLumenMarkdown.current
    // Keep Hide keyboard outside the scrolling actions on small screens.
    val outer = if (lumen != null) Modifier else Modifier.padding(horizontal = Spacing.s3, vertical = Spacing.s2)
    BoxWithConstraints(modifier.fillMaxWidth().then(outer), contentAlignment = Alignment.Center) {
        val insertsInMore = maxWidth < 520.dp
        val frame: @Composable (@Composable () -> Unit) -> Unit = if (lumen != null) {
            { row ->
                org.inkstead.app.lumen.markdown.LumenFormatBarFrame(testTag = "simpleBar", label = formatting) {
                    Box(Modifier.weight(1f)) { row() }
                    org.inkstead.app.lumen.markdown.LumenHideKeyboardButton()
                }
            }
        } else {
            { row ->
                Surface(
                    color = ink.surfaceRaised,
                    shape = RoundedCornerShape(18.dp),
                    border = BorderStroke(1.dp, ink.outline),
                    shadowElevation = 6.dp,
                    modifier = Modifier.testTag("simpleBar").semantics { contentDescription = formatting },
                ) { row() }
            }
        }
        frame {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = Spacing.s1),
            ) {
                TextStyleMenu(text, cursor, onAction)
                InkButton(stringResource(R.string.md_simple_bold), { onAction(SimpleBarEdits::bold) }, Modifier.testTag("simpleBold"), InkButtonStyle.Quiet)
                if (lumen != null && !lumen.wide) {
                    RichButton(R.drawable.ic_list, stringResource(R.string.md_simple_list), "simpleList") { onAction(SimpleBarEdits::list) }
                    RichButton(R.drawable.ic_kb_checklist, stringResource(R.string.md_simple_checklist), "simpleChecklist") { onAction(SimpleBarEdits::checklist) }
                    RichButton(R.drawable.ic_link, stringResource(R.string.md_simple_link), "simpleLink") { onAction(SimpleBarEdits::link) }
                } else {
                    InkButton(stringResource(R.string.md_simple_list), { onAction(SimpleBarEdits::list) }, Modifier.testTag("simpleList"), InkButtonStyle.Quiet)
                    InkButton(stringResource(R.string.md_simple_checklist), { onAction(SimpleBarEdits::checklist) }, Modifier.testTag("simpleChecklist"), InkButtonStyle.Quiet)
                    InkButton(stringResource(R.string.md_simple_link), { onAction(SimpleBarEdits::link) }, Modifier.testTag("simpleLink"), InkButtonStyle.Quiet)
                }
                if (insertsInMore) {
                    var more by remember { mutableStateOf(false) }
                    Box {
                        org.inkstead.inkdesign.InkIconButton(
                            painterResource(R.drawable.ic_more), stringResource(R.string.md_simple_more), { more = true },
                            modifier = Modifier.testTag("simpleMore"),
                        )
                        InkDropdownMenu(expanded = more, onDismissRequest = { more = false }) {
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.md_simple_photo)) },
                                leadingIcon = { Icon(painterResource(R.drawable.ic_image), contentDescription = null) },
                                onClick = {
                                    more = false
                                    onPhoto()
                                },
                                modifier = Modifier.testTag("simplePhoto"),
                            )
                            if (onHandwriting != null) {
                                DropdownMenuItem(
                                    text = { Text(stringResource(R.string.md_simple_handwriting)) },
                                    leadingIcon = { Icon(painterResource(R.drawable.ic_kb_pen), contentDescription = null) },
                                    onClick = {
                                        more = false
                                        onHandwriting()
                                    },
                                    modifier = Modifier.testTag("simpleHandwriting"),
                                )
                            }
                        }
                    }
                } else {
                    InkButton(stringResource(R.string.md_simple_photo), onPhoto, Modifier.testTag("simplePhoto"), InkButtonStyle.Quiet)
                    if (onHandwriting != null) {
                        InkButton(stringResource(R.string.md_simple_handwriting), onHandwriting, Modifier.testTag("simpleHandwriting"), InkButtonStyle.Quiet)
                    }
                }
            }
        }
    }
}

/** Aa: Title, Heading, Subheading, Body and Quote, the line's style checked. */
@Composable
private fun TextStyleMenu(text: String, cursor: Int, onAction: ((TextEdit) -> TextEdit) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val current = SimpleTextStyle.current(text, cursor)
    val styles = listOf(
        SimpleTextStyle.Title to R.string.md_style_title,
        SimpleTextStyle.Heading to R.string.md_style_heading,
        SimpleTextStyle.Subheading to R.string.md_style_subheading,
        SimpleTextStyle.Body to R.string.md_style_body,
        SimpleTextStyle.Quote to R.string.md_style_quote,
    )
    val label = stringResource(R.string.md_simple_text_styles)
    Box {
        InkButton("Aa", { open = true }, Modifier.testTag("simpleTextStyles").semantics { contentDescription = label }, InkButtonStyle.Quiet)
        InkDropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            styles.forEach { (style, words) ->
                DropdownMenuItem(
                    text = { Text(stringResource(words)) },
                    trailingIcon = { if (style == current) Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
                    onClick = {
                        open = false
                        onAction { SimpleTextStyle.apply(it, style) }
                    },
                    modifier = Modifier.testTag("style-${style.name}"),
                )
            }
        }
    }
}

/**
 * "How do you want to write?": Simple or Advanced, for this note or, with "Use for every note",
 * for every note on this device. A bottom sheet on a phone and a dialog on a tablet (Material).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun EditorModeSheet(
    current: EditorMode,
    compact: Boolean,
    onChoose: (EditorMode, forEveryNote: Boolean) -> Unit,
    onDismiss: () -> Unit,
) {
    var chosen by remember { mutableStateOf(current) }
    var forEveryNote by remember { mutableStateOf(false) }
    val content: @Composable () -> Unit = {
        EditorModeContent(chosen, { chosen = it }, forEveryNote, { forEveryNote = it }, onDone = { onChoose(chosen, forEveryNote) }, onCancel = onDismiss)
    }
    if (compact) {
        InkBottomSheet(onDismissRequest = onDismiss, modifier = Modifier.testTag("editorModeSheet")) {
            Box(Modifier.navigationBarsPadding()) { content() }
        }
    } else {
        InkDialog(onDismissRequest = onDismiss) {
            Surface(
                color = LocalInkColors.current.surfaceRaised,
                shape = MaterialTheme.shapes.extraLarge,
                modifier = Modifier.widthIn(max = 560.dp).testTag("editorModeSheet"),
            ) { content() }
        }
    }
}

@Composable
private fun EditorModeContent(
    chosen: EditorMode,
    onPick: (EditorMode) -> Unit,
    forEveryNote: Boolean,
    onEveryNote: (Boolean) -> Unit,
    onDone: () -> Unit,
    onCancel: () -> Unit,
) {
    val ink = LocalInkColors.current
    Column(
        verticalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier.verticalScroll(rememberScrollState()).padding(Spacing.s6),
    ) {
        Text(stringResource(R.string.md_mode_title), style = MaterialTheme.typography.titleLarge, color = ink.onSurface)
        // The two editors as choice cards (choice-card.json), the chosen one marked.
        InkChoiceCards(
            choices = listOf(
                // Simple is what every note starts in: the "Default" badge (`f3_md_mode`).
                InkChoice(stringResource(R.string.md_mode_simple), stringResource(R.string.md_mode_simple_detail), badge = stringResource(R.string.md_mode_default_badge)),
                InkChoice(stringResource(R.string.md_mode_advanced), stringResource(R.string.md_mode_advanced_detail)),
            ),
            selected = if (chosen == EditorMode.Simple) 0 else 1,
            onSelect = { onPick(if (it == 0) EditorMode.Simple else EditorMode.Advanced) },
            modifier = Modifier.testTag("editorModeCards"),
        )
        InkSwitchRow(
            title = stringResource(R.string.md_mode_every_note),
            checked = forEveryNote,
            onCheckedChange = onEveryNote,
            modifier = Modifier.fillMaxWidth().testTag("editorModeEveryNote"),
            hint = stringResource(if (forEveryNote) R.string.md_mode_every_note_on else R.string.md_mode_every_note_off),
        )
        Text(stringResource(R.string.md_mode_same_file), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2, Alignment.End), modifier = Modifier.fillMaxWidth()) {
            InkButton(stringResource(R.string.md_mode_cancel), onCancel, Modifier.testTag("editorModeCancel"), InkButtonStyle.Quiet)
            InkButton(stringResource(R.string.md_mode_done), onDone, Modifier.testTag("editorModeDone"), InkButtonStyle.Primary)
        }
    }
}

/** Settings › Markdown: the editor new and opened notes use on this device. */
@Composable
fun MarkdownEditorSettings(store: MarkdownEditorModeStore, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    var mode by remember { mutableStateOf(store.deviceDefault) }
    Column(modifier) {
        SettingsSectionHeader(stringResource(R.string.md_settings_editor), scope = SettingScope.ThisDevice)
        Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
            Column(
                verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3).testTag("settingsMarkdownEditor"),
            ) {
                Text(stringResource(R.string.md_settings_editor_for), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
                InkSegmented(
                    options = listOf(stringResource(R.string.md_mode_simple), stringResource(R.string.md_mode_advanced)),
                    selected = if (mode == EditorMode.Simple) 0 else 1,
                    onSelect = {
                        mode = if (it == 0) EditorMode.Simple else EditorMode.Advanced
                        store.deviceDefault = mode
                    },
                    modifier = Modifier.fillMaxWidth(),
                    tags = listOf("settingsEditorSimple", "settingsEditorAdvanced"),
                )
                Text(stringResource(R.string.md_settings_editor_detail), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
        }
    }
}
