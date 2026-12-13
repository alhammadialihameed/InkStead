// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.inkstead.app.lumen.extras.LumenTrash
import org.inkstead.app.lumen.extras.extrasOn
import org.inkstead.app.lumen.library.overview
import org.inkstead.app.lumen.library.LumenEmptyBlock
import org.inkstead.app.lumen.library.lumenSegment
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.background
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.TagActions
import org.inkstead.app.library.TagCount
import org.inkstead.app.library.TrashEntry
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkListMenu
import org.inkstead.inkdesign.InkMenuItem
import org.inkstead.inkdesign.InkSegmented

/** Loads a list off the main thread whenever the library changes. Null while loading. */
@Composable
private fun <T> rememberLoaded(
    repository: InkRepository,
    vararg keys: Any?,
    refresh: Int = 0,
    index: Boolean = false,
    load: suspend () -> List<T>,
): List<T>? {
    var value by remember(repository, *keys) { mutableStateOf<List<T>?>(null) }
    LaunchedEffect(repository, repository.revision, refresh, if (index) repository.indexRevision else 0, *keys) {
        // A read from the index while the core still fills it is shown, then read again when it is ready.
        val filling = index && repository.indexFilling()
        value = try {
            load()
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            emptyList()
        }
        if (filling) repository.awaitIndex()
    }
    return value
}

/**
 * Recently opened items, newest first (ORG-13), under flow 1's line (`f1_recent`); empty, "Nothing opened yet" with
 * Go to All notes (`f1_recent_empty`).
 */
@Composable
fun RecentScreen(
    repository: InkRepository,
    onOpen: (LibraryItem) -> Unit,
    modifier: Modifier = Modifier,
    onAllNotes: (() -> Unit)? = null,
    snackbar: SnackbarHostState? = null,
) {
    val items = rememberRecent(repository, RECENT_LIMIT)
    val clearRecent = rememberClearRecent(repository, snackbar)
    if (items == null) return
    // Lumen (LumenFlags library): the same items on the grouped canvas.
    if (LocalAppSettings.current?.lumen?.library == true) {
        org.inkstead.app.lumen.library.LumenRecentScreen(repository, items, onOpen, clearRecent, onAllNotes, modifier)
        return
    }
    if (items.isEmpty()) {
        EmptyState(
            stringResource(R.string.empty_recent),
            modifier,
            icon = R.drawable.ic_recent,
            detail = stringResource(R.string.empty_recent_line),
            primary = onAllNotes?.let { stringResource(R.string.go_to_all_notes) to it },
        )
        return
    }
    LazyColumn(modifier.fillMaxSize().testTag("recentList")) {
        item(key = "intro") {
            PlaceIntro(stringResource(R.string.recent_intro))
            Box(Modifier.fillMaxWidth().padding(horizontal = Spacing.s4), contentAlignment = Alignment.CenterEnd) {
                ClearRecentButton(clearRecent)
            }
        }
        items(items, key = { it.path }) { item ->
            ItemRow(item, actions = null, onClick = { onOpen(item) }, showFolder = true)
            HorizontalDivider(color = LocalInkColors.current.outline, modifier = Modifier.padding(start = 56.dp))
        }
    }
}

@Composable
internal fun rememberRecent(repository: InkRepository, limit: Int): List<LibraryItem>? =
    rememberLoaded(repository, limit, repository.librarySwitches, repository.encryptionRevision, refresh = repository.recentRevision) { repository.io { recent(limit) } }

@Composable
internal fun rememberClearRecent(repository: InkRepository, snackbar: SnackbarHostState?): () -> Unit {
    val scope = rememberCoroutineScope()
    val failed = stringResource(R.string.toast_action_failed)
    var clearing by remember(repository) { mutableStateOf(false) }
    return {
        if (!clearing) {
            clearing = true
            scope.launch {
                try {
                    repository.clearRecent()
                } catch (cancelled: kotlinx.coroutines.CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    snackbar?.showSnackbar(failed)
                } finally {
                    clearing = false
                }
            }
        }
    }
}

