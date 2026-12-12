// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.border
import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationDrawerItem
import androidx.compose.material3.NavigationDrawerItemDefaults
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
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.inkRevealIn
import org.inkstead.app.design.inkRevealOut
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.SavedSearch
import org.inkstead.app.library.SortOrder
import org.inkstead.app.library.TagCount
import org.inkstead.app.lumen.library.shelfAccess
import org.inkstead.app.ui.sync.SyncStatusCard
import org.inkstead.inkdesign.InkIconButton

/** Places in the sidebar, in the order of design/app-frame.md. */
enum class SidebarDestination(@StringRes val label: Int, @DrawableRes val icon: Int, val place: Place) {
    Search(R.string.search, R.drawable.ic_search, Place.Search),
    Recent(R.string.recent, R.drawable.ic_recent, Place.Recent),
    Pinned(R.string.pinned, R.drawable.ic_pin, Place.Pinned),
    AllNotes(R.string.all_notes, R.drawable.ic_note, Place.AllNotes),
    Tags(R.string.tags, R.drawable.ic_tag, Place.Tags),
    VoiceNotes(R.string.voice_notes, R.drawable.ic_mic, Place.VoiceNotes),
    Study(R.string.study, R.drawable.ic_study, Place.Study),
    Tasks(R.string.tasks, R.drawable.ic_tasks, Place.Tasks),
    Trash(R.string.trash, R.drawable.ic_trash, Place.Trash),
}

/**
 * The app sidebar from design/app-frame.md: search field, Recent, Pinned, All notes, the folder
 * tree, Tags (nested tags as a tree), the open library and sharing it, Voice notes, Study, Tasks,
 * Trash, then sync status and the settings gear at the bottom. In right-to-left languages it sits
 * on the right and the tree indents from the right; Compose mirrors both.
 */
