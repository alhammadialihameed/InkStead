// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.workspace

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.lumen.shell.LocalLumenShell
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.ui.OpenDoc
import org.inkstead.app.ui.TouchGate
import org.inkstead.app.ui.iconFor
import kotlin.math.roundToInt
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkTextField

/**
 * The workspace of one window: the [Workspace] as Compose state, what each tab shows, and
 * whether the workspace covers the library. Every change is saved through [store] (the open
 * library's) and replaced
 * by what the core returns. A [persistent] false window (one opened with "Open in new window")
 * keeps its tabs to itself.
 */
@Stable
class WorkspaceState(private val store: () -> WorkspaceStore, private val scope: CoroutineScope, val persistent: Boolean) {
    var workspace by mutableStateOf(Workspace())
        private set

    /** True while the workspace covers the library. */
    var shown by mutableStateOf(false)

    /** The screen each tab opens, by path; restored tabs get theirs when they are first shown. */
    private val docs = mutableStateMapOf<String, OpenDoc>()

    /**
     * The page each open notebook or PDF shows now, by path. Saved with the tabs, so a tab opens there again, but kept
     * out of [workspace]: scrolling changes the page again and again, and [workspace] is state the app around the
     * editor reads (the tabs, the document host), which a page change would rebuild each time.
     */
    private val pages = HashMap<String, String?>()
    private val saving = Mutex()

    fun docOf(path: String): OpenDoc? = docs[path]

    fun setDoc(path: String, doc: OpenDoc) {
        docs[path] = doc
    }

    fun update(next: Workspace) {
        if (next == workspace) return
        workspace = next
        if (next.isEmpty) shown = false
        val paths = next.tabs.mapTo(HashSet()) { it.path }
        docs.keys.filter { it !in paths }.forEach { docs.remove(it) }
        pages.keys.filter { it !in paths }.forEach { pages.remove(it) }
        if (!persistent) return
        save(next)
    }

    /** The page the tab of [path] shows now, saved so the tab opens there again; [workspace] stays as it is. */
    fun setPage(path: String, page: String?) {
        if (workspace.indexOf(path) < 0 || (pages.containsKey(path) && pages[path] == page)) return
        pages[path] = page
        if (persistent) save(workspace)
    }

    /** [w] with the pages the tabs show now. */
    private fun withPages(w: Workspace): Workspace = pages.entries.fold(w) { acc, (path, page) -> acc.withPage(path, page) }

    private fun save(next: Workspace) {
        scope.launch {
            saving.withLock {
                // The pages as they are now, read here on the main thread: [pages] changes only there, and a page
                // change while the store saves must not count as something the core changed.
                val toSave = withPages(next)
                val saved = withContext(Dispatchers.IO) { runCatching { store().save(toSave) }.getOrNull() } ?: return@withLock
                // Preserve local-only workspace state (scrollTogether and tab groups) when merging the core's reply.
                val merged = saved.copy(
                    scrollTogether = next.scrollTogether && saved.split != null,
                    groups = next.groups,
                ).normalized()
                if (workspace == next && merged != toSave) workspace = merged
            }
        }
    }

    fun relocateNote(from: String, to: String) {
        val next = workspace.relocated(from, to)
        if (next == workspace) return
        docs[to] = OpenDoc.Note(to)
        update(next)
    }

    /** Opens [doc] as a tab in front (or brings its tab there) and shows the workspace. */
    fun open(doc: OpenDoc) {
        val (path, page) = tabOf(doc)
        docs[path] = doc
        // Opened on a page (a search hit, a link): the tab opens there next time too.
        if (page != null) pages[path] = page
        update(workspace.open(path, page))
        shown = true
    }

    /**
     * Shows [doc] beside the tab of [from]: [from] stays in the leading pane and [doc] opens (or
     * moves) to the trailing one (flow 4, Side by side).
     */
    fun openBeside(from: String, doc: OpenDoc) {
        val (path, page) = tabOf(doc)
        docs[path] = doc
        if (page != null) pages[path] = page
        var next = workspace.open(path, page)
        next = next.activate(next.indexOf(from))
        update(next.openBeside(next.indexOf(path)))
        shown = true
    }