@Composable
internal fun ClearRecentButton(onClear: () -> Unit) {
    InkButton(
        stringResource(R.string.recent_clear), onClear, style = InkButtonStyle.Quiet,
        modifier = Modifier.testTag("clearRecent"),
    )
}

/**
 * The pinned items (M9), in the order they were pinned, as tiles. Each has the item menu, so it
 * can be unpinned here; Rename and Move are in the folder it is in.
 */
@Composable
fun PinnedScreen(repository: InkRepository, onOpen: (LibraryItem) -> Unit, modifier: Modifier = Modifier, snackbar: SnackbarHostState? = null) {
    val looks = org.inkstead.app.looks.LocalLooks.current
    val items = rememberLoaded(repository, looks) {
        repository.io { looks?.service()?.pinnedItems() ?: emptyList() }
    } ?: return
    val lumen = LocalAppSettings.current?.lumen?.library == true
    if (items.isEmpty() && !lumen) {
        EmptyState(stringResource(R.string.empty_pinned), modifier, icon = R.drawable.ic_pin)
        return
    }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    var dialog by remember { mutableStateOf<Pair<String, LibraryItem>?>(null) }
    val failed: () -> Unit = { scope.launch { snackbar?.showSnackbar(uiResources.getString(R.string.toast_action_failed)) } }
    val actions = ItemActions(
        onOpen = onOpen,
        onRename = { dialog = "rename" to it },
        onMove = { dialog = "move" to it },
        // As in a folder: moved to Trash with Undo (flow 1, `f1_trashed`).
        onTrash = { item ->
            if (snackbar != null) {
                trashWithUndo(repository, item, snackbar, scope, context, failed)
            } else {
                scope.launch { runCatching { repository.io { trashItem(item.path) } }; repository.changed() }
            }
        },
    )
    val compact = org.inkstead.app.ui.currentWidthClass().isCompact
    // Lumen (LumenFlags library): Lumen tiles on the grouped canvas; the actions and dialogs stay these.
    if (lumen) org.inkstead.app.lumen.library.LumenPinnedScreen(items, actions, onOpen, modifier) else androidx.compose.foundation.lazy.grid.LazyVerticalGrid(
        // Flow 1: three columns on a phone (two at large text), 136 dp columns on a tablet.
        columns = if (compact) {
            androidx.compose.foundation.lazy.grid.GridCells.Fixed(if (androidx.compose.ui.platform.LocalDensity.current.fontScale >= 1.3f) 2 else 3)
        } else {
            androidx.compose.foundation.lazy.grid.GridCells.Adaptive(minSize = 136.dp)
        },
        contentPadding = androidx.compose.foundation.layout.PaddingValues(Spacing.s4),
        horizontalArrangement = Arrangement.spacedBy(Spacing.s4),
        verticalArrangement = Arrangement.spacedBy(Spacing.s6),
        modifier = modifier.fillMaxSize().testTag("pinnedGrid"),
    ) {
        item(key = "intro", span = { androidx.compose.foundation.lazy.grid.GridItemSpan(maxLineSpan) }) {
            PlaceIntro(stringResource(R.string.pinned_intro), inset = false)
        }
        items(items.size, key = { items[it].path }) { i ->
            val item = items[i]
            ItemTile(item, actions, onClick = { onOpen(item) })
        }
    }
    when (val d = dialog) {
        null -> Unit
        else -> if (d.first == "rename") {
            LibraryNameDialog(
                repository = repository,
                parent = d.second.parent,
                onDismiss = { dialog = null },
                onError = failed,
                item = d.second,
            ) { dialog = null }
        } else {
            MoveDialog(repository, d.second, onDismiss = { dialog = null }) { target ->
                dialog = null
                moveWithUndo(repository, listOf(d.second), target, snackbar, scope, context, failed)
            }
        }
    }
}

