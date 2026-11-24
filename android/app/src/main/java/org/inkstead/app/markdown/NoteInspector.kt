// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.TextButton
import androidx.compose.material3.IconButton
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.library.LinkRef
import org.inkstead.app.library.MarkdownEditing
import org.inkstead.app.library.NoteProperty
import org.inkstead.app.ui.SectionLabel
import org.inkstead.app.ui.isolate
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/** A property value as the user reads it: a JSON list becomes "a, b". */
fun propertyText(value: String): String {
    val v = value.trim()
    if (!v.startsWith("[") || !v.endsWith("]")) return v
    return Regex("\"((?:[^\"\\\\]|\\\\.)*)\"|([^,\\[\\]\\s][^,\\[\\]]*)")
        .findAll(v.substring(1, v.length - 1))
        .map { (it.groups[1]?.value ?: it.groups[2]?.value ?: "").replace("\\\"", "\"").trim() }
        .filter { it.isNotEmpty() }
        .joinToString(", ")
}

/** The front matter as a block of key and value rows (MD-10). */
@Composable
fun PropertiesBlock(properties: List<NoteProperty>, modifier: Modifier = Modifier) {
    if (properties.isEmpty()) return
    val ink = LocalInkColors.current
    Surface(
        color = ink.surfaceRaised,
        shape = MaterialTheme.shapes.medium,
        border = androidx.compose.foundation.BorderStroke(1.dp, ink.outline),
        modifier = modifier.fillMaxWidth().testTag("properties"),
    ) {
        Column(Modifier.padding(vertical = Spacing.s2)) {
            properties.forEach { p ->
                Row(Modifier.padding(horizontal = Spacing.s3, vertical = Spacing.s1)) {
                    Text(
                        p.key,
                        style = MaterialTheme.typography.bodyMedium,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.width(120.dp),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(propertyText(p.value), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
                }
            }
        }
    }
}

/** The outline: every heading, indented by level; tap to jump (MD-01). */
@Composable
fun OutlinePanel(headings: List<MarkdownEditing.Heading>, onJump: (Int) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    LazyColumn(modifier.testTag("outline")) {
        item { SectionLabel(stringResource(R.string.outline)) }
        if (headings.isEmpty()) {
            item { EmptyLine(stringResource(R.string.outline_empty)) }
        }
        items(headings, key = { it.offset }) { h ->
            Text(
                h.text,
                style = if (h.level == 1) MaterialTheme.typography.titleSmall else MaterialTheme.typography.bodyMedium,
                color = ink.onSurface,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable(role = Role.Button) { onJump(h.offset) }
                    .heightIn(min = 40.dp)
                    .padding(start = (16 + (h.level - 1) * 14).dp, end = Spacing.s4, top = Spacing.s2, bottom = Spacing.s2),
            )
        }
    }
}

/** The info panel's tabs: the note's info, and its local graph (MD-22, M9). */
enum class InfoTab { Info, Graph }

/** "Note info" (or "Graph") and the close button, then the two tabs on a sunken track. */
@Composable
fun InfoTabs(tab: InfoTab, onTab: (InfoTab) -> Unit, onClose: (() -> Unit)? = null) {
    val ink = LocalInkColors.current
    Column(Modifier.fillMaxWidth().padding(start = Spacing.s4, end = Spacing.s2, top = Spacing.s2, bottom = Spacing.s3)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                stringResource(if (tab == InfoTab.Graph) R.string.graph else R.string.note_info),
                style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
                color = ink.onSurface,
                modifier = Modifier.weight(1f).semantics { heading() },
            )
            if (onClose != null) {
                IconButton(onClick = onClose, modifier = Modifier.testTag("infoClose")) {
                    Icon(painterResource(R.drawable.ic_close), contentDescription = stringResource(R.string.close), tint = ink.onSurface)
                }
            }
        }
        Row(
            horizontalArrangement = Arrangement.spacedBy(2.dp),
            modifier = Modifier
                .padding(top = Spacing.s2)
                .background(ink.surfaceSunken, RoundedCornerShape(11.dp))
                .padding(3.dp)
                .testTag("infoTabs"),
        ) {
            listOf(InfoTab.Info to R.string.graph_info_tab, InfoTab.Graph to R.string.graph).forEach { (value, label) ->
                val selected = tab == value
                val shape = RoundedCornerShape(8.dp)
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .heightIn(min = 32.dp)
                        .then(if (selected) Modifier.shadow(1.dp, shape).background(ink.surfaceRaised, shape) else Modifier)
                        .clip(shape)
                        .selectable(selected = selected, role = Role.Tab) { onTab(value) }
                        .padding(horizontal = Spacing.s3)
                        .testTag("infoTab-${value.name}"),
                ) {
                    Text(
                        stringResource(label),
                        style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                        color = if (selected) ink.accent else ink.onSurface,
                    )
                }
            }
        }
    }
}