    /** True when the tab of [path] is one of the two sides of the split view. */
    fun isSplit(path: String): Boolean {
        val w = workspace
        return w.split != null && (w.activeTab?.path == path || w.splitTab?.path == path)
    }

    /** Closes the tab of [path], if open. */
    fun close(path: String) {
        val i = workspace.indexOf(path)
        if (i >= 0) update(workspace.close(i))
    }

    /**
     * Reads the saved tabs (at launch, or after another library opened). Tabs opened before it
     * finished, such as today's note at launch, stay open in front. With [show] the workspace
     * covers the library when there are tabs; without [keepPages] they open on their first page.
     */
    suspend fun restore(show: Boolean, keepPages: Boolean = true) {
        val loaded = withContext(Dispatchers.IO) { runCatching { store().load() }.getOrNull() } ?: Workspace()
        // "Resume where you left off" off: the tabs open on their first page.
        val saved = if (keepPages) loaded else loaded.copy(tabs = loaded.tabs.map { it.copy(page = null) })
        val opened = workspace
        val keep = docs.toMap()
        var next = saved
        opened.tabs.forEach { next = next.open(it.path, it.page) }
        opened.activeTab?.let { tab -> next = next.activate(next.indexOf(tab.path)) }
        docs.clear()
        docs.putAll(keep)
        pages.clear()
        workspace = saved
        update(next)
        shown = (show || shown) && !next.isEmpty
    }

    /** Another library opened: its own tabs, behind its library. */
    fun reload() {
        docs.clear()
        pages.clear()
        workspace = Workspace()
        shown = false
        if (persistent) scope.launch { restore(show = false) }
    }

    companion object {
        /** The tab of a screen: the item path, and the page for notebooks and PDFs. */
        fun tabOf(doc: OpenDoc): Pair<String, String?> = when (doc) {
            is OpenDoc.Notebook -> doc.path.ifEmpty { doc.encode() } to doc.pageId
            is OpenDoc.Note -> doc.path to null
            is OpenDoc.Document -> doc.path to doc.page?.toString()
            is OpenDoc.Knowledge -> doc.path to null
        }
    }
}

/** "Open in new window" (Android multi-window): the item opens in a window of its own. */
object WorkspaceWindow {
    /** The path a window opened with "Open in new window" shows. */
    const val EXTRA_PATH = "org.inkstead.app.extra.WINDOW_PATH"

    fun pathOf(context: Context): String? = context.findActivity()?.intent?.getStringExtra(EXTRA_PATH)

    /** Starts another window of the app next to this one with [path] open. */
    fun open(context: Context, path: String): Boolean {
        val activity = context.findActivity() ?: return false
        val intent = Intent(activity, activity.javaClass)
            .putExtra(EXTRA_PATH, path)
            .addFlags(Intent.FLAG_ACTIVITY_LAUNCH_ADJACENT or Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_MULTIPLE_TASK)
        return runCatching { activity.startActivity(intent) }.isSuccess
    }
}

internal fun Context.findActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findActivity()
    else -> null
}

/** The width of the divider between the panes. */
private val DIVIDER = 12.dp

@Composable
internal fun SingleDocumentMenuItems(dismiss: () -> Unit) {
    val actions = LocalSingleDocumentActions.current ?: return
    @Composable
    fun item(label: Int, icon: Int, tag: String, action: () -> Unit) {
        DropdownMenuItem(
            text = { Text(stringResource(label)) },
            leadingIcon = { Icon(painterResource(icon), contentDescription = null) },
            onClick = { dismiss(); action() },
            modifier = Modifier.testTag(tag),
        )
    }
    item(R.string.ws_library, R.drawable.ic_grid, "wsLibrary", actions.library)
    item(R.string.ws_new_tab, R.drawable.ic_plus, "wsNewTab", actions.newTab)
    HorizontalDivider()
}

/** Reader menus can use the workspace actions without adding a second title bar. */
class SingleDocumentActions(val library: () -> Unit, val newTab: () -> Unit)

val LocalSingleDocumentActions = androidx.compose.runtime.compositionLocalOf<SingleDocumentActions?> { null }

/**
 * The workspace: the tab strip, one pane or two with a divider, and the floating window. On
 * phones ([compact]) there is one pane only. [resolve] finds the screen of a restored tab (null
 * closes it); [pane] shows a screen, whose own close or back closes its tab.
 */
