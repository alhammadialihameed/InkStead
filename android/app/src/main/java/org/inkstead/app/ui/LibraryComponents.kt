// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.inkstead.inkdesign.InkTextField
import org.inkstead.inkdesign.NotebookTileTokens
import android.content.Context
import android.text.format.DateUtils
import android.text.format.Formatter
import androidx.annotation.DrawableRes
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.isSecondaryPressed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.a11y.ItemA11yAction
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.design.inkOpenSource
import org.inkstead.app.document.DocFiles
import org.inkstead.app.document.DocKind
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.editor.drawThumbnail
import org.inkstead.app.encryption.EncryptionMenuEntry
import org.inkstead.app.encryption.EncryptionText
import org.inkstead.app.encryption.LocalEncryption
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryNaming
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.SortOrder
import org.inkstead.app.library.moveHereCandidates
import org.inkstead.app.reader.DocumentThumbnail
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkCheckboxRow

private val imageExtensions = setOf("png", "jpg", "jpeg", "gif", "webp", "heic", "bmp", "svg")

fun isImage(path: String): Boolean = path.substringAfterLast('.', "").lowercase() in imageExtensions

@DrawableRes
fun iconFor(kind: ItemKind, path: String = ""): Int = when (kind) {
    ItemKind.Folder -> R.drawable.ic_folder
    ItemKind.Notebook -> R.drawable.ic_notebook
    ItemKind.Note -> R.drawable.ic_note
    ItemKind.File -> when {
        isImage(path) -> R.drawable.ic_image
        DocFiles.kindOf(path) == DocKind.Pdf -> R.drawable.ic_pdf
        DocFiles.kindOf(path) == DocKind.Epub -> R.drawable.ic_book
        else -> R.drawable.ic_file
    }
}

fun kindLabel(context: Context, kind: ItemKind): String = context.getString(
    when (kind) {
        ItemKind.Folder -> R.string.kind_folder
        ItemKind.Notebook -> R.string.kind_notebook
        ItemKind.Note -> R.string.kind_note
        ItemKind.File -> R.string.kind_file
    },
)

/** A date in the system's format for the current language ("Oct 25, 2026"), or the time for today. */
fun formatDate(context: Context, ms: Long): String {
    if (ms <= 0) return ""
    val flags = if (DateUtils.isToday(ms)) {
        DateUtils.FORMAT_SHOW_TIME
    } else {
        DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_ABBREV_MONTH
    }
    return DateUtils.formatDateTime(context, ms, flags)
}

fun formatSize(context: Context, bytes: Long): String = Formatter.formatShortFileSize(context, bytes)

/** The folder name for an item's parent: "All notes" for the root. */
fun folderLabel(context: Context, parent: String): String =
    if (parent.isEmpty()) context.getString(R.string.all_notes) else LibraryPaths.fileName(parent)

/** Wraps an inserted name in Unicode isolates so it does not reorder the sentence around it (UI-08). */
fun isolate(name: String): String = "\u2068$name\u2069"

/** Right-click (or a stylus button click) opens the context menu, as a long press does (UI-01). */
fun Modifier.onSecondaryClick(action: () -> Unit): Modifier = this.then(
    Modifier.pointerInput(Unit) {
        awaitPointerEventScope {
            while (true) {
                val event = awaitPointerEvent()
                if (event.type == PointerEventType.Press && event.buttons.isSecondaryPressed) {
                    event.changes.forEach { it.consume() }
                    action()
                }
            }
        }
    },
)

/** What the context menu of an item offers. */
class ItemActions(
    val onOpen: (LibraryItem) -> Unit,
    val onRename: (LibraryItem) -> Unit,
    val onMove: (LibraryItem) -> Unit,
    val onTrash: (LibraryItem) -> Unit,
    /** M8: export in a format; null hides Export. */
    val onExport: ((LibraryItem, org.inkstead.app.exchange.ExportFormat) -> Unit)? = null,
)

/** The menu's main actions as TalkBack actions (UI-20 item 4): open, pin, rename, move, delete. */
@Composable
internal fun Modifier.itemActions(item: LibraryItem, actions: ItemActions?): Modifier {
    if (actions == null) return this
    val looks = org.inkstead.app.looks.LocalLooks.current
    val labels = ItemA11yAction.entries.associateWith { stringResource(it.label) }
    return semantics {
        customActions = ItemA11yAction.forItem(item.pinned, canPin = looks != null).map { action ->
            CustomAccessibilityAction(labels.getValue(action)) {
                when (action) {
                    ItemA11yAction.Open -> actions.onOpen(item)
                    ItemA11yAction.Pin, ItemA11yAction.Unpin -> looks?.togglePin(item)
                    ItemA11yAction.Rename -> actions.onRename(item)
                    ItemA11yAction.Move -> actions.onMove(item)
                    ItemA11yAction.Delete -> actions.onTrash(item)
                }
                true
            }
        }
    }
}

