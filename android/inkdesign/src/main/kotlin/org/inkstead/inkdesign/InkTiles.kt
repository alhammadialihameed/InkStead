// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import org.inkstead.app.design.onSwatch
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedCard
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.CollectionInfo
import androidx.compose.ui.semantics.CollectionItemInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.collectionInfo
import androidx.compose.ui.semantics.collectionItemInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalInkColors

/**
 * Notebook tile (group 4, `design/elements/notebook-tile.json`): one item in the library grid: its [cover] (the app
 * draws the first page or the cover inside the tile's page frame), the [title] on up to two lines and a [meta] line.
 * A tap opens it, a long press its menu. In select mode ([selecting]) it is a checkbox with the check at its corner.
 * Android ladder step: none, so our own tile. TalkBack: "Organic chemistry, notebook, synced, 24 pages".
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun InkNotebookTile(
    title: String,
    meta: String,
    spoken: String,
    onOpen: () -> Unit,
    modifier: Modifier = Modifier,
    onLongPress: (() -> Unit)? = null,
    selecting: Boolean = false,
    selected: Boolean = false,
    onSelectedChange: (Boolean) -> Unit = {},
    cover: @Composable () -> Unit = {},
) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(10.dp)
    val action = if (selecting) {
        Modifier.toggleable(value = selected, role = Role.Checkbox, onValueChange = onSelectedChange)
    } else {
        Modifier.combinedClickable(onClick = onOpen, onLongClick = onLongPress, role = Role.Button)
    }
    Column(
        verticalArrangement = Arrangement.spacedBy(6.dp),
        modifier = modifier.then(action).semantics(mergeDescendants = true) { contentDescription = spoken },
    ) {
        Box(
            Modifier
                .fillMaxWidth()
                .aspectRatio(0.75f)
                .background(NotebookTileTokens.page(ink), shape)
                .border(if (selected) 2.dp else 1.dp, if (selected) NotebookTileTokens.selectEdge(ink) else NotebookTileTokens.edge(ink), shape),
        ) {
            cover()
            if (selecting) {
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .align(Alignment.TopEnd)
                        .padding(6.dp)
                        .size(24.dp)
                        .background(if (selected) NotebookTileTokens.selected(ink) else NotebookTileTokens.selectFill(ink), CircleShape)
                        .border(1.5.dp, NotebookTileTokens.selectEdge(ink), CircleShape),
                ) {
                    if (selected) Icon(painterResource(InkIcon.Check.res), contentDescription = null, tint = NotebookTileTokens.check(ink), modifier = Modifier.size(16.dp))
                }
            }
        }
        Text(title, style = MaterialTheme.typography.titleSmall, color = NotebookTileTokens.title(ink), maxLines = 2, overflow = TextOverflow.Ellipsis)
        Text(meta, style = MaterialTheme.typography.bodySmall, color = NotebookTileTokens.meta(ink), maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** One swatch or tile to choose in a picker: its [name] (read out) and how it looks ([fill], or [art] drawn in it). */
class InkPick(val name: String, val fill: Color? = null, val art: (@Composable () -> Unit)? = null)

/**
 * A grid of [picks] where exactly one is chosen, each a radio button ("Selected, Red, radio button, 2 of 5"), the
 * chosen one with its ring and check. Used by Cover picker (`cover-picker.json`) and Folder look picker
 * (`folder-look-picker.json`): Android ladder step none, our own grid in a selectable group.
 */
@Composable
fun InkSwatchPicker(
    picks: List<InkPick>,
    selected: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    size: androidx.compose.ui.unit.Dp = 48.dp,
    round: Boolean = true,
) {
    val ink = LocalInkColors.current
    FlowRow(
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        modifier = modifier.selectableGroup().semantics { collectionInfo = CollectionInfo(1, picks.size) },
    ) {
        picks.forEachIndexed { i, pick ->
            val chosen = i == selected
            val shape = if (round) CircleShape else RoundedCornerShape(10.dp)
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(size)
                    // The whole swatch, ring included, is the touch target.
                    .selectable(selected = chosen, role = Role.RadioButton, onClick = { onSelect(i) })
                    .semantics {
                        contentDescription = pick.name
                        collectionItemInfo = CollectionItemInfo(0, 1, i, 1)
                    }
                    .border(if (chosen) 2.5.dp else 0.dp, if (chosen) CoverPickerTokens.ring(ink) else Color.Transparent, shape)
                    .padding(4.dp)
                    .background(pick.fill ?: CoverPickerTokens.page(ink), shape)
                    .border(1.dp, CoverPickerTokens.edge(ink), shape),
            ) {
                pick.art?.invoke()
                // The check on the swatch's own color: black or white, whichever reads (a yellow swatch gets black).
                if (chosen) Icon(painterResource(InkIcon.Check.res), contentDescription = null, tint = onSwatch(pick.fill ?: CoverPickerTokens.page(ink)), modifier = Modifier.size(20.dp))
            }
        }
    }
}

/** The colors of the Cover picker, from its element tokens, in order. */
fun inkCoverColors(c: InkTokens.Colors): List<Color> =
    listOf(CoverPickerTokens.color1(c), CoverPickerTokens.color2(c), CoverPickerTokens.color3(c), CoverPickerTokens.color4(c), CoverPickerTokens.color5(c))

/** The colors of the Folder look picker, from its element tokens, in order. */
fun inkFolderColors(c: InkTokens.Colors): List<Color> = listOf(
    FolderLookPickerTokens.color1(c), FolderLookPickerTokens.color2(c), FolderLookPickerTokens.color3(c),
    FolderLookPickerTokens.color4(c), FolderLookPickerTokens.color5(c), FolderLookPickerTokens.color6(c),
)

