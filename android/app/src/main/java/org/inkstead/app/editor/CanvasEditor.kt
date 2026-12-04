// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.foundation.border
import android.Manifest
import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.ContextWrapper
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.Modifier
import androidx.compose.foundation.layout.size
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.LayoutDirection
import androidx.core.content.FileProvider
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import org.inkstead.app.R
import org.inkstead.app.canvas.CanvasController
import org.inkstead.app.canvas.CanvasImages
import org.inkstead.app.canvas.CanvasPrefsStore
import org.inkstead.app.canvas.CanvasState
import org.inkstead.app.canvas.ExportChoice
import org.inkstead.app.canvas.ExportPdfDialog
import org.inkstead.app.canvas.ImageLayout
import org.inkstead.app.canvas.NewTableDialog
import org.inkstead.app.canvas.ZoomWindow
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.EraseFilter
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.knowledge.KnowledgeBridge
import org.inkstead.app.planner.AgendaEvents
import org.inkstead.app.planner.CalendarEvents
import org.inkstead.app.planner.EventBox
import org.inkstead.app.planner.PlannerEvents
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.capture.LocalCaptureLocked
import org.inkstead.app.capture.PendingPhotos
import java.time.LocalDate
import java.time.ZoneId
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/** The tools on the tray when the canvas is there; phones get fewer so the tray fits. */
fun canvasTrayTools(compact: Boolean): List<EditorTool> =
    // `e2-write`: the six pens and tools; shapes and text are in the insert group, the rest in More tools.
    if (compact) EditorTool.basic + EditorTool.Shapes else EditorTool.basic

/** Dialogs and pickers the canvas opens; one at a time. */
enum class CanvasDialog { None, Crop, Table, Link, Export, Stickers, EraseAll, Event, InkBlockScratch, PlannerHelp }

/**
 * Keeps the canvas state for the editor screen: the controller, its state as Compose state, the
 * settings from this device, and the dialog that is open.
 */
class CanvasScreenState(val canvas: CanvasController) {
    var state by mutableStateOf(canvas.state)
    var dialog by mutableStateOf(CanvasDialog.None)
    var transform by mutableStateOf(org.inkstead.app.ink.ViewTransform(1f, 0f, 0f))
    var viewW by mutableStateOf(0f)
    var viewH by mutableStateOf(0f)
    var eraseAll by mutableStateOf<Pair<EraseFilter, Int>?>(null)
    var event by mutableStateOf<EventBox?>(null)
    var showCalendar by mutableStateOf(false)
    var shapePanel by mutableStateOf(false)
    var cropId by mutableStateOf<String?>(null)

    /** The math or graph sheet that is open (M5, math/MathSheets.kt). */
    var math by mutableStateOf<org.inkstead.app.math.MathRequest?>(null)
    var view: InkSurfaceView? = null

    /** The middle of what is on screen, in page coordinates: where inserted things go. */
    fun viewCentre(): Pair<Float, Float> =
        if (viewW <= 0f) 200f to 200f else transform.toPage(viewW / 2, viewH / 2)

    fun visibleRect(): InkRect = transform.toPageRect(0f, 0f, viewW, viewH)

    /** Where the long press menu opened (#194), page coordinates; null while it is closed. */
    var longPressAt by mutableStateOf<Pair<Float, Float>?>(null)

    /** Where a long press selected an object and opened its menu (flow 2, decision 9); null while closed. */
    var objectMenuAt by mutableStateOf<Pair<Float, Float>?>(null)

    /** The spot the next insertion goes to, when the long press menu chose it. */
    var insertAt: Pair<Float, Float>? = null

    /** Where an insertion goes: the long press spot once, else the middle of the view. */
    fun insertPoint(): Pair<Float, Float> = (insertAt ?: viewCentre()).also { insertAt = null }

    /** The visible area, moved to be centred on the long press spot when there is one (images go in it). */
    fun insertRect(): InkRect {
        val r = visibleRect()
        val (x, y) = insertAt?.also { insertAt = null } ?: return r
        return InkRect(x - r.width / 2, y - r.height / 2, r.width, r.height)
    }
}

@Composable
fun rememberCanvasScreen(controller: org.inkstead.app.ink.EditorController): CanvasScreenState? {
    val context = LocalContext.current
    val screen = remember(controller) {
        if (controller.canvasPage == null) null else CanvasScreenState(CanvasController(controller, CanvasPrefsStore(context).load()))
    }
    if (screen != null) {
        DisposableEffect(screen) {
            val l: (CanvasState) -> Unit = { screen.state = it }
            val p: (org.inkstead.app.canvas.CanvasPrefs) -> Unit = { screen.canvas.setPrefs(it) }
            screen.canvas.addListener(l)
            CanvasPrefsStore.addListener(p)
            screen.canvas.refreshLayers()
            if (screen.canvas.openInRead()) screen.canvas.setReadMode(true)
            onDispose {
                screen.canvas.removeListener(l)
                CanvasPrefsStore.removeListener(p)
            }
        }
    }
    return screen
}

/** Read mode hides the system bars too (PAG-20). */
@Composable
fun ImmersiveWhile(on: Boolean) {
    val view = LocalView.current
    DisposableEffect(on) {
        val window = view.context.findActivity()?.window
        val ctl = window?.let { WindowCompat.getInsetsController(it, view) }
        if (on) ctl?.hide(WindowInsetsCompat.Type.systemBars()) else ctl?.show(WindowInsetsCompat.Type.systemBars())
        onDispose { ctl?.show(WindowInsetsCompat.Type.systemBars()) }
    }
}

private fun Context.findActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findActivity()
    else -> null
}

/**
 * Taps on the page: calendar events, planner tabs, checkboxes, links and tape (in this order),
 * then text boxes and table cells, with a finger or the pen (#193, Text T2, Table T2), and with a
 * finger also images. A finger tap on empty paper ends the selection.
 */