/**
 * The item's menu. [lumen] (LumenFlags library) gives the first entries the icons the Lumen board draws, as the later
 * entries already have, and opens with the board's order: Open, Rename, Move.
 */
@Composable
internal fun ItemMenu(item: LibraryItem, actions: ItemActions?, expanded: Boolean, lumen: Boolean = false, onDismiss: () -> Unit) {
    if (actions == null) return
    val lead: (Int) -> (@Composable () -> Unit)? = { icon -> if (lumen) ({ Icon(painterResource(icon), contentDescription = null) }) else null }
    InkDropdownMenu(expanded = expanded, onDismissRequest = onDismiss) {
        DropdownMenuItem(text = { Text(stringResource(R.string.action_open)) }, leadingIcon = lead(iconFor(item.kind, item.path)), onClick = { onDismiss(); actions.onOpen(item) })
        // A hidden title isn't shown in the rename field either.
        if (!item.titleHidden) {
            DropdownMenuItem(text = { Text(stringResource(R.string.action_rename)) }, leadingIcon = lead(R.drawable.ic_pencil), onClick = { onDismiss(); actions.onRename(item) })
        }
        DropdownMenuItem(text = { Text(stringResource(R.string.action_move)) }, leadingIcon = lead(R.drawable.ic_folder), onClick = { onDismiss(); actions.onMove(item) })
        // M9: Pin or Unpin, Color and symbol… on folders, Cover… on notebooks.
        org.inkstead.app.looks.LooksMenuItems(item, onDismiss)
        actions.onExport?.let { export ->
            ExportMenuItems(item.kind) { format -> onDismiss(); export(item, format) }
        }
        // M8: Encrypt… and Remove encryption on Markdown notes, notebooks and folders (SYN-23).
        val encryption = LocalEncryption.current
        val lockedNotebook = encryption != null && org.inkstead.app.encryption.LockedNotebookText.isLocked(item, encryption.model.status)
        when (if (lockedNotebook) null else EncryptionText.menuEntry(item, encryption != null && encryption.model.available)) {
            EncryptionMenuEntry.Encrypt -> DropdownMenuItem(
                text = { Text(stringResource(R.string.enc_encrypt_action)) },
                leadingIcon = { Icon(painterResource(R.drawable.ic_lock), contentDescription = null) },
                onClick = { onDismiss(); encryption?.encrypt(item) },
                modifier = Modifier.testTag("menuEncrypt"),
            )
            EncryptionMenuEntry.RemoveEncryption -> DropdownMenuItem(
                text = { Text(stringResource(R.string.enc_remove_action)) },
                leadingIcon = { Icon(painterResource(R.drawable.ic_cv_unlock), contentDescription = null) },
                onClick = { onDismiss(); encryption?.decrypt(item) },
                modifier = Modifier.testTag("menuDecrypt"),
            )
            null -> Unit
        }
        // M9: Lock notebook and Remove lock (PAG-25).
        val lockEntry = encryption?.let {
            org.inkstead.app.encryption.LockedNotebookText.menuEntry(item, it.model.status, it.model.locksAvailable)
        }
        when (lockEntry) {
            org.inkstead.app.encryption.LockMenuEntry.Lock -> DropdownMenuItem(
                text = { Text(stringResource(R.string.applock_lock_notebook)) },
                leadingIcon = { Icon(painterResource(R.drawable.ic_lock), contentDescription = null) },
                onClick = { onDismiss(); encryption?.lock(item) },
                modifier = Modifier.testTag("menuLockNotebook"),
            )
            org.inkstead.app.encryption.LockMenuEntry.RemoveLock -> DropdownMenuItem(
                text = { Text(stringResource(R.string.applock_remove_lock)) },
                leadingIcon = { Icon(painterResource(R.drawable.ic_cv_unlock), contentDescription = null) },
                onClick = { onDismiss(); encryption?.removeLock(item) },
                modifier = Modifier.testTag("menuRemoveLock"),
            )
            null -> Unit
        }
        // M8: a folder, note or notebook becomes a shared library of its own (SYN-24).
        val collab = org.inkstead.app.collab.LocalCollab.current
        if (collab != null && org.inkstead.app.collab.CollabText.canShareItem(item)) {
            DropdownMenuItem(
                text = { Text(stringResource(R.string.collab_share_item)) },
                leadingIcon = { Icon(painterResource(R.drawable.ic_share), contentDescription = null) },
                onClick = { onDismiss(); collab.share(item) },
                modifier = Modifier.testTag("menuShareWithPeople"),
            )
        }
        HorizontalDivider(color = LocalInkColors.current.outline)
        DropdownMenuItem(
            text = { Text(stringResource(R.string.action_trash), color = LocalInkColors.current.danger) },
            leadingIcon = if (lumen) ({ Icon(painterResource(R.drawable.ic_trash), contentDescription = null, tint = LocalInkColors.current.danger) }) else null,
            onClick = { onDismiss(); actions.onTrash(item) },
            modifier = Modifier.testTag("menuTrash"),
        )
    }
}