@Composable
fun WorkspaceScreen(
    state: WorkspaceState,
    compact: Boolean,
    resolve: suspend (WorkspaceTab) -> OpenDoc?,
    onNewTab: () -> Unit,
    // Lumen's tablet editor draws its own document tabs under the note's title bar (LumenDocTabStrip).
    lumenTabs: Boolean = false,
    pane: @Composable (doc: OpenDoc, onClose: () -> Unit, modifier: Modifier) -> Unit,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val w = state.workspace
    val active = w.activeTab ?: return
    val split = if (compact) null else w.splitTab
    val pip = if (compact) null else w.pipTab
    val scrollCoordinator = remember { WorkspaceScrollCoordinator() }
    scrollCoordinator.enabled = !compact && split != null && w.scrollTogether
    var confirmCloseAll by remember { mutableStateOf(false) }
    var showGroupDialog by remember { mutableStateOf(false) }
    // Back with nothing else to close shows the library; the tabs stay.
    BackHandler { state.shown = false }
    // A notebook that closed held back touches (TouchGate); they go to what shows now.
    LaunchedEffect(active.path, split?.path, pip?.path) {
        withFrameNanos { }
        TouchGate.release()
    }
    // A tab that changes sides or floats opens its editor again in the new place. Moving the
    // editor along (movableContentOf) left a notebook's SurfaceView at its old size and offset.
    fun paneOf(tab: WorkspaceTab, place: String): @Composable (Modifier) -> Unit = { modifier ->
        androidx.compose.runtime.key(tab.path, place) { TabPane(state, tab.path, resolve, pane, modifier) }
    }

    val showStrip = !lumenTabs && (!LocalLumenShell.current || w.tabs.size > 1)
    val actions = if (showStrip || lumenTabs) null else SingleDocumentActions({ state.shown = false }, onNewTab)
    val navigation = if (actions == null) Modifier else {
        val libraryLabel = stringResource(R.string.ws_library)
        val newTabLabel = stringResource(R.string.ws_new_tab)
        Modifier.onPreviewKeyEvent { event ->
            if (event.type == KeyEventType.KeyDown && event.isCtrlPressed && event.key == Key.O) {
                actions.newTab()
                true
            } else false
        }.semantics {
            customActions = listOf(
                CustomAccessibilityAction(libraryLabel) { actions.library(); true },
                CustomAccessibilityAction(newTabLabel) { actions.newTab(); true },
            )
        }
    }
    Column(Modifier.fillMaxSize().background(ink.surface).then(navigation).testTag("workspace")) {
        if (showStrip) {
            TabStrip(
                state = state,
                compact = compact,
                onNewTab = onNewTab,
                onNewWindow = { path ->
                    if (WorkspaceWindow.open(context, path)) state.close(path)
                },
                onRequestCloseAll = {
                    if (w.tabs.size > 1) confirmCloseAll = true else state.update(state.workspace.closeAll())
                },
                onRequestGroupNotes = { showGroupDialog = true },
            )
            HorizontalDivider(color = ink.outline)
        }
        BoxWithConstraints(
            Modifier
                .weight(1f)
                .fillMaxWidth()
                // With a single document the reader owns the top inset as well as the title.
                .then(if (showStrip) Modifier.consumeWindowInsets(WindowInsets.safeDrawing.only(WindowInsetsSides.Top)) else Modifier),
        ) {
            val total = maxWidth
            val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
            androidx.compose.runtime.CompositionLocalProvider(
                LocalSingleDocumentActions provides actions,
                LocalPaneDrag provides (split != null || pip != null),
                LocalWorkspaceScrollSync provides scrollCoordinator,
            ) {
                var ratio by remember(w.splitRatio) { mutableFloatStateOf(w.splitRatio) }
                val lead = total * ratio
                if (split != null) {
                    paneOf(split, "split")(Modifier.offset(x = lead + DIVIDER / 2).width(total - lead - DIVIDER / 2).fillMaxHeight())
                    val density = LocalDensity.current
                    val totalPx = with(density) { total.toPx() }
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .offset(x = lead - DIVIDER / 2)
                            .width(DIVIDER)
                            .fillMaxHeight()
                            .background(ink.surfaceSunken)
                            .draggable(
                                state = rememberDraggableState { dx ->
                                    ratio = (ratio + dx / totalPx).coerceIn(Workspace.MIN_RATIO, Workspace.MAX_RATIO)
                                },
                                orientation = Orientation.Horizontal,
                                reverseDirection = rtl,
                                onDragStopped = { state.update(state.workspace.withRatio(ratio)) },
                            )
                            .semantics { contentDescription = uiResources.getString(R.string.ws_divider) }
                            .testTag("wsDivider"),
                    ) {
                        Box(Modifier.width(4.dp).height(40.dp).clip(RoundedCornerShape(2.dp)).background(ink.outlineStrong))
                    }
                }
                if (pip != null) {
                    PipWindow(
                        title = tabName(pip.path),
                        onFront = { state.update(state.workspace.pipToFront()) },
                        onClose = { state.update(state.workspace.unfloat()) },
                        content = paneOf(pip, "pip"),
                    )
                }
                // The leading pane comes last, so its editor's Back wins over the others.
                paneOf(active, "active")(if (split != null) Modifier.width(lead - DIVIDER / 2).fillMaxHeight() else Modifier.fillMaxSize())
            }
        }
    }
    if (confirmCloseAll) {
        InkAlertDialog(
            onDismissRequest = { confirmCloseAll = false },
            modifier = Modifier.testTag("wsCloseAllDialog"),
            title = { Text(stringResource(R.string.ws_close_all_title)) },
            text = { Text(pluralStringResource(R.plurals.ws_close_all_body, w.tabs.size, w.tabs.size)) },
            confirmButton = {
                InkButton(
                    stringResource(R.string.ws_close_all),
                    onClick = {
                        confirmCloseAll = false
                        state.update(state.workspace.closeAll())
                    },
                    style = InkButtonStyle.Danger,
                    modifier = Modifier.testTag("wsCloseAllConfirm"),
                )
            },
            dismissButton = {
                InkButton(stringResource(R.string.cancel), { confirmCloseAll = false }, style = InkButtonStyle.Quiet)
            },
        )
    }
    if (showGroupDialog) {
        WorkspaceGroupDialog(
            workspace = w,
            onDismiss = { showGroupDialog = false },
            onAutoGroup = { rootLabel ->
                state.update(state.workspace.autoGroupByFolder(rootLabel))
                showGroupDialog = false
            },
            onCreateGroup = { name ->
                state.update(state.workspace.groupTabs(name, state.workspace.tabs.map { it.path }))
                showGroupDialog = false
            },
            onUngroup = { groupId ->
                state.update(state.workspace.ungroup(groupId))
            },
            onCloseGroup = { groupId ->
                state.update(state.workspace.closeGroup(groupId))
            },
        )
    }
}