fun canvasTap(screen: CanvasScreenState, x: Float, y: Float, pen: Boolean): Boolean {
    val canvas = screen.canvas
    val st = canvas.state
    st.events.lastOrNull { it.rect.contains(x, y) }?.let { screen.event = it; screen.dialog = CanvasDialog.Event; return true }
    canvas.hotspotAt(x, y)?.let { return canvas.editor.goToPageId(it) }
    // A folded sticky note opens; the one a tap opened folds back on a tap elsewhere (PAG-26).
    if (!st.readMode && canvas.stickyTap(x, y)) return true
    // A video plays in place or stops; ink written while it played plays it from there (PAG-27).
    canvas.editor.scene.objects().lastOrNull { org.inkstead.app.ink.PageVideo.of(it) != null && it.bounds.contains(x, y) }?.let {
        canvas.toggleVideo(it.id)
        return true
    }
    if (canvas.videoTimeTap(x, y, org.inkstead.app.canvas.CanvasGestures.TOUCH_PX / screen.transform.scale)) return true
    val scene = canvas.editor.scene
    scene.objects().lastOrNull { it.kind == ObjectKind.Checkbox && it.bounds.inset(-4f).contains(x, y) }?.let {
        canvas.toggleCheckbox(it.id)
        return true
    }
    if (!pen || st.prefs.followLinksWithPen || st.readMode) {
        canvas.linkAt(x, y)?.let { canvas.followLink(it); return true }
    }
    if (!pen) scene.tapeAt(x, y)?.let { canvas.toggleTape(it.id); return true }
    // A tap on a text box or a table cell edits it, with any tool (#193); a finger tap on an image
    // selects it. The pen opens text boxes and cells too (Text T2, Table T2).
    tapObject(screen, x, y, pen)?.let { return it }
    // A finger tap on empty paper ends a selection, whatever the tool, as with the lasso (a
    // table or image selected with the pen in hand). The pen's own tap ends it as it lands.
    if (!pen && canvas.editor.state.selection != null) {
        canvas.editor.clearSelection()
        return true
    }
    return false
}

/**
 * Whether a tap at ([x], [y]) would act on something (#193): what [canvasTap] acts on with a
 * finger. Acts on nothing; the touch model reads it when a touch lands.
 */
fun canvasTapTarget(screen: CanvasScreenState, x: Float, y: Float): Boolean {
    val canvas = screen.canvas
    val st = canvas.state
    if (st.events.any { it.rect.contains(x, y) } || canvas.hotspotAt(x, y) != null) return true
    val scene = canvas.editor.scene
    if (scene.objects().any { it.kind == ObjectKind.Checkbox && it.bounds.inset(-4f).contains(x, y) }) return true
    if (canvas.linkAt(x, y) != null || scene.tapeAt(x, y) != null) return true
    if (canvas.stickyAt(x, y)?.second?.folded == true) return true
    if (scene.objects().any { org.inkstead.app.ink.PageVideo.of(it) != null && it.bounds.contains(x, y) }) return true
    // Ink written while a video played: a finger tap on it plays the video from there (#401), also while
    // the finger draws.
    if (canvas.hasVideoTimeAt(x, y, org.inkstead.app.canvas.CanvasGestures.TOUCH_PX / screen.transform.scale)) return true
    return tappableObject(screen, x, y) != null
}

/** The unlocked text box, table, image or sticker under a finger tap, on a layer that is not locked. */
private fun tappableObject(screen: CanvasScreenState, x: Float, y: Float): org.inkstead.app.ink.CanvasObject? {
    if (screen.state.readMode) return null
    val scene = screen.canvas.editor.scene
    val o = scene.objectAt(x, y, org.inkstead.app.canvas.CanvasGestures.TOUCH_PX / screen.transform.scale) ?: return null
    if (o.locked || o.id in scene.untouchable()) return null
    return o.takeIf {
        it.kind == ObjectKind.Text || it.kind == ObjectKind.Table || it.kind == ObjectKind.Image || it.kind == ObjectKind.Sticker ||
            org.inkstead.app.ink.StickyNote.of(it)?.folded == false
    }
}

/** Acts on the text box, table or (with a finger) image under a tap; null when there is none. */
private fun tapObject(screen: CanvasScreenState, x: Float, y: Float, pen: Boolean): Boolean? {
    val canvas = screen.canvas
    val o = tappableObject(screen, x, y) ?: return null
    val note = org.inkstead.app.ink.StickyNote.of(o)
    if (note != null) {
        // An open sticky note types like a text box (PAG-26, #193), with the pen too.
        canvas.startEditing(o.id, null)
        return true
    }
    if (pen && o.kind != ObjectKind.Text && o.kind != ObjectKind.Table) return null
    return when (o.kind) {
        ObjectKind.Text -> {
            canvas.startEditing(o.id, null)
            true
        }
        ObjectKind.Table -> {
            val t = org.inkstead.app.canvas.TableLayout.of(o)
            canvas.startEditing(o.id, t.cellAt(x, y)?.let { (r, c) -> t.key(r, c) })
            true
        }
        ObjectKind.Image, ObjectKind.Sticker -> canvas.editor.select(org.inkstead.app.ink.CanvasSelection(emptyList(), listOf(o.id)))
        else -> null
    }
}

/**
 * The long press menu (#194): what to put at an empty spot a finger rested on — paste, a text
 * box, an image or a table — anchored at that spot.
 */
@Composable
fun LongPressMenu(screen: CanvasScreenState, pickers: CanvasPickers) {
    val at = screen.longPressAt ?: return
    val canvas = screen.canvas
    val context = LocalContext.current
    val (sx, sy) = screen.transform.toScreen(at.first, at.second)
    val close = { screen.longPressAt = null }
    // In the canvas's own box, from its top left also in right-to-left.
    Box(
        androidx.compose.ui.Modifier
            .absoluteOffset { androidx.compose.ui.unit.IntOffset(sx.toInt(), sy.toInt()) }
            .testTag("longPressMenu"),
    ) {
        InkDropdownMenu(expanded = true, onDismissRequest = close) {
            @Composable fun item(label: Int, tag: String, action: () -> Unit) = DropdownMenuItem(
                text = { Text(stringResource(label)) },
                onClick = { close(); action() },
                modifier = androidx.compose.ui.Modifier.testTag(tag),
            )
            // Text on the clipboard (Inkstead's own fragment, or plain text): asked without reading it.
            val hasText = context.getSystemService(ClipboardManager::class.java)?.primaryClipDescription
                ?.let { it.hasMimeType("text/*") } == true
            if (hasText) {
                item(R.string.cv_paste, "longPress-paste") {
                    val clip = clipboardText(context) ?: return@item
                    if (canvas.isFragment(clip)) canvas.paste(clip, at.first, at.second) else canvas.addTextBox(at.first, at.second, clip)
                }
            }
            item(R.string.cv_insert_text, "longPress-text") { canvas.addTextBox(at.first, at.second) }
            item(R.string.cv_insert_photos, "longPress-image") { screen.insertAt = at; pickers.photos() }
            item(R.string.cv_insert_table, "longPress-table") { screen.insertAt = at; screen.dialog = CanvasDialog.Table }
        }
    }
}

