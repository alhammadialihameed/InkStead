// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.SyncText
import org.inkstead.app.lumen.shell.LocalHomeQuickOpen
import org.inkstead.app.lumen.shell.LocalLumenShell
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.app.lumen.shell.LumenSearchEntry
import org.inkstead.app.ui.Place
import org.inkstead.app.ui.shownName
import org.inkstead.app.ui.sync.syncIcon
import org.inkstead.app.ui.sync.syncTint
import org.inkstead.app.ui.sync.syncTitle
import org.inkstead.inkdesign.LumenCanvas

/** The counts of the Notes home, read by NotesHome; null while they load. */
class LumenHomeCounts(
    val folders: List<LibraryItem>?,
    val allNotes: Int?,
    val pinned: Int?,
    val tags: Int?,
    val trash: Int,
)

/**
 * The phone's Notes home in Lumen (board Phone-Library, view "home"): the large "Notes", the sync line, then the places
 * (Search, Recent, Pinned, All notes) and the folders as groups of rows on the grouped canvas, as on the iPhone. Tags
 * shows only where the places outside the first Lumen release show ([showTags]). The libraries and Trash stay last, in
 * a group of their own. The FAB is the caller's.
 */
@Composable
fun LumenNotesHome(
    repository: InkRepository,
    counts: LumenHomeCounts,
    onPlace: (Place) -> Unit,
    onOpenSync: () -> Unit,
    showTags: Boolean,
    onOpenLibraries: (() -> Unit)?,
    fab: @Composable androidx.compose.foundation.layout.BoxScope.() -> Unit,
) {
    val margin = LumenLibraryLook.margin()
    val shell = LocalLumenShell.current
    LumenCanvas(Modifier.fillMaxSize().testTag("notesHome")) {
        Column(Modifier.fillMaxSize()) {
            if (shell) {
                LumenSearchEntry(
                    onSearch = { onPlace(Place.Search) },
                    branded = true,
                    modifier = Modifier.fillMaxWidth().padding(horizontal = margin, vertical = Spacing.s2),
                ) {
                    LocalHomeQuickOpen.current?.let { open ->
                        InkIconButton(painterResource(R.drawable.ic_quick_open), stringResource(R.string.quick_open), open, modifier = Modifier.testTag("quickOpen"))
                    }
                    if (onOpenLibraries != null) {
                        InkIconButton(painterResource(R.drawable.ic_book), stringResource(R.string.collab_my_library), onOpenLibraries, modifier = Modifier.testTag("homeLibrarySwitcher"))
                    }
                }
            }
            Column(
                Modifier
                    .weight(1f)
                    .padding(bottom = if (shell) 80.dp else 0.dp)
                    .verticalScroll(rememberScrollState())
                    .padding(start = margin, end = margin, top = Spacing.s6, bottom = if (shell) Spacing.s2 else 96.dp),
                verticalArrangement = Arrangement.spacedBy(Spacing.s4),
            ) {
                LumenLargeTitle(stringResource(R.string.notes), subtitle = null)
                SyncLine(repository, onOpenSync)
                Group(
                    buildList {
                        add(HomeEntry(R.drawable.ic_search, stringResource(R.string.search), null, "homeSearch") { onPlace(Place.Search) })
                        add(HomeEntry(R.drawable.ic_recent, stringResource(R.string.recent), null, "home-recent") { onPlace(Place.Recent) })
                        add(HomeEntry(R.drawable.ic_pin, stringResource(R.string.pinned), counts.pinned, "home-pinned") { onPlace(Place.Pinned) })
                        add(HomeEntry(R.drawable.ic_note, stringResource(R.string.all_notes), counts.allNotes, "home-allNotes") { onPlace(Place.AllNotes) })
                    },
                )
                Column {
                    Text(
                        stringResource(R.string.folders),
                        style = MaterialTheme.typography.titleSmall,
                        fontWeight = FontWeight.SemiBold,
                        color = if (shell) LocalInkColors.current.accent else LocalInkColors.current.onSurfaceMuted,
                        modifier = Modifier.padding(start = Spacing.s4, bottom = Spacing.s2).semantics { heading() },
                    )
                    val folders = counts.folders
                    if (folders != null && folders.isEmpty()) {
                        Box(Modifier.fillMaxWidth().lumenSegment(0, 1).padding(Spacing.s4)) {
                            Text(stringResource(R.string.no_folders), style = MaterialTheme.typography.bodyMedium, color = LocalInkColors.current.onSurfaceMuted)
                        }
                    }
                    folders.orEmpty().forEachIndexed { i, folder ->
                        FolderRow(folder, i, folders.orEmpty().size) { onPlace(Place.Folder(folder.path)) }
                    }
                }
                if (showTags) {
                    Group(listOf(HomeEntry(R.drawable.ic_tag, stringResource(R.string.tags), counts.tags, "home-tags") { onPlace(Place.Tags) }))
                }
                Group(
                    buildList {
                        if (onOpenLibraries != null) add(HomeEntry(R.drawable.ic_book, stringResource(R.string.collab_my_library), null, "home-libraries", onOpenLibraries))
                        org.inkstead.app.knowledge.knowledgeEntries().forEach { e ->
                            add(HomeEntry(e.icon, stringResource(e.title), null, "home-${e.view}") { onPlace(Place.Knowledge(e.view)) })
                        }
                        add(HomeEntry(R.drawable.ic_trash, stringResource(R.string.trash), counts.trash.takeIf { it > 0 }, "home-trash") { onPlace(Place.Trash) })
                    },
                )
            }
        }
        fab()
    }
}