/** Every tag with its count; nested tags indent under their parent (MD-09, Flow 3). */
@Composable
fun TagsScreen(
    repository: InkRepository,
    onTag: (String) -> Unit,
    modifier: Modifier = Modifier,
    snackbar: SnackbarHostState? = null,
) {
    val tags = rememberLoaded<TagCount>(repository, repository.librarySwitches, repository.encryptionRevision, index = true) { repository.io { tags() } } ?: return
    val lumenTags = LocalAppSettings.current?.lumen?.knowledge == true || extrasOn
    val canRemove = org.inkstead.app.lumen.knowledge.knowledgeOn
    var removing by remember(repository, repository.librarySwitches, repository.encryptionRevision) { mutableStateOf<String?>(null) }
    if (canRemove) removing?.let { TagRemoval(repository, it) { removing = null } }
    if (tags.isEmpty()) {
        if (repository.indexWaiting) {
            Text(stringResource(R.string.lk_indexing), modifier.padding(16.dp).testTag("tagsIndexing"), color = LocalInkColors.current.onSurfaceMuted)
            return
        }
        if (lumenTags) LumenEmptyBlock(stringResource(if (extrasOn) R.string.lumen_extras_empty_tags else R.string.tags), modifier, R.drawable.ic_tag, stringResource(R.string.tags_intro))
        else EmptyState(stringResource(R.string.empty_tags), modifier, icon = R.drawable.ic_tag)
        return
    }
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    var renamingTag by remember { mutableStateOf<String?>(null) }
    var mergingTag by remember { mutableStateOf<String?>(null) }
    var menuTag by remember { mutableStateOf<String?>(null) }

    LazyColumn(
        modifier.fillMaxSize().then(if (lumenTags) Modifier.background(ink.surfaceGrouped) else Modifier).testTag("tagList"),
        contentPadding = if (lumenTags) PaddingValues(16.dp) else PaddingValues(0.dp),
        verticalArrangement = Arrangement.spacedBy(if (lumenTags) 2.dp else 0.dp),
    ) {
        item(key = "intro") { PlaceIntro(stringResource(R.string.tags_intro)) }
        itemsIndexed(tags, key = { _, tag -> tag.tag }) { index, t ->
            val depth = t.tag.count { it == '/' }
            val canMerge = remember(t.tag, tags) { TagActions.mergeTargets(t.tag, tags).isNotEmpty() }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .then(if (lumenTags) Modifier.lumenSegment(index, tags.size) else Modifier)
                    .clickable(role = Role.Button) { onTag(t.tag) }
                    .padding(start = (16 + (if (lumenTags) depth.coerceAtMost(4) else depth) * 20).dp, end = Spacing.s2),
            ) {
                Icon(painterResource(R.drawable.ic_tag), contentDescription = null, tint = if (lumenTags && depth == 0) ink.accent else ink.onSurfaceMuted)
                Text(
                    // The whole tag ("#physics/lab"), indented under its parent (flow 1, `f1_tags`).
                    isolate("#" + t.tag),
                    style = if (lumenTags && depth == 0) MaterialTheme.typography.titleMedium else MaterialTheme.typography.bodyLarge,
                    color = if (lumenTags && depth > 0) ink.onSurfaceMuted else ink.onSurface,
                    modifier = Modifier
                        .weight(1f)
                        .padding(horizontal = Spacing.s3),
                )
                Text(
                    t.count.toString(),
                    style = MaterialTheme.typography.labelLarge,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier
                        .padding(end = Spacing.s1)
                        .semantics { contentDescription = context.resources.getQuantityString(R.plurals.note_count, t.count, t.count) },
                )
                Box {
                    InkIconButton(
                        painterResource(R.drawable.ic_more),
                        stringResource(R.string.tag_actions),
                        { menuTag = t.tag },
                        modifier = Modifier.testTag("tagActions-${t.tag}"),
                    )
                    InkListMenu(
                        expanded = menuTag == t.tag,
                        onDismiss = { menuTag = null },
                        items = buildList {
                            add(
                                InkMenuItem.Action(
                                    label = stringResource(R.string.tag_rename_action),
                                    icon = painterResource(R.drawable.ic_pencil),
                                    onClick = {
                                        menuTag = null
                                        renamingTag = t.tag
                                    },
                                ),
                            )
                            if (canRemove) {
                                add(InkMenuItem.Action(
                                    label = stringResource(R.string.lk_remove),
                                    icon = painterResource(R.drawable.ic_trash),
                                    onClick = { menuTag = null; removing = t.tag },
                                ))
                            }
                            if (canMerge) {
                                add(
                                    InkMenuItem.Action(
                                        label = stringResource(R.string.tag_merge_action),
                                        icon = painterResource(R.drawable.ic_tag),
                                        onClick = {
                                            menuTag = null
                                            mergingTag = t.tag
                                        },
                                    ),
                                )
                            }
                        },
                    )
                }
            }
        }
    }

    renamingTag?.let { oldTag ->
        RenameTagDialog(
            initialTag = oldTag,
            onDismiss = { renamingTag = null },
            onConfirm = { newTag ->
                renamingTag = null
                scope.launch {
                    runCatching { repository.io { renameTag(oldTag, newTag) } }
                        .onSuccess { report ->
                            repository.changed()
                            if (report.skippedLockedNotes > 0) {
                                snackbar?.showSnackbar(uiResources.getString(R.string.tag_op_skipped_locked, report.skippedLockedNotes))
                            }
                        }
                        .onFailure { snackbar?.showSnackbar(uiResources.getString(R.string.toast_action_failed)) }
                }
            },
        )
    }
    mergingTag?.let { sourceTag ->
        MergeTagSheet(
            sourceTag = sourceTag,
            allTags = tags,
            onDismiss = { mergingTag = null },
            onMerge = { targetTag ->
                mergingTag = null
                scope.launch {
                    runCatching { repository.io { mergeTags(sourceTag, targetTag) } }
                        .onSuccess { report ->
                            repository.changed()
                            if (report.skippedLockedNotes > 0) {
                                snackbar?.showSnackbar(uiResources.getString(R.string.tag_op_skipped_locked, report.skippedLockedNotes))
                            }
                        }
                        .onFailure { snackbar?.showSnackbar(uiResources.getString(R.string.toast_action_failed)) }
                }
            },
        )
    }
}