/** What an object's menu does that the screen owns: the clipboard, Delete's toast and the dialogs. */
class ObjectMenuActions(
    val onCut: () -> Unit,
    val onCopy: () -> Unit,
    val onDelete: () -> Unit,
    val onEditLink: () -> Unit,
    val onCrop: (String) -> Unit,
)

/**
 * The menu of the object a long press selected (flow 2, `e2-longpress-obj`, decision 14 = A; Ali 2026-11-26, decision
 * 9): the object's own actions first, Delete last in red, anchored at the spot. Text box: Edit text, Copy, Duplicate.
 * Table: Add row, Add column, Copy. Link: Open, Edit link…, Copy link, Remove link (the words stay as ink). Checkbox:
 * Check or Uncheck. Sticker: Copy, Duplicate, Bring to front. Image: Cut, Copy, Duplicate, Crop, Add link, Bring to
 * front. Other objects: Cut, Copy, Duplicate. Cut, Duplicate and Lock for any selection stay in the lasso bar and its
 * More. The object stays selected when the menu closes.
 */
@Composable
fun ObjectMenu(screen: CanvasScreenState, actions: ObjectMenuActions) {
    val at = screen.objectMenuAt ?: return
    val canvas = screen.canvas
    val context = LocalContext.current
    val close = { screen.objectMenuAt = null }
    val id = canvas.editor.state.selection?.objects?.singleOrNull()
    val o = id?.let { canvas.editor.scene.objectOf(it) }
    if (o == null) {
        // The selection went (a tap elsewhere, Undo): no menu for it.
        LaunchedEffect(Unit) { close() }
        return
    }
    val (sx, sy) = screen.transform.toScreen(at.first, at.second)
    Box(
        androidx.compose.ui.Modifier
            .absoluteOffset { androidx.compose.ui.unit.IntOffset(sx.toInt(), sy.toInt()) }
            .testTag("objectMenu"),
    ) {
        InkDropdownMenu(expanded = true, onDismissRequest = close) {
            @Composable fun item(label: Int, tag: String, danger: Boolean = false, action: () -> Unit) = DropdownMenuItem(
                text = {
                    Text(
                        stringResource(label),
                        color = if (danger) org.inkstead.app.design.LocalInkColors.current.danger else androidx.compose.ui.graphics.Color.Unspecified,
                    )
                },
                onClick = { close(); action() },
                modifier = androidx.compose.ui.Modifier.testTag("objectMenu-$tag"),
            )
            val json = org.inkstead.app.ink.Json.obj(o.json)
            when (o.kind) {
                ObjectKind.Text -> {
                    item(R.string.cv_edit_text, "editText") { canvas.editor.clearSelection(); canvas.startEditing(o.id) }
                    item(R.string.cv_copy, "copy", action = actions.onCopy)
                    item(R.string.cv_duplicate, "duplicate") { canvas.duplicate() }
                }
                ObjectKind.Table -> {
                    val t = org.inkstead.app.canvas.TableLayout.of(o)
                    item(R.string.cv_add_row, "addRow") {
                        canvas.tableEdit(o.id, "insertRow", t.rows.size)
                        canvas.editor.clearSelection()
                        canvas.editor.scene.objectOf(o.id)?.let { org.inkstead.app.canvas.TableLayout.of(it) }?.let { n ->
                            if (n.rows.isNotEmpty() && n.cols.isNotEmpty()) canvas.startEditing(o.id, n.key(n.rows.size - 1, 0))
                        }
                    }
                    item(R.string.cv_add_column, "addColumn") {
                        canvas.tableEdit(o.id, "insertCol", t.cols.size)
                        canvas.editor.clearSelection()
                        canvas.editor.scene.objectOf(o.id)?.let { org.inkstead.app.canvas.TableLayout.of(it) }?.let { n ->
                            if (n.rows.isNotEmpty() && n.cols.isNotEmpty()) canvas.startEditing(o.id, n.key(0, n.cols.size - 1))
                        }
                    }
                    item(R.string.cv_copy, "copy", action = actions.onCopy)
                }
                ObjectKind.Link -> {
                    val target = o.link ?: (json["target"] as? String)
                    if (target != null) item(R.string.action_open, "open") { canvas.followLink(target) }
                    item(R.string.cv_edit_link, "editLink", action = actions.onEditLink)
                    if (target != null) item(R.string.cv_copy_link, "copyLink") { copyToClipboard(context, target, "link") }
                    // The link goes; the words under it stay as ink (`e2-objects-unlinked`).
                    item(R.string.cv_remove_link, "removeLink") { canvas.removeObject(o.id) }
                }
                ObjectKind.Checkbox -> {
                    val checked = json["checked"] as? Boolean ?: false
                    item(if (checked) R.string.cv_uncheck else R.string.cv_check, "check") { canvas.toggleCheckbox(o.id) }
                }
                ObjectKind.Sticker -> {
                    item(R.string.cv_copy, "copy", action = actions.onCopy)
                    item(R.string.cv_duplicate, "duplicate") { canvas.duplicate() }
                    item(R.string.cv_bring_front, "front") { canvas.reorder("front") }
                }
                ObjectKind.Image -> {
                    item(R.string.cv_cut, "cut", action = actions.onCut)
                    item(R.string.cv_copy, "copy", action = actions.onCopy)
                    item(R.string.cv_duplicate, "duplicate") { canvas.duplicate() }
                    item(R.string.cv_crop, "crop") { actions.onCrop(o.id) }
                    item(R.string.cv_add_link, "addLink", action = actions.onEditLink)
                    item(R.string.cv_bring_front, "front") { canvas.reorder("front") }
                }
                else -> {
                    item(R.string.cv_cut, "cut", action = actions.onCut)
                    item(R.string.cv_copy, "copy", action = actions.onCopy)
                    item(R.string.cv_duplicate, "duplicate") { canvas.duplicate() }
                }
            }
            // A link is removed with Remove link; every other object ends with Delete in red.
            if (o.kind != ObjectKind.Link) item(R.string.delete, "delete", danger = true, action = actions.onDelete)
        }
    }
}

