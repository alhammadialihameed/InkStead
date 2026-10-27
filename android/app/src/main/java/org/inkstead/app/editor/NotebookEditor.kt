// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.content.Context
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import kotlinx.coroutines.delay
import org.inkstead.app.R
import org.inkstead.app.ui.KeyNavigation
import org.inkstead.app.ui.guardActivationKeys
import org.inkstead.app.ui.trackKeyNavigation
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.EditorMessage
import org.inkstead.app.ink.EditorState
import org.inkstead.app.ink.EditorTool

/** What the paper sheet is open for. */
private data class PaperRequest(val forNewPage: Boolean, val pageIndex: Int)

/**
 * The notebook editor: title bar, the page with the low-latency ink surface, the pen tray, the
 * pen box, the pages panel and the paper sheet. All state lives in [controller].
 */
@Composable
fun NotebookEditorScreen(controller: EditorController, onBack: () -> Unit, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    var state by remember(controller) { mutableStateOf(controller.state) }
    var penBoxOpen by remember { mutableStateOf(false) }
    var panelOpen by remember { mutableStateOf(false) }
    var paper by remember { mutableStateOf<PaperRequest?>(null) }
    var toast by remember { mutableStateOf<String?>(null) }
    var toastSerial by remember { mutableStateOf(0) }
    val focus = remember { FocusRequester() }

    val messages = MessageTexts.load(context)
    fun show(text: String) {
        toast = text
        toastSerial++
    }

    DisposableEffect(controller) {
        val listener: (EditorState) -> Unit = { state = it }
        controller.addStateListener(listener)
        controller.onMessage = { show(messages.getValue(it)) }
        state = controller.state
        onDispose {
            controller.removeStateListener(listener)
            controller.onMessage = {}
        }
    }

    // Save when the app goes to the background (PEN-01: never lose ink).
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, controller) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_PAUSE) controller.saveAll()
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }

    LaunchedEffect(toastSerial) {
        if (toast != null) {
            delay(TOAST_MS)
            toast = null
        }
    }
    // The editor holds the keyboard focus (also after a sheet closes), so Enter never presses Back.
    val keyNav = remember { KeyNavigation() }
    LaunchedEffect(paper) {
        keyNav.navigated = false
        if (paper == null) runCatching { focus.requestFocus() }
    }
    val exit = rememberCanvasExit(onBack)

    BackHandler {
        when {
            penBoxOpen -> penBoxOpen = false
            state.selection != null -> controller.clearSelection()
            panelOpen -> panelOpen = false
            else -> exit.close()
        }
    }

    fun guarded(action: () -> Unit) {
        try {
            action()
        } catch (e: Exception) {
            show(context.getString(R.string.toast_edit_failed))
        }
    }

    val penSettings = remember(context) { PenPrefs(context) { show(context.getString(R.string.toast_pen_only)) } }
    val canvasColors = CanvasColors(
        desk = ink.surfaceSunken.toArgb(),
        page = ink.page.toArgb(),
        pageEdge = ink.outline.toArgb(),
        templateLine = ink.templateLine.toArgb(),
        lasso = ink.lasso.toArgb(),
        accent = ink.accent.toArgb(),
        handleFill = ink.surfaceRaised.toArgb(),
    )

    val pageActions = PageActions(
        onOpen = { i -> guarded { controller.goToPage(i) } },
        onDuplicate = { i -> guarded { controller.duplicatePage(i) } },
        onDelete = { i -> guarded { controller.deletePage(i) } },
        onMove = { from, to -> guarded { controller.movePage(from, to) } },
        onToggleBookmark = { i -> guarded { controller.toggleBookmark(i) } },
        onChangePaper = { i -> paper = PaperRequest(forNewPage = false, pageIndex = i) },
        onAddPage = { paper = PaperRequest(forNewPage = true, pageIndex = state.currentIndex) },
        loadSvg = { id -> controller.pageSvg(id) },
    )

    BoxWithConstraints(
        modifier
            .fillMaxSize()
            .background(ink.surface)
            .windowInsetsPadding(WindowInsets.safeDrawing)
            .focusRequester(focus)
            .focusable()
            .trackKeyNavigation(keyNav)
            .onPreviewKeyEvent { e ->
                if (e.type != KeyEventType.KeyDown || !e.isCtrlPressed) return@onPreviewKeyEvent false
                when {
                    e.key == Key.Z && e.isShiftPressed -> { guarded { controller.redo() }; true }
                    e.key == Key.Z -> { guarded { controller.undo() }; true }
                    e.key == Key.Y -> { guarded { controller.redo() }; true }
                    else -> false
                }
            }
            .testTag("notebookEditor"),
    ) {
        val compact = maxWidth < 600.dp
        Column(Modifier.fillMaxSize()) {
            TitleBar(
                state = state,
                compact = compact,
                panelOpen = panelOpen,
                onBack = exit::close,
                onTogglePanel = { panelOpen = !panelOpen },
                onUndo = { guarded { controller.undo() } },
                onRedo = { guarded { controller.redo() } },
                onToggleBookmark = { guarded { controller.toggleBookmark() } },
                onAddPage = { paper = PaperRequest(forNewPage = true, pageIndex = state.currentIndex) },
                onChangePaper = { paper = PaperRequest(forNewPage = false, pageIndex = state.currentIndex) },
                onDuplicatePage = { guarded { controller.duplicatePage(state.currentIndex) } },
                onDeletePage = { guarded { controller.deletePage(state.currentIndex) } },
                keyNav = keyNav,
            )
            HorizontalDivider(color = ink.outline)
            Row(Modifier.weight(1f)) {
                if (panelOpen) {
                    PagesPanel(
                        state = state,
                        actions = pageActions,
                        modifier = if (compact) Modifier.fillMaxWidth() else Modifier.width(300.dp),
                    )
                    if (!compact) Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                }
                if (!(compact && panelOpen)) {
                    Box(Modifier.weight(1f).fillMaxHeight()) {
                        AndroidView(
                            factory = { ctx -> InkSurfaceView(ctx, penSettings).apply { bind(controller); exit.view = this } },
                            update = { view ->
                                view.bind(controller)
                                view.setColors(canvasColors)
                            },
                            onRelease = { view ->
                                view.bind(null)
                                exit.view = null
                            },
                            modifier = Modifier
                                .fillMaxSize()
                                .testTag("inkSurface"),
                        )
                        CanvasExitCover(exit, ink.surfaceSunken)
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                            modifier = Modifier
                                .align(Alignment.BottomCenter)
                                .padding(start = Spacing.s3, end = Spacing.s3, bottom = 18.dp),
                        ) {
                            AnimatedVisibility(visible = toast != null, enter = fadeIn(), exit = fadeOut()) {
                                Toast(toast.orEmpty())
                            }
                            state.selection?.let { sel ->
                                SelectionBar(
                                    count = sel.ids.size,
                                    onDelete = { guarded { controller.deleteSelection() } },
                                    onDone = { controller.clearSelection() },
                                )
                            }
                            if (penBoxOpen) {
                                PenBox(
                                    state = state,
                                    actions = PenBoxActions(
                                        onPreset = { controller.applyPreset(it) },
                                        onSavePreset = {
                                            val name = context.getString(R.string.preset_name, state.presets.size + 1)
                                            if (controller.saveCurrentAsPreset(name) != null) show(context.getString(R.string.toast_preset_saved))
                                        },
                                        onDeletePreset = { controller.deletePreset(it) },
                                        onPenType = { controller.setPenType(it) },
                                        onWidth = { controller.setWidth(it) },
                                        onColor = { controller.setColor(it) },
                                        onEraserMode = { if (it != state.eraserMode) controller.toggleEraserMode() },
                                        onEraserSize = { controller.setEraserSize(it) },
                                        onClose = { penBoxOpen = false },
                                    ),
                                )
                            }
                            ToolTray(
                                state = state,
                                compact = compact,
                                onTool = { tool ->
                                    when {
                                        // Tap the active pen again for its settings (flow 2).
                                        tool == state.tool && tool.pen != null -> penBoxOpen = !penBoxOpen
                                        // Tap the active eraser to switch mode (PEN-10).
                                        tool == state.tool && tool == EditorTool.Eraser -> controller.toggleEraserMode()
                                        else -> {
                                            controller.selectTool(tool)
                                            if (tool == EditorTool.Lasso) penBoxOpen = false
                                        }
                                    }
                                },
                                onColor = { controller.setColor(it) },
                                onOpenPenBox = { penBoxOpen = !penBoxOpen },
                            )
                        }
                    }
                }
            }
        }
        paper?.let { req ->
            val page = state.pages.getOrNull(req.pageIndex)
            TemplatePicker(
                templates = state.templates,
                initial = page?.template ?: "lined",
                forNewPage = req.forNewPage,
                onDismiss = { paper = null },
                onConfirm = { template, position ->
                    paper = null
                    guarded {
                        if (req.forNewPage) controller.addPage(template, position) else controller.setTemplate(req.pageIndex, template)
                    }
                },
            )
        }
    }
}

