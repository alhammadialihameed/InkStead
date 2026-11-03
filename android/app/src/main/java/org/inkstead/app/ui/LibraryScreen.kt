// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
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
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberSwipeToDismissBoxState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.canvas.pick
import org.inkstead.app.core.DocumentBridge
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.inkSwipeIcon
import org.inkstead.app.document.DocFiles
import org.inkstead.app.document.OfficeImport
import org.inkstead.app.document.OfficeOutcome
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.FolderLayout
import org.inkstead.app.library.FolderView
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.NotebookFiles
import org.inkstead.app.library.NotebookImportBridge
import org.inkstead.app.library.NotebookImportReport
import org.inkstead.app.library.SortField
import java.io.File

/** The pending dialog of the folder screen. */
private sealed interface FolderDialog {
    data object NewFolder : FolderDialog
    data object NewNote : FolderDialog
    data object NewNotebook : FolderDialog
    data class Rename(val item: LibraryItem) : FolderDialog
    data class Move(val item: LibraryItem) : FolderDialog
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

/**
 * A library folder (ORG-01, 03, 04): breadcrumb, sort, grid or list, Import and New, and a
 * context menu on every item. "" is All notes.
 */
@Composable
fun LibraryScreen(
    repository: InkRepository,
    settings: AppSettings,
    folder: String,
    snackbar: SnackbarHostState,
    onOpen: (LibraryItem) -> Unit,
    onFolder: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var view by remember(folder) { mutableStateOf(settings.folderView(folder)) }
    var items by remember(folder) { mutableStateOf(repository.cachedListing(listingKey(folder, view.sort))) }
    var failed by remember(folder) { mutableStateOf(false) }
    var dialog by remember { mutableStateOf<FolderDialog?>(null) }

    LaunchedEffect(folder, view, repository.revision) {
        // A read can fail for a moment while the index is attached at start; only a folder
        // that still cannot be read after a few tries shows the error.
        var result = runCatching { repository.io { listFolder(folder, view.sort) } }
        var attempt = 0
        while (result.isFailure && attempt < LIST_RETRIES) {
            attempt++
            kotlinx.coroutines.delay(LIST_RETRY_MS * attempt)
            result = runCatching { repository.io { listFolder(folder, view.sort) } }
        }
        result
            .onSuccess {
                items = it
                failed = false
                repository.cacheListing(listingKey(folder, view.sort), it)
            }
            .onFailure {
                android.util.Log.w("Inkstead", "Listing '$folder' failed", it)
                failed = items == null
            }
    }

    // M9: the pinned items above everything else on the library's home (All notes).
    val looks = org.inkstead.app.looks.LocalLooks.current
    var pinned by remember { mutableStateOf<List<LibraryItem>>(emptyList()) }
    if (folder.isEmpty() && looks != null) {
        LaunchedEffect(repository.revision, repository.ready) {
            pinned = withContext(Dispatchers.IO) { runCatching { looks.service()?.pinnedItems() }.getOrNull() } ?: emptyList()
        }
    }
    val pinnedShown = if (folder.isEmpty()) pinned else emptyList()

    fun showError() {
        scope.launch { snackbar.showSnackbar(context.getString(R.string.toast_action_failed)) }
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

    // What came of a Goodnotes or Notability import (M8), shown once.
    var notebookSummary by remember { mutableStateOf<String?>(null) }
    // Office files that could not be converted to PDF (DOC-11), shown once.
    var officeSummary by remember { mutableStateOf<String?>(null) }
    val importer = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isEmpty()) return@rememberLauncherForActivityResult
        scope.launch {
            val reports = mutableListOf<NotebookImportReport>()
            val office = mutableListOf<OfficeOutcome>()
            val imported = withContext(Dispatchers.IO) {
                uris.count { uri ->
                    runCatching { importUri(context, repository, uri, folder, { reports += it }, { office += it }) }.isSuccess
                }
            }
            repository.changed()
            if (reports.isNotEmpty()) {
                notebookSummary = reports.joinToString("\n\n") { NotebookFiles.summary(context.resources, it) }
            }
            if (office.any { it is OfficeOutcome.Failed }) {
                officeSummary = OfficeImport.summary(context.resources, office)
            }
            val text = if (imported == uris.size && office.isNotEmpty() && office.none { it is OfficeOutcome.Failed }) {
                context.getString(R.string.office_converted)
            } else if (imported == uris.size) {
                context.resources.getQuantityString(R.plurals.toast_imported, imported, imported)
            } else {
                context.getString(R.string.toast_import_failed, uris.size - imported)
            }
            snackbar.showSnackbar(text)
        }
    }
    val startImport = { importer.launch(IMPORT_TYPES) }
    // M8: export and import (SYN-21, SYN-22); null without the core API.
    val exchange = rememberExchange(repository, snackbar)

