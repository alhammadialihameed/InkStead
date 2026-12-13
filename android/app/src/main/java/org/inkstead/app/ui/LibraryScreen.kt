// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.content.Context
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.OutlinedButton
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import org.inkstead.app.library.GetStarted
import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import org.inkstead.app.lumen.library.lumenSegment
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.material3.Text
import androidx.compose.material3.rememberSwipeToDismissBoxState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.lumen.library.LibraryShelves
import org.inkstead.app.lumen.library.LumenFolderShelf
import org.inkstead.app.lumen.library.shelfAccess
import org.inkstead.app.lumen.library.shelves
import org.inkstead.app.canvas.pick
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.inkShelfItem
import org.inkstead.app.design.inkSwipeIcon
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.AllNotes
import org.inkstead.app.library.FolderLayout
import org.inkstead.app.library.FolderView
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.SortField
import org.inkstead.app.library.SortOrder
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton

/** The pending dialog of the folder screen. */
private sealed interface FolderDialog {
    data object NewFolder : FolderDialog
    data object NewNote : FolderDialog
    data object NewNotebook : FolderDialog
    data class Rename(val item: LibraryItem) : FolderDialog
    data class Move(val item: LibraryItem) : FolderDialog
    data class MoveMany(val items: List<LibraryItem>) : FolderDialog
    data object MoveHere : FolderDialog
}

/**
 * Moves an item to the trash and shows "Moved to trash" with Undo for 10 seconds (ORG-05).
 * Shared by every list that offers Delete.
 */
fun trashWithUndo(
    repository: InkRepository,
    item: LibraryItem,
    snackbar: SnackbarHostState,
    scope: CoroutineScope,
    context: Context,
    onError: () -> Unit,
) {
    scope.launch {
        val entry = runCatching { repository.io { trashItem(item.path) } }.getOrElse {
            onError()
            return@launch
        }
        repository.changed()
        val result = snackbar.showSnackbar(
            message = context.getString(R.string.toast_moved_to_trash, isolate(if (item.titleHidden) context.getString(R.string.applock_locked_notebook) else item.name)),
            actionLabel = context.getString(R.string.undo),
            duration = SnackbarDuration.Long,
        )
        if (result == SnackbarResult.ActionPerformed) {
            runCatching { repository.io { restoreTrash(entry.id) } }
            repository.changed()
        }
    }
}

/** Select's Delete (#313): the picked items to the trash, "3 items moved to Trash" with Undo. */
fun trashAllWithUndo(
    repository: InkRepository,
    items: List<LibraryItem>,
    snackbar: SnackbarHostState,
    scope: CoroutineScope,
    context: Context,
    onError: () -> Unit,
) {
    if (items.isEmpty()) return
    scope.launch {
        val entries = runCatching { repository.io { items.map { trashItem(it.path) } } }.getOrElse {
            onError()
            repository.changed()
            return@launch
        }
        repository.changed()
        val result = snackbar.showSnackbar(
            message = context.resources.getQuantityString(R.plurals.select_trashed, items.size, items.size),
            actionLabel = context.getString(R.string.undo),
            duration = SnackbarDuration.Long,
        )
        if (result == SnackbarResult.ActionPerformed) {
            runCatching { repository.io { entries.forEach { restoreTrash(it.id) } } }
            repository.changed()
        }
    }
}

/**
 * Move (flow 1): the items into `target`, then "“Physics lab” moved to Biology" or "3 items moved to Biology" with
 * Undo for 10 seconds (Ali 2026-11-26: Undo after trash, unpin or move stays 10 s), which moves them back.
 * Items already in `target` stay. Without a snackbar host the move is silent.
 */
fun moveWithUndo(
    repository: InkRepository,
    items: List<LibraryItem>,
    target: String,
    snackbar: SnackbarHostState?,
    scope: CoroutineScope,
    context: Context,
    onError: () -> Unit,
) {
    val moving = items.filter { it.parent != target }
    if (moving.isEmpty()) return
    scope.launch {
        val moved = mutableListOf<Pair<LibraryItem, LibraryItem>>()
        try {
            repository.io {
                moving.forEach { original -> moved.add(original to moveItem(original.path, target)) }
            }
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            onError()
        } finally {
            repository.changed()
        }
        if (moved.isEmpty()) return@launch
        val host = snackbar ?: return@launch
        val place = isolate(if (target.isEmpty()) context.getString(R.string.collab_my_library) else LibraryPaths.fileName(target))
        val first = moved.first().first
        val message = if (moved.size == 1) {
            context.getString(R.string.toast_moved_to, isolate(if (first.titleHidden) context.getString(R.string.applock_locked_notebook) else first.name), place)
        } else {
            context.resources.getQuantityString(R.plurals.select_moved_to, moved.size, moved.size, place)
        }
        val result = host.showSnackbar(message, actionLabel = context.getString(R.string.undo), duration = SnackbarDuration.Long)
        if (result == SnackbarResult.ActionPerformed) {
            runCatching { repository.io { moved.forEach { (original, item) -> moveItem(item.path, original.parent) } } }.onFailure { onError() }
            repository.changed()
        }
    }
}

/**
 * A library folder (ORG-01, 03, 04): breadcrumb, sort, grid or list, Import and New, and a
 * context menu on every item. "" is All notes.
 */

/**
 * A New picked outside the library screen, made by the library on screen with its usual dialogs
 * ("Notebook", "Note", "Folder", "Whiteboard", "Planner"), or its New menu opened ("Menu"): the
 * FAB menu of the phone's Notes home (#255), which goes to All notes first, and the tablet rail's
 * New (#253), which makes it in the folder on screen.
 */
object LibraryNewRequest {
    var pending by mutableStateOf<String?>(null)
}