/**
 * Buttons on the page itself (flow 2, `e2_planner`, `e2_whiteboard`; Ali 2026-11-26, A8): a planner's Today, a
 * whiteboard's Fit content, at the page's top trailing corner.
 */
@Composable
fun PageQuickActions(screen: CanvasScreenState, modifier: Modifier = Modifier) {
    val canvas = screen.canvas
    val whiteboard = canvas.editor.state.currentPage.isWhiteboard
    if (!canvas.isPlanner && !whiteboard) return
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = modifier.padding(12.dp)) {
        if (canvas.isPlanner) {
            InkButton(stringResource(R.string.cv_today), { goToToday(canvas) }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("plannerToday"))
        }
        if (whiteboard) {
            InkButton(stringResource(R.string.cv_fit_content), { screen.view?.fitContent() }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("fitContent"))
        }
    }
}

/** Copies the selection to the system clipboard as an Inkstead fragment (PEN-13). */
fun copyToClipboard(context: Context, text: String, label: String = "org.inkstead.inkj") {
    val cm = context.getSystemService(ClipboardManager::class.java) ?: return
    cm.setPrimaryClip(ClipData.newPlainText(label, text))
}

fun clipboardText(context: Context): String? {
    val cm = context.getSystemService(ClipboardManager::class.java) ?: return null
    return cm.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.coerceToText(context)?.toString()
}

/** Loads calendar events for the planner page on screen when the user asked for them. */
@Composable
fun PlannerCalendarLayer(screen: CanvasScreenState, plannerDate: String?) {
    val context = LocalContext.current
    val canvas = screen.canvas
    // Asked once per screen; the library's own agenda shows either way.
    var askedCalendar by remember { mutableStateOf(false) }
    var calendarAnswer by remember { mutableStateOf(0) }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { calendarAnswer++ }
    LaunchedEffect(plannerDate, screen.showCalendar, screen.state.art, calendarAnswer) {
        val art = screen.state.art
        if (!screen.showCalendar || plannerDate == null || art == null || art.slots.isEmpty()) {
            canvas.setEvents(emptyList())
            return@LaunchedEffect
        }
        val zone = ZoneId.systemDefault()
        val range = PlannerEvents.range(plannerDate, zone) ?: return@LaunchedEffect
        val (fromDate, toDate) = AgendaEvents.dates(range, zone)
        val library = canvas.editor.library
        val agenda = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            runCatching { AgendaEvents.of(KnowledgeBridge.library(library).agenda(fromDate, toDate), zone) }.getOrDefault(emptyList())
        }
        val system = if (CalendarEvents.hasPermission(context)) {
            kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { CalendarEvents.events(context, range.first, range.second) }
        } else {
            if (!askedCalendar) {
                askedCalendar = true
                permission.launch(Manifest.permission.READ_CALENDAR)
            }
            emptyList()
        }
        canvas.setEvents(PlannerEvents.place(system + agenda, art.slots, zone, timeline = plannerDate.length == 10))
    }
}

/** The pickers for images (Photo Picker, camera, Files) and sticker packs. */
class CanvasPickers(
    val photos: () -> Unit,
    val camera: () -> Unit,
    val files: () -> Unit,
    val stickerPack: () -> Unit,
    /** Insert › Video (PAG-27): a video from the files. */
    val video: () -> Unit = {},
)

/** Main-thread records for results whose workspace page key changes during activity recreation. */
private val notebookCameraPhotos = HashMap<String, PendingPhotos.Photo>()

@Composable
fun rememberCanvasPickers(screen: CanvasScreenState, photoLibraryRoot: String?, onError: () -> Unit): CanvasPickers {
    val context = LocalContext.current
    val canvas = screen.canvas
    fun insert(uris: List<Uri>) {
        // Cancelled: the long press spot no longer counts.
        if (uris.isEmpty()) screen.insertAt = null
        val prefs = canvas.state.prefs
        val prepared = uris.mapNotNull { CanvasImages.prepare(context, it, prefs.imageOriginal, prefs.stripLocation) }
        if (prepared.size < uris.size) onError()
        if (prepared.isEmpty()) return
        val rects = ImageLayout.place(prepared.map { it.width to it.height }, screen.insertRect(), canvas.editor.state.currentPage.width)
        prepared.zip(rects).forEach { (img, r) -> canvas.addImage(img.bytes, img.ext, r) }
    }
    val photos = rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia(20)) { insert(it) }
    val files = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { insert(it) }
    val video = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        val picked = VideoImport.read(context, uri) { canvas.notify(org.inkstead.app.canvas.CanvasNotice.VideoTooBig) }
        if (picked == null) {
            onError()
            return@rememberLauncherForActivityResult
        }
        val (x, y) = screen.viewCentre()
        canvas.addVideo(picked.bytes, picked.ext, picked.poster, org.inkstead.app.ink.PageVideo.frameSize(picked.width, picked.height), picked.seconds, picked.title, x, y)
    }
    // The camera's photo is found by its record (PendingPhotos), not by a path kept in memory, so a screen or a
    // process made again while the camera is open still adds it. It is deleted only once it is on the page and that
    // page's save worked; otherwise it waits, with Try again.
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val cameraKey = "inkstead:camera:${context.findActivity()?.taskId}:$photoLibraryRoot:${canvas.editor.notebookId}"
    var cameraPhoto by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf<String?>(null) }
    fun outputUri(file: File): Uri = FileProvider.getUriForFile(context, context.packageName + ".files", file)
    fun cameraBack() {
        // The photo as it was when the camera started: its record may have gone meanwhile (a camera that came back late).
        val inFlight = notebookCameraPhotos.remove(cameraKey)
        val started = inFlight ?: PendingPhotos.decode(cameraPhoto) ?: return
        cameraPhoto = null
        scope.launch {
            val kept = withContext(Dispatchers.IO) {
                runCatching { PendingPhotos.cameraDone(context, started) }.getOrNull()
            }
            if (kept == null) {
                // Cancelled: the long press spot no longer counts.
                screen.insertAt = null
                return@launch
            }
            PendingPhotos.addOnce(kept) { addPendingPhoto(context, screen, photoLibraryRoot, kept) }
        }
    }
    val camera = org.inkstead.app.capture.rememberTakePicture(
        notebookKey = cameraKey,
        pendingOutput = { notebookCameraPhotos[cameraKey]?.let { outputUri(File(it.file)) } },
        onResult = { cameraBack() },
        onDenied = {
            cameraBack()
            onError()
        },
    )
    val pack = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        val tmp = File.createTempFile("pack", ".zip", context.cacheDir)
        runCatching {
            context.contentResolver.openInputStream(uri)?.use { input -> tmp.outputStream().use { input.copyTo(it) } }
            canvas.editor.canvasLibrary?.importPack(tmp.absolutePath)
        }.onFailure { onError() }
        tmp.delete()
    }
    return CanvasPickers(
        photos = { photos.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) },
        camera = {
            scope.launch {
                if (photoLibraryRoot.isNullOrEmpty()) {
                    onError()
                    return@launch
                }
                val f = CanvasImages.cameraFile(context)
                // The record is written before the camera starts.
                val photo = withContext(Dispatchers.IO) {
                    runCatching { PendingPhotos.begin(context, f, PendingPhotos.NOTEBOOK, photoLibraryRoot, canvas.editor.notebookId) }.getOrNull()
                }
                if (photo == null) {
                    onError()
                    return@launch
                }
                notebookCameraPhotos[cameraKey] = photo
                cameraPhoto = PendingPhotos.encode(photo)
                camera(outputUri(f))
            }
        },
        files = { files.launch(arrayOf("image/*")) },
        stickerPack = { pack.launch(arrayOf("application/zip")) },
        video = { video.launch(arrayOf("video/*")) },
    )
}

