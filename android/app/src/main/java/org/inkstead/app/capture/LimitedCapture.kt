// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Rect
import android.os.Bundle
import android.text.InputType
import android.view.ActionMode
import android.view.DragEvent
import android.view.Menu
import android.view.MenuItem
import android.view.MotionEvent
import android.view.View
import android.view.accessibility.AccessibilityNodeInfo
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.view.textclassifier.TextClassifier
import android.widget.EditText
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.viewinterop.AndroidView
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.SceneRenderer
import org.inkstead.app.ink.Geometry
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.PageChange
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.ink.StrokeInput
import org.inkstead.app.ink.StrokeView
import org.inkstead.app.knowledge.KbIconButton
import kotlin.math.min

/*
 * A quick note while the device or Inkstead is locked. Everything here works on one new note, through [OnePage] or
 * [OneText], which can do nothing else. It isn't the editor with parts hidden. LimitedCaptureTest fails when
 * this file can reach anything more, so please don't add to its list without a security review.
 */

/** One page of one note: all that the limited page can read or change. */
internal interface OnePage {
    val width: Float
    val height: Float
    val canUndo: Boolean
    fun strokes(): List<StrokeView>
    fun add(points: List<InkPoint>)
    fun erase(path: List<InkPoint>)
    fun undo()
}

/** The text of one note: all that the limited text field can read or change. */
internal interface OneText {
    val text: String
    fun edit(text: String)
}

/**
 * Saves one note. Each change has a number, and a save only counts for the changes made before it began. So a failed
 * save is always tried again, also when an earlier one worked while the person was writing. [onSaved] gets whether
 * everything is saved now, on [onMain]. Main thread, but [write] runs on [saver], one at a time.
 */
internal class NumberedSaves(
    private val saver: SaveScheduler,
    private val write: () -> Unit,
    private val onMain: (() -> Unit) -> Unit,
    private val onSaved: (Boolean) -> Unit,
) {
    @Volatile
    private var changes = 0

    @Volatile
    private var savedUpTo = 0

    fun changed() {
        changes++
        saveIn(SAVE_DELAY_MS)
    }

    private fun saveIn(delayMs: Long) = saver.schedule("note", delayMs) {
        val upTo = changes
        if (runCatching(write).isSuccess) savedUpTo = maxOf(savedUpTo, upTo)
        onMain { onSaved(savedUpTo == changes) }
    }

    /** Saves now. Also tries again after a failed save, and while one that may still fail is running. */
    fun save() {
        if (savedUpTo != changes) saveIn(0)
        saver.flush()
    }

    /** Saves what is left. */
    fun close() {
        save()
        saver.shutdown()
    }

    private companion object {
        const val SAVE_DELAY_MS = 500L
    }
}

/**
 * [OnePage] over a page's own handle. It never gets the notebook, the library or the editor. It starts with [start],
 * which its caller checked, and never reads the page's strokes again. So it only shows, erases and undoes what was
 * written here, also when sync adds strokes to the page meanwhile. [onStrokes] gets them after each change, and
 * [onSaved] whether all of them are saved, on [onMain]. Main thread. Closing saves what is left.
 */
internal class HandlePage(
    private val handle: InkPageHandle,
    start: List<StrokeView>,
    saver: SaveScheduler,
    onMain: (() -> Unit) -> Unit,
    private val onStrokes: (List<StrokeView>) -> Unit,
    onSaved: (Boolean) -> Unit,
) : OnePage {
    private val saves = NumberedSaves(saver, handle::save, onMain, onSaved)
    private val style = PenDefaults.defaultStyle(PenTool.Ballpoint)
    private val own = LinkedHashMap<String, StrokeView>().apply { start.forEach { put(it.id, it) } }

    /** Every stroke that was ever one of [own], so an undo can only bring those back. */
    private val ever = HashSet(own.keys)

    /** The steps made here that can be undone. */
    private var steps = 0

    override val width: Float = handle.summary().width
    override val height: Float = handle.summary().height
    override val canUndo: Boolean get() = steps > 0 && handle.canUndo()

    override fun strokes(): List<StrokeView> = own.values.toList()

    override fun add(points: List<InkPoint>) {
        if (points.isEmpty()) return
        val stroke = handle.addStroke(style, points)
        own[stroke.id] = stroke
        ever += stroke.id
        steps++
        changed()
    }

    override fun erase(path: List<InkPoint>) {
        if (path.isEmpty()) return
        // Found among these strokes and removed by id, so nothing else on the page can go.
        val touched = own.values.filter { Geometry.pathTouchesOutline(path, PenDefaults.eraserSizes[1], it.outline, it.bbox) }.map { it.id }
        if (touched.isEmpty()) return
        take(handle.delete(touched))
        touched.forEach(own::remove)
        steps++
        changed()
    }

    override fun undo() {
        if (!canUndo) return
        take(handle.undo())
        steps--
        changed()
    }

    /** What one step here did to the page. */
    private fun take(change: PageChange) {
        change.removed.forEach(own::remove)
        change.added.filter { it.id in ever }.forEach { own[it.id] = it }
    }

    private fun changed() {
        onStrokes(strokes())
        saves.changed()
    }

    /** Saves now. Also tries again after a failed save. */
    fun save() = saves.save()

    fun close() = saves.close()
}