@Composable
fun LibraryScreen(
    repository: InkRepository,
    settings: AppSettings,
    folder: String,
    snackbar: SnackbarHostState,
    onOpen: (LibraryItem) -> Unit,
    onFolder: (String) -> Unit,
    modifier: Modifier = Modifier,
    /** Flow 1: Record opens Voice notes. */
    onPlace: (Place) -> Unit = {},
    /** Flow 1: "Set up" in Get started opens sync. */
    onOpenSync: () -> Unit = {},
) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    var view by remember(folder) { mutableStateOf(settings.folderView(folder)) }
    val lumen = settings.lumen.library
    val accessKey = if (lumen) repository.encryptionRevision else null
    // A cached listing may contain names from before a lock or library switch: Lumen keys it by the
    // encryption revision too (bumped by every lock and unlock), so a lock never shows an older list,
    // while a tab switch back to the same folder draws its last list in the first frame.
    val cacheKey = listingCacheKey(folder, view.sort, accessKey)
    var items by remember(repository, repository.librarySwitches, folder, accessKey) {
        mutableStateOf(repository.cachedListing(cacheKey))
    }
    var roots by remember(repository, repository.librarySwitches, folder, accessKey) {
        mutableStateOf(if (lumen) repository.cachedListing("$cacheKey#roots").orEmpty() else emptyList())
    }
    var failed by remember(repository, repository.librarySwitches, folder, accessKey) { mutableStateOf(false) }
    var dialog by remember(repository, repository.librarySwitches, folder, accessKey) { mutableStateOf<FolderDialog?>(null) }
    // All notes: how many folders the library has, so that folders without notes don't read as an empty library.
    var allNotesFolders by remember { mutableStateOf(0) }
    // Lumen (LumenFlags library): the same listing and actions, drawn on the grouped canvas with kind chips. The large
    // title belongs to the place only with the Lumen shell, whose bar no longer carries it.
    val largeTitle = settings.lumen.shell &&
        org.inkstead.app.lumen.shell.LumenShell.ownsTitle(Place.Folder(folder)) { settings.lumen.isOn(it) }
    var kindFilter by remember(folder) { mutableStateOf<org.inkstead.app.lumen.library.LumenKind?>(null) }

    LaunchedEffect(repository, repository.librarySwitches, folder, view, repository.revision, accessKey) {
        // All notes is every note from every folder (flow 1, Ali 2026-11-26); a folder is its own listing.
        suspend fun read() = repository.io {
            val access = if (lumen) shelfAccess() else null
            when {
                folder.isEmpty() && access != null -> access.shelves(view.sort) { listFolder(it, SortOrder.Default) }
                folder.isEmpty() -> LibraryShelves(AllNotes.collect(view.sort) { listFolder(it, SortOrder.Default) })
                else -> {
                    check(access?.allows(folder) != false)
                    val children = listFolder(folder, view.sort)
                    val visible = if (access == null) children else children.filter(access::visible)
                    LibraryShelves(AllNotes.Listing(visible, 0))
                }
            }
        }
        // A read can fail for a moment while the index is attached at start; only a folder
        // that still cannot be read after a few tries shows the error.
        var result = runCatching { read() }
        var attempt = 0
        while (result.isFailure && attempt < LIST_RETRIES) {
            attempt++
            kotlinx.coroutines.delay(LIST_RETRY_MS * attempt)
            result = runCatching { read() }
        }
        result
            .onSuccess {
                items = it.listing.items
                roots = it.roots
                allNotesFolders = it.listing.folders
                failed = false
                if (accessKey == repository.encryptionRevision.takeIf { lumen }) {
                    repository.cacheListing(cacheKey, it.listing.items)
                    if (lumen) repository.cacheListing("$cacheKey#roots", it.roots)
                }
            }
            .onFailure {
                android.util.Log.w("Inkstead", "Listing '$folder' failed", it)
                failed = items == null
            }
    }

    // M9: pinned items stay on top of All notes, in the one grid with their badge (flow 1, Ali 2026-11-26).
    val looks = org.inkstead.app.looks.LocalLooks.current

    fun showError() {
        scope.launch { snackbar.showSnackbar(uiResources.getString(R.string.toast_action_failed)) }
    }

    fun setView(new: FolderView) {
        view = new
        settings.setFolderView(folder, new)
    }

    fun mutate(open: Boolean = false, block: InkLibraryHandle.() -> LibraryItem) {
        scope.launch {
            runCatching { repository.io(block) }
                .onSuccess { created ->
                    repository.changed()
                    if (open) onOpen(created)
                }
                .onFailure { showError() }
        }
    }

    // Flow 11: the first notebook made on this device opens at once as "Untitled notebook", as on
    // the iPad; leaving it with ink and that name says where it went, with Rename. Later
    // notebooks are named first.
    val untitled = stringResource(R.string.untitled_notebook)
    fun newNotebook() {
        if (!FirstNotebook.claimable(settings)) {
            dialog = FolderDialog.NewNotebook
            return
        }
        mutate(open = true) {
            createNotebookIn(folder, untitled).also { FirstNotebook.made(it.path) }
        }
    }
    val leftFirst = FirstNotebook.left
    LaunchedEffect(leftFirst) {
        val path = leftFirst ?: return@LaunchedEffect
        FirstNotebook.left = null
        // Not in this effect, which clearing the request above ends.
        scope.launch {
            // Still under its first name (a rename moves it): say so, and offer the name.
            val item = runCatching { repository.io { listFolder(LibraryPaths.parentOf(path), SortOrder.Default) } }
                .getOrNull()?.firstOrNull { it.path == path } ?: return@launch
            val result = snackbar.showSnackbar(
                uiResources.getString(R.string.first_notebook_saved_as, isolate(LibraryPaths.stem(path))),
                actionLabel = uiResources.getString(R.string.action_rename),
                withDismissAction = true,
                duration = SnackbarDuration.Long,
            )
            if (result == SnackbarResult.ActionPerformed) dialog = FolderDialog.Rename(item)
        }
    }

    // Flow 1: the import sheet; "Show in library" opens the folder the import went into.
    val importFlow = rememberImportFlow(repository, snackbar, onShowFolder = { if (it != folder) onFolder(it) }, onOpenItem = onOpen)
    val startImport = { importFlow.start(folder) }
    // Flow 1, Library A1: the Recent strip on the library's home.
    val history = if (folder.isEmpty()) rememberRecent(repository, RECENT_STRIP).orEmpty() else emptyList()
    val recent = if (!lumen) history else remember(items, history) {
        // Use current metadata, even if history still holds a title from before a rename or lock.
        history.mapNotNull { old -> items?.firstOrNull { it.path == old.path } }
    }
    val clearRecent = rememberClearRecent(repository, snackbar)
    // M8: export and import (SYN-21, SYN-22); null without the core API.
    val exchange = rememberExchange(repository)

    // One set of actions per listing, so rows whose item did not change can skip recomposition. Its keys are
    // the keys of the `dialog` state the lambdas write to.
    val currentOnOpen by rememberUpdatedState(onOpen)
    val actions = remember(repository, repository.librarySwitches, folder, accessKey, exchange, snackbar, scope, context) {
        ItemActions(
            onOpen = { currentOnOpen(it) },
            onRename = { dialog = FolderDialog.Rename(it) },
            onMove = { dialog = FolderDialog.Move(it) },
            onTrash = { item -> trashWithUndo(repository, item, snackbar, scope, context, ::showError) },
            onExport = exchange?.let { ex -> { item, format -> ex.export(item.path, format) } },
        )
    }

    val canvasNew = org.inkstead.app.canvas.rememberNewCanvas()
    val whiteboardTitle = stringResource(R.string.cv_whiteboard_default_title)
    var menuRequests by remember { mutableStateOf(0) }
    // The library on screen makes what New outside it picked (the phone's FAB menu, the rail's New).
    val request = LibraryNewRequest.pending
    LaunchedEffect(request) {
        if (request == null) return@LaunchedEffect
        LibraryNewRequest.pending = null
        when (request) {
            "Notebook" -> newNotebook()
            "Note" -> dialog = FolderDialog.NewNote
            "Folder" -> dialog = FolderDialog.NewFolder
            // The Lumen New menu in the rail or the drawer (LumenNewMenuEntries) imports into the folder on screen.
            "Import" -> startImport()
            "Whiteboard", "Planner" -> canvasNew.pick(org.inkstead.app.canvas.NewCanvasKind.valueOf(request), folder, whiteboardTitle) { block -> mutate(open = true, block = block) }
            else -> menuRequests++
        }
    }
    val fabNew = LocalNewAsFab.current
    // #313: Select, several items at once.
    var selection by remember(repository, repository.librarySwitches, folder, accessKey) { mutableStateOf(LibrarySelection()) }
    val selecting = selection.active
    androidx.activity.compose.BackHandler(enabled = selecting) { selection = LibrarySelection() }
    val inPhoneFrame = LocalNewAsFab.current
    androidx.compose.runtime.DisposableEffect(selecting, inPhoneFrame) {
        if (inPhoneFrame) PhoneBars.selecting = selecting
        onDispose { if (inPhoneFrame) PhoneBars.selecting = false }
    }
    val ink = LocalInkColors.current
    val list = items
    // The kind chips and the filtered list walk the whole listing: only again when it or the filter changes,
    // not on every recomposition of the screen.
    val hasNotebooks = remember(list) { lumen && list?.any { it.kind == ItemKind.Notebook } == true }
    val recorded = if (hasNotebooks) {
        val usage = org.inkstead.app.lumen.library.rememberAudioUsage(repository)
        remember(usage) { usage.mapTo(HashSet()) { it.path } }
    } else emptySet()
    val kinds = remember(list, recorded, lumen) {
        if (lumen && list != null) org.inkstead.app.lumen.library.LumenKind.present(list, recorded) else emptyList()
    }
    val kind = kindFilter?.takeIf { it in kinds }
    // What the grid or list shows: the listing, or its kind in Lumen.
    val shown = remember(list, kind, recorded) {
        if (list != null) org.inkstead.app.lumen.library.LumenKind.filter(list, kind, recorded) else null
    }
    BoxWithConstraints(modifier.fillMaxSize().then(if (lumen) Modifier.background(ink.surfaceGrouped) else Modifier)) {
    val compactWidth = WidthClass.of(maxWidth).isCompact
    val margin = org.inkstead.app.lumen.library.LumenLibraryLook.margin()
    val tabletBar = if (lumen) org.inkstead.app.lumen.library.LocalLibraryBar.current else null
    val hasRecent = folder.isEmpty() && recent.isNotEmpty() && !selecting
    if (tabletBar != null) {
        var moreMenu by remember { mutableStateOf(false) }
        val barActions: @Composable () -> Unit = {
            if (!selecting) {
                InkIconButton(
                    painterResource(R.drawable.ic_lumen_select),
                    stringResource(R.string.select_action),
                    { selection = LibrarySelection(active = true) },
                    modifier = Modifier.testTag("selectButton"),
                )
                Box {
                    InkIconButton(
                        painterResource(R.drawable.ic_lumen_more_vert),
                        stringResource(R.string.more),
                        { moreMenu = true },
                        modifier = Modifier.testTag("libraryMore"),
                    )
                    InkDropdownMenu(expanded = moreMenu, onDismissRequest = { moreMenu = false }) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.import_action)) },
                            leadingIcon = { Icon(painterResource(R.drawable.ic_import), contentDescription = null) },
                            onClick = {
                                moreMenu = false
                                startImport()
                            },
                            modifier = Modifier.testTag("importButton"),
                        )
                        if (hasRecent) {
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.recent_show_all)) },
                                onClick = {
                                    moreMenu = false
                                    onPlace(Place.Recent)
                                },
                                modifier = Modifier.testTag("recentShowAll"),
                            )
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.recent_clear)) },
                                onClick = {
                                    moreMenu = false
                                    clearRecent()
                                },
                                modifier = Modifier.testTag("clearRecent"),
                            )
                        }
                    }
                }
            }
        }
        val latest by androidx.compose.runtime.rememberUpdatedState(barActions)
        androidx.compose.runtime.DisposableEffect(tabletBar) {
            val entry: @Composable () -> Unit = { latest() }
            tabletBar.show(entry)
            onDispose { tabletBar.hide(entry) }
        }
    }
    val inlineTools = largeTitle && folder.isEmpty() && !selecting &&
        (LocalNewInRail.current || fabNew)
    Column(Modifier.fillMaxSize().testTag("library")) {
        if (selecting && lumen) {
            LumenSelectToolbar(
                count = selection.picked.size,
                onSelectAll = { selection = selection.copy(picked = shown.orEmpty().map { it.path }.toSet()) },
                onDone = { selection = LibrarySelection() },
            )
        } else if (selecting) {
            SelectToolbar(
                count = selection.picked.size,
                folderTitle = folderLabel(context, folder),
                compact = compactWidth,
                onSelectAll = { selection = selection.copy(picked = items.orEmpty().map { it.path }.toSet()) },
                onDone = { selection = LibrarySelection() },
            )
        } else FolderToolbar(
            folder = folder,
            view = view,
            onFolder = onFolder,
            onView = ::setView,
            onImport = startImport,
            onSelect = { selection = LibrarySelection(active = true) },
            onNew = { kind ->
                when (kind) {
                    ItemKind.Folder -> dialog = FolderDialog.NewFolder
                    ItemKind.Notebook -> newNotebook()
                    else -> dialog = FolderDialog.NewNote
                }
            },
            onNewCanvas = { kind -> canvasNew.pick(kind, folder, whiteboardTitle) { block -> mutate(open = true, block = block) } },
            menuRequests = menuRequests,
            inlineTools = inlineTools,
            topBarTools = tabletBar != null,
            lumen = lumen,
        )
        if (!lumen) HorizontalDivider(color = LocalInkColors.current.outline)
        // M8: shared items shown in this folder (docs/collaboration.md 2.1).
        org.inkstead.app.collab.MountRows(repository, folder, onOpenItem = onOpen, onFolder = onFolder) { message ->
            scope.launch { snackbar.showSnackbar(message) }
        }
        // Flow 11 / flow 1 `f1_ready`: after the first run, a banner at the top of All notes (Ali, 2026-11-26).
        val readyCard: (@Composable () -> Unit)? = if (folder.isEmpty() && settings.readyCard && list != null && !selecting) {
            if (lumen) {
                {
                    org.inkstead.app.lumen.library.LumenReadyCard(
                        onHide = { settings.updateReadyCard(false) },
                        onImport = startImport,
                        onAddDevice = { SettingsRequests.openPage("add") },
                    )
                }
            } else {
                { LibraryReadyBanner(onHide = { settings.updateReadyCard(false) }) }
            }
        } else {
            null
        }
        // Flow 14 (`f14_library_turn_on_ai_features`, S1): the quiet AI card once the ready card is gone.
        val aiTurnOn = org.inkstead.app.ai.rememberAiTurnOn(repository.library)
        val topCard: (@Composable () -> Unit)? = readyCard
            ?: if (folder.isEmpty() && aiTurnOn.showsCard && list != null && !selecting) {
                {
                    if (lumen) {
                        org.inkstead.app.lumen.ai.LumenTurnOnCard(
                            stringResource(R.string.ai_turn_on_card, org.inkstead.app.ai.thisDevice()),
                            onTurnOn = { aiTurnOn.turnOn(); SettingsRequests.open() },
                            onDismiss = aiTurnOn::notNow,
                            modifier = Modifier,
                        )
                    } else org.inkstead.app.ai.AiTurnOnCard(aiTurnOn)
                }
            } else {
                null
            }
        // The phone's Notes home already lists folders. All notes has its own shelf on the rail and drawer layouts.
        val folderShelf: (@Composable () -> Unit)? = if (lumen && !inPhoneFrame && roots.isNotEmpty() && !selecting) {
            { LumenFolderShelf(roots, onFolder, onNew = { dialog = FolderDialog.NewFolder }) }
        } else null
        val header: @Composable () -> Unit = if (lumen) {
            {
                LumenListHeader(
                    folder = folder,
                    count = list?.size ?: 0,
                    view = view,
                    largeTitle = largeTitle,
                    afterRecent = hasRecent || folderShelf != null,
                    kinds = kinds,
                    kind = kind,
                    onKind = { kindFilter = it },
                    onView = ::setView,
                    margin = margin,
                )
            }
        } else {
            { ListHeader(folder, list?.size ?: 0, view, compactWidth, ::setView) }
        }
        val recentStrip: (@Composable () -> Unit)? = when {
            !hasRecent -> null
            lumen -> {
                {
                    org.inkstead.app.lumen.library.LumenRecentShelf(
                        repository, recent, onOpen,
                        onShowAll = { onPlace(Place.Recent) },
                        onClear = clearRecent,
                        showHeaderActions = tabletBar == null,
                    )
                }
            }
            else -> { { RecentStrip(recent, onOpen, onShowAll = { onPlace(Place.Recent) }, onClear = clearRecent) } }
        }
        // Lumen: the large title is always the list's first item. Recent and the AI card load later; a title that came
        // with them went in above what the list already showed, so the library opened scrolled past its own title.
        val lumenTitle: (@Composable () -> Unit)? = if (largeTitle) {
            {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    org.inkstead.app.lumen.library.LumenLargeTitle(
                        if (folder.isEmpty()) stringResource(R.string.all_notes) else folderLabel(context, folder),
                        pluralStringResource(R.plurals.item_count, list?.size ?: 0, list?.size ?: 0),
                        Modifier.weight(1f),
                    )
                    if (inlineTools && tabletBar == null) {
                        SelectButton { selection = LibrarySelection(active = true) }
                        InkIconButton(painterResource(R.drawable.ic_import), stringResource(R.string.import_action),
                            startImport, modifier = Modifier.testTag("importButton"))
                    }
                }
            }
        } else {
            null
        }
        // An empty folder and an error have no large title of their own: the shell's bar names the place.
        if (largeTitle && (failed || list?.isEmpty() == true)) org.inkstead.app.lumen.shell.LumenNoLargeTitle()
        when {
            failed -> PlaceholderScreen(text = stringResource(R.string.library_error))
            showLibraryProgress(lumen, list, failed) -> LibraryProgress()
            list == null -> Box(Modifier.fillMaxSize())
            // Folders but no notes yet: All notes says so, the library is not new.
            list.isEmpty() && folderShelf != null -> LazyColumn(
                contentPadding = PaddingValues(horizontal = margin, vertical = Spacing.s4),
            ) {
                item { folderShelf() }
                item {
                    org.inkstead.app.lumen.library.LumenEmptyBlock(
                        title = stringResource(R.string.all_notes_empty),
                        icon = R.drawable.ic_note,
                        body = stringResource(R.string.all_notes_empty_line),
                        primary = stringResource(R.string.new_notebook) to { newNotebook() },
                        secondary = stringResource(R.string.import_action) to startImport,
                    )
                }
            }
            list.isEmpty() && folder.isEmpty() && allNotesFolders > 0 && lumen -> org.inkstead.app.lumen.library.LumenEmptyBlock(
                title = stringResource(R.string.all_notes_empty),
                icon = R.drawable.ic_note,
                body = stringResource(R.string.all_notes_empty_line),
                primary = stringResource(R.string.new_notebook) to { newNotebook() },
                secondary = stringResource(R.string.import_action) to startImport,
            )
            list.isEmpty() && folder.isEmpty() && allNotesFolders > 0 -> EmptyState(
                text = stringResource(R.string.all_notes_empty),
                icon = R.drawable.ic_note,
                detail = stringResource(R.string.all_notes_empty_line),
                primary = stringResource(R.string.new_notebook) to { newNotebook() },
                secondary = stringResource(R.string.import_action) to startImport,
            )
            // The first-run checklist stays available while the welcome card is enabled.
            list.isEmpty() && folder.isEmpty() && lumen && !settings.readyCard -> {
                org.inkstead.app.lumen.library.LumenEmptyBlock(
                    title = stringResource(R.string.lumen_lib_empty_title),
                    modifier = Modifier.testTag("emptyLibraryTitle"),
                    icon = R.drawable.ic_note,
                    body = stringResource(R.string.lumen_lib_empty_body),
                    primary = stringResource(R.string.new_notebook) to { newNotebook() },
                    secondary = stringResource(R.string.imp_banner_title) to startImport,
                )
            }
            list.isEmpty() && folder.isEmpty() -> EmptyLibrary(
                checklist = GetStarted(hasNotes = false, syncOrFolder = repository.syncStatus.isOn || repository.inCloudFolder),
                place = libraryPlace(repository.inCloudFolder),
                apps = importFlow.apps,
                onNewNotebook = { newNotebook() },
                onQuickNote = { context.startActivity(org.inkstead.app.capture.QuickCaptureActivity.intent(context, "notebook", "shortcut")) },
                // Flow 1: Record starts a recording in a new voice note.
                onRecord = if (org.inkstead.app.speech.SpeechBridge.support != null) {
                    {
                        org.inkstead.app.speech.VoiceNotesRequest.recordOnOpen = true
                        onPlace(Place.VoiceNotes)
                    }
                } else {
                    null
                },
                onScan = org.inkstead.app.scan.LocalScan.current
                    ?.takeIf { org.inkstead.app.ui.sync.hasCamera(context) }
                    ?.let { scan -> { scan.start(org.inkstead.app.scan.ScanOrigin.Library(folder), null) } },
                onImport = startImport,
                onSetUpSync = onOpenSync,
                top = topCard,
                lumen = lumen,
            )
            // Flow 1 (`f1_folder_empty`): New in this folder opens the New menu.
            list.isEmpty() && lumen -> org.inkstead.app.lumen.library.LumenEmptyBlock(
                title = stringResource(R.string.empty_folder),
                icon = R.drawable.ic_folder,
                body = stringResource(R.string.empty_folder_line),
                primary = stringResource(R.string.new_in_folder) to { menuRequests++ },
                secondary = stringResource(R.string.import_action) to startImport,
                tertiary = stringResource(R.string.move_here) to { dialog = FolderDialog.MoveHere },
            )
            list.isEmpty() -> EmptyState(
                text = stringResource(R.string.empty_folder),
                icon = R.drawable.ic_folder,
                detail = stringResource(R.string.empty_folder_line),
                primary = stringResource(R.string.new_in_folder) to { menuRequests++ },
                secondary = stringResource(R.string.import_action) to startImport,
                tertiary = stringResource(R.string.move_here) to { dialog = FolderDialog.MoveHere },
            )
            lumen && view.layout == FolderLayout.Grid -> LazyVerticalGrid(
                columns = if (compactWidth) GridCells.Fixed(if (LocalDensity.current.fontScale >= 1.3f) 2 else 3) else GridCells.Adaptive(minSize = 140.dp),
                contentPadding = PaddingValues(start = margin, top = Spacing.s2, end = margin, bottom = if (selecting || (fabNew && !compactWidth)) FabClearance else Spacing.s6),
                horizontalArrangement = Arrangement.spacedBy(14.dp),
                verticalArrangement = Arrangement.spacedBy(18.dp),
                modifier = Modifier.fillMaxSize().testTag("libraryGrid"),
            ) {
                if (lumenTitle != null) item(key = "title", span = { GridItemSpan(maxLineSpan) }) { lumenTitle() }
                if (readyCard != null) item(key = "readyCard", span = { GridItemSpan(maxLineSpan) }) { readyCard() }
                if (recentStrip != null) item(key = "recent", span = { GridItemSpan(maxLineSpan) }) { recentStrip() }
                if (folderShelf != null) item(key = "folders", span = { GridItemSpan(maxLineSpan) }) { folderShelf() }
                if (readyCard == null && topCard != null) item(key = "aiCard", span = { GridItemSpan(maxLineSpan) }) { topCard() }
                item(key = "allHeader", span = { GridItemSpan(maxLineSpan) }) { header() }
                items(shown.orEmpty(), key = { it.path }, contentType = { "tile" }) { item ->
                    org.inkstead.app.lumen.library.LumenItemTile(
                        item,
                        actions,
                        onClick = { if (selecting) selection = selection.toggle(item.path) else onOpen(item) },
                        picked = if (selecting) item.path in selection.picked else null,
                        showFolder = folder.isEmpty(),
                    )
                }
            }
            lumen -> LazyColumn(Modifier.fillMaxSize().testTag("libraryList"), contentPadding = PaddingValues(top = Spacing.s2, bottom = if (selecting || (fabNew && !compactWidth)) FabClearance else Spacing.s6)) {
                if (lumenTitle != null) item(key = "title") { Box(Modifier.padding(horizontal = margin)) { lumenTitle() } }
                if (readyCard != null) item(key = "readyCard") { Box(Modifier.padding(horizontal = margin, vertical = Spacing.s2)) { readyCard() } }
                if (recentStrip != null) item(key = "recent") { Box(Modifier.padding(horizontal = margin)) { recentStrip() } }
                if (folderShelf != null) item(key = "folders") { Box(Modifier.padding(horizontal = margin)) { folderShelf() } }
                if (readyCard == null && topCard != null) item(key = "aiCard") { Box(Modifier.padding(horizontal = margin, vertical = Spacing.s2)) { topCard() } }
                item(key = "allHeader") { Box(Modifier.padding(start = margin, end = margin, bottom = Spacing.s3)) { header() } }
                val rows = shown.orEmpty()
                itemsIndexed(rows, key = { _, it -> it.path }, contentType = { _, _ -> "row" }) { i, item ->
                    Box(
                        Modifier
                            .padding(horizontal = margin)
                            .padding(top = if (i == 0) 0.dp else org.inkstead.app.lumen.library.LumenLibraryLook.rowGap)
                            .lumenSegment(i, rows.size),
                    ) {
                        if (selecting) {
                            ItemRow(item, actions, onClick = { selection = selection.toggle(item.path) }, picked = item.path in selection.picked, showFolder = folder.isEmpty(), lumen = true)
                        } else {
                            SwipeToTrash(onTrash = { actions.onTrash(item) }, rowColor = ink.surfaceRaised) {
                                ItemRow(item, actions, onClick = { onOpen(item) }, showFolder = folder.isEmpty(), lumen = true)
                            }
                        }
                    }
                }
            }
            view.layout == FolderLayout.Grid -> LazyVerticalGrid(
                // Flow 1: three columns on a phone (two at large text), 136 dp columns on a tablet.
                columns = if (compactWidth) GridCells.Fixed(if (LocalDensity.current.fontScale >= 1.3f) 2 else 3) else GridCells.Adaptive(minSize = 136.dp),
                contentPadding = PaddingValues(start = Spacing.s4, top = Spacing.s4, end = Spacing.s4, bottom = if (fabNew || selecting) FabClearance else Spacing.s4),
                horizontalArrangement = Arrangement.spacedBy(Spacing.s4),
                verticalArrangement = Arrangement.spacedBy(Spacing.s6),
                modifier = Modifier.fillMaxSize().testTag("libraryGrid"),
            ) {
                if (topCard != null) item(key = "readyCard", span = { GridItemSpan(maxLineSpan) }) { topCard() }
                if (recentStrip != null) item(key = "recent", span = { GridItemSpan(maxLineSpan) }) { recentStrip() }
                item(key = "allHeader", span = { GridItemSpan(maxLineSpan) }) { header() }
                items(list, key = { it.path }) { item ->
                    ItemTile(
                        item,
                        actions,
                        onClick = { if (selecting) selection = selection.toggle(item.path) else onOpen(item) },
                        picked = if (selecting) item.path in selection.picked else null,
                    )
                }
            }
            else -> LazyColumn(Modifier.fillMaxSize().testTag("libraryList"), contentPadding = PaddingValues(bottom = if (fabNew || selecting) FabClearance else 0.dp)) {
                if (topCard != null) item(key = "readyCard") { Box(Modifier.padding(Spacing.s4)) { topCard() } }
                if (recentStrip != null) item(key = "recent") { Box(Modifier.padding(Spacing.s4)) { recentStrip() } }
                item(key = "allHeader") { Box(Modifier.padding(horizontal = Spacing.s4)) { header() } }
                items(list, key = { it.path }) { item ->
                    if (selecting) {
                        ItemRow(item, actions, onClick = { selection = selection.toggle(item.path) }, picked = item.path in selection.picked)
                    } else {
                        SwipeToTrash(onTrash = { actions.onTrash(item) }) {
                            ItemRow(item, actions, onClick = { onOpen(item) })
                        }
                    }
                    HorizontalDivider(color = LocalInkColors.current.outline, modifier = Modifier.padding(start = 56.dp))
                }
            }
        }
    }
    // #312: on the phone New is a FAB with the FAB menu, in the iPad's order (P3 A); More opens
    // the full New menu of the toolbar.
    if (selecting) {
        val picked = items.orEmpty().filter { it.path in selection.picked }
        val any = picked.isNotEmpty()
        val allPinned = any && picked.all { it.pinned }
        val single = picked.singleOrNull()
        SelectionBar(
            listOf(
                SelectAction(R.drawable.ic_folder, stringResource(R.string.select_move), "selectMove", any) { dialog = FolderDialog.MoveMany(picked) },
                SelectAction(
                    if (allPinned) R.drawable.ic_star_filled else R.drawable.ic_star,
                    stringResource(if (allPinned) R.string.select_unpin else R.string.select_pin),
                    "selectPin",
                    any && looks != null,
                ) { picked.filter { it.pinned == allPinned }.forEach { looks?.togglePin(it) } },
                // A folder's color and symbol, a notebook's cover: one item at a time, as in its menu.
                SelectAction(
                    R.drawable.ic_palette,
                    stringResource(R.string.select_color),
                    "selectColor",
                    looks != null && single != null && (single.kind == ItemKind.Folder || single.kind == ItemKind.Notebook),
                ) {
                    val item = single ?: return@SelectAction
                    if (item.kind == ItemKind.Folder) looks?.openColorAndSymbol(item) else looks?.openCover(item)
                },
                SelectAction(
                    R.drawable.ic_share,
                    stringResource(R.string.select_export),
                    "selectExport",
                    exchange != null && picked.any { org.inkstead.app.exchange.ExportFormat.formats(it.kind).isNotEmpty() },
                ) { exchange?.exportAll(picked) },
                SelectAction(R.drawable.ic_trash, stringResource(R.string.select_delete), "selectDelete", any, danger = true) {
                    // Flow 1 (`f1_deleted`): Delete ends Select; Undo is on the snackbar.
                    selection = LibrarySelection()
                    trashAllWithUndo(repository, picked, snackbar, scope, context, ::showError)
                },
            ),
            compact = compactWidth,
            modifier = Modifier.align(Alignment.BottomCenter).then(if (compactWidth && !lumen) Modifier else Modifier.padding(bottom = Spacing.s6)),
            lumen = lumen,
        )
    }
    if (fabNew && !selecting) {
        NewFab(
            buildList {
                add(NewFabItem(R.drawable.ic_notebook, stringResource(R.string.kind_notebook), "new-Notebook") { newNotebook() })
                add(NewFabItem(R.drawable.ic_note, stringResource(R.string.home_new_note), "new-Note") { dialog = FolderDialog.NewNote })
                add(
                    NewFabItem(R.drawable.ic_kb_pen, whiteboardTitle, "new-Whiteboard") {
                        canvasNew.pick(org.inkstead.app.canvas.NewCanvasKind.Whiteboard, folder, whiteboardTitle) { block -> mutate(open = true, block = block) }
                    },
                )
                // Ali, 2026-11-26: Notebook, Note, Whiteboard, Recording, Folder, More; Scan document and Import… under More.
                if (org.inkstead.app.speech.SpeechBridge.support != null) {
                    add(
                        NewFabItem(R.drawable.ic_mic, stringResource(R.string.home_new_recording), "new-Recording") {
                            org.inkstead.app.speech.VoiceNotesRequest.recordOnOpen = true
                            onPlace(Place.VoiceNotes)
                        },
                    )
                }
                add(NewFabItem(R.drawable.ic_folder, stringResource(R.string.kind_folder), "new-Folder") { dialog = FolderDialog.NewFolder })
                add(NewFabItem(R.drawable.ic_more, stringResource(R.string.home_new_more), "new-More") { menuRequests++ })
            },
        )
    }
    }

    exchange?.let { ExchangeDialogs(it) }
    ImportSheet(
        importFlow,
        onExportLibrary = exchange?.let { ex ->
            {
                importFlow.close()
                // The whole library, whatever folder is open: "Export library as .zip" is also how a library moves to
                // another device. A folder has its own Export as .zip.
                ex.export("", org.inkstead.app.exchange.ExportFormat.Zip)
            }
        },
    )
    org.inkstead.app.canvas.NewCanvasDialogs(canvasNew, folder) { block -> mutate(open = true, block = block) }
    when (val d = dialog) {
        null -> Unit
        FolderDialog.NewFolder -> LibraryNameDialog(
            repository = repository,
            parent = folder,
            onDismiss = { dialog = null },
            onError = ::showError,
        ) { created ->
            dialog = null
            onOpen(created)
        }
        FolderDialog.NewNote -> NameDialog(
            title = stringResource(R.string.new_note),
            initial = stringResource(R.string.new_note_name),
            confirmLabel = stringResource(R.string.create),
            onDismiss = { dialog = null },
            placeholder = stringResource(R.string.name_placeholder_note),
        ) { name ->
            dialog = null
            // A folder with a default template starts its notes from it (MD-11 step 7).
            val kb = org.inkstead.app.knowledge.KnowledgeSettings.forApp(context)
            if (!org.inkstead.app.knowledge.KnowledgeNewFlow.newNoteFromDefault(kb, folder, name)) {
                mutate(open = true) { createNote(folder, name) }
            }
        }
        FolderDialog.NewNotebook -> NameDialog(
            title = stringResource(R.string.new_notebook),
            initial = stringResource(R.string.first_notebook_title),
            confirmLabel = stringResource(R.string.create),
            onDismiss = { dialog = null },
            placeholder = stringResource(R.string.name_placeholder_notebook),
        ) { name ->
            dialog = null
            mutate(open = true) { createNotebookIn(folder, name) }
        }
        is FolderDialog.Rename -> LibraryNameDialog(
            repository = repository,
            parent = d.item.parent,
            onDismiss = { dialog = null },
            onError = ::showError,
            item = d.item,
        ) { dialog = null }
        is FolderDialog.Move -> MoveDialog(repository, d.item, onDismiss = { dialog = null }) { target ->
            dialog = null
            moveWithUndo(repository, listOf(d.item), target, snackbar, scope, context, ::showError)
        }
        is FolderDialog.MoveMany -> MoveDialog(repository, d.items, onDismiss = { dialog = null }) { target ->
            dialog = null
            selection = LibrarySelection()
            moveWithUndo(repository, d.items, target, snackbar, scope, context, ::showError)
        }
        FolderDialog.MoveHere -> MoveHereDialog(repository, folder, onDismiss = { dialog = null }) { picked ->
            dialog = null
            moveWithUndo(repository, picked, folder, snackbar, scope, context, ::showError)
        }
    }
}

