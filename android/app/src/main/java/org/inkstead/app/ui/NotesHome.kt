// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.text.format.DateUtils
import androidx.annotation.DrawableRes
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkEdge
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.inkFadeIn
import org.inkstead.app.design.inkFadeOut
import org.inkstead.app.design.inkSlideIn
import org.inkstead.app.design.inkSlideOut
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.SortOrder
import org.inkstead.app.library.SyncText
import org.inkstead.app.ui.sync.syncIcon
import org.inkstead.app.ui.sync.syncTint
import org.inkstead.app.ui.sync.syncTitle

/** What the FAB menu of the Notes home makes (#255, Android design `aHome`, decision P3 A). */
enum class HomeNew { Notebook, Note, Whiteboard, Recording, Scan, More }

/**
 * The phone's Notes tab (#255): the Android drawing of `library-phone` (`aHome`). A search bar
 * with Settings at its end, the large "Notes" title with the sync chip, Continue (the item last
 * worked in), Recent, Pinned, All notes and Tags with their counts, then the folders with their
 * color dot and count. The FAB opens the New menu (M3 FAB menu). Trash and the open library are
 * not drawn on Android; with no drawer (decision P8 A) they sit last, as on the iPhone's home.
 */
@Composable
fun NotesHome(
    repository: InkRepository,
    onPlace: (Place) -> Unit,
    onOpen: (LibraryItem) -> Unit,
    onOpenSettings: () -> Unit,
    onOpenSync: () -> Unit,
    onNew: (HomeNew) -> Unit,
    canRecord: Boolean,
    canScan: Boolean,
    /** M8: the libraries on this device; null hides the row. */
    onOpenLibraries: (() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    var folders by remember { mutableStateOf<List<LibraryItem>?>(null) }
    var allCount by remember { mutableStateOf<Int?>(null) }
    var tagCount by remember { mutableStateOf<Int?>(null) }
    var trashCount by remember { mutableStateOf(0) }
    var pinnedCount by remember { mutableStateOf<Int?>(null) }
    var last by remember { mutableStateOf<LibraryItem?>(null) }
    val looks = org.inkstead.app.looks.LocalLooks.current
    LaunchedEffect(repository.revision) {
        runCatching {
            repository.io {
                val root = listFolder("", SortOrder.Default)
                HomeCounts(root, tags().size, listTrash().size, recent(1).firstOrNull())
            }
        }.onSuccess { c ->
            folders = c.root.filter { it.kind == ItemKind.Folder }
            allCount = c.root.size
            tagCount = c.tags
            trashCount = c.trash
            last = c.last
        }
        pinnedCount = withContext(Dispatchers.IO) { runCatching { looks?.service()?.pinnedItems()?.size }.getOrNull() }
    }
    var menu by rememberSaveable { mutableStateOf(false) }

    Box(Modifier.fillMaxSize().background(ink.surface).testTag("notesHome")) {
        // A plain scrolling column: the home is short, and its parts come and go as the counts load.
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 96.dp)) {
            HomeSearchBar(onSearch = { onPlace(Place.Search) }, onOpenSettings = onOpenSettings)
            HomeTitle(repository, onOpenSync)
            last?.let { item ->
                HomeSection(stringResource(R.string.home_continue))
                ContinueCard(item, onOpen = { onOpen(item) })
            }
            Column(Modifier.padding(top = Spacing.s2)) {
                HomeRow(R.drawable.ic_recent, stringResource(R.string.recent), null, "home-recent") { onPlace(Place.Recent) }
                HomeRow(R.drawable.ic_pin, stringResource(R.string.pinned), pinnedCount, "home-pinned") { onPlace(Place.Pinned) }
                HomeRow(R.drawable.ic_note, stringResource(R.string.all_notes), allCount, "home-allNotes") { onPlace(Place.AllNotes) }
                HomeRow(R.drawable.ic_tag, stringResource(R.string.tags), tagCount, "home-tags") { onPlace(Place.Tags) }
            }
            HomeSection(stringResource(R.string.folders))
            val shown = folders
            if (shown != null && shown.isEmpty()) {
                Text(
                    stringResource(R.string.no_folders),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3),
                )
            }
            shown.orEmpty().forEach { folder -> FolderRow(folder) { onPlace(Place.Folder(folder.path)) } }
            Column(Modifier.padding(top = Spacing.s4)) {
                if (onOpenLibraries != null) {
                    HomeRow(R.drawable.ic_book, stringResource(R.string.collab_my_library), null, "home-libraries", onClick = onOpenLibraries)
                }
                HomeRow(R.drawable.ic_trash, stringResource(R.string.trash), trashCount.takeIf { it > 0 }, "home-trash") { onPlace(Place.Trash) }
            }
        }
        // The FAB menu (M3): a scrim, the items stacked over the FAB, which turns into Close.
        AnimatedVisibility(visible = menu, enter = inkFadeIn(), exit = inkFadeOut(), modifier = Modifier.fillMaxSize()) {
            Box(
                Modifier
                    .fillMaxSize()
                    .background(ink.surface.copy(alpha = 0.7f))
                    .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { menu = false },
            )
        }
        Column(
            horizontalAlignment = Alignment.End,
            verticalArrangement = Arrangement.spacedBy(Spacing.s1),
            modifier = Modifier.align(Alignment.BottomEnd).padding(Spacing.s4),
        ) {
            AnimatedVisibility(visible = menu, enter = inkSlideIn(InkEdge.Bottom), exit = inkSlideOut(InkEdge.Bottom)) {
                Column(
                    horizontalAlignment = Alignment.End,
                    verticalArrangement = Arrangement.spacedBy(Spacing.s1),
                    modifier = Modifier.padding(bottom = Spacing.s2).testTag("homeNewMenu"),
                ) {
                    val entries = buildList {
                        add(Triple(HomeNew.Notebook, R.string.kind_notebook, R.drawable.ic_notebook))
                        add(Triple(HomeNew.Note, R.string.home_new_note, R.drawable.ic_note))
                        add(Triple(HomeNew.Whiteboard, R.string.cv_whiteboard_default_title, R.drawable.ic_kb_pen))
                        if (canRecord) add(Triple(HomeNew.Recording, R.string.home_new_recording, R.drawable.ic_mic))
                        if (canScan) add(Triple(HomeNew.Scan, R.string.home_new_scan, R.drawable.ic_scan))
                        add(Triple(HomeNew.More, R.string.home_new_more, R.drawable.ic_more))
                    }
                    entries.forEach { (kind, label, icon) ->
                        FabMenuItem(icon, stringResource(label), "new-${kind.name}") {
                            menu = false
                            onNew(kind)
                        }
                    }
                }
            }
            FloatingActionButton(
                onClick = { menu = !menu },
                containerColor = ink.accentContainer,
                contentColor = ink.onAccentContainer,
                modifier = Modifier.testTag("newButton"),
            ) {
                Icon(
                    painterResource(if (menu) R.drawable.ic_close else R.drawable.ic_plus),
                    contentDescription = stringResource(if (menu) R.string.home_new_close else R.string.new_action),
                )
            }
        }
    }
}

