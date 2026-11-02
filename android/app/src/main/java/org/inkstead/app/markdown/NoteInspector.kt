// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.library.LinkRef
import org.inkstead.app.library.MarkdownEditing
import org.inkstead.app.library.NoteProperty
import org.inkstead.app.ui.SectionLabel
import org.inkstead.app.ui.isolate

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

@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
fun InfoTabs(tab: InfoTab, onTab: (InfoTab) -> Unit) {
    SingleChoiceSegmentedButtonRow(
        Modifier
            .fillMaxWidth()
            .padding(horizontal = Spacing.s3, vertical = Spacing.s2)
            .testTag("infoTabs"),
    ) {
        listOf(InfoTab.Info to R.string.graph_info_tab, InfoTab.Graph to R.string.graph).forEachIndexed { i, (value, label) ->
            SegmentedButton(
                selected = tab == value,
                onClick = { onTab(value) },
                shape = SegmentedButtonDefaults.itemShape(i, 2),
                icon = {},
                modifier = Modifier.testTag("infoTab-${value.name}"),
            ) { Text(stringResource(label)) }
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
)

/** The info panel: properties, tags, backlinks and unlinked mentions, file path (MD-08, 09, 10). */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun InfoPanel(
    info: NoteInfo,
    onOpenRef: (LinkRef) -> Unit,
    onTag: (String) -> Unit,
    onLinkMention: (LinkRef) -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    LazyColumn(modifier.testTag("infoPanel")) {
        item { SectionLabel(stringResource(R.string.properties)) }
        item {
            if (info.properties.isEmpty()) {
                EmptyLine(stringResource(R.string.properties_empty))
            } else {
                PropertiesBlock(info.properties, Modifier.padding(horizontal = Spacing.s3))
            }
        }
        item { SectionLabel(stringResource(R.string.tags)) }
        item {
            if (info.tags.isEmpty()) {
                EmptyLine(stringResource(R.string.empty_tags))
            } else {
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                    verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                    modifier = Modifier.padding(horizontal = Spacing.s4),
                ) {
                    info.tags.forEach { tag ->
                        Surface(
                            color = ink.accentContainer,
                            contentColor = ink.onAccentContainer,
                            shape = MaterialTheme.shapes.small,
                            modifier = Modifier.clickable(role = Role.Button) { onTag(tag) },
                        ) {
                            Text(isolate("#$tag"), style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp))
                        }
                    }
                }
            }
        }
        refSection(R.string.backlinks, info.backlinks, R.string.empty_backlinks, onOpenRef, null)
        refSection(R.string.unlinked_mentions, info.mentions, R.string.unlinked_mentions_empty, onOpenRef, onLinkMention)
        item { SectionLabel(stringResource(R.string.file_path)) }
        item {
            Text(
                info.path,
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s1),
            )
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
    item { SectionLabel(stringResource(title)) }
    if (refs.isEmpty()) {
        item { EmptyLine(stringResource(empty)) }
    }
    items(refs, key = { "$title:${it.sourcePath}:${it.line}" }) { ref ->
        val ink = LocalInkColors.current
        Column(
            Modifier
                .fillMaxWidth()
                .clickable(role = Role.Button) { onOpen(ref) }
                .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                .testTag("ref-${ref.sourceTitle}"),
        ) {
            Text(ref.sourceTitle, style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
            Text(ref.context.trim(), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, maxLines = 3, overflow = TextOverflow.Ellipsis)
            if (onLink != null) {
                Text(
                    stringResource(R.string.link_mention),
                    style = MaterialTheme.typography.labelLarge,
                    color = ink.accent,
                    modifier = Modifier
                        .padding(top = Spacing.s1)
                        .clickable(role = Role.Button) { onLink(ref) },
                )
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