/** One tab's screen; a restored tab first finds what it opens. */
@Composable
private fun TabPane(
    state: WorkspaceState,
    path: String,
    resolve: suspend (WorkspaceTab) -> OpenDoc?,
    pane: @Composable (doc: OpenDoc, onClose: () -> Unit, modifier: Modifier) -> Unit,
    modifier: Modifier,
) {
    val doc = state.docOf(path)
    if (doc == null) {
        LaunchedEffect(path) {
            val tab = state.workspace.tabs.firstOrNull { it.path == path } ?: return@LaunchedEffect
            val found = runCatching { resolve(tab) }.getOrNull()
            if (found != null) state.setDoc(path, found) else state.close(path)
        }
        Box(modifier.background(LocalInkColors.current.surface))
        return
    }
    // A new screen for the same tab (a search hit on another page) opens the editor again.
    androidx.compose.runtime.key(doc) {
        Box(modifier.testTag("wsPane")) { pane(doc, { state.close(path) }, Modifier.fillMaxSize()) }
    }
}

/** The tabs, the Library button, the split buttons and New tab. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun TabStrip(
    state: WorkspaceState,
    compact: Boolean,
    onNewTab: () -> Unit,
    onNewWindow: (String) -> Unit,
    onRequestCloseAll: () -> Unit,
    onRequestGroupNotes: () -> Unit,
) {
    val ink = LocalInkColors.current
    val w = state.workspace
    val list = rememberLazyListState()
    var overflowOpen by remember { mutableStateOf(false) }
    LaunchedEffect(w.active, w.tabs.size) { if (w.active in w.tabs.indices) list.animateScrollToItem(w.active) }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .background(ink.surface)
            .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal))
            .heightIn(min = 48.dp)
            .testTag("wsStrip"),
    ) {
        InkIconButton(painterResource(R.drawable.ic_grid), stringResource(R.string.ws_library), { state.shown = false }, modifier = Modifier.testTag("wsLibrary"), tint = ink.onSurface)
        LazyRow(state = list, verticalAlignment = Alignment.CenterVertically, modifier = Modifier.weight(1f)) {
            itemsIndexed(w.tabs, key = { _, t -> t.path }) { i, tab ->
                TabChip(
                    tab = tab,
                    groupName = w.groupOf(tab.path)?.name,
                    active = i == w.active,
                    beside = !compact && i == w.split,
                    floating = !compact && i == w.pip,
                    compact = compact,
                    canSplit = w.tabs.size > 1,
                    onClick = { state.update(state.workspace.activate(i)) },
                    onClose = { state.update(state.workspace.close(i)) },
                    onOpenBeside = { state.update(state.workspace.openBeside(i)) },
                    onFloat = { state.update(state.workspace.float(i)) },
                    onCloseOthers = { state.update(state.workspace.closeOthers(i)) },
                    onCloseAll = onRequestCloseAll,
                    onGroupNotes = onRequestGroupNotes,
                    onNewWindow = { onNewWindow(tab.path) },
                )
            }
        }
        if (!compact && w.split != null) {
            InkIconButton(
                painterResource(R.drawable.ic_link),
                stringResource(R.string.ws_scroll_together),
                { state.update(state.workspace.toggleScrollTogether()) },
                modifier = Modifier
                    .semantics { selected = w.scrollTogether }
                    .testTag("wsScrollTogether"),
                tint = if (w.scrollTogether) ink.accent else ink.onSurface,
            )
            InkIconButton(painterResource(R.drawable.ic_kb_repeat), stringResource(R.string.ws_swap), { state.update(state.workspace.swap()) }, modifier = Modifier.testTag("wsSwap"), tint = ink.onSurface)
            InkIconButton(painterResource(R.drawable.ic_kb_columns), stringResource(R.string.ws_close_split), { state.update(state.workspace.closeSplit()) }, modifier = Modifier.testTag("wsCloseSplit"), tint = ink.onSurface)
        }
        InkIconButton(painterResource(R.drawable.ic_plus), stringResource(R.string.ws_new_tab), onNewTab, modifier = Modifier.testTag("wsNewTab"), tint = ink.onSurface)
        Box {
            InkIconButton(
                painterResource(R.drawable.ic_more),
                stringResource(R.string.ws_more_actions),
                { overflowOpen = true },
                modifier = Modifier.testTag("wsMore"),
                tint = ink.onSurface,
            )
            InkDropdownMenu(expanded = overflowOpen, onDismissRequest = { overflowOpen = false }) {
                if (!compact && w.split != null) {
                    DropdownMenuItem(
                        text = {
                            Text(
                                if (w.scrollTogether) stringResource(R.string.ws_scroll_together_on)
                                else stringResource(R.string.ws_scroll_together),
                            )
                        },
                        onClick = {
                            overflowOpen = false
                            state.update(state.workspace.toggleScrollTogether())
                        },
                        modifier = Modifier.testTag("wsMenuScrollTogether"),
                    )
                }
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.ws_group_notes)) },
                    onClick = {
                        overflowOpen = false
                        onRequestGroupNotes()
                    },
                    modifier = Modifier.testTag("wsMenuGroupNotes"),
                )
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.ws_close_all)) },
                    onClick = {
                        overflowOpen = false
                        onRequestCloseAll()
                    },
                    modifier = Modifier.testTag("wsMenuCloseAll"),
                )
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun TabChip(
    tab: WorkspaceTab,
    groupName: String?,
    active: Boolean,
    beside: Boolean,
    floating: Boolean,
    compact: Boolean,
    canSplit: Boolean,
    onClick: () -> Unit,
    onClose: () -> Unit,
    onOpenBeside: () -> Unit,
    onFloat: () -> Unit,
    onCloseOthers: () -> Unit,
    onCloseAll: () -> Unit,
    onGroupNotes: () -> Unit,
    onNewWindow: () -> Unit,
) {
    val ink = LocalInkColors.current
    var menu by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(8.dp)
    // Visible panes already name themselves. Keep their tabs named for TalkBack.
    val namedByPane = LocalLumenShell.current && (active || beside || floating)
    val openBesideLabel = stringResource(R.string.ws_open_beside)
    val floatLabel = stringResource(R.string.ws_float)
    val closeLabel = stringResource(R.string.ws_close)
    val closeOthersLabel = stringResource(R.string.ws_close_others)
    val closeAllLabel = stringResource(R.string.ws_close_all)
    val groupNotesLabel = stringResource(R.string.ws_group_notes)
    Box(Modifier.padding(horizontal = 2.dp)) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .heightIn(min = 36.dp)
                .clip(shape)
                .background(if (active) ink.accentContainer else ink.surface)
                .then(if (beside || floating || active) Modifier.border(1.dp, ink.accent, shape) else Modifier)
                .combinedClickable(role = Role.Tab, onClick = onClick, onLongClick = { menu = true }, onLongClickLabel = stringResource(R.string.ws_tab_menu))
                // The tab menu as TalkBack actions (UI-20 item 4).
                .semantics {
                    selected = active
                    if (namedByPane) contentDescription = tabName(tab.path)
                    customActions = buildList {
                        if (!compact && canSplit && !beside) add(CustomAccessibilityAction(openBesideLabel) { onOpenBeside(); true })
                        if (!compact && canSplit && !floating) add(CustomAccessibilityAction(floatLabel) { onFloat(); true })
                        add(CustomAccessibilityAction(groupNotesLabel) { onGroupNotes(); true })
                        add(CustomAccessibilityAction(closeLabel) { onClose(); true })
                        if (canSplit) add(CustomAccessibilityAction(closeOthersLabel) { onCloseOthers(); true })
                        add(CustomAccessibilityAction(closeAllLabel) { onCloseAll(); true })
                    }
                }
                .padding(start = Spacing.s2)
                .testTag("wsTab"),
        ) {
            Icon(painterResource(tabIcon(tab.path)), contentDescription = null, tint = if (active) ink.onAccentContainer else ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(6.dp))
            if (groupName != null) {
                Text(
                    groupName,
                    style = MaterialTheme.typography.labelSmall,
                    color = ink.accent,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.widthIn(max = 72.dp).padding(end = 4.dp),
                )
            }
            if (!namedByPane) Text(
                tabName(tab.path),
                style = MaterialTheme.typography.labelLarge,
                color = if (active) ink.onAccentContainer else ink.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.widthIn(max = 180.dp),
            )
            if (beside) Icon(painterResource(R.drawable.ic_kb_columns), contentDescription = stringResource(R.string.ws_beside), tint = ink.accent, modifier = Modifier.padding(start = 4.dp).size(14.dp))
            if (floating) Icon(painterResource(R.drawable.ic_cv_fit), contentDescription = stringResource(R.string.ws_floating), tint = ink.accent, modifier = Modifier.padding(start = 4.dp).size(14.dp))
            InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.ws_close_tab), onClose, modifier = Modifier.testTag("wsCloseTab"), tint = ink.onSurfaceMuted, iconModifier = Modifier.size(16.dp))
        }
        InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
            if (!compact && canSplit && !beside) {
                DropdownMenuItem(text = { Text(stringResource(R.string.ws_open_beside)) }, onClick = { menu = false; onOpenBeside() }, modifier = Modifier.testTag("wsOpenBeside"))
            }
            if (!compact && canSplit && !floating) {
                DropdownMenuItem(text = { Text(stringResource(R.string.ws_float)) }, onClick = { menu = false; onFloat() }, modifier = Modifier.testTag("wsFloat"))
            }
            DropdownMenuItem(text = { Text(stringResource(R.string.ws_group_notes)) }, onClick = { menu = false; onGroupNotes() }, modifier = Modifier.testTag("wsGroupNotes"))
            DropdownMenuItem(text = { Text(stringResource(R.string.ws_close)) }, onClick = { menu = false; onClose() }, modifier = Modifier.testTag("wsClose"))
            if (canSplit) {
                DropdownMenuItem(text = { Text(stringResource(R.string.ws_close_others)) }, onClick = { menu = false; onCloseOthers() }, modifier = Modifier.testTag("wsCloseOthers"))
            }
            DropdownMenuItem(text = { Text(stringResource(R.string.ws_close_all)) }, onClick = { menu = false; onCloseAll() }, modifier = Modifier.testTag("wsCloseAll"))
            if (!compact) {
                DropdownMenuItem(text = { Text(stringResource(R.string.ws_new_window)) }, onClick = { menu = false; onNewWindow() }, modifier = Modifier.testTag("wsNewWindow"))
            }
        }
    }
}

/** Dialog to organize open tabs into named groups or group by folder (Flow 13: Group notes). */
@Composable
private fun WorkspaceGroupDialog(
    workspace: Workspace,
    onDismiss: () -> Unit,
    onAutoGroup: (String) -> Unit,
    onCreateGroup: (String) -> Unit,
    onUngroup: (String) -> Unit,
    onCloseGroup: (String) -> Unit,
) {
    val ink = LocalInkColors.current
    var name by remember { mutableStateOf("") }
    val rootLabel = stringResource(R.string.library)
    InkAlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.testTag("wsGroupDialog"),
        title = { Text(stringResource(R.string.ws_group_notes)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                InkButton(
                    stringResource(R.string.ws_group_by_folder),
                    onClick = { onAutoGroup(rootLabel) },
                    style = InkButtonStyle.Secondary,
                    modifier = Modifier.fillMaxWidth().testTag("wsGroupByFolder"),
                )
                InkTextField(
                    value = name,
                    onValueChange = { name = it },
                    label = stringResource(R.string.ws_group_name),
                    placeholder = stringResource(R.string.ws_group_name_placeholder),
                    modifier = Modifier.fillMaxWidth().testTag("wsGroupNameField"),
                )
                if (workspace.groups.isNotEmpty()) {
                    HorizontalDivider(color = ink.outline)
                    workspace.groups.forEach { group ->
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Text(
                                "${group.name} (${group.paths.size})",
                                style = MaterialTheme.typography.bodyMedium,
                                color = ink.onSurface,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f),
                            )
                            InkButton(
                                stringResource(R.string.ws_ungroup),
                                onClick = { onUngroup(group.id) },
                                style = InkButtonStyle.Quiet,
                            )
                            InkButton(
                                stringResource(R.string.ws_close),
                                onClick = { onCloseGroup(group.id) },
                                style = InkButtonStyle.QuietDanger,
                            )
                        }
                    }
                }
            }
        },
        confirmButton = {
            InkButton(
                stringResource(R.string.ws_group_create),
                onClick = { onCreateGroup(name) },
                enabled = name.isNotBlank(),
                modifier = Modifier.testTag("wsGroupCreate"),
            )
        },
        dismissButton = {
            InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet)
        },
    )
}