/** A tile in the grid view: an icon card with the name and the date below. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun ItemTile(
    item: LibraryItem,
    actions: ItemActions?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    /** #313: null when not selecting; otherwise whether this item is picked (a tap toggles it). */
    picked: Boolean? = null,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val lockedNotebook = isLockedNotebook(item)
    var menu by remember { mutableStateOf(false) }
    val menuActions = actions.takeIf { picked == null }
    val showMenu by rememberUpdatedState { if (menuActions != null) menu = true }
    Column(
        modifier = modifier
            .combinedClickable(role = Role.Button, onClick = onClick, onLongClick = { if (picked != null) onClick() else showMenu() })
            .onSecondaryClick { showMenu() }
            .itemActions(item, menuActions)
            .testTag("item-${item.name}"),
    ) {
        Box {
            // M9: a colored folder's tile is tinted in its color, with a border in it.
            val folderColors = org.inkstead.app.looks.folderTileColors(item, ink.surfaceRaised)
            Surface(
                color = folderColors?.first ?: ink.surfaceRaised,
                shape = MaterialTheme.shapes.medium,
                border = if (picked == true) pickedBorder() else BorderStroke(1.dp, folderColors?.second ?: ink.outline),
                modifier = Modifier
                    .fillMaxWidth()
                    .aspectRatio(3f / 4f)
                    .inkOpenSource(item.path),
            ) {
                ItemCoverArt(item, lockedNotebook)
            }
            if (picked != null) {
                SelectCheck(picked, Modifier.align(Alignment.TopStart).padding(Spacing.s2))
            } else if (item.pinned) {
                org.inkstead.app.looks.PinBadge(Modifier.align(Alignment.TopStart).padding(Spacing.s2))
            }
            ItemMenu(item, menuActions, menu) { menu = false }
        }
        Row(verticalAlignment = Alignment.Top, modifier = Modifier.padding(top = Spacing.s2)) {
            if (item.encrypted) LockBadge(Modifier.padding(top = 3.dp, end = Spacing.s1))
            Text(
                text = shownName(item),
                style = MaterialTheme.typography.titleSmall.copy(fontFamily = ReadingFont),
                color = ink.onSurface,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }
        // Flow 1: the meta, then ··· for the item's menu (its own target; the cover opens the item).
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = if (item.kind == ItemKind.Folder) {
                    pluralStringResource(R.plurals.item_count, item.childCount, item.childCount)
                } else {
                    formatDate(context, item.modifiedMs)
                },
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                maxLines = 1,
                modifier = Modifier.weight(1f),
            )
            if (menuActions != null) {
                org.inkstead.inkdesign.InkIconButton(
                    painterResource(R.drawable.ic_more),
                    stringResource(R.string.lib_item_more, shownName(item)),
                    { menu = true },
                    modifier = Modifier.testTag("itemMore-${item.name}"),
                    tint = ink.onSurfaceMuted,
                )
            }
        }
    }
}

/**
 * What a tile's cover shows: a document's first page, the sample's first page, a notebook's cover, a folder's art, or
 * a lock for an encrypted item (no preview). [sampleLabel] puts "Sample" on the sample's page; the Lumen tile shows it
 * as a badge instead.
 */
