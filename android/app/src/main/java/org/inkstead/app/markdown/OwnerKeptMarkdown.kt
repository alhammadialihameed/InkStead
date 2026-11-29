// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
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
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkTextField

/**
 * Insert › Embed a note or file (owner-kept rows, flow 3, `3:md-insert`): notes, notebooks and files of the library to
 * embed with `![[…]]`, found as the quick switcher finds them. Folders can't be embedded and aren't offered.
 */
@Composable
internal fun EmbedPickerDialog(repository: InkRepository, onDismiss: () -> Unit, onPick: (LibraryItem) -> Unit) {
    val ink = LocalInkColors.current
    var query by remember { mutableStateOf("") }
    var items by remember { mutableStateOf<List<LibraryItem>>(emptyList()) }
    LaunchedEffect(query, repository.revision) {
        items = runCatching { repository.io { quickSwitch(query, 40) } }.getOrDefault(emptyList()).filter { it.kind != ItemKind.Folder }
    }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.testTag("embedPicker"),
        title = { Text(stringResource(R.string.md_insert_embed)) },
        text = {
            Column {
                InkTextField(query, { query = it }, stringResource(R.string.md_embed_find), modifier = Modifier.fillMaxWidth().testTag("embedFind"), showLabel = false)
                LazyColumn(Modifier.heightIn(max = 320.dp)) {
                    items(items, key = { it.path }) { item ->
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(min = 48.dp)
                                .clickable(role = Role.Button) { onPick(item) }
                                .padding(vertical = Spacing.s2)
                                .testTag("embed-${item.name}"),
                        ) {
                            Icon(
                                painterResource(
                                    when (item.kind) {
                                        ItemKind.Notebook -> R.drawable.ic_notebook
                                        ItemKind.Note -> R.drawable.ic_note
                                        else -> R.drawable.ic_link
                                    },
                                ),
                                contentDescription = null,
                                tint = ink.onSurfaceMuted,
                                modifier = Modifier.size(20.dp),
                            )
                            Text(
                                item.name,
                                style = MaterialTheme.typography.bodyLarge,
                                color = ink.onSurface,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.padding(start = Spacing.s3),
                            )
                        }
                    }
                }
            }
        },
        confirmButton = {},
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

/**
 * Writes [text] as the template [name] in [templatesFolder] (made when it isn't there yet), for the built-in templates
 * on first use and for More › Save as a template (owner-kept rows, flow 3). A name already taken gets the next free
 * one, as the library names a new note.
 */
internal suspend fun writeTemplate(repository: InkRepository, templatesFolder: String, name: String, text: String): LibraryItem =
    repository.io {
        if (templatesFolder.isNotEmpty()) {
            runCatching { createFolder(org.inkstead.app.library.LibraryPaths.parentOf(templatesFolder), org.inkstead.app.library.LibraryPaths.fileName(templatesFolder)) }
        }
        val item = createNote(templatesFolder, name)
        openNote(item.path).apply {
            setText(text)
            save()
        }
        item
    }

/**
 * The template gallery's built-ins (owner-kept rows, flow 3, `3:md-gallery`): Daily note, Lecture notes (Cornell),
 * Meeting, Book notes, Weekly review and Project, as name and source in the app's language. Each becomes a file in the
 * templates folder the first time it is used, so it can be changed like any other template.
 */
object BuiltInTemplates {
    private val ids = listOf(
        org.inkstead.app.R.string.md_tpl_daily to org.inkstead.app.R.string.md_tpl_daily_body,
        org.inkstead.app.R.string.md_tpl_cornell to org.inkstead.app.R.string.md_tpl_cornell_body,
        org.inkstead.app.R.string.md_tpl_meeting to org.inkstead.app.R.string.md_tpl_meeting_body,
        org.inkstead.app.R.string.md_tpl_book to org.inkstead.app.R.string.md_tpl_book_body,
        org.inkstead.app.R.string.md_tpl_weekly to org.inkstead.app.R.string.md_tpl_weekly_body,
        org.inkstead.app.R.string.md_tpl_project to org.inkstead.app.R.string.md_tpl_project_body,
    )

    fun all(context: android.content.Context): List<Pair<String, String>> =
        ids.map { (name, body) -> context.getString(name) to context.getString(body) }
}

/**
 * Present (owner-kept rows, flow 3, `3:md-present`): a note without `---` slide breaks asks how to split it, at each
 * `#` heading, at each `#` and `##` heading, or not at all (one slide that scrolls).
 */
enum class PresentSplit { H1, H2, One }

object PresentSplits {
    private val fence = Regex("^[ \\t]{0,3}(```|~~~)")

    /** Whether [text] has slide breaks of its own (a `---` line between blank lines). */
    fun hasBreaks(text: String): Boolean = org.inkstead.app.knowledge.StubSlides.ranges(text).size > 1

    /** The headings at [level] or above outside code, after the front matter: whether a split question makes sense. */
    fun headings(text: String, level: Int): Int = bodyLines(text).second.count { (line, code) -> !code && headingLevel(line) in 1..level }

    /** [text] with a slide break before each heading [split] names; the first slide is not left empty. */
    fun apply(text: String, split: PresentSplit): String {
        val level = when (split) {
            PresentSplit.H1 -> 1
            PresentSplit.H2 -> 2
            PresentSplit.One -> return text
        }
        val (front, lines) = bodyLines(text)
        val out = StringBuilder(front)
        var content = false
        for ((line, code) in lines) {
            if (!code && content && headingLevel(line) in 1..level) out.append("\n---\n\n")
            if (line.isNotBlank()) content = true
            out.append(line).append('\n')
        }
        return out.toString().removeSuffix("\n").let { if (text.endsWith("\n")) "$it\n" else it }
    }

    private fun headingLevel(line: String): Int {
        val hashes = line.takeWhile { it == '#' }.length
        return if (hashes in 1..6 && line.getOrNull(hashes) == ' ') hashes else 0
    }

    /** The front matter as it is, then each body line with whether it is inside a code fence. */
    private fun bodyLines(text: String): Pair<String, List<Pair<String, Boolean>>> {
        val fm = org.inkstead.app.library.StubMarkdown.frontMatterEnd(text)
        val body = if (fm > 0 && fm < text.length && text[fm] == '\n') fm + 1 else fm
        var code = false
        val lines = text.substring(body).removeSuffix("\n").split('\n').map { l ->
            val fenceLine = fence.containsMatchIn(l)
            if (fenceLine) code = !code
            l to (code || fenceLine)
        }
        return text.substring(0, body) to lines
    }
}