/** What the info panel shows for a note. */
class NoteInfo(
    val properties: List<NoteProperty>,
    val tags: List<String>,
    val backlinks: List<LinkRef>,
    val mentions: List<LinkRef>,
    val path: String,
    val words: Int = 0,
    val tasksDone: Int = 0,
    val tasks: Int = 0,
    val linksOut: Int = 0,
    /** When the note was made, in Unix milliseconds; 0 when unknown. */
    val createdMs: Long = 0,
)

/**
 * The info panel as flow 3 draws it (MD-08, 09, 10): Properties with "Edit as YAML" on a card of
 * name and value rows, the tags, linked and unlinked mentions as cards, Details (words, tasks,
 * links out) and the file path on the sunken surface.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun InfoPanel(
    info: NoteInfo,
    onOpenRef: (LinkRef) -> Unit,
    onTag: (String) -> Unit,
    onLinkMention: (LinkRef) -> Unit,
    onEditYaml: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
    onAddProperty: ((String, String) -> Unit)? = null,
    onAddTag: ((String) -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    var adding by remember { mutableStateOf(0) }
    LazyColumn(
        modifier.testTag("infoPanel"),
        contentPadding = PaddingValues(start = Spacing.s4, end = Spacing.s4, bottom = Spacing.s4),
        verticalArrangement = Arrangement.spacedBy(Spacing.s3),
    ) {
        item {
            @Composable
            fun yaml() {
                if (onEditYaml != null) {
                    Text(
                        stringResource(R.string.info_edit_yaml),
                        style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                        color = ink.accent,
                        modifier = Modifier
                            .clickable(role = Role.Button, onClick = onEditYaml)
                            .heightIn(min = 44.dp)
                            .wrapContentHeight()
                            .testTag("editYaml"),
                    )
                }
            }
            // "Edit as YAML" under the label when the text is large.
            if (LocalDensity.current.fontScale >= 1.5f) {
                Column {
                    CapsLabel(stringResource(R.string.properties))
                    yaml()
                }
            } else {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    CapsLabel(stringResource(R.string.properties), Modifier.weight(1f))
                    yaml()
                }
            }
        }
        item {
            InfoCard {
                if (info.properties.isEmpty()) {
                    Text(
                        stringResource(R.string.properties_empty),
                        style = MaterialTheme.typography.bodyMedium,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(vertical = 10.dp),
                    )
                } else {
                    info.properties.forEach { p ->
                        if (org.inkstead.app.knowledge.BaseLook.isStatusKey(p.key) && p.value.isNotBlank()) {
                            InfoRow(p.key, propertyText(p.value)) { org.inkstead.app.knowledge.StatusChip(p.value.trim()) }
                        } else {
                            InfoRow(p.key, propertyText(p.value))
                        }
                    }
                }
                if (onAddProperty != null) AddLine(stringResource(R.string.f3_info_add_property), "infoAddProperty") { adding = 1 }
            }
        }
        if (info.tags.isNotEmpty() || onAddTag != null) {
            item { CapsLabel(stringResource(R.string.tags)) }
            item {
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    info.tags.forEach { tag ->
                        Surface(
                            color = ink.accentContainer,
                            contentColor = ink.onAccentContainer,
                            shape = RoundedCornerShape(6.dp),
                            modifier = Modifier.clickable(role = Role.Button) { onTag(tag) },
                        ) {
                            Text(isolate("#$tag"), style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(horizontal = 7.dp, vertical = 2.dp))
                        }
                    }
                    if (onAddTag != null) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(4.dp),
                            modifier = Modifier
                                .clip(RoundedCornerShape(6.dp))
                                .border(1.dp, ink.outline, RoundedCornerShape(6.dp))
                                .clickable(role = Role.Button) { adding = 2 }
                                .padding(horizontal = 7.dp, vertical = 2.dp)
                                .testTag("infoAddTag"),
                        ) {
                            Icon(painterResource(R.drawable.ic_plus), contentDescription = null, tint = ink.accent, modifier = Modifier.size(14.dp))
                            Text(stringResource(R.string.f3_info_add_tag), style = MaterialTheme.typography.bodyMedium, color = ink.accent)
                        }
                    }
                }
            }
        }
        refSection(R.string.backlinks, info.backlinks, R.string.empty_backlinks, onOpenRef, null)
        if (info.mentions.isNotEmpty()) {
            refSection(R.string.unlinked_mentions, info.mentions, R.string.unlinked_mentions_empty, onOpenRef, onLinkMention)
        }
        item { CapsLabel(stringResource(R.string.info_details)) }
        item {
            InfoCard {
                InfoRow(stringResource(R.string.info_words), info.words.toString())
                if (info.tasks > 0) InfoRow(stringResource(R.string.tasks), stringResource(R.string.info_tasks_done, info.tasksDone, info.tasks))
                InfoRow(stringResource(R.string.info_links_out), info.linksOut.toString())
                if (info.createdMs > 0) {
                    InfoRow(
                        stringResource(R.string.f3_info_created),
                        java.time.Instant.ofEpochMilli(info.createdMs).atZone(java.time.ZoneId.systemDefault())
                            .format(java.time.format.DateTimeFormatter.ofLocalizedDateTime(java.time.format.FormatStyle.MEDIUM, java.time.format.FormatStyle.SHORT)),
                    )
                }
            }
        }
        item {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier
                    .fillMaxWidth()
                    .background(ink.surfaceSunken.copy(alpha = 0.6f), RoundedCornerShape(12.dp))
                    .padding(horizontal = 12.dp, vertical = 10.dp)
                    .semantics(mergeDescendants = true) {},
            ) {
                Icon(painterResource(R.drawable.ic_folder), contentDescription = stringResource(R.string.file_path), tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
                Text(
                    isolate(info.path),
                    style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace),
                    color = ink.onSurfaceMuted,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
    when (adding) {
        1 -> AddPropertyDialog(onDismiss = { adding = 0 }) { k, v ->
            adding = 0
            onAddProperty?.invoke(k, v)
        }
        2 -> org.inkstead.app.knowledge.TextPromptDialog(
            title = stringResource(R.string.f3_info_add_tag),
            label = stringResource(R.string.kb_tag),
            initial = "",
            confirm = stringResource(R.string.f3_info_add_tag),
            onDismiss = { adding = 0 },
        ) { tag ->
            adding = 0
            tag.trim().removePrefix("#").takeIf { it.isNotEmpty() && it.none(Char::isWhitespace) }?.let { onAddTag?.invoke(it) }
        }
    }
}

/** "Add property" under the properties, in the accent. */
@Composable
private fun AddLine(text: String, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .heightIn(min = 40.dp)
            .testTag(tag),
    ) {
        Icon(painterResource(R.drawable.ic_plus), contentDescription = null, tint = ink.accent, modifier = Modifier.size(16.dp))
        Text(text, style = MaterialTheme.typography.labelLarge, color = ink.accent)
    }
}