/** Notes with one tag, including nested tags, with List / Board view and tag actions (Flow 3). */
@Composable
fun TagItemsScreen(
    repository: InkRepository,
    tag: String,
    onOpen: (LibraryItem) -> Unit,
    modifier: Modifier = Modifier,
    initialBoardView: Boolean = false,
    onTagChanged: ((String) -> Unit)? = null,
    snackbar: SnackbarHostState? = null,
) {
    val items = rememberLoaded(repository, tag, repository.librarySwitches, repository.encryptionRevision) { repository.io { itemsWithTag(tag) } } ?: return
    val allTags = rememberLoaded<TagCount>(repository, repository.librarySwitches, repository.encryptionRevision) { repository.io { tags() } }.orEmpty()
    val canRemove = org.inkstead.app.lumen.knowledge.knowledgeOn
    var removing by remember(tag, repository, repository.librarySwitches, repository.encryptionRevision) { mutableStateOf<String?>(null) }
    if (canRemove) removing?.let { TagRemoval(repository, it) { removing = null } }
    val ink = LocalInkColors.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    var boardView by remember(tag, initialBoardView) { mutableStateOf(initialBoardView) }
    var menuOpen by remember { mutableStateOf(false) }
    var renaming by remember { mutableStateOf(false) }
    var merging by remember { mutableStateOf(false) }
    var itemMenuPath by remember { mutableStateOf<String?>(null) }
    val canMerge = remember(tag, allTags) { TagActions.mergeTargets(tag, allTags).isNotEmpty() }

    fun removeFrom(item: LibraryItem) {
        scope.launch {
            runCatching { repository.io { removeTagFromNote(item.path, tag) } }
                .onSuccess { changed ->
                    if (changed) repository.changed()
                }
                .onFailure { snackbar?.showSnackbar(uiResources.getString(R.string.toast_action_failed)) }
        }
    }

    Column(modifier.fillMaxSize()) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = Spacing.s4, vertical = Spacing.s2),
        ) {
            Box(Modifier.weight(1f)) {
                InkSegmented(
                    options = listOf(stringResource(R.string.tag_list_view), stringResource(R.string.tag_board_view)),
                    selected = if (boardView) 1 else 0,
                    onSelect = { boardView = it == 1 },
                    tags = listOf("tagViewList", "tagViewBoard"),
                )
            }
            Box {
                InkIconButton(
                    painterResource(R.drawable.ic_more),
                    stringResource(R.string.tag_actions),
                    { menuOpen = true },
                    modifier = Modifier.testTag("tagHeaderActions"),
                )
                InkListMenu(
                    expanded = menuOpen,
                    onDismiss = { menuOpen = false },
                    items = buildList {
                        add(
                            InkMenuItem.Action(
                                label = stringResource(R.string.tag_rename_action),
                                icon = painterResource(R.drawable.ic_pencil),
                                onClick = {
                                    menuOpen = false
                                    renaming = true
                                },
                            ),
                        )
                        if (canRemove) {
                            add(InkMenuItem.Action(
                                label = stringResource(R.string.lk_remove),
                                icon = painterResource(R.drawable.ic_trash),
                                onClick = { menuOpen = false; removing = tag },
                            ))
                        }
                        if (canMerge) {
                            add(
                                InkMenuItem.Action(
                                    label = stringResource(R.string.tag_merge_action),
                                    icon = painterResource(R.drawable.ic_tag),
                                    onClick = {
                                        menuOpen = false
                                        merging = true
                                    },
                                ),
                            )
                        }
                    },
                )
            }
        }
        HorizontalDivider(color = ink.outline)
        if (items.isEmpty()) {
            EmptyState(stringResource(R.string.empty_tags), Modifier.weight(1f), icon = R.drawable.ic_tag)
        } else if (boardView) {
            TagBoardView(
                items = items,
                onOpen = onOpen,
                onRemoveTag = ::removeFrom,
                modifier = Modifier.weight(1f),
            )
        } else {
            LazyColumn(Modifier.weight(1f).fillMaxWidth().testTag("tagItems")) {
                items(items, key = { it.path }) { item ->
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                        Box(Modifier.weight(1f)) {
                            ItemRow(item, actions = null, onClick = { onOpen(item) }, showFolder = true)
                        }
                        if (item.kind == ItemKind.Note) {
                            Box(Modifier.padding(end = Spacing.s2)) {
                                InkIconButton(
                                    painterResource(R.drawable.ic_more),
                                    stringResource(R.string.more_actions),
                                    { itemMenuPath = item.path },
                                    modifier = Modifier.testTag("tagItemMore-${item.path}"),
                                )
                                InkListMenu(
                                    expanded = itemMenuPath == item.path,
                                    onDismiss = { itemMenuPath = null },
                                    items = listOf(
                                        InkMenuItem.Action(
                                            label = stringResource(R.string.tag_remove_from_note),
                                            icon = painterResource(R.drawable.ic_trash),
                                            danger = true,
                                            onClick = {
                                                itemMenuPath = null
                                                removeFrom(item)
                                            },
                                        ),
                                    ),
                                )
                            }
                        }
                    }
                    HorizontalDivider(color = ink.outline, modifier = Modifier.padding(start = 56.dp))
                }
            }
        }
    }

    if (renaming) {
        RenameTagDialog(
            initialTag = tag,
            onDismiss = { renaming = false },
            onConfirm = { newTag ->
                renaming = false
                scope.launch {
                    runCatching { repository.io { renameTag(tag, newTag) } }
                        .onSuccess { report ->
                            repository.changed()
                            onTagChanged?.invoke(newTag)
                            if (report.skippedLockedNotes > 0) {
                                snackbar?.showSnackbar(uiResources.getString(R.string.tag_op_skipped_locked, report.skippedLockedNotes))
                            }
                        }
                        .onFailure { snackbar?.showSnackbar(uiResources.getString(R.string.toast_action_failed)) }
                }
            },
        )
    }
    if (merging) {
        MergeTagSheet(
            sourceTag = tag,
            allTags = allTags,
            onDismiss = { merging = false },
            onMerge = { targetTag ->
                merging = false
                scope.launch {
                    runCatching { repository.io { mergeTags(tag, targetTag) } }
                        .onSuccess { report ->
                            repository.changed()
                            onTagChanged?.invoke(targetTag)
                            if (report.skippedLockedNotes > 0) {
                                snackbar?.showSnackbar(uiResources.getString(R.string.tag_op_skipped_locked, report.skippedLockedNotes))
                            }
                        }
                        .onFailure { snackbar?.showSnackbar(uiResources.getString(R.string.toast_action_failed)) }
                }
            },
        )
    }
}