/** Swipe a list row towards the start to move it to the trash (ORG-05). */
@Composable
@OptIn(ExperimentalMaterial3Api::class)
fun SwipeToTrash(onTrash: () -> Unit, rowColor: androidx.compose.ui.graphics.Color? = null, content: @Composable () -> Unit) {
    val state = rememberSwipeToDismissBoxState()
    LaunchedEffect(state.currentValue) {
        if (state.currentValue == SwipeToDismissBoxValue.EndToStart) {
            onTrash()
            state.snapTo(SwipeToDismissBoxValue.Settled)
        }
    }
    val ink = LocalInkColors.current
    SwipeToDismissBox(
        state = state,
        enableDismissFromStartToEnd = false,
        backgroundContent = {
            Box(
                contentAlignment = Alignment.CenterEnd,
                modifier = Modifier
                    .fillMaxSize()
                    .background(ink.dangerContainer)
                    .padding(horizontal = Spacing.s6),
            ) {
                Icon(
                    painterResource(R.drawable.ic_trash),
                    contentDescription = stringResource(R.string.action_trash),
                    tint = ink.danger,
                    // Grows once letting go would move the row to the trash (design/motion.md).
                    modifier = Modifier.inkSwipeIcon(state.targetValue == SwipeToDismissBoxValue.EndToStart),
                )
            }
        },
    ) {
        Box(Modifier.background(rowColor ?: ink.surface)) { content() }
    }
}