@Composable
fun ColumnScope.Sidebar(
    repository: InkRepository,
    place: Place,
    onPlace: (Place) -> Unit,
    onOpenSettings: () -> Unit,
    onOpenSync: () -> Unit = onOpenSettings,
    onAddDevice: () -> Unit = onOpenSync,
    /** M8: the libraries on this device and joining shared ones; null hides the block. */
    onOpenLibraries: (() -> Unit)? = null,
    /** M8: the share sheet of the open library. */
    onShareLibrary: (() -> Unit)? = null,
    /** Flow 5: opens a saved search (smart folder) in Search. */
    onOpenSavedSearch: ((SavedSearch) -> Unit)? = null,
    /** #253: the rail header (the open library and New) above the places; it names the library itself. */
    header: (@Composable ColumnScope.() -> Unit)? = null,
    /**
     * False hides the places outside the first Lumen release (Tags, Voice notes, Study, Tasks and its views); only the
     * Lumen shell passes false (LumenFlags.showsExtraPlaces).
     */
    extraPlaces: Boolean = true,
) {
    // The Lumen shell's drawer (kit .m-drw): Today first, no search row (Search is in the top app bar and Ctrl+F).
    val lumen = org.inkstead.app.lumen.shell.LocalLumenShell.current
    val accessKey = if (lumen) repository.librarySwitches to repository.encryptionRevision else null
    // Null while the first read runs: "No folders yet" only once the library said so (C8).
    var folders by remember(accessKey) { mutableStateOf<List<LibraryItem>?>(null) }
    // Reuse the All notes walk. Unknown folders beyond its limit still offer disclosure.
    var branches by remember(accessKey) { mutableStateOf<Map<String, FolderBranch>>(emptyMap()) }
    var tags by remember(accessKey) { mutableStateOf<List<TagCount>>(emptyList()) }
    var savedSearches by remember(accessKey) { mutableStateOf<List<SavedSearch>>(emptyList()) }
    // Flow 1: counts beside All notes (what its grid shows) and Pinned, from reads made anyway.
    var allCount by remember(accessKey) { mutableStateOf<Int?>(null) }
    var pinnedCount by remember(accessKey) { mutableStateOf(0) }
    val looks = org.inkstead.app.looks.LocalLooks.current
    LaunchedEffect(repository.revision, accessKey) {
        runCatching {
            val children = mutableMapOf<String, FolderBranch>()
            repository.io {
                val access = if (lumen) shelfAccess() else null
                fun visible(path: String): List<LibraryItem> {
                    val entries = listFolder(path, SortOrder.Default)
                    return if (access == null) entries else entries.filter(access::visible)
                }
                val root = visible("")
                val notes = org.inkstead.app.library.AllNotes.collect(SortOrder.Default) { path ->
                    val entries = if (path.isEmpty()) root else visible(path)
                    if (lumen) children[path] = FolderBranch(entries.size, entries.any { it.kind == ItemKind.Folder })
                    entries
                }
                Triple(root, tags(), notes.items.size)
            } to children
        }.onSuccess { (listing, children) ->
            val (root, t, notes) = listing
            branches = children
            folders = root.filter { it.kind == ItemKind.Folder }
            allCount = notes
            tags = t
        }
        savedSearches = runCatching { repository.io { savedSearches() } }.getOrDefault(emptyList())
        pinnedCount = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            runCatching {
                val pinned = looks?.service()?.pinnedItems()
                if (lumen) pinned?.count(repository.library.shelfAccess()::visible) else pinned?.size
            }.getOrNull()
        } ?: 0
    }

    header?.invoke(this)
    Column(
        modifier = Modifier
            .weight(1f)
            .verticalScroll(rememberScrollState())
            .padding(horizontal = Spacing.s3, vertical = if (lumen) 0.dp else Spacing.s3),
    ) {
        if (lumen) {
            DrawerRow(
                label = stringResource(R.string.today),
                icon = R.drawable.ic_today,
                selected = place == org.inkstead.app.lumen.shell.LumenShell.TODAY,
                onClick = { onPlace(org.inkstead.app.lumen.shell.LumenShell.TODAY) },
                modifier = Modifier.testTag("sidebar-today"),
            )
        } else {
            SearchField(selected = place == Place.Search, onClick = { onPlace(Place.Search) })
            Spacer(Modifier.size(Spacing.s2))
        }
        SidebarItem(SidebarDestination.Recent, place, onPlace)
        SidebarItem(SidebarDestination.Pinned, place, onPlace, badge = pinnedCount.takeIf { it > 0 }?.toString())
        SidebarItem(SidebarDestination.AllNotes, place, onPlace, badge = allCount?.toString())

        SectionHeader(stringResource(R.string.folders))
        val shown = folders
        if (shown == null) {
            Spacer(Modifier.size(Spacing.s6))
        } else if (shown.isEmpty()) {
            Text(
                text = stringResource(R.string.no_folders),
                style = MaterialTheme.typography.bodyMedium,
                color = LocalInkColors.current.onSurfaceMuted,
                modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
            )
        } else {
            shown.forEach { FolderNode(repository, it, depth = 0, place = place, onPlace = onPlace, branches = branches) }
        }
        Spacer(Modifier.size(Spacing.s2))
        if (savedSearches.isNotEmpty() && onOpenSavedSearch != null) {
            SectionHeader(stringResource(R.string.saved_searches))
            savedSearches.forEach { saved ->
                DrawerRow(
                    label = saved.name,
                    icon = R.drawable.ic_search,
                    selected = false,
                    onClick = { onOpenSavedSearch(saved) },
                    modifier = Modifier.testTag("sidebarSavedSearch-${saved.id}"),
                )
            }
            Spacer(Modifier.size(Spacing.s2))
        }

        // Flow 1 (`f1_library`): "More" over Tags, Voice notes, Study, Tasks, Today and Trash.
        SectionHeader(stringResource(R.string.sidebar_more))
        if (lumen && extraPlaces) ExtraPlaces(repository, place, onPlace)
        // Tags is one of the places outside the first Lumen release: under the Lumen shell it shows with the others.
        if (org.inkstead.app.lumen.shell.LumenShell.showsTags(lumen, extraPlaces)) {
            SidebarItem(SidebarDestination.Tags, place, onPlace)
            TagTree(tags, place, onPlace)
        }
        // Sharing the library sits in the library menu at the top, not as a row here (Ali, 2026-11-26).
        if (onOpenLibraries != null && header == null) LibrariesBlock(repository, onOpenLibraries, onShareLibrary, libraryRow = true)
        if (!lumen && extraPlaces) ExtraPlaces(repository, place, onPlace)
        // Today is the Lumen drawer's first row.
        if (!lumen) org.inkstead.app.knowledge.KnowledgeSidebarEntries(place, onPlace)
        org.inkstead.app.knowledge.knowledgeEntries(repository).forEach { e ->
            DrawerRow(stringResource(e.title), e.icon, place == Place.Knowledge(e.view), { onPlace(Place.Knowledge(e.view)) }, Modifier.testTag("sidebar-${e.view}"))
        }
        // No count on Trash (flow 1, Ali 2026-11-26).
        SidebarItem(SidebarDestination.Trash, place, onPlace)
    }
    HorizontalDivider(color = LocalInkColors.current.outline)
    SidebarFooter(repository, onOpenSettings, onOpenSync, onAddDevice)
}