/** How long a camera photo waits for its page's save before it stays waiting. */
private const val PHOTO_SAVE_WAIT_MS = 15_000L

/** Photos that are on a page whose save hasn't worked yet: the photo's id to its page and object. Main thread. */
private val photosNotSaved = HashMap<String, Pair<String, String>>()

/**
 * Adds a waiting camera photo to the page on screen (CAP-7), and deletes it once it is on the page and that page's
 * save worked. Anything else leaves it waiting: another library, a photo that can't be read, a page or layer that
 * refuses the image, or a save that fails or doesn't finish. A photo already on the page is saved again, not added
 * twice. Returns true when the photo is safely in the note.
 */
suspend fun addPendingPhoto(context: android.content.Context, screen: CanvasScreenState, library: String?, photo: PendingPhotos.Photo): Boolean {
    val canvas = screen.canvas
    val editor = canvas.editor
    // An activity result can return to a different notebook after the app was recreated.
    if (library.isNullOrEmpty() || photo.library != library || photo.target != PendingPhotos.NOTEBOOK ||
        (photo.into != null && photo.into != editor.notebookId)
    ) return false
    val ready = if (photo.moved) photo else withContext(Dispatchers.IO) { runCatching { PendingPhotos.retryMove(context, photo) }.getOrDefault(photo) }
    val already = photosNotSaved[ready.id]?.takeIf { (page, obj) -> page == editor.state.currentPage.id && editor.scene.objectOf(obj) != null }
    val pageId: String
    if (already != null) {
        pageId = already.first
    } else {
        val prefs = canvas.state.prefs
        val img = withContext(Dispatchers.IO) {
            CanvasImages.prepare(context, Uri.fromFile(File(ready.file)), prefs.imageOriginal, prefs.stripLocation)
        } ?: return false
        val rect = ImageLayout.place(listOf(img.width to img.height), screen.insertRect(), editor.state.currentPage.width).first()
        pageId = editor.state.currentPage.id
        val added = canvas.addImage(img.bytes, img.ext, rect) ?: return false
        photosNotSaved[ready.id] = pageId to added.id
    }
    val saved = kotlinx.coroutines.withTimeoutOrNull(PHOTO_SAVE_WAIT_MS) {
        kotlinx.coroutines.suspendCancellableCoroutine<Boolean> { c -> editor.savePageNow(pageId) { ok -> if (c.isActive) c.resumeWith(Result.success(ok)) } }
    } ?: false
    if (!saved) return false
    photosNotSaved.remove(ready.id)
    withContext(Dispatchers.IO) { runCatching { PendingPhotos.done(context, ready) } }
    return true
}

/** The notebook's waiting camera photos, one line each, with Try again (on the page on screen) and Remove. */
@Composable
fun NotebookWaitingPhotos(screen: CanvasScreenState, photoLibraryRoot: String?, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val notebookId = screen.canvas.editor.notebookId
    val locked = LocalCaptureLocked.current
    val photos = org.inkstead.app.capture.rememberWaitingPhotos(photoLibraryRoot, PendingPhotos.NOTEBOOK)
        .filter { it.into == notebookId || (!locked && it.target == PendingPhotos.FOUND) }
    org.inkstead.app.capture.WaitingPhotosLines(
        photos,
        onTryAgain = { photo ->
            val latest = withContext(Dispatchers.IO) { PendingPhotos.find(context, photo.id) }
            if (latest != null) addPendingPhoto(context, screen, photoLibraryRoot, latest)
        },
        onRemove = { photo ->
            photosNotSaved.remove(photo.id)
            scope.launch { withContext(Dispatchers.IO) { runCatching { PendingPhotos.remove(context, photo) } } }
        },
        modifier = modifier,
    )
}