@Composable
private fun FolderToolbar(
    folder: String,
    view: FolderView,
    onFolder: (String) -> Unit,
    onView: (FolderView) -> Unit,
    onImport: () -> Unit,
    onNew: (ItemKind) -> Unit,
    onNewCanvas: (org.inkstead.app.canvas.NewCanvasKind) -> Unit = {},
    /** Counts up when the Notes home's FAB menu asked for this menu (More). */
    menuRequests: Int = 0,
    inlineTools: Boolean = false,
    /** Tablet Lumen hosts Select and More (Import) in the shell top bar. */
    topBarTools: Boolean = false,
    /** #313: starts Select. */
    onSelect: () -> Unit = {},
    /** Lumen (LumenFlags library): Grid or list and the sort sit over the items; the New menu in the board's order. */
    lumen: Boolean = false,
) {
    val ink = LocalInkColors.current
    var newMenu by remember { mutableStateOf(false) }
    LaunchedEffect(menuRequests) { if (menuRequests > 0) newMenu = true }
    // More can open the New menu even when the scrolling title has left the viewport.
    if (inlineTools) {
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.TopEnd) {
            InkDropdownMenu(expanded = newMenu, onDismissRequest = { newMenu = false }) {
                LumenNewMenuEntries(folder, onDone = { newMenu = false }, onNew = onNew, onNewCanvas = onNewCanvas, onImport = onImport)
            }
        }
        return
    }
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        // On phones Import and New lose their labels and grid or list is one button, so the
        // breadcrumb keeps some room.
        val compact = WidthClass.of(maxWidth).isCompact
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(if (compact) 0.dp else Spacing.s2),
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 52.dp)
                .padding(horizontal = Spacing.s2, vertical = Spacing.s1),
        ) {
            // Lumen: All notes has no trail (the title says where you are); a folder keeps its path.
            if (lumen && folder.isEmpty()) Box(Modifier.weight(1f)) else Breadcrumb(folder, onFolder, Modifier.weight(1f))
            if (lumen && !topBarTools) {
                SelectButton(onSelect)
                InkIconButton(painterResource(R.drawable.ic_import), stringResource(R.string.import_action), onImport, modifier = Modifier.testTag("importButton"))
            } else if (!lumen && compact) {
                val nextLayout = if (view.layout == FolderLayout.Grid) FolderLayout.List else FolderLayout.Grid
                InkIconButton(painterResource(if (view.layout == FolderLayout.Grid) R.drawable.ic_list else R.drawable.ic_grid), stringResource(if (nextLayout == FolderLayout.List) R.string.view_as_list else R.string.view_as_grid), { onView(view.copy(layout = nextLayout)) }, modifier = Modifier.testTag("viewToggle"))
                InkIconButton(painterResource(R.drawable.ic_import), stringResource(R.string.import_action), onImport, modifier = Modifier.testTag("importButton"))
                SelectButton(onSelect)
            } else if (!lumen) {
                LayoutSwitch(view.layout) { onView(view.copy(layout = it)) }
                SelectButton(onSelect)
                InkButton(stringResource(R.string.import_action), onImport, style = InkButtonStyle.Secondary, icon = painterResource(R.drawable.ic_import), modifier = Modifier.heightIn(min = 44.dp).testTag("importButton"))
            }
            Box {
                if (LocalNewInRail.current || LocalNewAsFab.current) {
                    // #253, #312: New is the rail's extended FAB or the phone's FAB (P3); the menu stays for "More".
                } else if (compact) {
                    InkIconButton(painterResource(R.drawable.ic_plus), stringResource(R.string.new_action), { newMenu = true }, modifier = Modifier.testTag("newButton"), tint = ink.accent)
                } else {
                    InkButton(stringResource(R.string.new_action), { newMenu = true }, icon = painterResource(R.drawable.ic_plus), modifier = Modifier.heightIn(min = 44.dp).testTag("newButton"))
                }
                InkDropdownMenu(expanded = newMenu, onDismissRequest = { newMenu = false }) {
                    if (lumen) {
                        LumenNewMenuEntries(folder, onDone = { newMenu = false }, onNew = onNew, onNewCanvas = onNewCanvas, onImport = onImport)
                    } else {
                        listOf(
                            Triple(ItemKind.Notebook, R.string.kind_notebook, R.drawable.ic_notebook),
                            Triple(ItemKind.Note, R.string.home_new_note, R.drawable.ic_note),
                            Triple(ItemKind.Folder, R.string.kind_folder, R.drawable.ic_folder),
                        ).forEach { (kind, label, icon) ->
                            DropdownMenuItem(
                                text = { Text(stringResource(label)) },
                                leadingIcon = { Icon(painterResource(icon), contentDescription = null) },
                                onClick = {
                                    newMenu = false
                                    onNew(kind)
                                },
                                modifier = Modifier.testTag("new-${kind.name}"),
                            )
                        }
                        // Flow 10: scan paper into this folder.
                        org.inkstead.app.scan.LocalScan.current?.let { scan ->
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.home_new_scan)) },
                                leadingIcon = { Icon(painterResource(R.drawable.ic_scan), contentDescription = null) },
                                onClick = {
                                    newMenu = false
                                    scan.start(org.inkstead.app.scan.ScanOrigin.Library(folder), null)
                                },
                                modifier = Modifier.testTag("new-Scan"),
                            )
                        }
                        // Flow 1: Import… in New (on a phone it sits under More, Ali 2026-11-26).
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.lib_new_import)) },
                            leadingIcon = { Icon(painterResource(R.drawable.ic_import), contentDescription = null) },
                            onClick = {
                                newMenu = false
                                onImport()
                            },
                            modifier = Modifier.testTag("new-Import"),
                        )
                        // DOC-16 (f4-m12 "Save a web page"): New › Web page asks how to keep it.
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.web_new_page)) },
                            leadingIcon = { Icon(painterResource(R.drawable.ic_globe), contentDescription = null) },
                            onClick = {
                                newMenu = false
                                org.inkstead.app.document.WebPageAsk.open()
                            },
                            modifier = Modifier.testTag("new-WebPage"),
                        )
                        // M6: checklist, note from a template, database view.
                        org.inkstead.app.knowledge.KnowledgeNewMenuEntries(folder) { newMenu = false }
                        org.inkstead.app.canvas.NewCanvasMenuItems { kind ->
                            newMenu = false
                            onNewCanvas(kind)
                        }
                    }
                }
            }
        }
    }
}

