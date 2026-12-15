// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import android.os.Handler
import android.os.Looper
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.PermanentDrawerSheet
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.movableContentOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import org.inkstead.app.R
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.encryption.EncryptionStatus
import org.inkstead.app.encryption.EncryptionText
import org.inkstead.app.history.HistoryBridge
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.lumen.shell.LumenNav
import org.inkstead.app.lumen.shell.LumenRailFrame
import org.inkstead.app.lumen.shell.LumenShellSize
import org.inkstead.app.lumen.shell.LocalDrawerAction
import org.inkstead.app.ui.Place
import org.inkstead.app.ui.iconFor
import org.inkstead.app.workspace.WorkspaceState
import org.inkstead.app.workspace.tabName
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.navigationFill

/*
 * The Lumen Markdown editor on a tablet (board Tablet-Markdown, Tablet-Markdown-Portrait): the open notes as document
 * tabs under the editor's title bar, and the library's sidebar beside the editor (a rail in a medium window). Only
 * with the Lumen shell and Markdown areas on, in a window of tablet width; the phone and the old design keep their
 * editor as it was.
 */

/** The sessions behind the document tabs; null outside the Lumen tablet editor, where the editor owns its note. */
val LocalNoteTabSessions = staticCompositionLocalOf<NoteTabSessions?> { null }

/** The document tab strip the editor shows under its title bar; null where there is none. */
val LocalNoteTabStrip = staticCompositionLocalOf<(@Composable () -> Unit)?> { null }

/** True while the library's sidebar or rail sits beside the editor: the title bar then has no Back of its own. */
val LocalLumenEditingFrame = staticCompositionLocalOf { false }

/**
 * Whether [path] is an encrypted note: sealed (`.md.age`), listed as encrypted, or inside an encrypted folder. Without
 * a [status] (no encryption in this build or library) only the sealed name tells.
 */
fun isEncryptedNotePath(path: String, status: EncryptionStatus?): Boolean {
    if (path.endsWith(EncryptionText.ENCRYPTED_SUFFIX)) return true
    if (status == null) return false
    if (EncryptionText.isEncryptedNote(status, path)) return true
    val above = LibraryPaths.ancestry(LibraryPaths.parentOf(path))
    return above.any { it in status.encryptedFolders }
}

/**
 * True when the library locked, or its encryption changed, after the editor of [path] opened and [path] is an
 * encrypted note. Then nothing of it may show any more (as the lists drop what they read before a lock).
 */
@Composable
fun lockedSinceOpened(repository: InkRepository, path: String): Boolean {
    val revision = repository.encryptionRevision
    var openedAt by remember(path) { androidx.compose.runtime.mutableIntStateOf(revision) }
    val model = org.inkstead.app.encryption.LocalEncryption.current?.model
    val status = model?.status
    if (status != null && !status.unlocked && isEncryptedNotePath(path, status)) return true
    if (revision == openedAt) return false
    // The status is read again after the change, off the main thread: until that read is in, the old status may
    // still say "unlocked". Only a status read after the change may open the note again.
    val readAtChange = remember(path, revision) { model?.revision }
    if (!isEncryptedNotePath(path, status)) return false
    if (model != null && readAtChange != null && model.revision > readAtChange && status?.unlocked == true) {
        // Unlocked again: the tab opens its note afresh from the core (its old session was closed at the lock).
        SideEffect { openedAt = revision }
        return false
    }
    return true
}

/**
 * The note sessions behind the document tabs of this window. [enabled] while the Lumen tablet editor can show; off,
 * every note that no editor holds is saved and closed. Only the tabs in [openPaths] keep a session. Every kept note is
 * saved when the app goes to the background, and an encrypted one is closed as soon as the library locks.
 */
