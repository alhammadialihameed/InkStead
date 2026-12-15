// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import org.inkstead.app.lumen.knowledge.knowledgeCanvas
import org.inkstead.app.lumen.knowledge.knowledgeOn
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
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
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
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.inkdesign.BacklinksTokens
import org.inkstead.inkdesign.NoteInfoTokens
import org.inkstead.inkdesign.InkTextField
import org.inkstead.app.R
import org.inkstead.inkdesign.LumenSurfaces
import org.inkstead.inkdesign.lumenCard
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
import org.inkstead.inkdesign.InkIconButton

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
fun OutlinePanel(headings: List<MarkdownEditing.Heading>, onJump: (Int) -> Unit, modifier: Modifier = Modifier, cursor: Int = -1) {
    val ink = LocalInkColors.current
    // The heading the cursor is under is marked (`f3_md_outline`).
    val current = headings.lastOrNull { it.offset <= cursor }?.offset
    val lumen = org.inkstead.app.lumen.markdown.LocalLumenMarkdown.current != null
    LazyColumn(modifier.testTag("outline")) {
        item { SectionLabel(stringResource(R.string.outline)) }
        if (headings.isEmpty()) {
            item { EmptyLine(stringResource(R.string.outline_empty)) }
        } else {
            item {
                Text(
                    androidx.compose.ui.res.pluralStringResource(R.plurals.md_n_headings, headings.size, headings.size),
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(horizontal = Spacing.s4).padding(bottom = Spacing.s2).testTag("outlineCount"),
                )
            }
        }
        items(headings, key = { it.offset }) { h ->
            val here = h.offset == current
            if (lumen) {
                // Lumen: the heading under the caret on a soft pill, inset from the panel's edges. Like a line of the
                // note, a heading goes the way its first strong letter reads: an Arabic one starts (and indents) from
                // the right in an English app, an English one from the left in an Arabic app.
                val dir = when (org.inkstead.app.lumen.markdown.LumenMarkdownText.firstStrongIsRtl(h.text)) {
                    true -> androidx.compose.ui.unit.LayoutDirection.Rtl
                    false -> androidx.compose.ui.unit.LayoutDirection.Ltr
                    null -> androidx.compose.ui.platform.LocalLayoutDirection.current
                }
                androidx.compose.runtime.CompositionLocalProvider(androidx.compose.ui.platform.LocalLayoutDirection provides dir) {
                Text(
                    h.text,
                    style = org.inkstead.app.lumen.markdown.LumenMarkdownText.body(
                        if (h.level == 1) MaterialTheme.typography.titleSmall else MaterialTheme.typography.bodyMedium,
                    ),
                    color = if (here) ink.accent else ink.onSurface,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 8.dp, vertical = 1.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(if (here) ink.tintSoft else androidx.compose.ui.graphics.Color.Transparent)
                        .semantics { selected = here }
                        .clickable(role = Role.Button) { onJump(h.offset) }
                        .heightIn(min = 40.dp)
                        .padding(start = (8 + (h.level - 1) * 14).dp, end = Spacing.s2, top = Spacing.s2, bottom = Spacing.s2)
                        .testTag("outlineItem"),
                )
                }
                return@items
            }
            Text(
                h.text,
                style = if (h.level == 1) MaterialTheme.typography.titleSmall else MaterialTheme.typography.bodyMedium,
                color = if (here) ink.accent else ink.onSurface,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier
                    .fillMaxWidth()
                    .background(if (here) ink.accentContainer else androidx.compose.ui.graphics.Color.Transparent)
                    .semantics { selected = here }
                    .clickable(role = Role.Button) { onJump(h.offset) }
                    .heightIn(min = 40.dp)
                    .padding(start = (16 + (h.level - 1) * 14).dp, end = Spacing.s4, top = Spacing.s2, bottom = Spacing.s2),
            )
        }
    }
}

/** In Lumen the local graph moves to the header to make room for Versions. */
enum class InfoTab { Info, Links, Graph, Versions }