    val actions = ItemActions(
        onOpen = onOpen,
        onRename = { dialog = FolderDialog.Rename(it) },
        onMove = { dialog = FolderDialog.Move(it) },
        onTrash = { item -> trashWithUndo(repository, item, snackbar, scope, context, ::showError) },
        onExport = exchange?.let { ex -> { item, format -> ex.export(item.path, format) } },
    )

    val canvasNew = org.inkstead.app.canvas.rememberNewCanvas()
    val whiteboardTitle = stringResource(R.string.cv_whiteboard_default_title)
    Column(modifier.fillMaxSize().testTag("library")) {
        FolderToolbar(
            folder = folder,
            view = view,
            onFolder = onFolder,
            onView = ::setView,
            onImport = startImport,
            onImportPdf = { importer.launch(arrayOf("application/pdf")) },
            exchange = exchange,
            onNew = { kind ->
                dialog = when (kind) {
                    ItemKind.Folder -> FolderDialog.NewFolder
                    ItemKind.Notebook -> FolderDialog.NewNotebook
                    else -> FolderDialog.NewNote
                }
            },
            onNewCanvas = { kind -> canvasNew.pick(kind, folder, whiteboardTitle) { block -> mutate(open = true, block = block) } },
        )
        HorizontalDivider(color = LocalInkColors.current.outline)
        // M8: shared items shown in this folder (docs/collaboration.md 2.1).
        org.inkstead.app.collab.MountRows(repository, folder, onOpenItem = onOpen, onFolder = onFolder) { message ->
            scope.launch { snackbar.showSnackbar(message) }
        }
        val list = items
        // Flow 11: after the first run, under the library's notebooks.
        val readyCard: (@Composable () -> Unit)? = if (folder.isEmpty() && settings.readyCard && list != null) {
            {
                val sample = settings.sampleFolder?.let { name -> list.firstOrNull { it.path == name } }
                LibraryReadyCard(
                    sample = sample,
                    onOpenSample = onOpen,
                    onNewNotebook = { dialog = FolderDialog.NewNotebook },
                    onDeleteSample = { actions.onTrash(it) },
                    onHide = { settings.updateReadyCard(false) },
                )
            }
        } else {
            null
        }
        if (list != null && list.isEmpty() && readyCard != null) {
            Box(Modifier.padding(Spacing.s4)) { readyCard() }
        }
        when {
            failed -> PlaceholderScreen(text = stringResource(R.string.library_error))
            list == null -> Box(Modifier.fillMaxSize())
            list.isEmpty() && folder.isEmpty() -> EmptyState(
                text = stringResource(R.string.empty_library),
                icon = R.drawable.ic_notebook,
                primary = stringResource(R.string.new_notebook) to { dialog = FolderDialog.NewNotebook },
                secondary = stringResource(R.string.import_action) to startImport,
            )
            list.isEmpty() -> EmptyState(
                text = stringResource(R.string.empty_folder),
                icon = R.drawable.ic_folder,
                primary = stringResource(R.string.new_notebook) to { dialog = FolderDialog.NewNotebook },
                secondary = stringResource(R.string.import_action) to startImport,
            )
            view.layout == FolderLayout.Grid -> LazyVerticalGrid(
                columns = GridCells.Adaptive(minSize = 150.dp),
                contentPadding = PaddingValues(Spacing.s4),
                horizontalArrangement = Arrangement.spacedBy(Spacing.s4),
                verticalArrangement = Arrangement.spacedBy(Spacing.s6),
                modifier = Modifier.fillMaxSize().testTag("libraryGrid"),
            ) {
                if (pinnedShown.isNotEmpty()) {
                    item(key = "pinnedHeader", span = { GridItemSpan(maxLineSpan) }) { HomeSectionHeader(stringResource(R.string.looks_pinned)) }
                    items(pinnedShown, key = { "pinned\u0000" + it.path }) { item ->
                        ItemTile(item, actions, onClick = { onOpen(item) }, modifier = Modifier.testTag("pinned-${item.name}"))
                    }
                    item(key = "allHeader", span = { GridItemSpan(maxLineSpan) }) { HomeSectionHeader(stringResource(R.string.all_notes)) }
                }
                items(list, key = { it.path }) { item ->
                    ItemTile(item, actions, onClick = { onOpen(item) })
                }
                if (readyCard != null) item(key = "readyCard", span = { GridItemSpan(maxLineSpan) }) { readyCard() }
            }
            else -> LazyColumn(Modifier.fillMaxSize().testTag("libraryList")) {
                if (pinnedShown.isNotEmpty()) {
                    item(key = "pinnedHeader") { SectionLabel(stringResource(R.string.looks_pinned)) }
                    items(pinnedShown, key = { "pinned\u0000" + it.path }) { item ->
                        ItemRow(item, actions, onClick = { onOpen(item) }, showFolder = true)
                        HorizontalDivider(color = LocalInkColors.current.outline, modifier = Modifier.padding(start = 56.dp))
                    }
                    item(key = "allHeader") { SectionLabel(stringResource(R.string.all_notes)) }
                }
                items(list, key = { it.path }) { item ->
                    SwipeToTrash(onTrash = { actions.onTrash(item) }) {
                        ItemRow(item, actions, onClick = { onOpen(item) })
                    }
                    HorizontalDivider(color = LocalInkColors.current.outline, modifier = Modifier.padding(start = 56.dp))
                }
                if (readyCard != null) item(key = "readyCard") { Box(Modifier.padding(Spacing.s4)) { readyCard() } }
            }
        }
    }