@Composable
internal fun ItemCoverArt(item: LibraryItem, lockedNotebook: Boolean, sampleLabel: Boolean = true, kindLabel: Boolean = true) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    Box(contentAlignment = Alignment.Center, modifier = Modifier.fillMaxSize()) {
        // An encrypted note shows no preview: a lock and "Encrypted" (SYN-23).
        if (item.encrypted && item.kind == ItemKind.Note) {
            EncryptedTile()
            return@Box
        }
        // An encrypted notebook shows no page: a plain cover with a lock, a locked
        // notebook (PAG-25) a shield lock.
        if (item.encrypted && item.kind == ItemKind.Notebook) {
            EncryptedNotebookCover(locked = lockedNotebook)
            return@Box
        }
        if (item.kind == ItemKind.Folder) {
            org.inkstead.app.looks.FolderArt(item.color, item.symbol)
            return@Box
        }
        val icon: @Composable () -> Unit = {
            Icon(
                painterResource(iconFor(item.kind, item.path)),
                contentDescription = null,
                tint = if (item.kind == ItemKind.Folder) ink.accent else ink.outlineStrong,
                modifier = Modifier.size(40.dp),
            )
        }
        val repository = LocalInkRepository.current
        val sample = remember { AppSettings.forApp(context).sampleFolder }
        // PDFs show their first page and EPUBs their cover (DOC-14).
        if (item.kind == ItemKind.File && DocFiles.isDocument(item.path) && repository != null && repository.core.isNative) {
            DocumentThumbnail(repository, item, fallback = icon)
            if (kindLabel) TileKindLabel(item.path.substringAfterLast('.', "").uppercase(), Modifier.align(Alignment.BottomEnd))
        } else if (item.kind == ItemKind.Notebook && item.path == sample && repository != null) {
            // The sample shows its first page (flow 1, Q-UI-14).
            SamplePage(repository, item)
            if (sampleLabel) TileKindLabel(stringResource(R.string.tile_sample), Modifier.align(Alignment.BottomEnd))
        } else if (item.kind == ItemKind.Notebook) {
            // M9: the notebook's cover from the core; the plain look is a colored cover
            // with its title on a label, as in flow 1.
            org.inkstead.app.looks.NotebookCover(item, fallback = { PlainCover(item) })
        } else {
            icon()
        }
    }
}

/** The kind on a paper tile ("PDF", "Sample"), bottom end, in the quiet chip of flow 1. */
@Composable
private fun TileKindLabel(text: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Text(
        text,
        style = MaterialTheme.typography.labelSmall,
        color = ink.onSurfaceMuted,
        modifier = modifier
            .padding(Spacing.s2)
            .background(ink.surfaceSunken, RoundedCornerShape(InkTokens.Radius.s))
            .padding(horizontal = 6.dp, vertical = 2.dp),
    )
}

/** Cover colors from the pen palette, picked by a stable key so a notebook keeps its color. */
private val coverColors = listOf(
    InkTokens.Ink.inkBlue, InkTokens.Ink.inkRed, InkTokens.Ink.inkGreen, InkTokens.Ink.inkPurple, InkTokens.Ink.inkOrange,
    InkTokens.Ink.inkBrown, InkTokens.Ink.inkPink, InkTokens.Ink.inkOlive, InkTokens.Ink.inkLightBlue,
)

/** The color of a notebook without a cover of its own, stable for its path. */
internal fun plainCoverColor(item: LibraryItem): Color = coverColors[item.path.sumOf { it.code } % coverColors.size]

/** A notebook without a cover of its own: a colored cover with its title on a white label. */
@Composable
private fun PlainCover(item: LibraryItem) {
    val ink = LocalInkColors.current
    Box(Modifier.fillMaxSize().background(plainCoverColor(item))) {
        Text(
            shownName(item),
            style = MaterialTheme.typography.labelMedium,
            color = NotebookTileTokens.label(ink),
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier
                .padding(start = Spacing.s6, end = Spacing.s4, top = Spacing.s6)
                .fillMaxWidth()
                .background(NotebookTileTokens.labelFill(ink), RoundedCornerShape(InkTokens.Radius.s))
                .padding(Spacing.s2),
        )
    }
}