/** A new property: its name and value. */
@Composable
private fun AddPropertyDialog(onDismiss: () -> Unit, onAdd: (String, String) -> Unit) {
    var name by remember { mutableStateOf("") }
    var value by remember { mutableStateOf("") }
    val key = name.trim().replace(Regex("\\s+"), "_")
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.f3_info_add_property)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                OutlinedTextField(name, { name = it }, singleLine = true, label = { Text(stringResource(R.string.f3_prop_name)) }, modifier = Modifier.fillMaxWidth().testTag("propName"))
                OutlinedTextField(value, { value = it }, singleLine = true, label = { Text(stringResource(R.string.f3_prop_value)) }, modifier = Modifier.fillMaxWidth().testTag("propValue"))
            }
        },
        confirmButton = {
            InkButton(stringResource(R.string.f3_info_add_property), { onAdd(key, value.trim()) }, style = InkButtonStyle.Quiet, enabled = key.isNotEmpty() && key.none { it in ":#{}[]," }, modifier = Modifier.testTag("propAdd"))
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

/** A small capital label over a group. */
@Composable
private fun CapsLabel(text: String, modifier: Modifier = Modifier) {
    Text(
        text.uppercase(),
        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold, letterSpacing = 0.6.sp),
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = modifier.padding(horizontal = 2.dp).padding(top = Spacing.s1).semantics { heading() },
    )
}