/**
 * The New menu in Lumen (board Library, FAB menu): what makes a page first (Notebook, Note, the canvases), then Scan
 * and Folder, then what brings something in (Import…, Web page) and the knowledge entries. Only what the app has; the
 * same tags as the other menu. The Lumen shell's New in the rail and the drawer opens this same menu (RailNewButton).
 */
@Composable
internal fun LumenNewMenuEntries(
    folder: String,
    onDone: () -> Unit,
    onNew: (ItemKind) -> Unit,
    onNewCanvas: (org.inkstead.app.canvas.NewCanvasKind) -> Unit,
    onImport: () -> Unit,
) {
    val entry: @Composable (Int, Int, String, () -> Unit) -> Unit = { label, icon, tag, action ->
        DropdownMenuItem(
            text = { Text(stringResource(label)) },
            leadingIcon = { Icon(painterResource(icon), contentDescription = null) },
            onClick = {
                onDone()
                action()
            },
            modifier = Modifier.testTag(tag),
        )
    }
    entry(R.string.kind_notebook, R.drawable.ic_notebook, "new-Notebook") { onNew(ItemKind.Notebook) }
    entry(R.string.home_new_note, R.drawable.ic_note, "new-Note") { onNew(ItemKind.Note) }
    org.inkstead.app.canvas.NewCanvasMenuItems { kind ->
        onDone()
        onNewCanvas(kind)
    }
    org.inkstead.app.scan.LocalScan.current?.let { scan ->
        entry(R.string.home_new_scan, R.drawable.ic_scan, "new-Scan") { scan.start(org.inkstead.app.scan.ScanOrigin.Library(folder), null) }
    }
    entry(R.string.kind_folder, R.drawable.ic_folder, "new-Folder") { onNew(ItemKind.Folder) }
    HorizontalDivider(color = LocalInkColors.current.outline)
    entry(R.string.lib_new_import, R.drawable.ic_import, "new-Import", onImport)
    entry(R.string.web_new_page, R.drawable.ic_globe, "new-WebPage") { org.inkstead.app.document.WebPageAsk.open() }
    org.inkstead.app.knowledge.KnowledgeNewMenuEntries(folder, onDone)
}