/** The sample notebook's first page, drawn from its saved SVG preview on the page color. */
@Composable
private fun SamplePage(repository: org.inkstead.app.editor.InkRepository, item: LibraryItem) {
    val ink = LocalInkColors.current
    val thumb by produceState<org.inkstead.app.editor.Thumbnail?>(null, item.path, item.modifiedMs) {
        value = withContext(Dispatchers.IO) {
            runCatching {
                val folder = repository.fileOf(item.path) ?: return@runCatching null
                val pages = org.json.JSONObject(java.io.File(folder, "book.json").readText()).getJSONArray("pages")
                val first = (0 until pages.length()).map { pages.getJSONObject(it) }.minByOrNull { it.optString("order") }
                    ?: return@runCatching null
                // The preview's white sheet is left out, so the page color of the theme shows.
                val svg = java.io.File(folder, first.getString("id") + ".svg").readText()
                    .replace(Regex("<rect width=\"[^\"]*\" height=\"[^\"]*\" fill=\"#FFFFFF\"/>"), "")
                org.inkstead.app.editor.loadThumbnail(svg) { src -> java.io.File(folder, src) }
            }.getOrNull()
        }
    }
    Canvas(Modifier.fillMaxSize().testTag("samplePage")) {
        drawRect(ink.page)
        val t = thumb ?: return@Canvas
        val img = t.image
        val k = minOf(size.width / img.viewWidth, size.height / img.viewHeight)
        withTransform({
            translate((size.width - img.viewWidth * k) / 2, (size.height - img.viewHeight * k) / 2)
            scale(k, k, pivot = Offset.Zero)
            translate(-img.viewX, -img.viewY)
        }) {
            drawThumbnail(t)
        }
    }
}

/** The small lock next to the name of an encrypted note, notebook or folder (SYN-23). */
@Composable
fun LockBadge(modifier: Modifier = Modifier) {
    Icon(
        painterResource(R.drawable.ic_lock),
        contentDescription = stringResource(R.string.enc_encrypted_label),
        tint = LocalInkColors.current.onSurfaceMuted,
        modifier = modifier.size(14.dp).testTag("lockBadge"),
    )
}

/** The card of an encrypted note: no text preview, a lock and "Encrypted". */
@Composable
private fun EncryptedTile() {
    val ink = LocalInkColors.current
    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.testTag("encryptedTile")) {
        Icon(painterResource(R.drawable.ic_lock), contentDescription = null, tint = ink.outlineStrong, modifier = Modifier.size(40.dp))
        Text(
            stringResource(R.string.enc_encrypted_label),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(top = Spacing.s2),
        )
    }
}

/** The card of an encrypted notebook: the cover colour and a lock, no page preview. */
@Composable
private fun EncryptedNotebookCover(locked: Boolean = false) {
    val ink = LocalInkColors.current
    val description = if (locked) stringResource(R.string.applock_locked_notebook) else null
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .fillMaxSize()
            .background(ink.accentContainer)
            .testTag(if (locked) "lockedNotebookCover" else "encryptedNotebookCover"),
    ) {
        Icon(
            painterResource(if (locked) R.drawable.ic_lock_shield else R.drawable.ic_lock),
            contentDescription = description,
            tint = ink.accent,
            modifier = Modifier.size(40.dp),
        )
    }
}

/** A locked notebook (PAG-25), by the encryption status. */
@Composable
internal fun isLockedNotebook(item: LibraryItem): Boolean {
    val encryption = LocalEncryption.current ?: return item.titleHidden
    return item.titleHidden || org.inkstead.app.encryption.LockedNotebookText.isLocked(item, encryption.model.status)
}

/** The item's name, or "Locked notebook" while the core hides a locked notebook's title. */
@Composable
fun shownName(item: LibraryItem): String =
    if (item.titleHidden) stringResource(R.string.applock_locked_notebook) else item.name