/** Rows on a raised card with 14 corners. */
@Composable
private fun InfoCard(content: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(14.dp),
        border = BorderStroke(1.dp, ink.outline.copy(alpha = 0.7f)),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(Modifier.padding(horizontal = 14.dp, vertical = 6.dp)) { content() }
    }
}

/** The name in a 96 wide column, the value beside it; under each other when the text is large. */
@Composable
private fun InfoRow(name: String, value: String, chip: (@Composable () -> Unit)? = null) {
    val ink = LocalInkColors.current
    val large = LocalDensity.current.fontScale >= 1.5f
    if (large) {
        Column(Modifier.fillMaxWidth().padding(vertical = 6.dp).semantics(mergeDescendants = true) {}) {
            Text(name, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            if (chip != null) chip() else Text(value, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
        }
    } else {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            modifier = Modifier.fillMaxWidth().heightIn(min = 40.dp).semantics(mergeDescendants = true) {},
        ) {
            Text(name, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.width(96.dp))
            if (chip != null) Box(Modifier.weight(1f)) { chip() } else Text(value, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, modifier = Modifier.weight(1f))
        }
    }
}

private fun LazyListScope.refSection(
    title: Int,
    refs: List<LinkRef>,
    empty: Int,
    onOpen: (LinkRef) -> Unit,
    onLink: ((LinkRef) -> Unit)?,
) {
    item { CapsLabel(stringResource(title)) }
    if (refs.isEmpty()) {
        item { InfoCard { Text(stringResource(empty), style = MaterialTheme.typography.bodyMedium, color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.padding(vertical = 10.dp)) } }
    }
    items(refs, key = { "$title:${it.sourcePath}:${it.line}" }) { ref ->
        val ink = LocalInkColors.current
        Surface(
            color = ink.surfaceRaised,
            shape = RoundedCornerShape(12.dp),
            border = BorderStroke(1.dp, ink.outline.copy(alpha = 0.7f)),
            modifier = Modifier.fillMaxWidth().clickable(role = Role.Button) { onOpen(ref) }.testTag("ref-${ref.sourceTitle}"),
        ) {
            Column(Modifier.padding(horizontal = 14.dp, vertical = 12.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    Icon(painterResource(R.drawable.ic_note), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
                    Text(ref.sourceTitle, style = MaterialTheme.typography.titleSmall, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                Text(
                    ref.context.trim(),
                    style = MaterialTheme.typography.bodyMedium.copy(fontFamily = ReadingFont),
                    color = ink.onSurface,
                    maxLines = 3,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(top = 4.dp),
                )
                if (onLink != null) {
                    Text(
                        stringResource(R.string.link_mention),
                        style = MaterialTheme.typography.labelLarge,
                        color = ink.accent,
                        modifier = Modifier
                            .padding(top = Spacing.s1)
                            .clickable(role = Role.Button) { onLink(ref) }
                            .heightIn(min = 44.dp)
                            .wrapContentHeight(),
                    )
                }
            }
        }
    }
}

@Composable
private fun EmptyLine(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.bodyMedium,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
    )
}