    exchange?.let { ExchangeDialogs(it, onShowFolder = onFolder) }
    org.inkstead.app.canvas.NewCanvasDialogs(canvasNew, folder) { block -> mutate(open = true, block = block) }
    officeSummary?.let { summary ->
        InkAlertDialog(
            onDismissRequest = { officeSummary = null },
            title = { Text(stringResource(R.string.office_title)) },
            text = { Text(summary) },
            confirmButton = { TextButton(onClick = { officeSummary = null }) { Text(stringResource(android.R.string.ok)) } },
        )
    }
    notebookSummary?.let { summary ->
        InkAlertDialog(
            onDismissRequest = { notebookSummary = null },
            title = { Text(stringResource(R.string.nbi_title)) },
            text = { Text(summary) },
            confirmButton = { TextButton(onClick = { notebookSummary = null }) { Text(stringResource(android.R.string.ok)) } },
        )
    }
    when (val d = dialog) {
        null -> Unit
        FolderDialog.NewFolder -> NameDialog(
            title = stringResource(R.string.new_folder),
            initial = stringResource(R.string.new_folder_name),
            confirmLabel = stringResource(R.string.create),
            onDismiss = { dialog = null },
        ) { name ->
            dialog = null
            mutate { createFolder(folder, name) }
        }
        FolderDialog.NewNote -> NameDialog(
            title = stringResource(R.string.new_note),
            initial = stringResource(R.string.new_note_name),
            confirmLabel = stringResource(R.string.create),
            onDismiss = { dialog = null },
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
        ) { name ->
            dialog = null
            mutate(open = true) { createNotebookIn(folder, name) }
        }
        is FolderDialog.Rename -> NameDialog(
            title = stringResource(R.string.action_rename),
            initial = d.item.name,
            confirmLabel = stringResource(R.string.action_rename),
            onDismiss = { dialog = null },
        ) { name ->
            dialog = null
            mutate { renameItem(d.item.path, name) }
        }
        is FolderDialog.Move -> MoveDialog(repository, d.item, onDismiss = { dialog = null }) { target ->
            dialog = null
            mutate { moveItem(d.item.path, target) }
        }
    }
}