/** A row in the list view: icon, name, kind and folder or date, size. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun ItemRow(
    item: LibraryItem,
    actions: ItemActions?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    showFolder: Boolean = false,
    trailing: (@Composable () -> Unit)? = null,
    /** #313: null when not selecting; otherwise whether this item is picked (a tap toggles it). */
    picked: Boolean? = null,
    /** The Lumen library (LumenFlags): the menu with the board's icons. */
    lumen: Boolean = false,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    var menu by remember { mutableStateOf(false) }
    val menuActions = actions.takeIf { picked == null }
    val showMenu by rememberUpdatedState { if (menuActions != null) menu = true }
    Box(modifier) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
            modifier = Modifier
                .fillMaxWidth()
                .combinedClickable(role = Role.Button, onClick = onClick, onLongClick = { if (picked != null) onClick() else showMenu() })
                .onSecondaryClick { showMenu() }
                .itemActions(item, menuActions)
                .heightIn(min = 56.dp)
                .inkOpenSource(item.path)
                .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                .testTag("item-${item.name}"),
        ) {
            // M9: a folder's symbol and color, a notebook in its built-in cover's color.
            val (rowIcon, rowTint) = org.inkstead.app.looks.smallIconFor(
                item,
                iconFor(item.kind, item.path),
                if (item.kind == ItemKind.Folder) ink.accent else ink.onSurfaceMuted,
            )
            if (picked != null) SelectCheck(picked)
            Icon(painterResource(rowIcon), contentDescription = null, tint = rowTint)
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    if (item.encrypted) LockBadge(Modifier.padding(end = Spacing.s1))
                    Text(
                        shownName(item),
                        style = MaterialTheme.typography.bodyLarge,
                        color = ink.onSurface,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    if (item.pinned) org.inkstead.app.looks.PinMark(Modifier.padding(start = Spacing.s1))
                }
                // Dates and sizes are formatted once per item, not on every recomposition while a list scrolls.
                val detail = remember(item, showFolder, context) { buildList {
                    add(kindLabel(context, item.kind))
                    if (showFolder) add(folderLabel(context, item.parent))
                    if (item.kind == ItemKind.Folder) {
                        add(context.resources.getQuantityString(R.plurals.item_count, item.childCount, item.childCount))
                    } else {
                        add(formatDate(context, item.modifiedMs))
                        if (item.size > 0) add(formatSize(context, item.size))
                    }
                }.filter { it.isNotEmpty() }.joinToString(" · ") }
                Text(detail, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            trailing?.invoke()
        }
        ItemMenu(item, menuActions, menu, lumen) { menu = false }
    }
}

/**
 * An empty state (UI-16): an icon, one sentence (with an optional line under it) and actions,
 * one primary, never an error tone. The same parts and sizes as the iPad's InkEmptyState
 * and HarmonyOS's EmptyState. E-ink mode leaves the icon out.
 */
@Composable
fun EmptyState(
    text: String,
    modifier: Modifier = Modifier,
    @androidx.annotation.DrawableRes icon: Int? = null,
    detail: String? = null,
    primary: Pair<String, () -> Unit>? = null,
    secondary: Pair<String, () -> Unit>? = null,
    tertiary: Pair<String, () -> Unit>? = null,
) {
    val ink = LocalInkColors.current
    val eink = LocalAppSettings.current?.display?.eink == true
    Box(contentAlignment = Alignment.Center, modifier = modifier.fillMaxSize().testTag("emptyState")) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(Spacing.s3),
            modifier = Modifier
                .widthIn(max = 420.dp)
                .padding(Spacing.s8),
        ) {
            if (icon != null && !eink) {
                Icon(painterResource(icon), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(48.dp))
            }
            Text(text, style = MaterialTheme.typography.titleMedium, color = ink.onSurface, textAlign = TextAlign.Center)
            if (detail != null) {
                Text(detail, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, textAlign = TextAlign.Center)
            }
            if (primary != null || secondary != null || tertiary != null) {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s2, Alignment.CenterHorizontally), modifier = Modifier.padding(top = Spacing.s2)) {
                    primary?.let { (label, action) ->
                        InkButton(label, action)
                    }
                    secondary?.let { (label, action) -> InkButton(label, action, style = InkButtonStyle.Quiet) }
                    tertiary?.let { (label, action) -> InkButton(label, action, style = InkButtonStyle.Quiet) }
                }
            }
        }
    }
}