/**
 * Template tile (group 4, `design/elements/template-tile.json`): one template to choose: a small page ([art]) with its
 * [name], a radio button in a selectable group ("Lined, radio button, selected, 2 of 10"). Android ladder step: none.
 */
@Composable
fun InkTemplateTiles(names: List<String>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier, art: @Composable (Int) -> Unit = {}) {
    val ink = LocalInkColors.current
    FlowRow(
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        modifier = modifier.selectableGroup().semantics { collectionInfo = CollectionInfo(1, names.size) },
    ) {
        names.forEachIndexed { i, name ->
            val chosen = i == selected
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier
                    .selectable(selected = chosen, role = Role.RadioButton, onClick = { onSelect(i) })
                    .semantics(mergeDescendants = true) { collectionItemInfo = CollectionItemInfo(0, 1, i, 1) }
                    .padding(4.dp),
            ) {
                Box(
                    Modifier
                        .size(width = 72.dp, height = 96.dp)
                        .background(TemplateTileTokens.page(ink), RoundedCornerShape(6.dp))
                        .border(if (chosen) 2.5.dp else 1.dp, if (chosen) TemplateTileTokens.ring(ink) else TemplateTileTokens.edge(ink), RoundedCornerShape(6.dp)),
                ) { art(i) }
                Text(name, style = MaterialTheme.typography.labelMedium, color = if (chosen) TemplateTileTokens.selectedText(ink) else TemplateTileTokens.name(ink))
            }
        }
    }
}

/** A hit in a search result: where it is ([place], "Page 48, handwriting") and the [snippet] around it. */
class InkHit(val place: String, val snippet: String, val onOpen: () -> Unit)

/**
 * Search result (group 4, `design/elements/search-result.json`): one item found: its [title], where it lives ([meta])
 * and each hit in a sunken box with its place; a hit opens there. Android ladder step: none, so our own OutlinedCard
 * with a Surface per hit. TalkBack: "Physics lab, notebook, 2 hits", then "Page 48, handwriting, so the period is".
 */
@Composable
fun InkSearchResult(title: String, meta: String, hits: List<InkHit>, modifier: Modifier = Modifier, icon: Painter? = null) {
    val ink = LocalInkColors.current
    OutlinedCard(
        colors = CardDefaults.outlinedCardColors(containerColor = SearchResultTokens.card(ink)),
        border = BorderStroke(1.dp, SearchResultTokens.cardEdge(ink)),
        modifier = modifier.fillMaxWidth(),
    ) {
        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.semantics(mergeDescendants = true) {}) {
                if (icon != null) Icon(icon, contentDescription = null, tint = SearchResultTokens.kindIcon(ink), modifier = Modifier.size(20.dp))
                Column {
                    Text(title, style = MaterialTheme.typography.titleSmall, color = SearchResultTokens.title(ink))
                    Text(meta, style = MaterialTheme.typography.bodySmall, color = SearchResultTokens.meta(ink))
                }
            }
            hits.forEach { hit ->
                Surface(onClick = hit.onOpen, shape = RoundedCornerShape(10.dp), color = SearchResultTokens.hit(ink), modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
                    Column(Modifier.padding(10.dp)) {
                        Text(hit.place, style = MaterialTheme.typography.labelMedium, color = SearchResultTokens.place(ink))
                        Text(hit.snippet, style = MaterialTheme.typography.bodyMedium, color = SearchResultTokens.snippet(ink), maxLines = 2, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
        }
    }
}

/** A version on the timeline: its [time], what changed ([detail]), an optional [name] tag (named versions). */
class InkVersion(val time: String, val detail: String, val name: String? = null)

/**
 * Version history (group 4, `design/elements/version-history.json`): earlier versions on a timeline: a node per
 * version on the line, its time, what changed, the [InkVersion.name] tagged; choosing one ([chosen]) shows it.
 * Android ladder step: none, so our own timeline with selectable rows ("09:15, Before the exam, autosave, iPhone.
 * Selected"). The day headings are [InkSectionHeader]s placed by the caller.
 */
@Composable
fun InkVersionTimeline(versions: List<InkVersion>, chosen: Int, onChoose: (Int) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxWidth().selectableGroup()) {
        versions.forEachIndexed { i, v ->
            val on = i == chosen
            Row(
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .background(if (on) VersionHistoryTokens.chosenFill(ink) else Color.Transparent, RoundedCornerShape(10.dp))
                    .selectable(selected = on, role = Role.RadioButton, onClick = { onChoose(i) })
                    .semantics(mergeDescendants = true) {}
                    .padding(horizontal = 12.dp, vertical = 8.dp),
            ) {
                Box(
                    Modifier
                        .padding(top = 4.dp)
                        .size(12.dp)
                        .background(if (on) VersionHistoryTokens.chosenEdge(ink) else VersionHistoryTokens.nodeFill(ink), CircleShape)
                        .border(1.5.dp, VersionHistoryTokens.node(ink), CircleShape),
                )
                Column(Modifier.weight(1f)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(v.time, style = MaterialTheme.typography.titleSmall, color = if (on) VersionHistoryTokens.chosenText(ink) else VersionHistoryTokens.time(ink))
                        if (v.name != null) {
                            Surface(shape = RoundedCornerShape(50), color = VersionHistoryTokens.nameFill(ink), border = BorderStroke(1.dp, VersionHistoryTokens.nameEdge(ink))) {
                                Text(v.name, style = MaterialTheme.typography.labelSmall, color = VersionHistoryTokens.name(ink), modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp))
                            }
                        }
                    }
                    Text(v.detail, style = MaterialTheme.typography.bodySmall, color = VersionHistoryTokens.detail(ink))
                }
            }
        }
    }
}