/**
 * The trash (ORG-05): name, original folder, days left, Restore and Delete permanently, and
 * Empty trash. Both deletes ask first.
 */
@Composable
fun TrashScreen(repository: InkRepository, snackbar: SnackbarHostState, modifier: Modifier = Modifier) {
    if (extrasOn) {
        if (org.inkstead.app.design.LocalAppLocked.current) return
        androidx.compose.runtime.key(repository, repository.librarySwitches, repository.encryptionRevision) {
            TrashContent(repository, snackbar, modifier)
        }
    } else TrashContent(repository, snackbar, modifier)
}

private data class RestoreReport(val restored: Int, val locked: Int, val failed: Int)

internal fun restoreCandidates(entries: List<TrashEntry>) = entries.filterNot { it.locked }.map { it.id }

@Composable
private fun TrashContent(repository: InkRepository, snackbar: SnackbarHostState, modifier: Modifier) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    var restoring by remember { mutableStateOf(false) }
    val entries = if (extrasOn) {
        val result = repository.overview { listTrash() } ?: return
        result.getOrNull() ?: run {
            Text(stringResource(R.string.toast_action_failed), modifier.padding(16.dp))
            return
        }
    } else rememberLoaded<TrashEntry>(repository) { repository.io { listTrash() } } ?: return
    var confirmRestore by remember(entries) { mutableStateOf(false) }
    var confirmEmpty by remember { mutableStateOf(false) }
    var confirmDelete by remember { mutableStateOf<TrashEntry?>(null) }
    val ink = LocalInkColors.current

    // The action returns an optional message. It is shown after the list reloads, because
    // showSnackbar suspends until the snackbar goes away.
    fun perform(action: suspend () -> String?) {
        scope.launch {
            val result = runCatching { action() }
            repository.changed()
            val message = result.getOrElse { uiResources.getString(R.string.toast_action_failed) }
            if (message != null) snackbar.showSnackbar(message)
        }
    }

    fun restore(entry: TrashEntry) {
        perform {
            val item = repository.io { restoreTrash(entry.id) }
            uiResources.getString(R.string.toast_restored, isolate(item.name), isolate(folderLabel(context, item.parent)))
        }
    }

    if (entries.isEmpty()) {
        if (extrasOn) {
            LumenEmptyBlock(
                stringResource(R.string.lumen_extras_empty_trash), modifier.background(ink.surfaceGrouped),
                R.drawable.ic_trash, stringResource(R.string.trash_hint),
            )
        } else EmptyState(stringResource(R.string.empty_trash), modifier, icon = R.drawable.ic_trash)
        return
    }
    if (extrasOn) {
        LumenTrash(entries, modifier, ::restore, onRequestDelete = { confirmDelete = it },
            onRequestEmpty = { confirmEmpty = true }, onRestoreAll = { if (!restoring) confirmRestore = true })
        if (confirmRestore) {
            val ids = restoreCandidates(entries)
            val skipped = entries.size - ids.size
            ConfirmDialog(
                title = stringResource(R.string.trash_restore_all),
                text = stringResource(R.string.trash_restore_plan, ids.size, skipped),
                confirmLabel = stringResource(if (ids.isEmpty()) R.string.trash_close else R.string.trash_restore_all),
                destructive = false,
                onDismiss = { confirmRestore = false },
            ) {
                confirmRestore = false
                if (ids.isNotEmpty()) {
                    restoring = true
                    val generation = repository.librarySwitches
                    val protection = repository.encryptionRevision
                    perform {
                        try {
                            val report = repository.io {
                                check(generation == repository.librarySwitches && protection == repository.encryptionRevision)
                                val current = listTrash().associateBy { it.id }
                                var locked = skipped
                                var restored = 0
                                for (id in ids) {
                                    if (generation != repository.librarySwitches || protection != repository.encryptionRevision) break
                                    val entry = current[id] ?: continue
                                    if (entry.locked) locked++
                                    else if (runCatching { restoreTrash(id) }.isSuccess) restored++
                                }
                                RestoreReport(restored, locked, entries.size - restored - locked)
                            }
                            uiResources.getString(R.string.trash_restore_result, report.restored, report.locked, report.failed)
                        } finally {
                            restoring = false
                        }
                    }
                }
            }
        }
    } else Column(modifier.fillMaxSize().testTag("trash")) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = Spacing.s4, vertical = Spacing.s2),
        ) {
            Text(
                stringResource(R.string.trash_hint),
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                modifier = Modifier.weight(1f),
            )
            InkButton(stringResource(R.string.empty_trash_action), { confirmEmpty = true }, style = InkButtonStyle.QuietDanger, modifier = Modifier.testTag("emptyTrash"))
        }
        HorizontalDivider(color = ink.outline)
        LazyColumn(Modifier.fillMaxSize()) {
            items(entries, key = { it.id }) { e ->
                TrashRow(
                    entry = e,
                    onRestore = { restore(e) },
                    onDelete = { confirmDelete = e },
                )
                HorizontalDivider(color = ink.outline, modifier = Modifier.padding(start = 56.dp))
            }
        }
    }
    if (confirmEmpty) {
        ConfirmDialog(
            title = stringResource(R.string.empty_trash_title),
            text = pluralStringResource(R.plurals.empty_trash_text, entries.size, entries.size),
            confirmLabel = stringResource(R.string.empty_trash_action),
            onDismiss = { confirmEmpty = false },
        ) {
            confirmEmpty = false
            perform { repository.io { emptyTrash() }; null }
        }
    }
    confirmDelete?.let { e ->
        ConfirmDialog(
            title = stringResource(R.string.delete_permanently_title),
            text = stringResource(R.string.delete_permanently_text,
                isolate(if (extrasOn && e.locked) stringResource(R.string.enc_value_locked) else e.name)),
            confirmLabel = stringResource(R.string.delete_permanently),
            onDismiss = { confirmDelete = null },
        ) {
            confirmDelete = null
            perform { repository.io { deleteTrash(e.id) }; null }
        }
    }
}