/** Pen, eraser and undo on [page]. There are no menus, and nothing here opens anything else. */
@Composable
internal fun LimitedPage(page: OnePage, fingerWrites: () -> Boolean, palmRadiusDp: () -> Float, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    var erasing by remember(page) { mutableStateOf(false) }
    var changes by remember(page) { mutableIntStateOf(0) }
    val label = stringResource(R.string.kb_quick_capture)
    Column(modifier.fillMaxSize().testTag("limitedPage")) {
        Row(Modifier.fillMaxWidth().padding(horizontal = Spacing.s2)) {
            KbIconButton(R.drawable.ic_kb_pen, stringResource(R.string.tool_ballpoint), pressed = !erasing, tag = "limitedPen") { erasing = false }
            KbIconButton(R.drawable.ic_eraser, stringResource(R.string.tool_eraser), pressed = erasing, tag = "limitedEraser") { erasing = true }
            // Read again after each change.
            val canUndo = remember(changes, page) { page.canUndo }
            KbIconButton(R.drawable.ic_undo, stringResource(R.string.undo), enabled = canUndo, tag = "limitedUndo") {
                page.undo()
                changes++
            }
        }
        AndroidView(
            factory = { context -> LimitedInkView(context, page, fingerWrites, palmRadiusDp).apply { onChange = { changes++ } } },
            update = { view ->
                view.contentDescription = label
                view.erasing = erasing
                view.desk = ink.surface.toArgb()
                view.paper = ink.page.toArgb()
                // Read here, so an undo draws the page again.
                view.show(changes)
            },
            modifier = Modifier.fillMaxSize().testTag("limitedInk"),
        )
    }
}