/** A section title on the library's home grid: Pinned, then All notes (M9). */
@Composable
private fun HomeSectionHeader(text: String) {
    Text(
        text = text,
        style = MaterialTheme.typography.titleSmall,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(top = Spacing.s1).testTag("section-$text"),
    )
}

/** Swipe a list row towards the start to move it to the trash (ORG-05). */
@Composable
@OptIn(ExperimentalMaterial3Api::class)
fun SwipeToTrash(onTrash: () -> Unit, content: @Composable () -> Unit) {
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
        Box(Modifier.background(ink.surface)) { content() }
    }
}

@Composable
private fun FolderToolbar(
    folder: String,
    view: FolderView,
    onFolder: (String) -> Unit,
    onView: (FolderView) -> Unit,
    onImport: () -> Unit,
    onImportPdf: () -> Unit = onImport,
    exchange: Exchange? = null,
    onNew: (ItemKind) -> Unit,
    onNewCanvas: (org.inkstead.app.canvas.NewCanvasKind) -> Unit = {},
) {
    val ink = LocalInkColors.current
    var sortMenu by remember { mutableStateOf(false) }
    var newMenu by remember { mutableStateOf(false) }
    var importMenu by remember { mutableStateOf(false) }
    // Without the M8 API Import opens the file picker straight away, as before.
    val openImport = { if (exchange == null) onImport() else importMenu = true }
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        // On phones Import and New lose their labels so the breadcrumb keeps some room.
        val compact = WidthClass.of(maxWidth).isCompact
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 52.dp)
                .padding(horizontal = Spacing.s2),
        ) {
            Breadcrumb(folder, onFolder, Modifier.weight(1f))
            Box {
                IconButton(onClick = { sortMenu = true }, modifier = Modifier.testTag("sortButton")) {
                    Icon(painterResource(R.drawable.ic_sort), contentDescription = stringResource(R.string.sort))
                }
                SortMenu(view, sortMenu, onDismiss = { sortMenu = false }, onView = onView)
            }
            val nextLayout = if (view.layout == FolderLayout.Grid) FolderLayout.List else FolderLayout.Grid
            IconButton(onClick = { onView(view.copy(layout = nextLayout)) }, modifier = Modifier.testTag("viewToggle")) {
                Icon(
                    painterResource(if (view.layout == FolderLayout.Grid) R.drawable.ic_list else R.drawable.ic_grid),
                    contentDescription = stringResource(if (nextLayout == FolderLayout.List) R.string.view_as_list else R.string.view_as_grid),
                )
            }
            Box {
                if (compact) {
                    IconButton(onClick = openImport, modifier = Modifier.testTag("importButton")) {
                        Icon(painterResource(R.drawable.ic_import), contentDescription = stringResource(R.string.import_action))
                    }
                } else {
                    TextButton(onClick = openImport, modifier = Modifier.testTag("importButton")) {
                        Icon(painterResource(R.drawable.ic_import), contentDescription = null, tint = ink.onSurface)
                        Text(stringResource(R.string.import_action), color = ink.onSurface, modifier = Modifier.padding(start = Spacing.s1))
                    }
                }
                if (exchange != null) {
                    ImportMenu(
                        folder = folder,
                        expanded = importMenu,
                        onDismiss = { importMenu = false },
                        onFiles = onImport,
                        onPdf = onImportPdf,
                        exchange = exchange,
                    )
                }
            }
            Box {
                if (compact) {
                    IconButton(onClick = { newMenu = true }, modifier = Modifier.testTag("newButton")) {
                        Icon(painterResource(R.drawable.ic_plus), contentDescription = stringResource(R.string.new_action), tint = ink.accent)
                    }
                } else {
                    TextButton(onClick = { newMenu = true }, modifier = Modifier.testTag("newButton")) {
                        Icon(painterResource(R.drawable.ic_plus), contentDescription = null, tint = ink.accent)
                        Text(stringResource(R.string.new_action), color = ink.accent, modifier = Modifier.padding(start = Spacing.s1))
                    }
                }
                InkDropdownMenu(expanded = newMenu, onDismissRequest = { newMenu = false }) {
                    listOf(
                        Triple(ItemKind.Notebook, R.string.kind_notebook, R.drawable.ic_notebook),
                        Triple(ItemKind.Note, R.string.kind_note, R.drawable.ic_note),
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

/**
 * Import from files, a vault or a .zip, from other note apps (ORG-19), and the folder (or the
 * library) as a .zip.
 */
@Composable
private fun ImportMenu(folder: String, expanded: Boolean, onDismiss: () -> Unit, onFiles: () -> Unit, onPdf: () -> Unit, exchange: Exchange) {
    InkDropdownMenu(expanded = expanded, onDismissRequest = onDismiss, modifier = Modifier.testTag("importMenu")) {
        DropdownMenuItem(
            text = { Text(stringResource(R.string.ex_import_files)) },
            leadingIcon = { Icon(painterResource(R.drawable.ic_import), contentDescription = null) },
            onClick = { onDismiss(); onFiles() },
            modifier = Modifier.testTag("importFiles"),
        )
        DropdownMenuItem(
            text = { Text(stringResource(R.string.ex_import_vault)) },
            leadingIcon = { Icon(painterResource(R.drawable.ic_folder), contentDescription = null) },
            onClick = { onDismiss(); exchange.importVault(folder) },
            modifier = Modifier.testTag("importVault"),
        )
        DropdownMenuItem(
            text = { Text(stringResource(R.string.ex_import_zip)) },
            leadingIcon = { Icon(painterResource(R.drawable.ic_import), contentDescription = null) },
            onClick = { onDismiss(); exchange.importArchive(folder) },
            modifier = Modifier.testTag("importZip"),
        )
        HorizontalDivider()
        Text(
            stringResource(R.string.ex_import_apps),
            style = MaterialTheme.typography.labelMedium,
            color = LocalInkColors.current.onSurfaceMuted,
            modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
        )
        AppImportItem("Evernote", R.string.ex_import_evernote_hint, "importEvernote") { onDismiss(); exchange.importAppExport(folder) }
        AppImportItem("OneNote", R.string.ex_import_onenote_hint, "importOneNote") { onDismiss(); exchange.importAppExport(folder) }
        AppImportItem("Niman", R.string.ex_import_niman_hint, "importNiman") { onDismiss(); exchange.importVault(folder) }
        AppImportItem("Noteful", R.string.ex_import_noteful_hint, "importNoteful") { onDismiss(); onPdf() }
        AppImportItem("StarNote", R.string.ex_import_starnote_hint, "importStarNote") { onDismiss(); onPdf() }
        HorizontalDivider()
        DropdownMenuItem(
            text = { Text(stringResource(if (folder.isEmpty()) R.string.ex_export_library else R.string.ex_export_folder)) },
            leadingIcon = { Icon(painterResource(R.drawable.ic_share), contentDescription = null) },
            onClick = { onDismiss(); exchange.export(folder, org.inkstead.app.exchange.ExportFormat.Zip) },
            modifier = Modifier.testTag("exportFolder"),
        )
    }
}

/** One app in the Import menu: its name, and what to export there first. */
@Composable
private fun AppImportItem(app: String, @StringRes hint: Int, tag: String, onClick: () -> Unit) {
    DropdownMenuItem(
        text = {
            Column {
                Text(app)
                Text(stringResource(hint), style = MaterialTheme.typography.bodySmall, color = LocalInkColors.current.onSurfaceMuted)
            }
        },
        onClick = onClick,
        modifier = Modifier.testTag(tag),
    )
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
            TextButton(onClick = { onFolder(path) }, enabled = !last) {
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

@Composable
private fun SortMenu(view: FolderView, expanded: Boolean, onDismiss: () -> Unit, onView: (FolderView) -> Unit) {
    InkDropdownMenu(expanded = expanded, onDismissRequest = onDismiss, modifier = Modifier.testTag("sortMenu")) {
        listOf(
            SortField.Name to R.string.sort_name,
            SortField.Modified to R.string.sort_modified,
            SortField.Created to R.string.sort_created,
            SortField.Size to R.string.sort_size,
            SortField.Kind to R.string.sort_kind,
        ).forEach { (field, label) ->
            DropdownMenuItem(
                text = { Text(stringResource(label)) },
                trailingIcon = { if (view.sort.field == field) Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
                onClick = { onView(view.copy(sort = view.sort.copy(field = field))) },
            )
        }
        HorizontalDivider()
        DropdownMenuItem(
            text = { Text(stringResource(R.string.sort_ascending)) },
            trailingIcon = { if (view.sort.ascending) Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
            onClick = { onView(view.copy(sort = view.sort.copy(ascending = true))) },
        )
        DropdownMenuItem(
            text = { Text(stringResource(R.string.sort_descending)) },
            trailingIcon = { if (!view.sort.ascending) Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
            onClick = { onView(view.copy(sort = view.sort.copy(ascending = false))) },
        )
        HorizontalDivider()
        DropdownMenuItem(
            text = { Text(stringResource(R.string.sort_folders_first)) },
            trailingIcon = { if (view.sort.foldersFirst) Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
            onClick = { onView(view.copy(sort = view.sort.copy(foldersFirst = !view.sort.foldersFirst))) },
        )
    }
}

/** Single files only in M2: Markdown, plain text and images (ORG-15). */
/** Text, images, PDFs and EPUBs (M3). */
private val IMPORT_TYPES = DocFiles.importTypes

/**
 * Copies a picked document to a private temporary file under its own name, then lets the core
 * copy it into the library (the core needs a file path, the picker gives a content URI).
 * Goodnotes and Notability notebooks are converted instead (M8); their report goes to [onNotebook].
 * Office files become PDFs with the original next to them (DOC-11); what came of each goes to
 * [onOffice].
 */
private fun importUri(
    context: Context,
    repository: InkRepository,
    uri: Uri,
    folder: String,
    onNotebook: (NotebookImportReport) -> Unit,
    onOffice: (OfficeOutcome) -> Unit,
): LibraryItem {
    val name = context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
        if (c.moveToFirst()) c.getString(0) else null
    } ?: uri.lastPathSegment?.substringAfterLast('/') ?: "Imported"
    val safe = LibraryPaths.cleanName(name) ?: "Imported"
    val dir = File(context.cacheDir, "import/${System.nanoTime()}").apply { mkdirs() }
    val temp = File(dir, safe)
    try {
        context.contentResolver.openInputStream(uri)?.use { input ->
            temp.outputStream().use { input.copyTo(it) }
        } ?: throw java.io.FileNotFoundException(uri.toString())
        val importer = NotebookImportBridge.importer
        if (NotebookFiles.isNotebook(safe) && importer.isNative) {
            val report = importer.importNotebook(repository.library, temp.absolutePath, folder)
            onNotebook(report)
            return report.items.first()
        }
        val documents = DocumentBridge.documents
        if (DocFiles.convertsToPdf(safe) && documents.isNative) {
            val (outcome, original) = OfficeImport.import(documents, repository.library, temp.absolutePath, safe, folder)
            onOffice(outcome)
            return (outcome as? OfficeOutcome.Converted)?.pdf ?: original
        }
        return repository.library.importFile(temp.absolutePath, folder)
    } finally {
        dir.deleteRecursively()
    }
}

private const val LIST_RETRIES = 3
private const val LIST_RETRY_MS = 300L

private fun listingKey(folder: String, sort: Any): String = "$folder\u0000$sort"