@Composable
private fun TitleBar(
    state: EditorState,
    compact: Boolean,
    panelOpen: Boolean,
    onBack: () -> Unit,
    onTogglePanel: () -> Unit,
    onUndo: () -> Unit,
    onRedo: () -> Unit,
    onToggleBookmark: () -> Unit,
    onAddPage: () -> Unit,
    onChangePaper: () -> Unit,
    onDuplicatePage: () -> Unit,
    onDeletePage: () -> Unit,
    keyNav: KeyNavigation = remember { KeyNavigation() },
) {
    val ink = LocalInkColors.current
    var more by remember { mutableStateOf(false) }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        modifier = Modifier
            .fillMaxWidth()
            .height(60.dp)
            .background(ink.surface)
            .padding(horizontal = Spacing.s3)
            .guardActivationKeys(keyNav),
    ) {
        BarButton(R.drawable.ic_back, R.string.editor_back, onClick = onBack)
        BarButton(R.drawable.ic_sidebar, R.string.editor_pages_panel, pressed = panelOpen, onClick = onTogglePanel, tag = "togglePanel")
        Column(Modifier.weight(1f).padding(start = 4.dp)) {
            Text(
                stringResource(R.string.editor_context, state.currentIndex + 1, state.pages.size),
                style = MaterialTheme.typography.labelSmall,
                color = ink.onSurfaceMuted,
                maxLines = 1,
                modifier = Modifier.testTag("pageContext"),
            )
            Text(
                state.notebookTitle,
                style = MaterialTheme.typography.titleMedium.copy(fontFamily = ReadingFont),
                color = ink.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        BarButton(R.drawable.ic_undo, R.string.undo, enabled = state.canUndo, onClick = onUndo, tag = "undo")
        BarButton(R.drawable.ic_redo, R.string.redo, enabled = state.canRedo, onClick = onRedo, tag = "redo")
        if (!compact) {
            BarDivider()
            BarButton(
                R.drawable.ic_bookmark,
                if (state.currentPage.bookmarked) R.string.remove_bookmark else R.string.bookmark_page,
                pressed = state.currentPage.bookmarked,
                onClick = onToggleBookmark,
                tag = "bookmark",
            )
            BarButton(R.drawable.ic_plus, R.string.add_page, onClick = onAddPage, tag = "addPage")
        }
        Box {
            BarButton(R.drawable.ic_more, R.string.more, onClick = { more = true }, tag = "more")
            DropdownMenu(expanded = more, onDismissRequest = { more = false }) {
                if (compact) {
                    DropdownMenuItem(text = { Text(stringResource(R.string.add_page)) }, onClick = { more = false; onAddPage() })
                    DropdownMenuItem(
                        text = { Text(stringResource(if (state.currentPage.bookmarked) R.string.remove_bookmark else R.string.bookmark_page)) },
                        onClick = { more = false; onToggleBookmark() },
                    )
                }
                DropdownMenuItem(text = { Text(stringResource(R.string.change_paper)) }, onClick = { more = false; onChangePaper() })
                DropdownMenuItem(text = { Text(stringResource(R.string.duplicate_page)) }, onClick = { more = false; onDuplicatePage() })
                DropdownMenuItem(text = { Text(stringResource(R.string.delete_page)) }, onClick = { more = false; onDeletePage() })
            }
        }
    }
}

@Composable
private fun BarButton(icon: Int, label: Int, enabled: Boolean = true, pressed: Boolean = false, tag: String? = null, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    IconButton(
        onClick = onClick,
        enabled = enabled,
        colors = IconButtonDefaults.iconButtonColors(
            containerColor = if (pressed) ink.accentContainer else Color.Transparent,
            contentColor = if (pressed) ink.onAccentContainer else ink.onSurface,
            disabledContentColor = ink.onSurfaceMuted.copy(alpha = 0.5f),
        ),
        modifier = Modifier
            .then(if (tag != null) Modifier.testTag(tag) else Modifier),
    ) {
        Icon(painterResource(icon), contentDescription = stringResource(label))
    }
}

@Composable
private fun SelectionBar(count: Int, onDelete: () -> Unit, onDone: () -> Unit) {
    val ink = LocalInkColors.current
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(20.dp),
        border = BorderStroke(1.dp, ink.outline),
        shadowElevation = 6.dp,
        modifier = Modifier.testTag("selectionBar"),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
            modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
        ) {
            Text(
                stringResource(R.string.selection_count, count),
                style = MaterialTheme.typography.labelLarge,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(horizontal = Spacing.s2),
            )
            BarDivider()
            TextButton(onClick = onDelete, modifier = Modifier.testTag("deleteSelection")) {
                Icon(painterResource(R.drawable.ic_trash), contentDescription = null, tint = ink.onSurface)
                Text(stringResource(R.string.delete), color = ink.onSurface, modifier = Modifier.padding(start = Spacing.s1))
            }
            TextButton(onClick = onDone) { Text(stringResource(R.string.done), color = ink.accent) }
        }
    }
}