/** The Insert menu (PAG-14 to PAG-18, LRN-01): text, table, images, stickers, checkbox, link. */
@Composable
fun InsertMenu(screen: CanvasScreenState, pickers: CanvasPickers, expanded: Boolean, onDismiss: () -> Unit, guides: (() -> Unit)? = null) {
    val canvas = screen.canvas
    InkDropdownMenu(expanded = expanded, onDismissRequest = onDismiss) {
        @Composable fun item(label: Int, action: () -> Unit) = DropdownMenuItem(text = { Text(stringResource(label)) }, onClick = { onDismiss(); action() })
        item(R.string.cv_insert_text) { screen.viewCentre().let { (x, y) -> canvas.addTextBox(x - 120f, y) } }
        // PAG-26 (`Insert: sticky note and video`): next to Text box.
        item(R.string.m12_insert_sticky) { screen.viewCentre().let { (x, y) -> canvas.addStickyNote(x, y) } }
        item(R.string.m12_insert_video) { pickers.video() }
        item(R.string.cv_insert_table) { screen.dialog = CanvasDialog.Table }
        // Shape (M12 Insert sheet): on a phone the docked toolbar has no Shapes tool, so it is here (A6).
        DropdownMenuItem(
            text = { Text(stringResource(R.string.cv_tool_shapes)) },
            onClick = {
                onDismiss()
                canvas.editor.selectTool(EditorTool.Shapes)
                screen.shapePanel = true
            },
            modifier = androidx.compose.ui.Modifier.testTag("insertShape"),
        )
        item(R.string.cv_insert_photos) { pickers.photos() }
        item(R.string.cv_insert_camera) { pickers.camera() }
        item(R.string.cv_insert_files) { pickers.files() }
        if (!LocalCaptureLocked.current) {
            item(R.string.cv_insert_sticker) { screen.dialog = CanvasDialog.Stickers }
        }
        item(R.string.cv_insert_checkbox) { screen.viewCentre().let { (x, y) -> canvas.addCheckbox(x, y) } }
        item(R.string.cv_insert_link) { screen.dialog = CanvasDialog.Link }
        if (org.inkstead.app.math.SearchMathBridge.math != null) {
            item(R.string.math_insert_formula) { screen.math = org.inkstead.app.math.MathRequest.Typed }
            item(R.string.math_insert_graph) { org.inkstead.app.math.MathActions.insertGraph(screen, emptyList()) }
        }
        val context = LocalContext.current
        val clip = clipboardText(context)
        if (clip != null && canvas.isFragment(clip)) item(R.string.cv_paste) { screen.viewCentre().let { (x, y) -> canvas.paste(clip, x, y) } }
        // Tape, laser, measure, insert space and the aids are in More tools at the end of the tray
        // (flow 2 `e2-moretools`, #278).
        HorizontalDivider()
        item(R.string.cv_insert_whiteboard_page) { canvas.addWhiteboardPage() }
        // Flow 10 (Capture A3): scanned paper as new pages of this notebook.
        org.inkstead.app.scan.LocalScan.current?.let { scan ->
            val editor = canvas.editor
            DropdownMenuItem(
                text = { Text(stringResource(R.string.scan_in_notebook)) },
                onClick = {
                    onDismiss()
                    editor.saveAll()
                    scan.start(
                        org.inkstead.app.scan.ScanOrigin.Notebook(editor.notebookId, editor.notebookPath, editor.state.notebookTitle, editor.state.pages.size),
                        editor,
                    )
                },
                modifier = androidx.compose.ui.Modifier.testTag("insertScan"),
            )
        }
    }
}

/** The ruler, mirror and zoom window menu (PEN-21, PEN-26, PEN-29). */
@Composable
fun GuidesMenu(screen: CanvasScreenState, expanded: Boolean, onDismiss: () -> Unit) {
    val canvas = screen.canvas
    val page = canvas.editor.state.currentPage
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    InkDropdownMenu(expanded = expanded, onDismissRequest = onDismiss) {
        @Composable fun item(label: Int, on: Boolean, action: () -> Unit) = DropdownMenuItem(
            text = { Text(stringResource(label)) },
            trailingIcon = if (on) ({ Text("✓") }) else null,
            onClick = { onDismiss(); action() },
        )
        val (cx, cy) = screen.viewCentre()
        val ruler = screen.state.ruler?.kind
        item(R.string.cv_ruler, ruler == "ruler") { canvas.toggleRuler("ruler", cx, cy) }
        item(R.string.cv_set_square, ruler == "setsquare") { canvas.toggleRuler("setsquare", cx, cy) }
        item(R.string.cv_protractor, ruler == "protractor") { canvas.toggleRuler("protractor", cx + org.inkstead.app.canvas.RulerMath.RULER_LENGTH / 2, cy) }
        HorizontalDivider()
        val mirror = screen.state.mirror?.kind
        item(R.string.cv_mirror_vertical, mirror == "vertical") { canvas.toggleMirror("vertical", page.width, page.height) }
        item(R.string.cv_mirror_horizontal, mirror == "horizontal") { canvas.toggleMirror("horizontal", page.width, page.height) }
        item(R.string.cv_mirror_both, mirror == "both") { canvas.toggleMirror("both", page.width, page.height) }
        HorizontalDivider()
        item(R.string.cv_zoom_window, screen.state.zoomWindow != null) {
            if (screen.state.zoomWindow != null) canvas.setZoomWindow(null)
            else canvas.setZoomWindow(
                ZoomWindow.start(page.width, page.height, screen.viewW.coerceAtLeast(600f), 220f * (screen.view?.resources?.displayMetrics?.density ?: 2f), screen.transform.scale, canvas.state.prefs.zoomMagnification, rtl),
            )
        }
    }
}