/** Voice notes, Study, and Tasks with its saved views: with Tags, the places a Lumen build can hide (LumenArea.ExtraPlaces). */
@Composable
private fun ExtraPlaces(repository: InkRepository, place: Place, onPlace: (Place) -> Unit) {
    val lumen = org.inkstead.app.lumen.shell.LocalLumenShell.current
    if (!lumen) SidebarItem(SidebarDestination.VoiceNotes, place, onPlace)
    SidebarItem(SidebarDestination.Study, place, onPlace)
    // Flow 9: Tasks with its open count, and the saved views under it with theirs.
    val tasksContext = androidx.compose.ui.platform.LocalContext.current
    LaunchedEffect(repository.revision) {
        org.inkstead.app.tasks.TaskViews.load(tasksContext)
        org.inkstead.app.tasks.TaskViews.refresh(repository)
    }
    val views = org.inkstead.app.tasks.TaskViews
    DrawerRow(
        label = stringResource(SidebarDestination.Tasks.label),
        icon = SidebarDestination.Tasks.icon,
        selected = place == Place.Tasks && views.current == null,
        onClick = {
            views.current = null
            views.resets++
            onPlace(Place.Tasks)
        },
        badge = views.openCount?.takeIf { it > 0 }?.toString(),
    )
    if (lumen) SidebarItem(SidebarDestination.VoiceNotes, place, onPlace)
    views.saved.forEach { v ->
        DrawerRow(
            label = v.name,
            icon = views.iconRes(v.icon),
            selected = place == Place.Tasks && views.current == v.name,
            onClick = {
                views.current = v.name
                onPlace(Place.Tasks)
            },
            badge = views.counts[v.name]?.toString(),
            modifier = Modifier.padding(start = Spacing.s6).testTag("savedView-${v.name}"),
        )
    }
}

/**
 * design/app-frame.md: which library is open (My library or the shared one) and sharing it, under
 * Tags on every platform. The first row opens the libraries, the second the share sheet.
 */
@Composable
private fun LibrariesBlock(repository: InkRepository, onOpenLibraries: () -> Unit, onShareLibrary: (() -> Unit)?, libraryRow: Boolean = true) {
    val current = java.io.File(repository.libraryRoot).absolutePath
    val own = java.io.File(repository.ownLibraryPath).absolutePath == current
    var sharedName by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(current, repository.librarySwitches) {
        sharedName = if (own) {
            null
        } else {
            kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                val dir = repository.sharedLibrariesDir ?: return@withContext null
                runCatching { org.inkstead.app.collab.CollabBridge.support?.librariesIn(dir.absolutePath) }.getOrNull()
                    ?.firstOrNull { java.io.File(it.path).absolutePath == current }?.name
            }
        }
    }
    if (libraryRow) DrawerRow(
        label = if (own) stringResource(R.string.collab_my_library) else sharedName ?: stringResource(R.string.collab_shared_section),
        icon = if (own) R.drawable.ic_book else R.drawable.ic_share,
        selected = false,
        onClick = onOpenLibraries,
        modifier = Modifier.testTag("sidebarLibraries"),
    )
    if (onShareLibrary != null) {
        DrawerRow(
            label = stringResource(R.string.collab_share_library),
            icon = R.drawable.ic_share,
            selected = false,
            onClick = onShareLibrary,
            modifier = Modifier.testTag("sidebarShare"),
        )
    }
}