/** Create or rename after checking the item's own folder, including when a suggestion is accepted. */
@Composable
internal fun LibraryNameDialog(
    repository: InkRepository,
    parent: String,
    onDismiss: () -> Unit,
    onError: () -> Unit,
    item: LibraryItem? = null,
    onSaved: (LibraryItem) -> Unit,
) {
    val initial = item?.name ?: stringResource(R.string.new_folder_name)
    var draft by remember(repository, parent, item?.path) { mutableStateOf(initial) }
    var suggestion by remember(repository, parent, item?.path) { mutableStateOf<String?>(null) }
    var saving by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    fun submit(name: String) {
        if (saving) return
        draft = name
        saving = true
        scope.launch {
            try {
                val (alternative, saved) = repository.io {
                    synchronized(this) {
                        val siblings = listFolder(parent, SortOrder.Default)
                        val free = LibraryNaming.clash(name, item?.kind ?: ItemKind.Folder, siblings, item?.path)
                        free to if (free != null) null else if (item == null) createFolder(parent, name) else renameItem(item.path, name)
                    }
                }
                suggestion = alternative
                if (saved != null) {
                    repository.changed()
                    onSaved(saved)
                }
            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                suggestion = null
                onError()
            } finally {
                saving = false
            }
        }
    }

    val free = suggestion
    if (free == null) {
        NameDialog(
            title = stringResource(when (item?.kind) {
                null -> R.string.new_folder
                ItemKind.Notebook -> R.string.rename_notebook
                ItemKind.Note -> R.string.rename_note
                ItemKind.Folder -> R.string.rename_folder
                ItemKind.File -> R.string.rename_file
            }),
            initial = draft,
            confirmLabel = stringResource(if (item == null) R.string.create else R.string.action_rename),
            onDismiss = { if (!saving) onDismiss() },
            placeholder = if (item == null) stringResource(R.string.name_placeholder_folder) else null,
            enabled = !saving,
            onConfirm = ::submit,
        )
    } else {
        fun editName() { if (!saving) suggestion = null }
        InkAlertDialog(
            onDismissRequest = ::editName,
            title = { Text(stringResource(R.string.library_name_used, isolate(draft))) },
            confirmButton = {
                InkButton(
                    stringResource(R.string.library_use_name, isolate(free)),
                    { submit(free) },
                    style = InkButtonStyle.Quiet,
                    enabled = !saving,
                    modifier = Modifier.testTag("nameClashUse"),
                )
            },
            dismissButton = {
                InkButton(
                    stringResource(R.string.library_choose_name),
                    ::editName,
                    style = InkButtonStyle.Quiet,
                    enabled = !saving,
                    modifier = Modifier.testTag("nameClashEdit"),
                )
            },
        )
    }
}

/** Asks for a name: new folder, new note, rename. */
@Composable
fun NameDialog(
    title: String,
    initial: String,
    confirmLabel: String,
    onDismiss: () -> Unit,
    /** What the field asks for while empty ("Folder name"); the title otherwise. */
    placeholder: String? = null,
    enabled: Boolean = true,
    onConfirm: (String) -> Unit,
) {
    var value by remember { mutableStateOf(TextFieldValue(initial, TextRange(0, initial.length))) }
    val focus = remember { FocusRequester() }
    val valid = enabled && LibraryPaths.cleanName(value.text) != null
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            InkTextField(
                value,
                { value = it },
                title,
                modifier = Modifier
                    .fillMaxWidth()
                    .focusRequester(focus)
                    .testTag("nameField"),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions(onDone = { if (valid) onConfirm(value.text.trim()) }),
                placeholder = placeholder,
                showLabel = false,
            )
        },
        confirmButton = {
            InkButton(confirmLabel, { onConfirm(value.text.trim()) }, style = InkButtonStyle.Quiet, enabled = valid, modifier = Modifier.testTag("nameConfirm"))
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
    LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }
}

