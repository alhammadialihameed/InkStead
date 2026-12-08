// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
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
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.Json
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkRadio
import org.inkstead.inkdesign.InkTextField

/** Recognized handwriting waiting for the user's choice: Replace with text box or Insert into note. */
data class ConvertToTextRequest(val text: String, val bounds: InkRect)

/** Pure helpers for Convert to text (flow 5 `5:to-text`). */
object ConvertToTextLogic {
    /** Builds the canvas text-object JSON placed at [bounds]. */
    fun textBoxJson(text: String, bounds: InkRect): String {
        val w = bounds.width.coerceAtLeast(160f)
        return Json.write(
            linkedMapOf(
                "type" to "text",
                "x" to bounds.x,
                "y" to bounds.y,
                "w" to w,
                "h" to null,
                "rot" to 0,
                "md" to text.trim(),
                "style" to linkedMapOf(
                    "font" to "system",
                    "size" to 14,
                    "color" to "#1A1A1AFF",
                    "align" to "start",
                    "dir" to "auto",
                ),
            ),
        )
    }

    /** Appends [addition] to [existing] Markdown note content with clean paragraph spacing. */
    fun appendToNoteText(existing: String, addition: String): String {
        val clean = addition.trim()
        if (clean.isEmpty()) return existing
        val base = existing.trimEnd()
        return if (base.isEmpty()) "$clean\n" else "$base\n\n$clean\n"
    }
}

/**
 * Dialog for lasso "Convert to text" (flow 5 `5:to-text`): previews the recognized handwriting
 * and lets the user choose **Replace with text box** or **Insert into note** (keeping the ink).
 */
@Composable
fun ConvertToTextDialog(
    request: ConvertToTextRequest,
    repository: InkRepository?,
    onDismiss: () -> Unit,
    onReplaceWithTextBox: (String) -> Unit,
    onInsertIntoNote: (text: String, notePath: String?, newNoteTitle: String) -> Unit,
) {
    val ink = LocalInkColors.current
    var text by remember(request) { mutableStateOf(request.text) }
    var pickingNote by remember(request) { mutableStateOf(false) }
    var notes by remember { mutableStateOf<List<LibraryItem>>(emptyList()) }
    var selectedPath by remember { mutableStateOf<String?>(null) }
    var newNoteTitle by remember { mutableStateOf("") }

    LaunchedEffect(pickingNote, repository?.revision) {
        if (!pickingNote || repository == null) return@LaunchedEffect
        val list = runCatching {
            repository.io {
                quickSwitch("", 40).filter { it.kind == ItemKind.Note && !it.encrypted }
            }
        }.getOrDefault(emptyList())
        notes = list
        if (selectedPath == null && list.isNotEmpty()) selectedPath = list.first().path
    }

    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.cv_convert_to_text)) },
        text = {
            Column(
                verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                modifier = Modifier.verticalScroll(rememberScrollState()),
            ) {
                InkTextField(
                    value = text,
                    onValueChange = { text = it },
                    label = stringResource(R.string.cv_convert_to_text_preview),
                    lines = 3,
                    modifier = Modifier.fillMaxWidth().testTag("convertToTextField"),
                )
                if (pickingNote) {
                    Text(
                        stringResource(R.string.cv_insert_into_note_pick),
                        style = MaterialTheme.typography.titleSmall,
                        color = ink.onSurfaceMuted,
                    )
                    notes.take(8).forEach { note ->
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(min = 48.dp)
                                .clickable(role = Role.RadioButton) { selectedPath = note.path }
                                .padding(horizontal = Spacing.s1)
                                .testTag("convertTarget-${note.path}"),
                        ) {
                            InkRadio(selected = selectedPath == note.path, onClick = null)
                            Text(
                                note.name,
                                style = MaterialTheme.typography.bodyLarge,
                                color = ink.onSurface,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f),
                            )
                        }
                    }
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 48.dp)
                            .clickable(role = Role.RadioButton) { selectedPath = null }
                            .padding(horizontal = Spacing.s1)
                            .testTag("convertTargetNew"),
                    ) {
                        InkRadio(selected = selectedPath == null, onClick = null)
                        Text(
                            stringResource(R.string.cv_insert_into_new_note),
                            style = MaterialTheme.typography.bodyLarge,
                            color = ink.onSurface,
                        )
                    }
                    if (selectedPath == null) {
                        InkTextField(
                            value = newNoteTitle,
                            onValueChange = { newNoteTitle = it },
                            label = stringResource(R.string.cv_new_note_name),
                            modifier = Modifier.fillMaxWidth().testTag("convertNewNoteField"),
                        )
                    }
                } else {
                    HorizontalDivider(color = ink.outline)
                    Text(
                        stringResource(R.string.cv_convert_to_text_hint),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                    )
                }
            }
        },
        confirmButton = {
            if (pickingNote) {
                val canInsert = text.isNotBlank() && (selectedPath != null || newNoteTitle.isNotBlank())
                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    InkButton(stringResource(R.string.back), { pickingNote = false }, style = InkButtonStyle.Quiet)
                    InkButton(
                        stringResource(R.string.cv_insert_into_note),
                        { onInsertIntoNote(text.trim(), selectedPath, newNoteTitle.trim()) },
                        enabled = canInsert,
                        modifier = Modifier.testTag("convertInsertConfirm"),
                    )
                }
            } else {
                Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
                    InkButton(
                        stringResource(R.string.cv_replace_with_text_box),
                        { onReplaceWithTextBox(text.trim()) },
                        enabled = text.isNotBlank(),
                        modifier = Modifier.testTag("convertReplaceTextBox"),
                    )
                    InkButton(
                        stringResource(R.string.cv_insert_into_note),
                        { pickingNote = true },
                        style = InkButtonStyle.Secondary,
                        enabled = text.isNotBlank(),
                        modifier = Modifier.testTag("convertInsertIntoNote"),
                    )
                    InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet)
                }
            }
        },
    )
}