@Composable
private fun SearchField(selected: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Surface(
        color = if (selected) ink.accentContainer else ink.surfaceSunken,
        contentColor = if (selected) ink.onAccentContainer else ink.onSurfaceMuted,
        shape = MaterialTheme.shapes.medium,
        border = if (selected) androidx.compose.foundation.BorderStroke(1.5.dp, org.inkstead.inkdesign.SidebarTokens.selectedEdge(ink)) else null,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = Size.hitTarget)
            .clickable(role = Role.Button, onClick = onClick)
            .testTag("sidebarSearch"),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.padding(horizontal = Spacing.s3, vertical = Spacing.s2),
        ) {
            Icon(painterResource(R.drawable.ic_search), contentDescription = null, modifier = Modifier.size(20.dp))
            Text(stringResource(R.string.search), style = MaterialTheme.typography.bodyLarge)
        }
    }
}

@Composable
private fun SidebarItem(
    destination: SidebarDestination,
    place: Place,
    onPlace: (Place) -> Unit,
    badge: String? = null,
) {
    val selected = when (destination) {
        SidebarDestination.AllNotes -> place == Place.AllNotes
        SidebarDestination.Tags -> place == Place.Tags
        else -> place == destination.place
    }
    DrawerRow(
        label = stringResource(destination.label),
        icon = destination.icon,
        selected = selected,
        onClick = { onPlace(destination.place) },
        badge = badge,
    )
}

@Composable
private fun DrawerRow(
    label: String,
    @DrawableRes icon: Int?,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    badge: String? = null,
    /** M9: a folder's color; null for the row's own color. */
    iconTint: androidx.compose.ui.graphics.Color? = null,
) {
    val ink = LocalInkColors.current
    // At the largest text sizes a long row wraps to a second line, as on the iPad, instead of
    // being cut short ("Share libra…").
    val lines = if (LocalDensity.current.fontScale >= 1.5f) 2 else 1
    if (org.inkstead.app.lumen.shell.LocalLumenShell.current) {
        org.inkstead.app.lumen.shell.LumenDrawerRow(label, icon, selected, onClick, modifier, badge, iconTint, lines)
        return
    }
    NavigationDrawerItem(
        label = { Text(label, style = MaterialTheme.typography.bodyLarge, maxLines = lines, overflow = TextOverflow.Ellipsis) },
        icon = icon?.let {
            {
                if (iconTint != null) {
                    Icon(painterResource(it), contentDescription = null, tint = iconTint)
                } else {
                    Icon(painterResource(it), contentDescription = null)
                }
            }
        },
        badge = badge?.let { { Text(it, style = MaterialTheme.typography.labelMedium) } },
        selected = selected,
        onClick = onClick,
        shape = MaterialTheme.shapes.medium,
        colors = NavigationDrawerItemDefaults.colors(
            selectedContainerColor = ink.accentContainer,
            selectedTextColor = ink.onAccentContainer,
            selectedIconColor = ink.onAccentContainer,
            selectedBadgeColor = ink.onAccentContainer,
            unselectedContainerColor = ink.surface,
            unselectedTextColor = ink.onSurface,
            unselectedIconColor = ink.onSurface,
            unselectedBadgeColor = ink.onSurfaceMuted,
        ),
        // Phase 5 (M3 sizes, 5.2): the accent edge InkSidebarRow draws, so the state does not rest on the fill (1.2:1).
        modifier = modifier
            .heightIn(min = Size.hitTarget)
            .then(if (selected) Modifier.border(1.5.dp, org.inkstead.inkdesign.SidebarTokens.selectedEdge(ink), MaterialTheme.shapes.medium) else Modifier),
    )
}

private data class FolderBranch(val count: Int, val expandable: Boolean)