/** The dialogs of the canvas, by [CanvasScreenState.dialog]. */
@Composable
fun CanvasDialogs(screen: CanvasScreenState, onDone: (String) -> Unit) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val canvas = screen.canvas
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    when (screen.dialog) {
        CanvasDialog.Crop -> screen.cropId?.let { id ->
            org.inkstead.app.canvas.CropDialog(canvas, id, onDismiss = { screen.dialog = CanvasDialog.None; screen.cropId = null })
        }
        CanvasDialog.Table -> NewTableDialog(rtl, onDismiss = { screen.dialog = CanvasDialog.None; screen.insertAt = null }) { rows, cols ->
            screen.dialog = CanvasDialog.None
            val (x, y) = screen.insertPoint()
            // Centred on the spot, but kept on the page: on a phone the long press can be on the
            // grey below it, and a table there is out of reach and its menus fall under the keyboard.
            val page = canvas.editor.state.currentPage
            val w = cols * 96f
            val h = rows * 28f
            val left = if (page.width > w) (x - w / 2).coerceIn(0f, page.width - w) else x - w / 2
            val top = if (page.height > h) (y - h / 2).coerceIn(0f, page.height - h) else y - h / 2
            canvas.addTable(left, top, rows, cols, rtl)
        }
        CanvasDialog.Link -> org.inkstead.app.canvas.LinkPrompt(
            pages = canvas.editor.state.pages,
            currentPageId = canvas.editor.state.currentPage.id,
            notebookPath = canvas.editor.notebookPath,
            onDismiss = { screen.dialog = CanvasDialog.None },
            onConfirm = { target ->
                screen.dialog = CanvasDialog.None
                if (canvas.editor.state.selection != null) canvas.linkSelection(target)
                else screen.viewCentre().let { (x, y) -> canvas.addLink(InkRect(x - 80f, y - 10f, 160f, 20f), target, target) }
            },
        )
        CanvasDialog.Export -> ExportPdfDialog(screen.state, onDismiss = { screen.dialog = CanvasDialog.None }) { choice: ExportChoice ->
            screen.dialog = CanvasDialog.None
            val dir = File(context.cacheDir, "export").apply { mkdirs() }
            val name = canvas.editor.state.notebookTitle.ifBlank { "Notebook" }.replace(Regex("[\\\\/:*?\"<>|]"), "_")
            val dest = File(dir, "$name.pdf")
            val pages = if (choice.allPages) canvas.editor.state.pages.map { it.id } else listOf(canvas.editor.state.currentPage.id)
            if (canvas.exportPdf(dest.absolutePath, pages, choice.layerIds, choice.tape)) {
                shareFile(context, dest, "application/pdf")
            } else {
                onDone(uiResources.getString(R.string.toast_edit_failed))
            }
        }
        CanvasDialog.EraseAll -> {
            val pending = screen.eraseAll
            InkAlertDialog(
                onDismissRequest = { screen.dialog = CanvasDialog.None },
                title = { Text(stringResource(if (pending?.first?.isActive != false) R.string.cv_erase_all_kind else R.string.cv_clear_page)) },
                text = { Text(context.resources.getQuantityString(R.plurals.cv_erase_all_confirm, pending?.second ?: 0, pending?.second ?: 0)) },
                confirmButton = {
                    InkButton(stringResource(R.string.cv_erase), {
                        screen.dialog = CanvasDialog.None
                        pending?.let { canvas.eraseAll(it.first) }
                    }, style = InkButtonStyle.Quiet, modifier = androidx.compose.ui.Modifier.testTag("eraser.confirmErase"))
                },
                dismissButton = { InkButton(stringResource(R.string.cancel), { screen.dialog = CanvasDialog.None }, style = InkButtonStyle.Quiet) },
            )
        }
        CanvasDialog.Event -> {
            val e = screen.event
            InkAlertDialog(
                onDismissRequest = { screen.dialog = CanvasDialog.None },
                title = { Text(e?.event?.title.orEmpty()) },
                text = { Text(e?.label.orEmpty()) },
                confirmButton = {
                    InkButton(stringResource(R.string.cv_put_on_page), {
                        screen.dialog = CanvasDialog.None
                        e?.let { canvas.putEventOnPage(it) }
                    }, style = InkButtonStyle.Quiet)
                },
                dismissButton = { InkButton(stringResource(R.string.cancel), { screen.dialog = CanvasDialog.None }, style = InkButtonStyle.Quiet) },
            )
        }
        else -> Unit
    }
}

/** "Today" for planners (LRN-15): the page of today, or the nearest week or month page. */
fun goToToday(canvas: CanvasController): Boolean = canvas.goToToday(LocalDate.now())

/** The canvas buttons in the title bar (flow 2 toolbar): read mode, guides, insert, today. */
@Composable
fun CanvasTitleActions(screen: CanvasScreenState, compact: Boolean, pickers: CanvasPickers) {
    val canvas = screen.canvas
    val context = LocalContext.current
    var menu by remember { mutableStateOf<String?>(null) }
    val page = canvas.editor.state.currentPage
    if (!LocalCaptureLocked.current && screen.state.backlinks.isNotEmpty() && !compact) {
        Box {
            InkButton(context.resources.getQuantityString(R.plurals.cv_linked_from, screen.state.backlinks.size, screen.state.backlinks.size), { menu = "backlinks" }, style = InkButtonStyle.Quiet)
            InkDropdownMenu(expanded = menu == "backlinks", onDismissRequest = { menu = null }) {
                screen.state.backlinks.forEach { ref ->
                    DropdownMenuItem(text = { Text(ref.sourceTitle) }, onClick = { menu = null; canvas.followLink(ref.sourcePath) })
                }
            }
        }
    }
    // A planner's Today and a whiteboard's Fit content are on the page (PageQuickActions; Ali 2026-11-26, A8).
    // `e2-write`: read mode is in More, the guides in More tools; Insert shows on a narrow window,
    // where the insert group folds into it (`e2-narrow`).
    if (compact) Box {
        BarButton(R.drawable.ic_plus, R.string.cv_insert, tag = "insert") { menu = "insert" }
        InsertMenu(screen, pickers, menu == "insert", onDismiss = { menu = null })
    }
}

/** The canvas entries of the title bar's More menu. */
@Composable
fun CanvasMoreItems(screen: CanvasScreenState, close: () -> Unit) {
    // The page's own settings (lock, read mode, live math) are in the page menu, the tools in
    // Insert (#174, flow 2); More keeps a planner's calendar.
    val canvas = screen.canvas
    val editor = canvas.editor
    if (!LocalCaptureLocked.current && editor.state.currentPage.plannerDate != null) {
        MoreItem(
            R.drawable.ic_kb_calendar,
            stringResource(if (screen.showCalendar) R.string.cv_hide_calendar else R.string.cv_show_calendar),
            "plannerCalendar", close,
        ) { screen.showCalendar = !screen.showCalendar }
    }
    if (org.inkstead.app.BuildConfig.DEBUG && !LocalCaptureLocked.current) {
        MoreItem(R.drawable.ic_kb_pen, stringResource(R.string.cv_inkblock_scratch), "inkBlockScratch", close) { screen.dialog = CanvasDialog.InkBlockScratch }
    }
}

/**
 * What goes onto the page, grouped on a sunken track after undo and redo (flow 2, Writing): text box,
 * shapes and image in notebooks with the canvas, then [mic] when the notebook records.
 */