/**
 * The floating window, about 320 by 420: drag it by its title bar, resize it from the corner;
 * it stays inside the workspace.
 */
@Composable
private fun PipWindow(title: String, onFront: () -> Unit, onClose: () -> Unit, content: @Composable (Modifier) -> Unit) {
    val ink = LocalInkColors.current
    val density = LocalDensity.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    BoxWithConstraints(Modifier.fillMaxSize().zIndex(2f)) {
        val maxW = constraints.maxWidth.toFloat()
        val maxH = constraints.maxHeight.toFloat()
        val margin = with(density) { Spacing.s4.toPx() }
        val minSide = with(density) { 200.dp.toPx() }
        var width by remember { mutableFloatStateOf(with(density) { 320.dp.toPx() }) }
        var height by remember { mutableFloatStateOf(with(density) { 420.dp.toPx() }) }
        width = width.coerceIn(minOf(minSide, maxW), maxW)
        height = height.coerceIn(minOf(minSide, maxH), maxH)
        var x by remember { mutableFloatStateOf(if (rtl) margin else maxW - width - margin) }
        var y by remember { mutableFloatStateOf(margin) }
        x = x.coerceIn(0f, (maxW - width).coerceAtLeast(0f))
        y = y.coerceIn(0f, (maxH - height).coerceAtLeast(0f))
        Surface(
            shape = RoundedCornerShape(12.dp),
            color = ink.surfaceRaised,
            modifier = Modifier
                .absoluteOffset { IntOffset(x.roundToInt(), y.roundToInt()) }
                .size(with(density) { width.toDp() }, with(density) { height.toDp() })
                .shadow(12.dp, RoundedCornerShape(12.dp))
                .border(1.dp, ink.outline, RoundedCornerShape(12.dp))
                .testTag("wsPip"),
        ) {
            Box {
                Column(Modifier.fillMaxSize()) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(2.dp),
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(if (LocalLumenShell.current) 48.dp else 40.dp)
                            .background(ink.surfaceSunken)
                            .pointerInputDrag { dx, dy ->
                                x = (x + dx).coerceIn(0f, (maxW - width).coerceAtLeast(0f))
                                y = (y + dy).coerceIn(0f, (maxH - height).coerceAtLeast(0f))
                            }
                            .padding(start = Spacing.s3)
                            .testTag("wsPipTitle"),
                    ) {
                        if (LocalLumenShell.current) {
                            Box(Modifier.weight(1f).semantics { contentDescription = title }, contentAlignment = Alignment.Center) {
                                Spacer(Modifier.size(36.dp, 4.dp).background(ink.onSurfaceMuted, RoundedCornerShape(2.dp)))
                            }
                        } else {
                            Text(title, style = MaterialTheme.typography.labelLarge, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                        }
                        InkIconButton(painterResource(R.drawable.ic_cv_fit), stringResource(R.string.ws_bring_front), onFront, modifier = Modifier.testTag("wsPipFront"), tint = ink.onSurface, iconModifier = Modifier.size(18.dp))
                        InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.ws_close_window), onClose, modifier = Modifier.testTag("wsPipClose"), tint = ink.onSurface, iconModifier = Modifier.size(18.dp))
                    }
                    content(Modifier.weight(1f).fillMaxWidth().consumeWindowInsets(WindowInsets.safeDrawing))
                }
                // The corner that resizes the window.
                Box(
                    Modifier
                        .align(AbsoluteAlignment.BottomRight)
                        .size(28.dp)
                        .pointerInputDrag { dx, dy ->
                            width = (width + dx).coerceIn(minOf(minSide, maxW), maxW - x)
                            height = (height + dy).coerceIn(minOf(minSide, maxH), maxH - y)
                        }
                        .testTag("wsPipResize"),
                ) {
                    Box(Modifier.align(Alignment.Center).size(12.dp).border(2.dp, ink.outlineStrong, RoundedCornerShape(topStart = 12.dp)))
                }
            }
        }
    }
}