private class HomeCounts(val root: List<LibraryItem>, val tags: Int, val trash: Int, val last: LibraryItem?)

/** The M3 search bar at the top of the home: it opens Search; Settings sits at its end. */
@Composable
private fun HomeSearchBar(onSearch: () -> Unit, onOpenSettings: () -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .clip(RoundedCornerShape(28.dp))
            .background(ink.surfaceSunken)
            .clickable(role = Role.Button, onClick = onSearch)
            .padding(start = Spacing.s4)
            .testTag("homeSearch"),
    ) {
        Icon(painterResource(R.drawable.ic_search), contentDescription = null, tint = ink.onSurface, modifier = Modifier.size(24.dp))
        Text(
            stringResource(R.string.home_search),
            style = MaterialTheme.typography.bodyLarge,
            color = ink.onSurfaceMuted,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f).padding(horizontal = Spacing.s4),
        )
        IconButton(onClick = onOpenSettings, modifier = Modifier.padding(end = Spacing.s1).testTag("homeSettings")) {
            Icon(painterResource(R.drawable.ic_settings), contentDescription = stringResource(R.string.settings), tint = ink.onSurface)
        }
    }
}

/** "Notes" and the sync chip: "Synced" when up to date, else the status line's title. */
@Composable
private fun HomeTitle(repository: InkRepository, onOpenSync: () -> Unit) {
    val ink = LocalInkColors.current
    val status = repository.syncStatus
    val upToDate = SyncText.line(status) == SyncText.Line.UpToDate
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier.fillMaxWidth().padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s4, bottom = Spacing.s2),
    ) {
        Text(
            stringResource(R.string.notes),
            style = MaterialTheme.typography.headlineMedium,
            color = ink.onSurface,
            maxLines = 1,
            modifier = Modifier.weight(1f, fill = false).semantics { heading() },
        )
        Surface(
            onClick = onOpenSync,
            shape = RoundedCornerShape(8.dp),
            color = if (upToDate) ink.accentContainer else ink.surface,
            contentColor = if (upToDate) ink.onAccentContainer else ink.onSurface,
            border = if (upToDate) null else androidx.compose.foundation.BorderStroke(1.dp, ink.outline),
            modifier = Modifier.heightIn(min = Size.hitTarget).padding(vertical = 6.dp).testTag("homeSync"),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier.padding(horizontal = Spacing.s3),
            ) {
                Icon(
                    painterResource(if (upToDate) R.drawable.ic_check else syncIcon(status)),
                    contentDescription = null,
                    tint = if (upToDate) ink.onAccentContainer else syncTint(status),
                    modifier = Modifier.size(18.dp),
                )
                Text(
                    if (upToDate) stringResource(R.string.home_synced) else syncTitle(status),
                    style = MaterialTheme.typography.labelLarge,
                    maxLines = 1,
                )
            }
        }
    }
}