@Composable
fun ConfirmDialog(
    title: String,
    text: String,
    confirmLabel: String,
    /** False for a confirm that loses nothing, such as "Encrypt this folder?". */
    destructive: Boolean = true,
    onDismiss: () -> Unit,
    onConfirm: () -> Unit,
) {
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = { Text(text) },
        confirmButton = {
            InkButton(
                confirmLabel, onConfirm, modifier = Modifier.testTag("confirm"),
                style = if (destructive) InkButtonStyle.QuietDanger else InkButtonStyle.Quiet,
            )
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

/** Selects existing library items for the empty folder's Move here action. */
@Composable
internal fun MoveHereDialog(
    repository: InkRepository,
    target: String,
    onDismiss: () -> Unit,
    onMove: (List<LibraryItem>) -> Unit,
) {
    val context = LocalContext.current
    var items by remember(repository, target) { mutableStateOf<List<LibraryItem>?>(null) }
    var failed by remember(repository, target) { mutableStateOf(false) }
    var selection by remember(repository, target) { mutableStateOf(LibrarySelection()) }
    LaunchedEffect(repository, target, repository.revision) {
        try {
            items = repository.io { moveHereCandidates(target) }
            failed = false
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            failed = true
        }
    }
    val selected = items.orEmpty().filter { it.path in selection.picked }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.move_title_to, isolate(LibraryPaths.fileName(target)))) },
        text = {
            when {
                failed -> Text(stringResource(R.string.library_error))
                items == null -> Text(stringResource(R.string.library_loading))
                items.orEmpty().isEmpty() -> Text(stringResource(R.string.move_here_no_items))
                else -> LazyColumn(Modifier.heightIn(max = 360.dp).testTag("moveHereList")) {
                    items(items.orEmpty(), key = { it.path }) { item ->
                        val parent = item.parent.ifEmpty { folderLabel(context, "") }
                        InkCheckboxRow(
                            label = stringResource(
                                R.string.move_here_item,
                                isolate(shownName(item)),
                                kindLabel(context, item.kind),
                                isolate(parent),
                            ),
                            checked = item.path in selection.picked,
                            onCheckedChange = { selection = selection.toggleForMove(item.path) },
                            modifier = Modifier.testTag("moveHereItem-${item.path}"),
                        )
                    }
                }
            }
        },
        confirmButton = {
            InkButton(
                stringResource(R.string.move_here), { onMove(selected) },
                style = InkButtonStyle.Quiet, enabled = !failed && selected.isNotEmpty(),
                modifier = Modifier.testTag("moveHereConfirm"),
            )
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

/**
 * "Move to…": browse the folder tree and pick a destination. The item itself (and, for a folder,
 * everything inside it) is not offered.
 */
@Composable
fun MoveDialog(
    repository: InkRepository,
    item: LibraryItem,
    onDismiss: () -> Unit,
    onMove: (String) -> Unit,
) = MoveDialog(repository, listOf(item), onDismiss, onMove)

/** "Move to…" for several items at once (#313): none of them, nor what is inside them, is offered. */
@Composable
fun MoveDialog(
    repository: InkRepository,
    items: List<LibraryItem>,
    onDismiss: () -> Unit,
    onMove: (String) -> Unit,
) {
    val context = LocalContext.current
    val item = items.first()
    var folder by remember { mutableStateOf(item.parent) }
    var folders by remember { mutableStateOf<List<LibraryItem>>(emptyList()) }
    LaunchedEffect(folder) {
        folders = runCatching {
            repository.io { listFolder(folder, SortOrder.Default) }
        }.getOrDefault(emptyList()).filter { f -> f.kind == ItemKind.Folder && items.none { LibraryPaths.isInside(f.path, it.path) } }
    }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Text(
                if (items.size == 1) {
                    stringResource(R.string.move_title, isolate(shownName(item)))
                } else {
                    pluralStringResource(R.plurals.select_move_title, items.size, items.size)
                },
            )
        },
        text = {
            Column {
                Text(
                    folderLabel(context, folder),
                    style = MaterialTheme.typography.labelLarge,
                    color = LocalInkColors.current.onSurfaceMuted,
                    modifier = Modifier.padding(bottom = Spacing.s2),
                )
                LazyColumn(Modifier.heightIn(max = 360.dp).testTag("moveList")) {
                    if (folder.isNotEmpty()) {
                        item(key = "..") {
                            PickerRow(R.drawable.ic_back, stringResource(R.string.move_up)) { folder = LibraryPaths.parentOf(folder) }
                        }
                    }
                    items(folders, key = { it.path }) { f ->
                        val (icon, tint) = org.inkstead.app.looks.smallIconFor(f, R.drawable.ic_folder, LocalInkColors.current.onSurfaceMuted)
                        PickerRow(icon, f.name, tint) { folder = f.path }
                    }
                }
                if (folders.isEmpty() && folder.isEmpty()) {
                    Text(stringResource(R.string.move_no_folders), style = MaterialTheme.typography.bodyMedium)
                }
            }
        },
        confirmButton = {
            InkButton(stringResource(R.string.move_here), { onMove(folder) }, style = InkButtonStyle.Quiet, enabled = items.any { it.parent != folder }, modifier = Modifier.testTag("moveHere"))
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

@Composable
private fun PickerRow(
    @DrawableRes icon: Int,
    label: String,
    tint: androidx.compose.ui.graphics.Color = LocalInkColors.current.onSurfaceMuted,
    onClick: () -> Unit,
) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = Size.hitTarget)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = Spacing.s2),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = tint)
        Text(label, style = MaterialTheme.typography.bodyLarge, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Spacer(Modifier.weight(1f))
    }
}

/** A plain section header in lists. */
@Composable
fun SectionLabel(text: String, modifier: Modifier = Modifier) {
    Text(
        text = text,
        style = MaterialTheme.typography.labelMedium,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = modifier
            .padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s4, bottom = Spacing.s1),
    )
}