@Composable
fun rememberNoteTabSessions(
    repository: InkRepository,
    openPaths: List<String>,
    enabled: Boolean,
    onSaveFailed: (Throwable) -> Unit = {},
): NoteTabSessions {
    val untitled = stringResource(R.string.new_note_name)
    val fallbackFailed by rememberUpdatedState(onSaveFailed)
    val tabs = remember(repository) {
        val main = Handler(Looper.getMainLooper())
        lateinit var holder: NoteTabSessions
        holder = NoteTabSessions(
            // A failed save reaches the main thread (openNote) and goes to the editor on screen.
            open = { path -> runCatching { repository.openNote(path) { e -> holder.onSaveFailed(e) } }.getOrNull()?.let { (s, saver) -> NoteTabSession(s, saver) } },
            closed = { path ->
                // As the editor does when a note closes: a version when it changed (ORG-12), and the first heading as
                // the name of an untitled note.
                HistoryBridge.checkpointLater(repository.library, path)
                repository.nameFromHeading(path, untitled)
            },
            dispatch = { task ->
                if (Looper.myLooper() == Looper.getMainLooper()) task() else main.post(task)
            },
            fallbackSaveFailed = { e -> fallbackFailed(e) },
        )
        holder
    }
    // Where each tab was survives the process (the tabs themselves are the core's workspace): read when the window
    // is saved, so the note on screen counts with the place it has now.
    val savedPlaces = rememberSaveable(saver = SavedPlaces.Saver) { SavedPlaces(emptyMap()) }
    remember(tabs) {
        tabs.restorePlaces(savedPlaces.restored)
        savedPlaces.read = { tabs.places() }
        true
    }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, tabs) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_PAUSE || event == Lifecycle.Event.ON_STOP) tabs.flushAll()
        }
        lifecycle.addObserver(observer)
        onDispose {
            lifecycle.removeObserver(observer)
            tabs.releaseAll()
        }
    }
    // A lock, or a note encrypted elsewhere: an encrypted note keeps nothing in memory, as the lists drop their cache.
    val revision = repository.encryptionRevision
    val status = org.inkstead.app.encryption.LocalEncryption.current?.model?.status
    remember(tabs, revision) {
        tabs.releaseWhere { isEncryptedNotePath(it, status) }
        true
    }
    SideEffect {
        if (enabled) tabs.keepOnly(openPaths) else tabs.releaseAll()
    }
    return tabs
}

/** The tabs' places in the window's saved state: [restored] from the last one, [read] for the next. */
private class SavedPlaces(val restored: Map<String, NoteTabPlace>) {
    var read: () -> Map<String, NoteTabPlace> = { restored }

    companion object {
        val Saver = androidx.compose.runtime.saveable.Saver<SavedPlaces, ArrayList<Any>>(
            save = { NoteTabSessions.flatten(it.read()) },
            restore = { SavedPlaces(NoteTabSessions.unflatten(it)) },
        )
    }
}

/**
 * The document tabs (board `.mk-tabs`): a 36 dp pill per open item, its icon, its name and Close, the one in front on
 * the navigation fill; New note after the last. Tapping a tab brings it to the front.
 */
@Composable
fun LumenDocTabStrip(state: WorkspaceState, onNewTab: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val w = state.workspace
    val list = rememberLazyListState()
    LaunchedEffect(w.active, w.tabs.size) { if (w.active in w.tabs.indices) list.animateScrollToItem(w.active) }
    LazyRow(
        state = list,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(6.dp),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(start = 16.dp, end = 16.dp),
        modifier = modifier
            .fillMaxWidth()
            .background(ink.surface)
            .drawBehind {
                val y = size.height - 0.5.dp.toPx()
                drawLine(ink.outline, Offset(0f, y), Offset(size.width, y), strokeWidth = 1.dp.toPx())
            }
            .padding(bottom = 6.dp)
            .testTag("lumenDocTabs"),
    ) {
        itemsIndexed(w.tabs, key = { _, t -> t.path }) { i, tab ->
            LumenDocTab(
                name = tabName(tab.path),
                icon = tabIcon(tab.path),
                active = i == w.active,
                onClick = { state.update(state.workspace.activate(state.workspace.indexOf(tab.path))) },
                onClose = { state.close(tab.path) },
            )
        }
        item(key = "lumenDocTabNew") {
            InkIconButton(
                painterResource(R.drawable.ic_plus),
                stringResource(R.string.new_note),
                onNewTab,
                modifier = Modifier.testTag("lumenDocTabNew"),
                tint = ink.onSurface,
            )
        }
    }
}