@Composable
private fun Toast(text: String) {
    Surface(
        color = LocalInkColors.current.onSurface,
        contentColor = LocalInkColors.current.surface,
        shape = RoundedCornerShape(12.dp),
        modifier = Modifier
            .widthIn(max = 480.dp)
            .testTag("toast"),
    ) {
        Text(
            text,
            style = MaterialTheme.typography.bodyMedium,
            modifier = Modifier.padding(horizontal = Spacing.s4, vertical = 10.dp),
        )
    }
}

/** Toast texts per message, read once per composition from resources. */
internal object MessageTexts {
    fun load(context: Context): Map<EditorMessage, String> = mapOf(
        EditorMessage.Undone to context.getString(R.string.toast_undone),
        EditorMessage.Redone to context.getString(R.string.toast_redone),
        EditorMessage.NothingToUndo to context.getString(R.string.toast_nothing_to_undo),
        EditorMessage.EraserPrecise to context.getString(R.string.toast_eraser_precise),
        EditorMessage.EraserWholeStroke to context.getString(R.string.toast_eraser_whole),
        EditorMessage.PageAdded to context.getString(R.string.toast_page_added),
        EditorMessage.PageDeleted to context.getString(R.string.toast_page_deleted),
        EditorMessage.Bookmarked to context.getString(R.string.toast_bookmarked),
        EditorMessage.BookmarkRemoved to context.getString(R.string.toast_bookmark_removed),
        EditorMessage.SaveFailed to context.getString(R.string.toast_save_failed),
    )
}

/** "Automatic" pen mode (PEN-04): remembers on this device whether a pen has been used. */
class PenPrefs(context: Context, private val firstPen: () -> Unit) : InkSurfaceView.InputSettings {
    private val prefs = context.applicationContext.getSharedPreferences("inkstead", Context.MODE_PRIVATE)

    private var seen = prefs.getBoolean(KEY_PEN_SEEN, false)

    override var penSeen: Boolean
        get() = seen
        set(value) {
            seen = value
            prefs.edit().putBoolean(KEY_PEN_SEEN, value).apply()
        }

    override fun onFirstPen() = firstPen()

    private companion object {
        const val KEY_PEN_SEEN = "penSeen"
    }
}

private const val TOAST_MS = 2200L