@Composable
private fun HomeSection(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.titleSmall,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s4, bottom = Spacing.s2).semantics { heading() },
    )
}

/** The item last worked in, with its cover, name and when; a tap opens it where it was. */
@Composable
private fun ContinueCard(item: LibraryItem, onOpen: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val name = shownName(item)
    val whenText = if (item.modifiedMs > 0) {
        DateUtils.getRelativeTimeSpanString(item.modifiedMs, System.currentTimeMillis(), DateUtils.MINUTE_IN_MILLIS).toString()
    } else {
        ""
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s4),
        modifier = Modifier
            .padding(horizontal = Spacing.s4)
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .border(1.dp, ink.outline, RoundedCornerShape(16.dp))
            .background(ink.surfaceRaised)
            .clickable(role = Role.Button, onClickLabel = stringResource(R.string.home_continue_open, name), onClick = onOpen)
            .padding(Spacing.s3)
            .testTag("homeContinue"),
    ) {
        MiniCover(item, Modifier.size(width = 64.dp, height = 84.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(name, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = ink.onSurface, maxLines = 2, overflow = TextOverflow.Ellipsis)
            if (whenText.isNotEmpty()) Text(whenText, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, maxLines = 1)
            Text(folderLabel(context, item.parent), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

/** An M3 list item: icon, label, and the count at the end. */
@Composable
private fun HomeRow(@DrawableRes icon: Int, label: String, count: Int?, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = Spacing.s4)
            .testTag(tag),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = ink.onSurface, modifier = Modifier.size(24.dp))
        Text(
            label,
            style = MaterialTheme.typography.bodyLarge,
            color = ink.onSurface,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f).padding(horizontal = Spacing.s4),
        )
        if (count != null) Text(count.toString(), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
    }
}

/** A folder: its symbol, its name, then its color dot and how many items it holds. */
@Composable
private fun FolderRow(folder: LibraryItem, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val (icon, tint) = org.inkstead.app.looks.smallIconFor(folder, R.drawable.ic_folder, ink.onSurface)
    val dot = org.inkstead.app.looks.folderTint(folder)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = Spacing.s4)
            .testTag("homeFolder-${folder.name}"),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = tint, modifier = Modifier.size(24.dp))
        Text(
            shownName(folder),
            style = MaterialTheme.typography.bodyLarge,
            color = ink.onSurface,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f).padding(horizontal = Spacing.s4),
        )
        if (dot != null) {
            Box(Modifier.size(10.dp).clip(CircleShape).background(dot))
            Spacer(Modifier.width(Spacing.s2))
        }
        Text(folder.childCount.toString(), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
    }
}

/** One item of the FAB menu: a tonal pill with its icon and label. */
@Composable
private fun FabMenuItem(@DrawableRes icon: Int, label: String, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Surface(
        onClick = onClick,
        shape = CircleShape,
        color = ink.accentContainer,
        contentColor = ink.onAccentContainer,
        shadowElevation = 3.dp,
        modifier = Modifier.heightIn(min = 56.dp).testTag(tag),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.padding(horizontal = Spacing.s6, vertical = Spacing.s4),
        ) {
            Icon(painterResource(icon), contentDescription = null, modifier = Modifier.size(24.dp))
            Text(label, style = MaterialTheme.typography.titleMedium, maxLines = 1)
        }
    }
}