@Composable
fun InsertGroup(screen: CanvasScreenState?, pickers: CanvasPickers?, tool: EditorTool, mic: (@Composable () -> Unit)?) {
    val ink = org.inkstead.app.design.LocalInkColors.current
    androidx.compose.foundation.layout.Row(
        horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(2.dp),
        verticalAlignment = androidx.compose.ui.Alignment.CenterVertically,
        modifier = androidx.compose.ui.Modifier
            .clip(androidx.compose.foundation.shape.RoundedCornerShape(12.dp))
            .background(ink.surfaceSunken)
            .padding(3.dp),
    ) {
        if (screen != null && pickers != null) {
            val editor = screen.canvas.editor
            InsertButton(R.drawable.ic_text, R.string.cv_tool_text, on = tool == EditorTool.Text, tag = "insertText") { editor.selectTool(EditorTool.Text) }
            InsertButton(R.drawable.ic_shapes, R.string.cv_tool_shapes, on = tool == EditorTool.Shapes, tag = "insertShapes") {
                // As the tray's Shapes did: the shape panel opens with the tool, and a second tap closes it.
                if (tool == EditorTool.Shapes) {
                    screen.shapePanel = !screen.shapePanel
                } else {
                    editor.selectTool(EditorTool.Shapes)
                    screen.shapePanel = true
                }
            }
            InsertButton(R.drawable.ic_image, R.string.cv_insert_photos, tag = "insertImage") { pickers.photos() }
        }
        mic?.invoke()
    }
}

/** A 38 dp button of the insert group, on the accent container while its tool is on. */
@Composable
fun InsertButton(icon: Int, label: Int, on: Boolean = false, danger: Boolean = false, tag: String? = null, onClick: () -> Unit) {
    val ink = org.inkstead.app.design.LocalInkColors.current
    val name = stringResource(label)
    org.inkstead.app.a11y.LargeToolbarLabel(name) {
        androidx.compose.foundation.layout.Box(
            contentAlignment = androidx.compose.ui.Alignment.Center,
            modifier = androidx.compose.ui.Modifier
                .size(38.dp)
                .clip(androidx.compose.foundation.shape.RoundedCornerShape(10.dp))
                .background(if (on) ink.accentContainer else if (danger) ink.dangerContainer else androidx.compose.ui.graphics.Color.Transparent)
                // Phase 5 (M3 sizes, 5.7): the accent edge carries "on".
                .then(if (on) androidx.compose.ui.Modifier.border(1.5.dp, org.inkstead.inkdesign.FormatBarTokens.onEdge(ink), androidx.compose.foundation.shape.RoundedCornerShape(10.dp)) else androidx.compose.ui.Modifier)
                .clickable(onClick = onClick)
                .semantics {
                    contentDescription = name
                    role = Role.Button
                    selected = on
                }
                .then(if (tag != null) androidx.compose.ui.Modifier.testTag(tag) else androidx.compose.ui.Modifier),
        ) {
            androidx.compose.material3.Icon(
                painterResource(icon),
                contentDescription = null,
                tint = if (on) ink.onAccentContainer else if (danger) ink.danger else ink.onSurface,
                modifier = androidx.compose.ui.Modifier.size(21.dp),
            )
        }
    }
}

/** Hands [file] (in the cache's export folder) to the share sheet through the app's FileProvider. */
fun shareFile(context: android.content.Context, file: File, mime: String): Boolean = runCatching {
    val uri = FileProvider.getUriForFile(context, context.packageName + ".files", file)
    val send = android.content.Intent(android.content.Intent.ACTION_SEND).apply {
        type = mime
        putExtra(android.content.Intent.EXTRA_STREAM, uri)
        addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
    context.startActivity(android.content.Intent.createChooser(send, null))
}.isSuccess

/** A file name for an export from the notebook's title. */
private fun exportName(canvas: CanvasController): String =
    canvas.editor.state.notebookTitle.ifBlank { "Notebook" }.replace(Regex("[\\\\/:*?\"<>|]"), "_")

/**
 * Share in the title bar (flow 2, Writing): every page with its visible layers and tape as a PDF,
 * straight to the share sheet. False when the export failed.
 */
fun shareNotebookPdf(
    context: android.content.Context,
    canvas: CanvasController,
    layers: List<org.inkstead.app.ink.LayerInfo>,
    /** The pages to export (the overview's Export); all pages when null. */
    only: List<String>? = null,
): Boolean {
    val dir = File(context.cacheDir, "export").apply { mkdirs() }
    val dest = File(dir, "${exportName(canvas)}.pdf")
    val pages = only ?: canvas.editor.state.pages.map { it.id }
    val visible = layers.filter { !it.isDeleted && it.visible }.map { it.id }
    if (!canvas.exportPdf(dest.absolutePath, pages, visible, true)) return false
    return shareFile(context, dest, "application/pdf")
}

/**
 * "Share as image" in the lasso's More (flow 2, Lasso A2): the selected ink drawn on white at twice
 * its size, as a PNG to the share sheet. Text boxes and images in the selection are not drawn.
 */
fun shareSelectionImage(context: android.content.Context, editor: org.inkstead.app.ink.EditorController): Boolean {
    val sel = editor.state.selection ?: return false
    val strokes = sel.ids.mapNotNull { editor.scene[it] }
    if (strokes.isEmpty()) return false
    val pad = 12f
    val b = sel.bounds
    val k = 2f
    val w = ((b.width + 2 * pad) * k).toInt().coerceIn(1, 4096)
    val h = ((b.height + 2 * pad) * k).toInt().coerceIn(1, 4096)
    val bitmap = android.graphics.Bitmap.createBitmap(w, h, android.graphics.Bitmap.Config.ARGB_8888)
    val c = android.graphics.Canvas(bitmap)
    c.drawColor(android.graphics.Color.WHITE) // ink-content: exported picture of the selection on white paper, as it prints
    c.scale(k, k)
    c.translate(pad - b.x, pad - b.y)
    val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply { style = android.graphics.Paint.Style.FILL }
    for (v in strokes) {
        paint.color = SceneRenderer.argbOf(v)
        c.drawPath(SceneRenderer.pathOf(v.outline), paint)
    }
    val dir = File(context.cacheDir, "export").apply { mkdirs() }
    val dest = File(dir, "selection-${System.currentTimeMillis()}.png")
    val ok = runCatching { dest.outputStream().use { bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it) } }.getOrDefault(false)
    bitmap.recycle()
    return ok && shareFile(context, dest, "image/png")
}