@Composable
private fun LumenDocTab(name: String, icon: Int, active: Boolean, onClick: () -> Unit, onClose: () -> Unit) {
    val ink = LocalInkColors.current
    val eink = LocalEink.current
    val pill = RoundedCornerShape(18.dp)
    val fill = if (active) ink.navigationFill else androidx.compose.ui.graphics.Color.Transparent
    // E-ink: the selected pill is black with a white label (the kit's e-ink selection).
    val label = when {
        active && eink -> ink.surface
        active -> ink.onSurface
        else -> ink.onSurfaceMuted
    }
    val closeLabel = stringResource(R.string.ws_close_tab)
    // The whole row is 48 dp tall to touch; the pill drawn inside is the board's 36 dp.
    Box(Modifier.heightIn(min = 48.dp), contentAlignment = Alignment.Center) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .heightIn(min = 36.dp)
                .clip(pill)
                .background(fill)
                .clickable(role = Role.Tab, onClick = onClick)
                .semantics {
                    selected = active
                    customActions = listOf(CustomAccessibilityAction(closeLabel) { onClose(); true })
                }
                .padding(start = 12.dp)
                .testTag("lumenDocTab"),
        ) {
            Icon(painterResource(icon), contentDescription = null, tint = label, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(6.dp))
            Text(
                name,
                style = MaterialTheme.typography.labelLarge.copy(fontSize = 14.sp, lineHeight = 20.sp, fontWeight = FontWeight.Medium),
                color = label,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.widthIn(max = 200.dp),
            )
            // Close: the board's 16 dp cross in a 28 by 36 dp target inside the pill, as a Material input chip's.
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .padding(start = 2.dp)
                    .size(width = 28.dp, height = 36.dp)
                    .clickable(onClickLabel = closeLabel, role = Role.Button, onClick = onClose)
                    .semantics { contentDescription = closeLabel }
                    .testTag("lumenDocTabClose"),
            ) {
                Icon(painterResource(R.drawable.ic_close), contentDescription = null, tint = label, modifier = Modifier.size(16.dp))
            }
            Spacer(Modifier.width(4.dp))
        }
    }
}

private fun tabIcon(path: String): Int = when {
    path.endsWith(".ink") -> iconFor(ItemKind.Notebook)
    path.endsWith(".md") || path.endsWith(EncryptionText.ENCRYPTED_SUFFIX) -> iconFor(ItemKind.Note)
    else -> iconFor(ItemKind.File, path)
}

/**
 * The library's navigation beside an open note on a tablet (board Tablet-Markdown): [LumenNav.Drawer] the 296 dp
 * sidebar, collapsible to the rail; [LumenNav.Rail] the 96 dp rail with its menu opening the drawer over the editor.
 * A place picked there leaves the documents for that place; the tabs stay.
 */
@Composable
fun LumenEditingFrame(
    nav: LumenNav,
    place: Place,
    root: Place,
    extraPlaces: Boolean,
    sidebar: @Composable ColumnScope.(onDone: () -> Unit) -> Unit,
    onPlace: (Place) -> Unit,
    onOpenSettings: () -> Unit,
    newButton: @Composable () -> Unit,
    syncButton: @Composable () -> Unit,
    content: @Composable (Modifier) -> Unit,
) {
    val ink = LocalInkColors.current
    var collapsed by rememberSaveable { mutableStateOf(false) }
    val latestContent by rememberUpdatedState(content)
    // Keep the editor alive across sidebar collapse/expand and Drawer/Rail width changes.
    val body = remember { movableContentOf<Modifier> { latestContent(it) } }
    CompositionLocalProvider(LocalLumenEditingFrame provides true) {
        if (nav == LumenNav.Drawer && !collapsed) {
            Row(Modifier.fillMaxSize().testTag("lumenEditingFrame")) {
                PermanentDrawerSheet(
                    modifier = Modifier.width(LumenShellSize.drawer).fillMaxHeight().testTag("sidebar"),
                    drawerContainerColor = ink.surfaceGrouped,
                    drawerTonalElevation = 0.dp,
                ) {
                    val collapse: @Composable () -> Unit = {
                        InkIconButton(
                            painterResource(R.drawable.ic_menu),
                            stringResource(R.string.lumen_shell_collapse_drawer),
                            { collapsed = true },
                            modifier = Modifier.testTag("collapseDrawer"),
                            tint = ink.onSurface,
                        )
                    }
                    CompositionLocalProvider(LocalDrawerAction provides collapse) { sidebar {} }
                }
                body(Modifier.weight(1f).fillMaxHeight())
            }
        } else {
            Box(Modifier.fillMaxSize().testTag("lumenEditingFrame")) {
                LumenRailFrame(
                    place, extraPlaces, root, sidebar, onPlace, onOpenSettings,
                    newButton = newButton,
                    syncButton = syncButton,
                    expand = if (nav == LumenNav.Drawer) ({ collapsed = false }) else null,
                    main = { body(it) },
                )
            }
        }
    }
}