/** Draws [page] to fit, and takes the pen. It has no long press, drag, hover, shortcuts or actions for screen readers. */
@SuppressLint("ViewConstructor", "ClickableViewAccessibility")
internal class LimitedInkView(
    context: Context,
    private val page: OnePage,
    private val fingerWrites: () -> Boolean,
    private val palmRadiusDp: () -> Float,
) : View(context) {
    var onChange: () -> Unit = {}
    var erasing = false
    var desk = 0
    var paper = 0

    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val live = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }
    private val pen = PenDefaults.defaultStyle(PenTool.Ballpoint)
    private var shown = -1
    private var strokes: List<Pair<Path, Int>> = emptyList()

    private val points = ArrayList<InkPoint>()
    private val livePath = Path()
    private var pointer = NONE
    private var byStylus = false
    private var erases = false
    private var startMs = 0L

    init {
        isLongClickable = false
        isFocusable = false
        isHapticFeedbackEnabled = false
        importantForAutofill = IMPORTANT_FOR_AUTOFILL_NO
    }

    /** Reads the page again when [version] changed. */
    fun show(version: Int) {
        if (version != shown) {
            shown = version
            read()
        }
        invalidate()
    }

    private fun read() {
        strokes = page.strokes().map { SceneRenderer.pathOf(it.outline) to SceneRenderer.argbOf(it) }
    }

    private val scale: Float get() = min(width / page.width.coerceAtLeast(1f), height / page.height.coerceAtLeast(1f)).coerceAtLeast(0.01f)
    private val left: Float get() = (width - page.width * scale) / 2f

    override fun onDraw(canvas: Canvas) {
        canvas.drawColor(desk)
        canvas.save()
        canvas.translate(left, 0f)
        canvas.scale(scale, scale)
        canvas.clipRect(0f, 0f, page.width, page.height)
        fill.color = paper
        canvas.drawRect(0f, 0f, page.width, page.height, fill)
        for ((path, color) in strokes) {
            fill.color = color
            canvas.drawPath(path, fill)
        }
        if (pointer != NONE && !erases) {
            live.color = InkColor.toArgb(pen.color)
            live.strokeWidth = pen.width
            canvas.drawPath(livePath, live)
        }
        canvas.restore()
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        val i = event.actionIndex
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_POINTER_DOWN -> down(event, i)
            MotionEvent.ACTION_MOVE -> {
                val p = event.findPointerIndex(pointer)
                if (p >= 0) {
                    if (isPalm(event, p)) drop() else move(event, p)
                }
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP -> if (event.getPointerId(i) == pointer) {
                // The system may say only at the end that it was a palm.
                if (event.flags and MotionEvent.FLAG_CANCELED != 0) drop() else {
                    point(event.getX(i), event.getY(i), event.getPressure(i), event.getAxisValue(MotionEvent.AXIS_TILT, i), event.getOrientation(i), event.eventTime)
                    finish()
                }
            }
            MotionEvent.ACTION_CANCEL -> drop()
        }
        return true
    }

    private fun down(event: MotionEvent, i: Int) {
        val tool = event.getToolType(i)
        val stylus = tool == MotionEvent.TOOL_TYPE_STYLUS || tool == MotionEvent.TOOL_TYPE_ERASER
        when {
            // The pen always wins from a finger.
            stylus -> if (byStylus && pointer != NONE) return else drop()
            // A second finger isn't writing, and nothing but the pen writes beside it.
            pointer != NONE -> {
                if (!byStylus) drop()
                return
            }
            event.pointerCount > 1 || !fingerWrites() || isPalm(event, i) -> return
        }
        pointer = event.getPointerId(i)
        byStylus = stylus
        erases = erasing || tool == MotionEvent.TOOL_TYPE_ERASER
        startMs = event.eventTime
        points.clear()
        livePath.reset()
        point(event.getX(i), event.getY(i), event.getPressure(i), event.getAxisValue(MotionEvent.AXIS_TILT, i), event.getOrientation(i), event.eventTime)
        invalidate()
    }

    private fun isPalm(event: MotionEvent, i: Int): Boolean =
        event.getToolType(i) == MotionEvent.TOOL_TYPE_FINGER &&
            event.getTouchMajor(i) / 2f > palmRadiusDp() * resources.displayMetrics.density

    private fun move(event: MotionEvent, p: Int) {
        for (h in 0 until event.historySize) {
            point(
                event.getHistoricalX(p, h), event.getHistoricalY(p, h), event.getHistoricalPressure(p, h),
                event.getHistoricalAxisValue(MotionEvent.AXIS_TILT, p, h), event.getHistoricalOrientation(p, h), event.getHistoricalEventTime(h),
            )
        }
        point(event.getX(p), event.getY(p), event.getPressure(p), event.getAxisValue(MotionEvent.AXIS_TILT, p), event.getOrientation(p), event.eventTime)
        invalidate()
    }

    private fun point(x: Float, y: Float, pressure: Float, tilt: Float, orientation: Float, timeMs: Long) {
        val px = (x - left) / scale
        val py = y / scale
        val (altitude, azimuth) = if (byStylus) StrokeInput.altitudeAzimuth(tilt, orientation) else StrokeInput.UNKNOWN to StrokeInput.UNKNOWN
        points += InkPoint(px, py, if (byStylus) pressure.coerceIn(0f, 1f) else 0.5f, altitude, azimuth, (timeMs - startMs).toInt())
        if (points.size == 1) {
            livePath.moveTo(px, py)
            // A dot shows too.
            livePath.lineTo(px + 0.01f, py)
        } else {
            livePath.lineTo(px, py)
        }
    }

    private fun finish() {
        val done = ArrayList(points)
        val erased = erases
        drop()
        if (erased) page.erase(done) else page.add(done)
        read()
        onChange()
    }

    /** Gives up what is being drawn. Nothing of it reaches the page. */
    private fun drop() {
        pointer = NONE
        byStylus = false
        points.clear()
        livePath.reset()
        invalidate()
    }

    override fun onDragEvent(event: DragEvent): Boolean = false

    private companion object {
        const val NONE = -1
    }
}