@Composable
private fun TrashRow(entry: TrashEntry, onRestore: () -> Unit, onDelete: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 64.dp)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
            .testTag("trash-${entry.name}"),
    ) {
        Icon(painterResource(iconFor(entry.kind, entry.name)), contentDescription = null, tint = ink.onSurfaceMuted)
        Column(Modifier.weight(1f)) {
            Text(entry.name, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(
                listOf(
                    folderLabel(context, entry.originalParent),
                    uiResources.getString(R.string.trashed_on, formatDate(context, entry.trashedMs)),
                    context.resources.getQuantityString(R.plurals.days_left, entry.daysLeft, entry.daysLeft),
                ).joinToString(" · "),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                maxLines = 2,
            )
        }
        Box {
            Row {
                InkButton(stringResource(R.string.restore), onRestore, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("restore"))
                InkButton(stringResource(R.string.delete), onDelete, style = InkButtonStyle.QuietDanger, modifier = Modifier.testTag("deletePermanently"))
            }
        }
    }
}

private const val RECENT_LIMIT = 50

/** The muted line under a place's title that says what the place holds (flow 1: Recent, Pinned, Tags). */
@Composable
private fun PlaceIntro(text: String, modifier: Modifier = Modifier, inset: Boolean = true) {
    Text(
        text,
        style = MaterialTheme.typography.bodyMedium,
        color = LocalInkColors.current.onSurfaceMuted,
        // In a grid with its own padding, no inset of its own.
        modifier = modifier.fillMaxWidth().padding(horizontal = if (inset) Spacing.s4 else 0.dp, vertical = Spacing.s2).testTag("placeIntro"),
    )
}