/**
 * Over the items in Lumen: the large title where the place carries it, "Everything else" under Recent (else the count),
 * the sort as an icon with its menu and the grid-or-list switch, then the kind chips.
 */
@Composable
private fun LumenListHeader(
    folder: String,
    count: Int,
    view: FolderView,
    largeTitle: Boolean,
    afterRecent: Boolean,
    kinds: List<org.inkstead.app.lumen.library.LumenKind>,
    kind: org.inkstead.app.lumen.library.LumenKind?,
    onKind: (org.inkstead.app.lumen.library.LumenKind?) -> Unit,
    onView: (FolderView) -> Unit,
    margin: androidx.compose.ui.unit.Dp = 0.dp,
) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    var menu by remember { mutableStateOf(false) }
    val countText = pluralStringResource(R.plurals.item_count, count, count)
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        val title = when {
            afterRecent -> stringResource(R.string.lumen_lib_everything_else)
            largeTitle -> null
            else -> countText
        }
        org.inkstead.app.lumen.library.LumenSectionTitle(title, tag = "shownHeader") {
            val sortLabel = stringResource(
                when (view.sort.field) {
                    SortField.Modified -> R.string.lib_sort_last_edited
                    SortField.Name -> R.string.sort_name
                    SortField.Created -> R.string.sort_created
                    SortField.Size -> R.string.sort_size
                    SortField.Kind -> R.string.sort_kind
                },
            )
            Box {
                InkIconButton(painterResource(R.drawable.ic_sort), stringResource(R.string.lib_sort_by, sortLabel), { menu = true }, modifier = Modifier.testTag("sortButton"), tint = ink.onSurface)
                SortMenu(view, menu, onDismiss = { menu = false }, onView = onView)
            }
            val next = if (view.layout == FolderLayout.Grid) FolderLayout.List else FolderLayout.Grid
            InkIconButton(
                painterResource(if (next == FolderLayout.List) R.drawable.ic_list else R.drawable.ic_grid),
                stringResource(if (next == FolderLayout.List) R.string.view_as_list else R.string.view_as_grid),
                { onView(view.copy(layout = next)) },
                modifier = Modifier.testTag("viewToggle"),
                tint = ink.onSurface,
            )
        }
        org.inkstead.app.lumen.library.LumenKindChips(kinds, kind, onKind, pageMargin = margin, bleed = margin)
    }
}