/** The text of the one new note. It is all that can be read or changed here. */
@Composable
internal fun LimitedText(note: OneText, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val label = stringResource(R.string.kb_quick_capture)
    AndroidView(
        factory = { context -> LimitedEditText(context).apply { start(note) } },
        update = { field ->
            field.setTextColor(ink.onSurface.toArgb())
            field.hint = label
            field.setHintTextColor(ink.onSurfaceMuted.toArgb())
        },
        modifier = modifier.fillMaxSize().imePadding().padding(horizontal = Spacing.s4, vertical = Spacing.s3).testTag("limitedText"),
    )
}

/**
 * A plain text field without any way in or out but typing: no text menu (so no Paste, Share or other apps' actions),
 * no clipboard shortcuts, drag and drop, links, autofill, spelling menu or pasted pictures. The same goes for what
 * screen readers may ask it to do. The keyboard's own clipboard is outside the app; that is checked on a device.
 */
@SuppressLint("ViewConstructor", "AppCompatCustomView")
internal class LimitedEditText(context: Context) : EditText(context) {
    private val noMenu = object : ActionMode.Callback {
        override fun onCreateActionMode(mode: ActionMode, menu: Menu): Boolean = false
        override fun onPrepareActionMode(mode: ActionMode, menu: Menu): Boolean = false
        override fun onActionItemClicked(mode: ActionMode, item: MenuItem): Boolean = false
        override fun onDestroyActionMode(mode: ActionMode) = Unit
    }

    fun start(note: OneText) {
        background = null
        gravity = android.view.Gravity.TOP or android.view.Gravity.START
        textDirection = TEXT_DIRECTION_FIRST_STRONG
        inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE or InputType.TYPE_TEXT_FLAG_CAP_SENTENCES
        imeOptions = EditorInfo.IME_FLAG_NO_EXTRACT_UI or EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING
        customSelectionActionModeCallback = noMenu
        customInsertionActionModeCallback = noMenu
        setTextClassifier(TextClassifier.NO_OP)
        isLongClickable = false
        importantForAutofill = IMPORTANT_FOR_AUTOFILL_NO
        isSaveEnabled = false
        setText(note.text)
        setSelection(text.length)
        addTextChangedListener(object : android.text.TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) = Unit
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) = Unit
            override fun afterTextChanged(s: android.text.Editable?) = note.edit(s?.toString().orEmpty())
        })
        requestFocus()
    }

    /** Every menu item, shortcut and reader action for text comes through here, Paste and Share included. */
    override fun onTextContextMenuItem(id: Int): Boolean = false

    override fun isSuggestionsEnabled(): Boolean = false

    override fun performLongClick(): Boolean = true

    override fun performLongClick(x: Float, y: Float): Boolean = true

    override fun onDragEvent(event: DragEvent): Boolean = false

    override fun onCreateInputConnection(outAttrs: EditorInfo): InputConnection? =
        super.onCreateInputConnection(outAttrs).also { outAttrs.contentMimeTypes = emptyArray() }

    override fun onInitializeAccessibilityNodeInfo(info: AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfo(info)
        info.actionList.toList().filter { it.id !in READER_ACTIONS }.forEach { info.removeAction(it) }
    }

    override fun performAccessibilityAction(action: Int, arguments: Bundle?): Boolean =
        action in READER_ACTIONS && super.performAccessibilityAction(action, arguments)

    override fun onFocusChanged(focused: Boolean, direction: Int, previouslyFocusedRect: Rect?) {
        super.onFocusChanged(focused, direction, previouslyFocusedRect)
        if (focused) post { context.getSystemService(android.view.inputmethod.InputMethodManager::class.java)?.showSoftInput(this, 0) }
    }

    companion object {
        /** What screen readers may ask for: moving around, and typing. Not Copy, Cut, Paste or other apps' actions. */
        internal val READER_ACTIONS = setOf(
            AccessibilityNodeInfo.ACTION_FOCUS,
            AccessibilityNodeInfo.ACTION_CLEAR_FOCUS,
            AccessibilityNodeInfo.ACTION_CLICK,
            AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS,
            AccessibilityNodeInfo.ACTION_CLEAR_ACCESSIBILITY_FOCUS,
            AccessibilityNodeInfo.ACTION_NEXT_AT_MOVEMENT_GRANULARITY,
            AccessibilityNodeInfo.ACTION_PREVIOUS_AT_MOVEMENT_GRANULARITY,
            AccessibilityNodeInfo.ACTION_SET_SELECTION,
            AccessibilityNodeInfo.ACTION_SET_TEXT,
            AccessibilityNodeInfo.ACTION_SCROLL_FORWARD,
            AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD,
        )
    }
}