/** The same inspector navigation appears in the side pane and the phone sheet. */
@Composable
fun InfoTabs(tab: InfoTab, onTab: (InfoTab) -> Unit, onClose: (() -> Unit)? = null, lumen: Boolean = false, sheet: Boolean = false) {
    val ink = LocalInkColors.current
    val frame = when {
        lumen && sheet -> Modifier.background(ink.surfaceGrouped).padding(start = 24.dp, end = 16.dp)
        lumen -> Modifier.background(ink.surfaceGrouped).padding(start = 16.dp, end = 16.dp, top = 14.dp)
        else -> Modifier.padding(start = Spacing.s4, end = Spacing.s2, top = Spacing.s2, bottom = Spacing.s3)
    }
    Column(Modifier.fillMaxWidth().then(frame)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                stringResource(if (tab == InfoTab.Graph) R.string.graph else R.string.note_info),
                style = when {
                    lumen && sheet -> MaterialTheme.typography.titleLarge.copy(fontSize = 22.sp, lineHeight = 28.sp, fontWeight = FontWeight.SemiBold)
                    else -> MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold)
                },
                color = ink.onSurface,
                modifier = Modifier.weight(1f).semantics { heading() },
            )
            if (lumen) {
                InkIconButton(painterResource(R.drawable.ic_graph), stringResource(R.string.graph), { onTab(if (tab == InfoTab.Graph) InfoTab.Info else InfoTab.Graph) },
                    modifier = Modifier.testTag("infoTab-Graph").semantics { selected = tab == InfoTab.Graph }, tint = if (tab == InfoTab.Graph) ink.accent else ink.onSurface)
            }
            if (onClose != null) {
                InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.close), onClose, modifier = Modifier.testTag("infoClose"), tint = ink.onSurface)
            }
        }
        if (lumen && tab == InfoTab.Graph) {
            org.inkstead.inkdesign.InkButton(stringResource(R.string.note_info), { onTab(InfoTab.Info) }, style = org.inkstead.inkdesign.InkButtonStyle.Quiet)
            return@Column
        }
        val third = if (lumen) InfoTab.Versions to R.string.shell_versions else InfoTab.Graph to R.string.graph
        val tabs = listOf(InfoTab.Info to R.string.graph_info_tab, InfoTab.Links to R.string.md_links_tab, third)
        Box(Modifier.padding(top = Spacing.s2)
            .then(if (lumen && sheet) Modifier.padding(start = 4.dp, end = 12.dp) else Modifier)
            .fillMaxWidth().testTag("infoTabs")) {
            if (lumen) org.inkstead.inkdesign.InkTabs(
                tabs = tabs.map { stringResource(it.second) },
                selected = tabs.indexOfFirst { it.first == tab }.coerceAtLeast(0),
                onSelect = { onTab(tabs[it].first) },
                modifier = Modifier.fillMaxWidth().background(ink.surface),
                tags = tabs.map { "infoTab-${it.first.name}" },
            ) else org.inkstead.inkdesign.InkSegmented(
                options = tabs.map { (_, label) -> stringResource(label) },
                selected = tabs.indexOfFirst { it.first == tab }.coerceAtLeast(0),
                onSelect = { onTab(tabs[it].first) },
                modifier = Modifier.fillMaxWidth(),
                tags = tabs.map { (value, _) -> "infoTab-${value.name}" },
            )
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
    /** When the note was last changed, in Unix milliseconds; 0 when unknown. */
    val modifiedMs: Long = 0,
    val sourceIcons: Map<String, Int> = emptyMap(),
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
    /** Flow 3: opens the tag sheet (Rename, Merge, Remove from this note, Board view). */
    onTagSheet: ((String) -> Unit)? = null,
    /** Info (properties, tags, details) or Links (backlinks and mentions, counted). */
    section: InfoTab = InfoTab.Info,
) {
    val ink = LocalInkColors.current
    val lumen = org.inkstead.app.lumen.markdown.LocalLumenMarkdown.current != null
    var adding by remember { mutableStateOf(0) }
    if (section == InfoTab.Links) {
        LinksPanel(info, onOpenRef, onLinkMention, modifier)
        return
    }
    if (lumen) {
        LumenInfoContent(
            info = info,
            onTag = onTag,
            onEditYaml = onEditYaml,
            canAddProperty = onAddProperty != null,
            canAddTag = onAddTag != null,
            onTagSheet = onTagSheet,
            onRequestAddProperty = { adding = 1 },
            onRequestAddTag = { adding = 2 },
            modifier = modifier,
        )
    } else {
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
                        // "Course", not "course"; dates as dates ("3 Nov 2026") (`f3_md_info`).
                        val name = p.key.replaceFirstChar { it.titlecase(androidx.compose.ui.platform.LocalConfiguration.current.locales[0]) }
                        if (org.inkstead.app.knowledge.BaseLook.isStatusKey(p.key) && p.value.isNotBlank()) {
                            InfoRow(name, propertyText(p.value)) { org.inkstead.app.knowledge.StatusChip(p.value.trim()) }
                        } else {
                            InfoRow(name, propertyLabel(propertyText(p.value)))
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
                    // Material 3 chips with the tag's name, no "#" (`f3_md_info`).
                    info.tags.forEach { tag ->
                        Surface(
                            color = androidx.compose.ui.graphics.Color.Transparent,
                            contentColor = ink.onSurface,
                            shape = RoundedCornerShape(8.dp),
                            border = BorderStroke(1.dp, ink.outline),
                            modifier = Modifier
                                .heightIn(min = 32.dp)
                                .clickable(role = Role.Button) {
                                    if (onTagSheet != null) onTagSheet(tag) else onTag(tag)
                                }
                                .testTag("infoTag-$tag"),
                        ) {
                            Text(isolate(tag), style = MaterialTheme.typography.labelLarge, modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp))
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
        item { CapsLabel(stringResource(R.string.info_details)) }
        item {
            InfoCard {
                // Words, Created, Modified (Ali 2026-11-26, M7); the links are counted in the Links tab.
                InfoRow(stringResource(R.string.info_words), info.words.toString())
                val when_ = { ms: Long ->
                    java.time.Instant.ofEpochMilli(ms).atZone(java.time.ZoneId.systemDefault())
                        .format(java.time.format.DateTimeFormatter.ofLocalizedDateTime(java.time.format.FormatStyle.MEDIUM, java.time.format.FormatStyle.SHORT))
                }
                if (info.createdMs > 0) InfoRow(stringResource(R.string.f3_info_created), when_(info.createdMs))
                if (info.modifiedMs > 0) InfoRow(stringResource(R.string.info_modified), when_(info.modifiedMs))
            }
        }
        item {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier
                    .fillMaxWidth()
                    .background(NoteInfoTokens.field(ink), RoundedCornerShape(12.dp))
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

/** Front-matter properties shown as key/value rows in Lumen; tags use the dedicated tags row. */
internal fun lumenInspectorProperties(properties: List<NoteProperty>): List<NoteProperty> =
    properties.filterNot { it.key.equals("tags", ignoreCase = true) }

/** All tags for the Lumen tags row: note tags merged with any front-matter tags, deduplicated in order. */
internal fun lumenInspectorTags(info: NoteInfo): List<String> {
    val seen = LinkedHashSet<String>()
    info.tags.forEach { raw ->
        val clean = raw.trim().removePrefix("#")
        if (clean.isNotEmpty()) seen.add(clean)
    }
    info.properties
        .filter { it.key.equals("tags", ignoreCase = true) }
        .forEach { prop ->
            propertyValues(prop.value).forEach { raw ->
                val clean = raw.trim().removePrefix("#")
                if (clean.isNotEmpty()) seen.add(clean)
            }
        }
    return seen.toList()
}

/** Localized integer formatting for the Lumen words row (e.g. "1,284"). */
internal fun lumenWordCountText(words: Int, locale: java.util.Locale = java.util.Locale.getDefault()): String =
    java.text.NumberFormat.getIntegerInstance(locale).format(words)

/**
 * Compact continuous key/value rows with fine dividers for Lumen Note info (board `.mk-props` / `.mk-prop`),
 * retaining all real values, edit actions (add property, YAML, tags) and secondary date details.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun LumenInfoContent(
    info: NoteInfo,
    onTag: (String) -> Unit,
    onEditYaml: (() -> Unit)?,
    canAddProperty: Boolean,
    canAddTag: Boolean,
    onTagSheet: ((String) -> Unit)?,
    onRequestAddProperty: () -> Unit,
    onRequestAddTag: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val eink = org.inkstead.app.design.LocalEink.current
    val locales = androidx.compose.ui.platform.LocalConfiguration.current.locales
    val locale = if (!locales.isEmpty) locales[0] else java.util.Locale.getDefault()
    val large = LocalDensity.current.fontScale >= 1.5f
    val properties = remember(info.properties) { lumenInspectorProperties(info.properties) }
    val tags = remember(info.tags, info.properties) { lumenInspectorTags(info) }
    val formatTimestamp = remember(locale) {
        { ms: Long ->
            java.time.Instant.ofEpochMilli(ms)
                .atZone(java.time.ZoneId.systemDefault())
                .format(
                    java.time.format.DateTimeFormatter
                        .ofLocalizedDateTime(java.time.format.FormatStyle.MEDIUM, java.time.format.FormatStyle.SHORT)
                        .withLocale(locale),
                )
        }
    }
    LazyColumn(
        modifier.testTag("infoPanel"),
        contentPadding = PaddingValues(start = Spacing.s4, end = Spacing.s4, top = 12.dp, bottom = 24.dp),
    ) {
        itemsIndexed(properties, key = { index, prop -> "lumen-prop:$index:${prop.key}" }) { _, prop ->
            LumenInfoRow(
                label = prop.key,
                value = propertyLabel(propertyText(prop.value), locale),
                large = large,
            )
        }
        if (tags.isNotEmpty() || canAddTag) {
            item(key = "lumen-tags") {
                LumenInfoSlotRow(
                    label = stringResource(R.string.tags).lowercase(locale),
                    large = large,
                    compactVertical = true,
                    mergeRow = false,
                ) {
                    val tagShape = RoundedCornerShape(8.dp)
                    FlowRow(
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalArrangement = Arrangement.spacedBy(0.dp),
                    ) {
                        tags.forEach { tag ->
                            Box(
                                contentAlignment = Alignment.Center,
                                modifier = Modifier
                                    .defaultMinSize(minWidth = 48.dp, minHeight = 48.dp)
                                    .clickable(role = Role.Button) {
                                        if (onTagSheet != null) onTagSheet(tag) else onTag(tag)
                                    }
                                    .testTag("infoTag-$tag"),
                            ) {
                                Text(
                                    isolate("#$tag"),
                                    style = org.inkstead.app.lumen.markdown.LumenMarkdownText.body(
                                        MaterialTheme.typography.bodySmall.copy(fontSize = 13.sp, lineHeight = 18.sp),
                                    ),
                                    color = ink.onAccentContainer,
                                    modifier = Modifier
                                        .clip(tagShape)
                                        .background(ink.accentContainer, tagShape)
                                        .then(if (eink) Modifier.border(1.dp, ink.outlineStrong, tagShape) else Modifier)
                                        .padding(horizontal = 8.dp, vertical = 2.dp),
                                )
                            }
                        }
                        if (canAddTag) {
                            Box(
                                contentAlignment = Alignment.Center,
                                modifier = Modifier
                                    .defaultMinSize(minWidth = 48.dp, minHeight = 48.dp)
                                    .clickable(role = Role.Button, onClick = onRequestAddTag)
                                    .testTag("infoAddTag"),
                            ) {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                                    modifier = Modifier
                                        .clip(tagShape)
                                        .border(1.dp, ink.outlineStrong, tagShape)
                                        .padding(horizontal = 8.dp, vertical = 2.dp),
                                ) {
                                    Icon(
                                        painterResource(R.drawable.ic_plus),
                                        contentDescription = null,
                                        tint = NoteInfoTokens.action(ink),
                                        modifier = Modifier.size(14.dp),
                                    )
                                    Text(
                                        stringResource(R.string.f3_info_add_tag),
                                        style = org.inkstead.app.lumen.markdown.LumenMarkdownText.body(
                                            MaterialTheme.typography.bodySmall.copy(fontSize = 13.sp, lineHeight = 18.sp),
                                        ),
                                        color = NoteInfoTokens.action(ink),
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
        item(key = "lumen-words") {
            LumenInfoRow(
                label = stringResource(R.string.info_words).lowercase(locale),
                value = lumenWordCountText(info.words, locale),
                large = large,
            )
        }
        item(key = "lumen-file") {
            LumenInfoRow(
                label = stringResource(R.string.file_path).lowercase(locale),
                value = isolate(info.path),
                large = large,
                forceLtrValue = true,
                maxValueLines = if (large) Int.MAX_VALUE else 2,
            )
        }
        if (canAddProperty || onEditYaml != null) {
            item(key = "lumen-actions") {
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(0.dp),
                    modifier = Modifier.fillMaxWidth().padding(top = 6.dp),
                ) {
                    if (canAddProperty) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                            modifier = Modifier
                                .defaultMinSize(minWidth = 48.dp, minHeight = 48.dp)
                                .clip(RoundedCornerShape(999.dp))
                                .clickable(role = Role.Button, onClick = onRequestAddProperty)
                                .padding(horizontal = 8.dp)
                                .testTag("infoAddProperty"),
                        ) {
                            Icon(
                                painterResource(R.drawable.ic_plus),
                                contentDescription = null,
                                tint = NoteInfoTokens.action(ink),
                                modifier = Modifier.size(18.dp),
                            )
                            Text(
                                stringResource(R.string.f3_info_add_property),
                                style = org.inkstead.app.lumen.markdown.LumenMarkdownText.body(
                                    MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                                ),
                                color = NoteInfoTokens.action(ink),
                            )
                        }
                    }
                    if (onEditYaml != null) {
                        Box(
                            contentAlignment = Alignment.Center,
                            modifier = Modifier
                                .defaultMinSize(minWidth = 48.dp, minHeight = 48.dp)
                                .clip(RoundedCornerShape(999.dp))
                                .clickable(role = Role.Button, onClick = onEditYaml)
                                .padding(horizontal = 8.dp)
                                .testTag("editYaml"),
                        ) {
                            Text(
                                stringResource(R.string.info_edit_yaml),
                                style = org.inkstead.app.lumen.markdown.LumenMarkdownText.body(
                                    MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                                ),
                                color = NoteInfoTokens.action(ink),
                            )
                        }
                    }
                }
            }
        }
        if (info.createdMs > 0 || info.modifiedMs > 0) {
            item(key = "lumen-dates-gap") { Spacer(Modifier.height(6.dp)) }
        }
        if (info.createdMs > 0) {
            item(key = "lumen-created") {
                LumenInfoRow(
                    label = stringResource(R.string.f3_info_created).lowercase(locale),
                    value = formatTimestamp(info.createdMs),
                    large = large,
                )
            }
        }
        if (info.modifiedMs > 0) {
            item(key = "lumen-modified") {
                LumenInfoRow(
                    label = stringResource(R.string.info_modified).lowercase(locale),
                    value = formatTimestamp(info.modifiedMs),
                    large = large,
                )
            }
        }
    }
}

/** One compact key/value text row in the Lumen inspector, separated by a fine divider. */
@Composable
private fun LumenInfoRow(
    label: String,
    value: String,
    large: Boolean,
    forceLtrValue: Boolean = false,
    maxValueLines: Int = Int.MAX_VALUE,
) {
    val ink = LocalInkColors.current
    val baseValueStyle = org.inkstead.app.lumen.markdown.LumenMarkdownText.body(
        MaterialTheme.typography.bodyMedium.copy(fontSize = 14.sp, lineHeight = 20.sp),
    )
    val valueStyle = if (forceLtrValue) baseValueStyle.copy(textDirection = TextDirection.Ltr) else baseValueStyle
    LumenInfoSlotRow(label = label, large = large, compactVertical = false, mergeRow = true) {
        Text(
            value,
            style = valueStyle,
            color = NoteInfoTokens.value(ink),
            maxLines = maxValueLines,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

/** Shared key + value slot with fine 1 dp divider; stacks key above value at large font scales. */
@Composable
private fun LumenInfoSlotRow(
    label: String,
    large: Boolean,
    compactVertical: Boolean,
    mergeRow: Boolean,
    content: @Composable () -> Unit,
) {
    val ink = LocalInkColors.current
    val keyStyle = org.inkstead.app.lumen.markdown.LumenMarkdownText.body(
        MaterialTheme.typography.bodySmall.copy(fontSize = 13.sp, lineHeight = 18.sp),
    )
    val verticalPad = if (compactVertical) 0.dp else 8.dp
    Column(Modifier.fillMaxWidth().testTag("lumenInfoRow")) {
        if (large) {
            Column(
                verticalArrangement = Arrangement.spacedBy(2.dp),
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 4.dp, vertical = if (compactVertical) 4.dp else 8.dp)
                    .semantics(mergeDescendants = mergeRow) {},
            ) {
                Text(label, style = keyStyle, color = NoteInfoTokens.key(ink))
                content()
            }
        } else {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 4.dp, vertical = verticalPad)
                    .semantics(mergeDescendants = mergeRow) {},
            ) {
                Text(
                    label,
                    style = keyStyle,
                    color = NoteInfoTokens.key(ink),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.width(86.dp),
                )
                Box(Modifier.weight(1f)) { content() }
            }
        }
        HorizontalDivider(
            thickness = 1.dp,
            color = NoteInfoTokens.divider(ink),
            modifier = Modifier.testTag("lumenInfoDivider"),
        )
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
                InkTextField(name, { name = it }, stringResource(R.string.f3_prop_name), modifier = Modifier.fillMaxWidth().testTag("propName"))
                InkTextField(value, { value = it }, stringResource(R.string.f3_prop_value), modifier = Modifier.fillMaxWidth().testTag("propValue"))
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
    if (org.inkstead.app.lumen.markdown.LocalLumenMarkdown.current != null) {
        // Lumen (`pn-sec`): a quiet title in sentence case; no capitals and no letter spacing, which Arabic has not.
        Text(
            text,
            style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
            color = LocalInkColors.current.onSurfaceMuted,
            modifier = modifier.padding(horizontal = 4.dp).padding(top = Spacing.s2).semantics { heading() },
        )
        return
    }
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
    if (org.inkstead.app.lumen.markdown.LocalLumenMarkdown.current != null) {
        // Lumen: a white card on the panel's grouped canvas.
        Column(Modifier.fillMaxWidth().lumenCard().padding(horizontal = 14.dp, vertical = 6.dp)) { content() }
        return
    }
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(14.dp),
        border = BorderStroke(1.dp, NoteInfoTokens.divider(ink)),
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

/** The Links tab (`f3_md_links`): "2 backlinks", then "1 unlinked mention", each counted. */
@Composable
fun LinksPanel(info: NoteInfo, onOpenRef: (LinkRef) -> Unit, onLinkMention: (LinkRef) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val lumen = org.inkstead.app.lumen.markdown.LocalLumenMarkdown.current != null
    LazyColumn(
        (if (lumen) modifier.background(ink.surfaceGrouped) else modifier.knowledgeCanvas()).testTag("linksPanel"),
        contentPadding = PaddingValues(start = Spacing.s4, end = Spacing.s4, bottom = if (lumen) 24.dp else Spacing.s4),
        verticalArrangement = Arrangement.spacedBy(if (lumen) 2.dp else Spacing.s3),
    ) {
        if (info.backlinks.isEmpty() && info.mentions.isEmpty()) {
            // `f3_md_links_empty`.
            item {
                Column(Modifier.padding(vertical = Spacing.s4).testTag("linksEmpty")) {
                    Text(stringResource(R.string.md_links_none), style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
                    Text(stringResource(R.string.md_links_none_line), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                }
            }
            return@LazyColumn
        }
        if (lumen) {
            mentionGroup(R.string.backlinks, info.backlinks, info.sourceIcons, onOpenRef, null)
            mentionGroup(R.string.unlinked_mentions, info.mentions, info.sourceIcons, onOpenRef, onLinkMention)
            return@LazyColumn
        }
        refSection(R.plurals.md_n_backlinks, info.backlinks.size, info.backlinks, R.string.empty_backlinks, onOpenRef, null)
        if (info.mentions.isNotEmpty()) {
            refSection(R.plurals.md_n_mentions, info.mentions.size, info.mentions, R.string.unlinked_mentions_empty, onOpenRef, onLinkMention)
        }
    }
}

private fun LazyListScope.mentionGroup(
    title: Int,
    refs: List<LinkRef>,
    icons: Map<String, Int>,
    onOpen: (LinkRef) -> Unit,
    onLink: ((LinkRef) -> Unit)?,
) {
    if (refs.isEmpty()) return
    item {
        Text(stringResource(title), color = LocalInkColors.current.onSurface,
            style = MaterialTheme.typography.titleSmall.copy(fontSize = 14.sp, lineHeight = 20.sp, fontWeight = FontWeight.SemiBold),
            modifier = Modifier.padding(start = 4.dp, end = 4.dp, top = 14.dp, bottom = 4.dp).semantics { heading() })
    }
    itemsIndexed(refs) { index, ref ->
        val ink = LocalInkColors.current
        val top = if (index == 0) 20.dp else 4.dp
        val bottom = if (index == refs.lastIndex) 20.dp else 4.dp
        val shape = RoundedCornerShape(top, top, bottom, bottom)
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp),
            modifier = Modifier.fillMaxWidth().clip(shape).background(ink.surfaceRaised)
                .clickable(role = Role.Button) { onOpen(ref) }.testTag("ref-${ref.sourceTitle}")
                .padding(horizontal = 16.dp, vertical = 8.dp),
        ) {
            Box(Modifier.size(40.dp), contentAlignment = Alignment.Center) {
                Icon(painterResource(icons[ref.sourcePath] ?: R.drawable.ic_note), contentDescription = null,
                    tint = ink.onSurface, modifier = Modifier.size(24.dp))
            }
            Column(Modifier.weight(1f)) {
                Text(isolate(ref.sourceTitle), style = MaterialTheme.typography.bodyLarge.copy(fontSize = 16.sp, lineHeight = 24.sp),
                    color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(isolate(ref.context.trim()), style = MaterialTheme.typography.bodyMedium.copy(fontSize = 14.sp, lineHeight = 20.sp),
                    color = ink.onSurfaceMuted, maxLines = 3, overflow = TextOverflow.Ellipsis)
            }
            if (onLink != null) {
                Text(stringResource(R.string.link_mention), style = MaterialTheme.typography.labelLarge, color = ink.accent,
                    modifier = Modifier.clickable(role = Role.Button) { onLink(ref) }
                        .heightIn(min = 48.dp).wrapContentHeight().padding(horizontal = 8.dp).testTag("linkMention"))
            }
        }
    }
}

private fun LazyListScope.refSection(
    titles: Int,
    count: Int,
    refs: List<LinkRef>,
    empty: Int,
    onOpen: (LinkRef) -> Unit,
    onLink: ((LinkRef) -> Unit)?,
) {
    val title = titles
    item { CapsLabel(androidx.compose.ui.res.pluralStringResource(titles, count, count)) }
    if (refs.isEmpty()) {
        item { InfoCard { Text(stringResource(empty), style = MaterialTheme.typography.bodyMedium, color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.padding(vertical = 10.dp)) } }
    }
    items(refs, key = { "$title:${it.sourcePath}:${it.line}" }) { ref ->
        val ink = LocalInkColors.current
        val lumen = knowledgeOn || org.inkstead.app.lumen.markdown.LocalLumenMarkdown.current != null
        Surface(
            // Lumen: soft mention tiles, the card of the kit without an edge.
            color = if (lumen) ink.surfaceRaised else BacklinksTokens.card(ink),
            shape = RoundedCornerShape(if (lumen) LumenSurfaces.cardRadius else 12.dp),
            border = if (lumen) null else BorderStroke(1.dp, BacklinksTokens.cardEdge(ink)),
            modifier = Modifier.fillMaxWidth().then(if (lumen) Modifier.lumenCard() else Modifier).clickable(role = Role.Button) { onOpen(ref) }.testTag("ref-${ref.sourceTitle}"),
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
                            .heightIn(min = if (knowledgeOn) 48.dp else 44.dp)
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

/** Reuse the history timeline. Selection opens the same preview, copy and restore actions as the editor menu. */
@Composable
internal fun InspectorVersions(
    repository: org.inkstead.app.editor.InkRepository,
    path: String,
    previewOpen: Boolean,
    onSelect: (String) -> Unit,
    modifier: Modifier,
) {
    val result = androidx.compose.runtime.produceState<Result<List<org.inkstead.app.history.NoteVersion>>?>(
        null, repository, path, previewOpen,
    ) {
        if (!previewOpen) value = runCatching { repository.io { org.inkstead.app.history.HistoryBridge.of(this).noteVersions(path) } }
    }.value
    val versions = result?.getOrNull()
    when {
        result == null -> Box(modifier)
        versions.isNullOrEmpty() -> Box(modifier.fillMaxWidth().padding(Spacing.s4)) {
            Text(stringResource(if (result.isFailure) R.string.history_failed else R.string.history_empty), color = LocalInkColors.current.onSurfaceMuted)
        }
        else -> org.inkstead.app.history.Timeline(versions, null, onSelect, modifier)
    }
}