/** Grid or list as one control with two parts (Library A1); the chosen part is raised. */
@Composable
private fun LayoutSwitch(layout: FolderLayout, onLayout: (FolderLayout) -> Unit) {
    val ink = LocalInkColors.current
    Row(
        Modifier
            .background(ink.surfaceSunken, RoundedCornerShape(12.dp))
            .padding(3.dp)
            .selectableGroup()
            .testTag("viewToggle"),
    ) {
        listOf(
            Triple(FolderLayout.Grid, R.drawable.ic_grid, R.string.view_as_grid),
            Triple(FolderLayout.List, R.drawable.ic_list, R.string.view_as_list),
        ).forEach { (option, icon, label) ->
            val on = layout == option
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(width = 44.dp, height = 38.dp)
                    .background(if (on) ink.surfaceRaised else androidx.compose.ui.graphics.Color.Transparent, RoundedCornerShape(9.dp))
                    // Phase 5 (M3 sizes, 5.5): the accent edge carries the chosen layout.
                    .then(if (on) Modifier.border(1.5.dp, org.inkstead.inkdesign.SegmentedControlTokens.pill(ink), RoundedCornerShape(9.dp)) else Modifier)
                    .selectable(selected = on, role = Role.RadioButton, onClick = { onLayout(option) })
                    .testTag("layout-${option.name}"),
            ) {
                Icon(painterResource(icon), contentDescription = stringResource(label), tint = if (on) ink.onSurface else ink.onSurfaceMuted, modifier = Modifier.size(20.dp))
            }
        }
    }
}

/**
 * Over the items: on a phone "24 items", on a tablet "All notes" or "Items" with the count; then the sort as a text
 * menu ("Date edited ⌄"), which also holds Grid or List (flow 1).
 */
@Composable
private fun ListHeader(folder: String, count: Int, view: FolderView, compact: Boolean, onView: (FolderView) -> Unit) {
    val ink = LocalInkColors.current
    var menu by remember { mutableStateOf(false) }
    val sortLabel = stringResource(
        when (view.sort.field) {
            SortField.Modified -> R.string.lib_sort_last_edited
            SortField.Name -> R.string.sort_name
            SortField.Created -> R.string.sort_created
            SortField.Size -> R.string.sort_size
            SortField.Kind -> R.string.sort_kind
        },
    )
    val sortDescription = stringResource(R.string.lib_sort_by, sortLabel)
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(top = Spacing.s1)) {
        if (compact) {
            Text(
                pluralStringResource(R.plurals.item_count, count, count),
                style = MaterialTheme.typography.titleSmall,
                color = ink.onSurfaceMuted,
                modifier = Modifier.weight(1f).semantics { heading() }.testTag("shownHeader"),
            )
        } else {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier.weight(1f).semantics(mergeDescendants = true) { heading() }.testTag("shownHeader"),
            ) {
                Text(
                    stringResource(if (folder.isEmpty()) R.string.all_notes else R.string.lib_items_header),
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                    color = ink.onSurface,
                )
                Text(count.toString(), style = MaterialTheme.typography.titleMedium, color = ink.onSurfaceMuted)
            }
        }
        Box {
            org.inkstead.inkdesign.InkButton(onClick = { menu = true }, style = org.inkstead.inkdesign.InkButtonStyle.Quiet, modifier = Modifier.semantics { contentDescription = sortDescription }.testTag("sortButton")) {
                Text(sortLabel, color = ink.accent, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium)
                Icon(painterResource(R.drawable.ic_chevron_down), contentDescription = null, tint = ink.accent, modifier = Modifier.padding(start = Spacing.s1).size(14.dp))
            }
            SortMenu(view, menu, onDismiss = { menu = false }, onView = onView)
        }
    }
}