/** One folder in the tree, with its subfolders loaded when it is opened. */
@Composable
private fun FolderNode(
    repository: InkRepository,
    folder: LibraryItem,
    depth: Int,
    place: Place,
    onPlace: (Place) -> Unit,
    branches: Map<String, FolderBranch>,
) {
    val lumen = org.inkstead.app.lumen.shell.LocalLumenShell.current
    val ink = LocalInkColors.current
    val current = (place as? Place.Folder)?.path
    var expanded by rememberSaveable(folder.path) {
        mutableStateOf(current != null && current.startsWith(folder.path + "/"))
    }
    var children by remember(folder.path) { mutableStateOf<List<LibraryItem>>(emptyList()) }
    LaunchedEffect(folder.path, expanded, repository.revision) {
        if (expanded) {
            children = runCatching {
                repository.io {
                    val access = if (lumen) shelfAccess() else null
                    listFolder(folder.path, SortOrder.Default).filter {
                        it.kind == ItemKind.Folder && access?.visible(it) != false
                    }
                }
            }.getOrDefault(emptyList())
        }
    }
    val selected = current == folder.path
    val hasChildren = branches[folder.path]?.expandable ?: (folder.childCount > 0)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = (if (lumen) depth.coerceAtMost(4) * 16 else depth * 16).dp)
            .testTag("folder-${folder.name}"),
    ) {
        if (hasChildren) {
            val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
            // Phase 5 (M3 sizes, 4.3): the 48 dp target of IconButton, not 32 dp.
            InkIconButton(
                painterResource(R.drawable.ic_chevron_down),
                stringResource(if (expanded) R.string.collapse else R.string.expand),
                { expanded = !expanded },
                tint = ink.onSurfaceMuted,
                // Closed arrows point toward the text: right in LTR, left in RTL.
                iconModifier = Modifier.size(18.dp).rotate(if (expanded) 0f else if (rtl) 90f else -90f),
            )
        } else if (!lumen) {
            Spacer(Modifier.width(32.dp))
        }
        // M9: the folder's symbol in its color.
        val (icon, tint) = org.inkstead.app.looks.smallIconFor(folder, R.drawable.ic_folder, ink.onSurface)
        DrawerRow(
            label = folder.name,
            icon = if (lumen && icon == R.drawable.ic_folder) R.drawable.ic_folder_filled else icon,
            iconTint = if (folder.color != null && (lumen || !selected)) tint else null,
            selected = selected,
            onClick = { onPlace(Place.Folder(folder.path)) },
            modifier = Modifier.weight(1f),
            badge = if (lumen) branches[folder.path]?.count?.toString() else folder.childCount.toString(),
        )
    }
    AnimatedVisibility(expanded, enter = inkRevealIn(), exit = inkRevealOut()) {
        Column { children.forEach { FolderNode(repository, it, depth + 1, place, onPlace, branches) } }
    }
}

/** Tags with their counts; nested tags ("a/b") indent under their parent. */
@Composable
private fun TagTree(tags: List<TagCount>, place: Place, onPlace: (Place) -> Unit) {
    val ink = LocalInkColors.current
    val current = (place as? Place.Tag)?.tag
    tags.take(MAX_SIDEBAR_TAGS).forEach { t ->
        val depth = t.tag.count { it == '/' }
        val label = isolate("#" + t.tag.substringAfterLast('/'))
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 36.dp)
                .clickable(role = Role.Button) { onPlace(Place.Tag(t.tag)) }
                .padding(start = (40 + depth * 16).dp, end = Spacing.s4)
                .testTag("tag-${t.tag}"),
        ) {
            Text(
                label,
                style = MaterialTheme.typography.bodyMedium,
                color = if (current == t.tag) ink.accent else ink.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            Text(t.count.toString(), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
        }
    }
}

private const val MAX_SIDEBAR_TAGS = 30

@Composable
private fun SectionHeader(text: String) {
    val lumen = org.inkstead.app.lumen.shell.LocalLumenShell.current
    Text(
        text = text,
        style = if (lumen) MaterialTheme.typography.labelLarge else MaterialTheme.typography.labelMedium,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, top = if (lumen) Spacing.s3 else Spacing.s4, bottom = if (lumen) Spacing.s2 else Spacing.s1),
    )
}

/** The sync status card (SYN-12) and the settings gear. */
@Composable
private fun SidebarFooter(repository: InkRepository, onOpenSettings: () -> Unit, onOpenSync: () -> Unit, onAddDevice: () -> Unit) {
    val ink = LocalInkColors.current
    val lumen = org.inkstead.app.lumen.shell.LocalLumenShell.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = if (lumen) 16.dp else Spacing.s2, vertical = if (lumen) 12.dp else Spacing.s1),
    ) {
        SyncStatusCard(repository, onOpenSyncSettings = onOpenSync, onAddDevice = onAddDevice, modifier = Modifier.weight(1f))
        InkIconButton(painterResource(if (lumen) R.drawable.ic_lumen_nav_settings else R.drawable.ic_settings), stringResource(R.string.settings), onOpenSettings, modifier = Modifier.testTag("sidebarSettings"), tint = ink.onSurface)
    }
}