private fun Modifier.pointerInputDrag(onDrag: (Float, Float) -> Unit): Modifier =
    this.then(
        Modifier.pointerInput(Unit) {
            detectDragGestures { change, drag ->
                change.consume()
                onDrag(drag.x, drag.y)
            }
        },
    )

/** The small "N tabs" pill on the library that brings the workspace back. */
@Composable
fun WorkspacePill(state: WorkspaceState, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val n = state.workspace.tabs.size
    if (state.shown || n == 0) return
    Surface(
        onClick = { state.shown = true },
        shape = RoundedCornerShape(InkRadiusFull),
        color = ink.accentContainer,
        shadowElevation = if (LocalLumenShell.current && org.inkstead.app.design.LocalEink.current) 0.dp else 4.dp,
        modifier = modifier.testTag("wsPill"),
    ) {
        Text(
            pluralStringResource(R.plurals.ws_tabs, n, n),
            style = MaterialTheme.typography.labelLarge,
            color = ink.onAccentContainer,
            modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
        )
    }
}

private val InkRadiusFull = 999.dp

/** A tab's name: the file name without `.md` or `.ink`. */
fun tabName(path: String): String {
    val name = LibraryPaths.fileName(path)
    return when {
        name.endsWith(".md") -> name.removeSuffix(".md")
        name.endsWith(".ink") -> name.removeSuffix(".ink")
        else -> name
    }
}

private fun tabIcon(path: String): Int = when {
    path.endsWith(".ink") -> iconFor(ItemKind.Notebook)
    path.endsWith(".md") -> iconFor(ItemKind.Note)
    else -> iconFor(ItemKind.File, path)
}