private class HomeEntry(@DrawableRes val icon: Int, val label: String, val count: Int?, val tag: String, val onClick: () -> Unit)

@Composable
private fun Group(entries: List<HomeEntry>) {
    Column {
        entries.forEachIndexed { i, e ->
            HomeRow(i, entries.size, e.tag, e.onClick) {
                val ink = LocalInkColors.current
                if (LocalLumenShell.current) {
                    Box(Modifier.size(40.dp), contentAlignment = Alignment.Center) {
                        Icon(painterResource(e.icon), contentDescription = null, tint = ink.onSurface, modifier = Modifier.size(22.dp))
                    }
                } else {
                    Icon(painterResource(e.icon), contentDescription = null, tint = ink.accent, modifier = Modifier.size(22.dp))
                }
                RowLabel(e.label, Modifier.weight(1f))
                if (e.count != null) RowCount(e.count)
                RowChevron()
            }
        }
    }
}

/** One segment of a group: 56 dp at least, the whole row is the target. */
@Composable
private fun HomeRow(index: Int, count: Int, tag: String, onClick: () -> Unit, content: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s4),
        modifier = Modifier
            .padding(top = if (index == 0) 0.dp else LumenLibraryLook.rowGap)
            .fillMaxWidth()
            .lumenSegment(index, count)
            .clickable(role = Role.Button, onClick = onClick)
            .heightIn(min = 56.dp)
            .padding(horizontal = Spacing.s4)
            .testTag(tag),
        content = content,
    )
}

@Composable
private fun RowLabel(text: String, modifier: Modifier) {
    Text(text, style = MaterialTheme.typography.bodyLarge, color = LocalInkColors.current.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = modifier)
}

@Composable
private fun RowCount(count: Int) {
    Text(count.toString(), style = MaterialTheme.typography.bodyLarge, color = LocalInkColors.current.onSurfaceMuted)
}

/** The chevron of a row that opens a place; the drawable mirrors in Arabic. */
@Composable
private fun RowChevron() {
    Icon(painterResource(R.drawable.ic_chevron_right), contentDescription = null, tint = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.size(20.dp))
}

/** A folder: its symbol in its color, its name, how many items it holds. */
@Composable
private fun FolderRow(folder: LibraryItem, index: Int, count: Int, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val (icon, tint) = org.inkstead.app.looks.smallIconFor(folder, R.drawable.ic_folder_filled, ink.accent)
    val dot: Color? = org.inkstead.app.looks.folderTint(folder)
    HomeRow(index, count, "homeFolder-${folder.name}", onClick) {
        val shell = LocalLumenShell.current
        Box(Modifier.size(if (shell) 40.dp else 22.dp), contentAlignment = Alignment.Center) {
            val symbol = if (shell && icon == R.drawable.ic_folder) R.drawable.ic_folder_filled else icon
            Icon(painterResource(symbol), contentDescription = null, tint = dot ?: tint, modifier = Modifier.size(if (shell) 24.dp else 22.dp))
        }
        RowLabel(shownName(folder), Modifier.weight(1f))
        RowCount(folder.childCount)
        RowChevron()
    }
}

/** The sync line (board `lb-sync`): "Synced" when up to date, else the status's own title, and it opens Sync. */
@Composable
private fun SyncLine(repository: InkRepository, onOpenSync: () -> Unit) {
    val ink = LocalInkColors.current
    val status = repository.syncStatus
    val upToDate = SyncText.line(status) == SyncText.Line.UpToDate
    if (LocalLumenShell.current) {
        Row(
            Modifier.fillMaxWidth().clip(androidx.compose.foundation.shape.RoundedCornerShape(16.dp))
                .background(if (upToDate) ink.successContainer else ink.surfaceRaised)
                .clickable(role = Role.Button, onClick = onOpenSync)
                .heightIn(min = 48.dp)
                .padding(horizontal = 16.dp, vertical = 8.dp)
                .testTag("homeSync"),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Icon(painterResource(syncIcon(status)), null, tint = syncTint(status), modifier = Modifier.size(22.dp))
            Text(
                syncTitle(status),
                style = MaterialTheme.typography.bodyLarge,
                fontWeight = FontWeight.SemiBold,
                color = ink.onSurface,
                modifier = Modifier.weight(1f),
            )
            RowChevron()
        }
        return
    }
    HomeRow(0, 1, "homeSync", onOpenSync) {
        Box(
            Modifier.size(32.dp).clip(CircleShape).background(if (upToDate) ink.successContainer else ink.surfaceSunken),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                painterResource(if (upToDate) R.drawable.ic_synced else syncIcon(status)),
                contentDescription = null,
                tint = if (upToDate) ink.success else syncTint(status),
                modifier = Modifier.size(18.dp),
            )
        }
        Text(
            if (upToDate) stringResource(R.string.home_synced) else syncTitle(status),
            style = MaterialTheme.typography.bodyLarge,
            fontWeight = FontWeight.SemiBold,
            color = ink.onSurface,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        RowChevron()
    }
}