/** Library A1's Recent strip: cards with the cover, the title and when, side by side. */
@Composable
private fun RecentStrip(items: List<LibraryItem>, onOpen: (LibraryItem) -> Unit, onShowAll: () -> Unit, onClear: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.testTag("recentStrip")) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), itemVerticalAlignment = Alignment.CenterVertically) {
            Text(
                stringResource(R.string.recent),
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.SemiBold,
                color = ink.onSurface,
                modifier = Modifier.padding(end = Spacing.s2).semantics { heading() },
            )
            // Library A1: "Show all" opens Recent.
            InkButton(stringResource(R.string.recent_show_all), onShowAll, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("recentShowAll"))
            ClearRecentButton(onClear)
        }
        // Recent shelf (design/motion.md): flings, then settles on a card.
        val shelf = rememberLazyListState()
        LazyRow(
            state = shelf,
            flingBehavior = org.inkstead.app.design.inkShelfFling(shelf),
            horizontalArrangement = Arrangement.spacedBy(Spacing.s4),
            contentPadding = PaddingValues(bottom = 6.dp),
        ) {
            items(items, key = { "recent\u0000" + it.path }) { item ->
                val name = shownName(item)
                val now = System.currentTimeMillis()
                val whenText = if (item.modifiedMs > 0) {
                    org.inkstead.app.ui.sync.relativeTime(item.modifiedMs, now)
                } else {
                    ""
                }
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                    modifier = inkShelfItem()
                        .width(236.dp)
                        .clip(RoundedCornerShape(14.dp))
                        .border(1.dp, ink.outline, RoundedCornerShape(14.dp))
                        .background(ink.surfaceRaised)
                        .clickable(role = Role.Button, onClickLabel = stringResource(R.string.lib_open, name)) { onOpen(item) }
                        .padding(10.dp)
                        .testTag("recent-${item.name}"),
                ) {
                    MiniCover(item, Modifier.size(width = 44.dp, height = 58.dp))
                    Column(Modifier.weight(1f, fill = false), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(name, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        // "10 min ago · Physics" (Library A1).
                        Text(
                            listOf(whenText, folderLabel(context, item.parent)).filter { it.isNotEmpty() }.joinToString(" · "),
                            style = MaterialTheme.typography.bodySmall,
                            color = ink.onSurfaceMuted,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }
        }
    }
}

/** All notes › School › Lab notes. Each part opens that folder. */
@Composable
private fun Breadcrumb(folder: String, onFolder: (String) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val parts = LibraryPaths.ancestry(folder)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .horizontalScroll(rememberScrollState(), reverseScrolling = true)
            .testTag("breadcrumb"),
    ) {
        parts.forEachIndexed { i, path ->
            val last = i == parts.lastIndex
            if (i > 0) {
                Icon(
                    painterResource(R.drawable.ic_chevron_right),
                    contentDescription = null,
                    tint = ink.onSurfaceMuted,
                    modifier = Modifier.padding(horizontal = 2.dp),
                )
            }
            org.inkstead.inkdesign.InkButton(onClick = { onFolder(path) }, style = org.inkstead.inkdesign.InkButtonStyle.Quiet, enabled = !last) {
                Text(
                    folderLabel(context, path),
                    style = if (last) MaterialTheme.typography.titleMedium else MaterialTheme.typography.bodyLarge,
                    color = if (last) ink.onSurface else ink.onSurfaceMuted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

/**
 * Flow 1's sort menu (`f1_sort_menu`): "Sort by", the field, the direction in the field's own words (Newest first
 * for dates, A to Z for names), Folders first, then Grid or List.
 */
@Composable
private fun SortMenu(view: FolderView, expanded: Boolean, onDismiss: () -> Unit, onView: (FolderView) -> Unit) {
    val ink = LocalInkColors.current
    val check: @Composable (Boolean) -> Unit = { on -> if (on) Icon(painterResource(R.drawable.ic_check), contentDescription = null) }
    InkDropdownMenu(expanded = expanded, onDismissRequest = onDismiss, modifier = Modifier.testTag("sortMenu")) {
        Text(
            stringResource(R.string.sort_heading),
            style = MaterialTheme.typography.labelLarge,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2).semantics { heading() },
        )
        listOf(
            SortField.Name to R.string.sort_name,
            SortField.Modified to R.string.sort_modified,
            SortField.Created to R.string.sort_created,
            SortField.Size to R.string.sort_size,
            SortField.Kind to R.string.sort_kind,
        ).forEach { (field, label) ->
            DropdownMenuItem(
                text = { Text(stringResource(label)) },
                trailingIcon = { check(view.sort.field == field) },
                onClick = { onView(view.copy(sort = view.sort.copy(field = field))) },
                modifier = Modifier.testTag("sort-${field.name}"),
            )
        }
        HorizontalDivider()
        // Descending first where it reads "Newest first" or "Largest first".
        val (firstLabel, secondLabel) = when (view.sort.field) {
            SortField.Modified, SortField.Created -> R.string.sort_newest_first to R.string.sort_oldest_first
            SortField.Size -> R.string.sort_largest_first to R.string.sort_smallest_first
            SortField.Name, SortField.Kind -> R.string.sort_a_to_z to R.string.sort_z_to_a
        }
        val firstAscending = view.sort.field == SortField.Name || view.sort.field == SortField.Kind
        DropdownMenuItem(
            text = { Text(stringResource(firstLabel)) },
            trailingIcon = { check(view.sort.ascending == firstAscending) },
            onClick = { onView(view.copy(sort = view.sort.copy(ascending = firstAscending))) },
            modifier = Modifier.testTag("sortDirectionFirst"),
        )
        DropdownMenuItem(
            text = { Text(stringResource(secondLabel)) },
            trailingIcon = { check(view.sort.ascending != firstAscending) },
            onClick = { onView(view.copy(sort = view.sort.copy(ascending = !firstAscending))) },
            modifier = Modifier.testTag("sortDirectionSecond"),
        )
        HorizontalDivider()
        DropdownMenuItem(
            text = { Text(stringResource(R.string.sort_folders_first)) },
            trailingIcon = { check(view.sort.foldersFirst) },
            onClick = { onView(view.copy(sort = view.sort.copy(foldersFirst = !view.sort.foldersFirst))) },
        )
        HorizontalDivider()
        listOf(FolderLayout.Grid to R.string.view_grid, FolderLayout.List to R.string.view_list).forEach { (layout, label) ->
            DropdownMenuItem(
                text = { Text(stringResource(label)) },
                trailingIcon = { check(view.layout == layout) },
                onClick = { onView(view.copy(layout = layout)) },
                modifier = Modifier.testTag("sortLayout-${layout.name}"),
            )
        }
    }
}

/** Library A1: four cards on the Recent strip (two show at once in portrait and on a phone). */
private const val RECENT_STRIP = 4
private const val LIST_RETRIES = 3
private const val LIST_RETRY_MS = 300L

private fun listingKey(folder: String, sort: Any): String = "$folder\u0000$sort"

/**
 * The key of a folder's cached listing. With Lumen [accessKey] is the encryption revision, which every lock and unlock
 * bumps, so a listing read before a lock is never drawn after it; the legacy key stays as it was.
 */
internal fun listingCacheKey(folder: String, sort: Any, accessKey: Int?): String =
    listingKey(folder, sort) + (accessKey?.let { "#lock$it" } ?: "")

internal fun showLibraryProgress(lumen: Boolean, items: List<LibraryItem>?, failed: Boolean) =
    lumen && items == null && !failed

@Composable
internal fun LibraryProgress() {
    Box(Modifier.fillMaxSize().padding(Spacing.s6), contentAlignment = Alignment.Center) {
        org.inkstead.inkdesign.InkProgress(stringResource(R.string.library_loading), null, Modifier.testTag("libraryReading"))
    }
}
