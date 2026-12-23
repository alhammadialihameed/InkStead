// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Path
import android.graphics.Rect
import android.os.Build
import android.os.SystemClock
import android.util.Log
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.VelocityTracker
import android.view.ViewConfiguration
import android.view.Surface
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.os.Bundle
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityNodeProvider
import org.inkstead.app.R
import org.inkstead.app.a11y.Announcer
import org.inkstead.app.a11y.PageDescription
import org.inkstead.app.a11y.PageObjectA11y
import androidx.graphics.lowlatency.CanvasFrontBufferedRenderer
import androidx.graphics.surface.SurfaceControlCompat
import org.inkstead.app.design.InkPen
import android.view.HapticFeedbackConstants
import org.inkstead.app.canvas.CancelledPointer
import org.inkstead.app.canvas.CanvasController
import org.inkstead.app.canvas.CanvasGestures
import org.inkstead.app.canvas.HoverPreview
import org.inkstead.app.canvas.LaserLook
import org.inkstead.app.canvas.SelectionDrag
import org.inkstead.app.canvas.ShapeSnapHaptic
import org.inkstead.app.canvas.Overlay
import org.inkstead.app.canvas.WhiteboardMath
import org.inkstead.app.ink.Affine
import org.inkstead.app.ink.CanvasObject
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.PageRecognition
import org.inkstead.app.ink.EditorState
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.EinkInk
import org.inkstead.app.ink.EraserMode
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.PageSummary
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenPressure
import org.inkstead.app.ink.PencilTilt
import org.inkstead.app.ink.StrokeInput
import org.inkstead.app.ink.StrokeView
import org.inkstead.app.ink.Templates
import org.inkstead.app.ink.ViewTransform
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.hypot

/**
 * The writing surface. Wet ink goes to the front buffer through androidx.graphics
 * (CanvasFrontBufferedRenderer), so only the stroke being written is redrawn while the pen moves;
 * the page and its committed strokes live in the multi-buffered layer (PEN-01). If the
 * front-buffered renderer cannot start, frames are drawn with a plain locked surface canvas.
 *
 * Input: the core's touch model says what each touch is (ADR 0001, #179, #202). The pen (or
 * its eraser end) and a mouse write, erase or lasso. Fingers scroll, zoom within the core's
 * limits and glide on; a two- or three-finger tap undoes or redoes, and a double tap switches
 * between page width and the previous zoom (PEN-04, PEN-05). A palm is ignored, and a finger
 * held while the pen writes gives the pen its second behavior (PEN-31). Until a pen has been
 * seen, one finger writes ("Automatic" in PEN-04).
 */
@SuppressLint("ViewConstructor")
class InkSurfaceView(
    context: Context,
    private val settings: InputSettings,
    fullBleed: Boolean = false,
) : SurfaceView(context), SurfaceHolder.Callback {

    /** Device settings the view needs; kept by the editor screen. */
    interface InputSettings {
        /** True once a stylus has been used on this device. */
        var penSeen: Boolean
        /** Called the first time a pen is seen, so the screen can explain pen-only mode. */
        fun onFirstPen()

        /** One finger writes (Draw with finger: Automatic until a pen is seen, Always, Never). */
        val fingerWrites: Boolean get() = !penSeen

        /** A touch at least this wide (major radius, dp) is a resting palm (Palm size). */
        val palmRadius: Float get() = 40f

        /** A two-finger tap undoes; a three-finger tap redoes (Gestures and keyboard). */
        val twoFingerUndo: Boolean get() = true
        val threeFingerRedo: Boolean get() = true

        /** How long a finger tap may take, in ms (Gestures and keyboard › Tap timeout). */
        val tapTimeoutMs: Long get() = TAP_TIMEOUT_MS

        /** Whether a short predicted tail is drawn while the stylus writes (PEN-02). */
        val strokePrediction: Boolean get() = true
        /** The writing hand (UI-06); null while not set. */
        val writingHand: org.inkstead.app.ui.WritingHand? get() = null
    }

    /**
     * Something drawn on the page under the ink, such as a PDF page (DOC-02). [frame] is called
     * on the main thread for every dry frame and returns what to draw, in page coordinates.
     */
    fun interface PageBackdrop {
        fun frame(transform: ViewTransform, viewWidth: Int, viewHeight: Int): ((Canvas) -> Unit)?
    }

    /** Drawn under the ink; null for a notebook page. */
    var backdrop: PageBackdrop? = null
        set(value) {
            field = value
            rebuildDry(force = true)
        }

    /**
     * Turns the page on a quick one-finger swipe: +1 for the next page, -1 for the previous one.
     * Null (the notebook editor) leaves swipes as scrolling. The PDF reader sets [swipePageVertical]
     * from Settings › PDF and ePub › Page turn (Scroll vs Page by page).
     */
    var onSwipePage: ((Int) -> Unit)? = null

    /** True for vertical scroll-edge page turns (Scroll); false for horizontal page-by-page swipes. */
    var swipePageVertical: Boolean = false

    /**
     * Optional override for a two-finger tap (PDF reader: Nothing / Undo / Show or hide the page
     * strip). Return true when handled so the default undo tap does not run.
     */
    var onTwoFingerTap: (() -> Boolean)? = null

    /** Told when the page moves or zooms, for overlays that follow the page. */
    var onTransformChanged: ((ViewTransform) -> Unit)? = null
    private var reportedTransform: ViewTransform? = null

    private var controller: EditorController? = null
    private var colors: CanvasColors = CanvasColors(0xFFE9EEEE.toInt(), -1, 0x14000000, 0xFFDCE6E8.toInt(), 0xFF00687A.toInt(), 0xFF00687A.toInt(), -1)
    private val density = resources.displayMetrics.density
    // Fit, zoom and pan must all use the same viewport. Keep the bottom writing space.
    private val sideMarginPx = if (fullBleed) 0f else SIDE_MARGIN_DP * density
    private val topMarginPx = if (fullBleed) 0f else TOP_MARGIN_DP * density

    /** The live page's turn (PAG-28): every transform of the live page carries it. */
    private var liveTurn: org.inkstead.app.ink.PageTurn? = null
    // Its own JVM name: setTransform(t) below clamps a transform and sets it.
    @set:JvmName("setTransformWithTurn")
    private var transform = ViewTransform(1f, 0f, 0f)
        set(value) {
            field = if (value.turn == liveTurn) value else value.copy(turn = liveTurn)
        }
    private var fitScale = 1f
    /** The page, view width and page flow the view was last fitted for. */
    private data class FitKey(val pageId: String, val width: Int, val row: Boolean?)

    private var fittedFor: FitKey? = null

    // Rendering
    private var frontRenderer: CanvasFrontBufferedRenderer<WetFrame>? = null
    private var surfaceReady = false

    @Volatile private var dry: DrySnapshot? = null

    /** How often the dry frame was built from the page, for tests. */
    internal var dryBuilds = 0
        private set

    @Volatile private var lastWet: WetFrame? = null
    private var holdDryRender = false
    private val pathCache = HashMap<StrokeView, RenderStroke>()
    private var builtVersion = -1

    // Pen state
    private enum class Mode { None, Ink, Erase, Lasso, MoveSelection, ScaleSelection, RotateSelection, Canvas, ShapeHandle }

    private var mode = Mode.None
    private var penPointerId = NO_POINTER
    private var penIsFinger = false
    private val input = StrokeInput()
    private var eraseHidden = HashSet<String>()
    private var eraseTrail: Path? = null
    private var dragStartX = 0f
    private var dragStartY = 0f
    private var dragMatrix = Affine.Identity
    private var scaleAnchorX = 0f
    private var scaleAnchorY = 0f
    private var scaleStartDist = 1f
    private var rotateStartAngle = 0f
    private var rotateSnapped = 0f

    // Finger gestures
    private val fingers = LinkedHashMap<Int, FloatArray>()
    private var gestureStart = 0L
    private var gestureMaxFingers = 0
    private var gestureMoved = false
    private var lastSpan = 0f
    private var lastCx = 0f
    private var lastCy = 0f
    private var startCx = 0f
    private var startCy = 0f

    // M4 canvas: tools, layers, objects and guides. Null in the PDF reader.
    /** The canvas tools' state (ruler, tape, laser); tests read it. */
    var canvasController: CanvasController? = null
        private set
    private var gestures: CanvasGestures? = null
    private var images: ImageCache? = null
    private val canvasListener: (org.inkstead.app.canvas.CanvasState) -> Unit = {
        rebuildDry(force = true)
        // Tape opened or closed: TalkBack's state follows.
        controller?.let { c -> describeObjects(c) }
    }

    /**
     * A transform that the view does not change, for the zoom window (PEN-26): the page area
     * under the window, magnified. Fingers do not scroll it.
     */
    var fixedTransform: (() -> ViewTransform)? = null
        set(value) {
            field = value
            fittedFor = null
            rebuildDry(force = true)
        }

    /**
     * Fingers are left to the parent (a handwriting block in a scrolling note, MD-18): only the
     * pen draws here.
     */
    var passFingers: Boolean = false

    /**
     * Ink and canvas objects only start on the page (the notebook editor): on the grey around a
     * page, below it on a phone or beside it on a tablet, the pen writes nothing, as on iPad, where
     * the page alone takes the pen. Whiteboards have no edge. Off in the reader, where the extra
     * margin (DOC-05) lies outside the page.
     */
    var onlyOnPage: Boolean = false

    /** The selection when the lasso landed, which a held finger adds to or takes from (PEN-31). */
    private var lassoBase: org.inkstead.app.ink.Selection? = null

    /** The pen got near the end of the zoom window, for auto-advance (PEN-26). */
    var onPenNearEnd: ((Float) -> Unit)? = null

    /** A short press of the side button while hovering (PEN-06). */
    var onSideButtonClick: (() -> Unit)? = null

    /** A tap that is not a stroke: links, planner tabs, checkboxes (PAG-12, PAG-22, LRN-01). */
    var onTap: ((Float, Float) -> Boolean)? = null

    /** A tap with the pen while writing; [onTap] when not set (the "follow links with the pen" setting, PAG-12). */
    var onPenTap: ((Float, Float) -> Boolean)? = null

    /** Playback with a replay mode (AUD-03); null draws the page as it is. */
    var replay: ReplayFrame? = null
        set(value) {
            if (field === value) return
            field = value
            rebuildDry(force = true)
        }

    /** The mark under stamped ink while the player is open (AUD-02). */
    var tapMarks: TapMarksFrame? = null
        set(value) {
            if (field === value) return
            field = value
            rebuildDry(force = true)
        }

    /**
     * A long press with a finger, in page pt: the menu of stamped ink (AUD-02). Returns true
     * when it was used; otherwise the press selects an object as before.
     */
    var onFingerLongPress: ((Float, Float) -> Boolean)? = null

    /** A long press on an empty spot (#194): the screen shows its menu there (page coordinates). */
    var onLongPressMenu: ((Float, Float) -> Unit)? = null

    /** A long press selected an object at (x, y): the screen shows that object's own menu (flow 2, decision 9). */
    var onObjectMenu: ((Float, Float) -> Unit)? = null

    /** Whether a tap at a page point would act on something (#193); the touch model reads it. */
    var hasTapTarget: ((Float, Float) -> Boolean)? = null

    /** Extra things the screen draws on the dry layer (the zoom window's frame). */
    var extraGuides: (() -> Overlay)? = null

    /** Where the pen is and the stroke being written, for other people in a shared library (M8). */
    var presence: org.inkstead.app.collab.PenPresence? = null

    /** A stroke in progress was announced to [presence], and how many of its points went. */
    private var presenceStroke = false
    private var presenceSent = 0

    // The touch model (ADR 0001, #179): what each touch is, the held finger, palms and taps.
    private val touchModel: PageTouchModel = PageTouches.newModel()
    /** The pointers reported to [touchModel] that are down. */
    private val reported = HashSet<Int>()
    private val velocity: VelocityTracker = VelocityTracker.obtain()

    // M10 finger modifiers (PEN-31) and fill within lines (PEN-32)
    private var modifierFinger = NO_POINTER
    /** The second behavior of the stroke in progress (`nothing`, `fill`, `straightLine`, ...). */
    private var behavior = org.inkstead.app.inktools.FingerModifiers.NOTHING
    /** Where the straight line starts in the stroke's points; -1 for none. */
    private var straightFrom = -1
    private var fill: org.inkstead.app.inktools.FillSession? = null
    private var fillSent = 0
    private var fillPath: Path? = null
    /** The id the pen's stroke gets when committed, made at pen-down (pencil T3). */
    private var penStrokeId: String? = null
    /** The wet pencil's grain, from [penStrokeId]; null for the other pens and once the wet layer goes. */
    private var wetGrain: org.inkstead.app.ink.WetPencilGrain? = null

    /**
     * Shows or hides the chip next to the held finger: the behavior's id and the finger's place in
     * view pixels, or null when the finger lifted (flow 12, chip A1).
     */
    var onModifierChip: ((behavior: String?, x: Float, y: Float) -> Unit)? = null

    private var hover: Overlay? = null
    private var sideButtonDownAt = 0L
    private var rulerDrag = false

    private val sceneListener: () -> Unit = { onSceneChanged() }
    private val stateListener: (EditorState) -> Unit = { onStateChanged() }
    private val recognitionListener: (PageRecognition) -> Unit = { onRecognition(it) }

    init {
        holder.addCallback(this)
        isFocusable = true
    }

    fun bind(controller: EditorController?) {
        if (this.controller === controller) return
        this.controller?.removeSceneListener(sceneListener)
        this.controller?.removeStateListener(stateListener)
        this.controller?.removeRecognitionListener(recognitionListener)
        this.controller = controller
        controller?.addSceneListener(sceneListener)
        controller?.addStateListener(stateListener)
        controller?.addRecognitionListener(recognitionListener)
        touchModel.reset()
        reported.clear()
        stopFling()
        cancelPendingUndo()
        lastTap = null
        flowKey = null
        modifierFinger = NO_POINTER
        lastTool = controller?.state?.tool
        fittedFor = null
        pathCache.clear()
        builtVersion = -1
        onSceneChanged()
    }

    /** Connects the M4 canvas; null keeps the M1 tools (the PDF reader). */
    fun bindCanvas(canvas: CanvasController?) {
        if (canvasController === canvas) return
        canvasController?.removeListener(canvasListener)
        canvasController = canvas
        gestures = canvas?.let {
            CanvasGestures(it).apply {
                accent = colors.accent
                darkPage = LaserLook.isDark(colors.page)
                density = resources.displayMetrics.density
                handleLabel = { kind, value -> shapeHandleLabel(kind, value) }
            }
        }
        images?.shutdown()
        images = canvas?.let { cc ->
            ImageCache(
                resolve = { src -> cc.editor.canvasNotebook?.assetPath(src) ?: src.takeIf { java.io.File(it).isFile } },
                onLoaded = { post { rebuildDry(force = true) } },
                vectorArt = { src -> cc.editor.canvasNotebook?.assetArt(src) },
            )
        }
        canvas?.addListener(canvasListener)
        rebuildDry(force = true)
    }

    val canvasGestures: CanvasGestures? get() = gestures

    /**
     * The page as it is on screen now (without the stroke being drawn), for covering the canvas
     * while the screen closes: the surface goes away before the window has drawn the next
     * screen, and without a cover that showed as a black frame (C6). Null when nothing is drawn yet.
     */
    fun snapshot(): android.graphics.Bitmap? {
        val d = dry ?: return null
        if (width <= 0 || height <= 0) return null
        return runCatching {
            val picture = android.graphics.Picture()
            SceneRenderer.drawDry(picture.beginRecording(width, height), d)
            picture.endRecording()
            // Rendered by the GPU, so the PDF tiles (hardware bitmaps) draw too.
            android.graphics.Bitmap.createBitmap(picture)
        }.getOrNull()
    }

    /** Draws the dry layer again, for example when the backdrop has new tiles. */
    fun refresh() = rebuildDry(force = true)

    /**
     * E-ink mode (M9, UI-10): ink draws black and highlights gray (EinkInk), and watercolor is a
     * flat tint (PEN-34 T7). The strokes keep their colors; only the drawing changes.
     */
    var eInk: Boolean = false
        set(value) {
            if (field == value) return
            field = value
            // The cached strokes carry the color they draw in.
            pathCache.clear()
            rebuildDry(force = true)
        }

    /** [argb] of the stroke being written with [tool], as this view shows it. */
    private fun wetArgb(argb: Int, tool: PenTool): Int = if (eInk) EinkInk.stroke(argb, tool) else argb

    fun setColors(colors: CanvasColors) {
        if (colors == this.colors) return
        this.colors = colors
        gestures?.darkPage = LaserLook.isDark(colors.page)
        rebuildDry(force = true)
    }

    /** Zooms back to the page width (two-finger double tap in PEN-05, and after a page change). */
    fun fitToWidth() {
        val page = controller?.scene?.summary ?: return
        if (width == 0) return
        transform = ViewTransform.fitWidth(width.toFloat(), page.turn.width, sideMarginPx, topMarginPx)
        fitScale = transform.scale
        rebuildDry(force = true)
    }

    // Lifecycle and surfaces

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        frontRenderer = try {
            CanvasFrontBufferedRenderer(this, frontCallback)
        } catch (e: RuntimeException) {
            Log.w(TAG, "Front-buffered rendering unavailable, using the plain surface", e)
            null
        }
    }

    override fun onDetachedFromWindow() {
        removeCallbacks(dryRetry)
        removeCallbacks(dryApplied)
        removeCallbacks(surfaceRedraw)
        dryInFlight = false
        dryAgain = false
        frontRenderer?.release(true)
        frontRenderer = null
        controller?.removeSceneListener(sceneListener)
        controller?.removeStateListener(stateListener)
        controller?.removeRecognitionListener(recognitionListener)
        canvasController?.removeListener(canvasListener)
        images?.shutdown()
        removeCallbacks(holdCheck)
        removeCallbacks(wheelRest)
        removeCallbacks(longPressCheck)
        removeCallbacks(fingerHold)
        removeCallbacks(laserFrame)
        removeCallbacks(dropResizeCover)
        stopFling()
        cancelPendingUndo()
        lastTap = null
        resizeCover = null
        if (InkPen.down) InkPen.down = false
        super.onDetachedFromWindow()
    }

    override fun surfaceCreated(holder: SurfaceHolder) {
        surfaceReady = true
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val maxRate = display?.supportedModes?.maxOfOrNull { it.refreshRate } ?: 60f
            runCatching { holder.surface.setFrameRate(maxRate, Surface.FRAME_RATE_COMPATIBILITY_DEFAULT) }
        }
    }

    override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
        // The front-buffered renderer hears about the new size after this view (its callback was
        // added later) and then builds new layers. A frame sent now went to the old layers, so the
        // canvas stayed black after a resize, such as opening the pages panel on a tablet. Draw
        // again once every callback has run.
        removeCallbacks(surfaceRedraw)
        post(surfaceRedraw)
    }

    private val surfaceRedraw: Runnable = Runnable {
        removeCallbacks(dryRetry)
        dryInFlight = false
        dryAgain = false
        // The resize cover goes once this frame has been shown.
        coverUntilShown = resizeCover != null
        renderDry()
        if (frontRenderer?.isValid() != true) post(dropResizeCover)
    }

    /*
     * A new size gives the surface new, empty buffers, which showed black through the window
     * until the page was drawn again: for a moment at every resize, and while the pages panel
     * slid in. The page as it was is drawn over the surface's hole in the window itself (as when
     * the screen closes, CanvasExit) until the first frame at the new size is on screen.
     */
    private var resizeCover: android.graphics.Bitmap? = null
    private var coverUntilShown = false

    private val dropResizeCover: Runnable = Runnable {
        coverUntilShown = false
        if (resizeCover != null) {
            resizeCover = null
            invalidate()
        }
    }

    override fun dispatchDraw(canvas: Canvas) {
        super.dispatchDraw(canvas)
        resizeCover?.let { canvas.drawBitmap(it, 0f, 0f, null) }
    }

    override fun surfaceDestroyed(holder: SurfaceHolder) {
        surfaceReady = false
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        if (oldw > 0 && oldh > 0 && surfaceReady) {
            // Taken before the page is fitted to the new size: what was on screen.
            resizeCover = snapshot()
            removeCallbacks(dropResizeCover)
            postDelayed(dropResizeCover, RESIZE_COVER_MAX_MS)
            invalidate()
        }
        val keep = SurfaceFit.keepsView(oldw, w, rowFlow = flow?.isRow == true, zoomedIn = transform.scale > fitScale * 1.001f)
        if (!keep) fittedFor = null
        rebuildDry(force = true)
        // Kept: only clamped to the new size.
        if (keep) setTransform(transform)
        // The pen's edge band follows the pen again from its next event (P7).
        shieldedAt = null
        systemGestureExclusionRects = emptyList()
    }

    /**
     * A scroll went past an end of the notebook by (dx, dy) px at (x, y) ([StretchFrame]: the
     * system's overscroll stretch, Android 12+).
     */
    var onOverscroll: ((dx: Float, dy: Float, x: Float, y: Float) -> Unit)? = null

    /** The fingers lifted (0, 0), or a glide reached an end at (vx, vy) px/s: the stretch springs back. */
    var onOverscrollRelease: ((vx: Float, vy: Float) -> Unit)? = null

    /** Where the pen's edge band is now (its centre, in px), or null when there is none. */
    private var shieldedAt: Float? = null

    /**
     * Back gestures and the pen (P7, PEN-05): while the pen hovers over or writes on the page, a
     * band of the side edges as tall as Android allows (200 dp) follows it, so the pen never goes
     * back, also when it writes at the very edge. A finger outside the band still swipes back,
     * with the system's predictive back preview. Hover comes before contact, so the band is in
     * place before the tip touches.
     */
    private fun shieldEdges(y: Float) {
        val now = shieldedAt
        if (now != null && kotlin.math.abs(now - y) < EDGE_BAND_STEP_DP * density) return
        shieldedAt = y
        val edge = (EDGE_EXCLUSION_DP * density).toInt()
        val half = (EDGE_BAND_DP * density / 2).toInt()
        val top = (y.toInt() - half).coerceIn(0, maxOf(0, height - 2 * half))
        val bottom = minOf(height, top + 2 * half)
        systemGestureExclusionRects = listOf(Rect(0, top, edge, bottom), Rect(width - edge, top, width, bottom))
    }

    /** The pen left: the edges go back to the system. */
    private fun unshieldEdges() {
        if (shieldedAt == null) return
        shieldedAt = null
        systemGestureExclusionRects = emptyList()
    }

    private val frontCallback = object : CanvasFrontBufferedRenderer.Callback<WetFrame> {
        override fun onDrawFrontBufferedLayer(canvas: Canvas, bufferWidth: Int, bufferHeight: Int, param: WetFrame) {
            SceneRenderer.drawWet(canvas, param)
            org.inkstead.app.perf.PerfFrames.inkDrawn()
        }

        override fun onDrawMultiBufferedLayer(canvas: Canvas, bufferWidth: Int, bufferHeight: Int, params: Collection<WetFrame>) {
            dry?.let { SceneRenderer.drawDry(canvas, it) }
        }

        override fun onMultiBufferedLayerRenderComplete(
            frontBufferedLayerSurfaceControl: SurfaceControlCompat,
            multiBufferedLayerSurfaceControl: SurfaceControlCompat,
            transaction: SurfaceControlCompat.Transaction,
        ) {
            // Android 12 and later; before it the next dry frame waits for the next animation frame.
            val listening = android.os.Build.VERSION.SDK_INT >= 31 && runCatching {
                transaction.addTransactionCommittedListener(
                    context.mainExecutor,
                    object : SurfaceControlCompat.TransactionCommittedListener {
                        // The next dry frame may start now (#180, #181): waiting for the next
                        // animation frame as well allowed one dry frame every second vsync.
                        override fun onTransactionCommitted() {
                            org.inkstead.app.perf.PerfFrames.end("first page")
                            dryApplied.run()
                        }
                    },
                )
            }.isSuccess
            if (!listening) post { postOnAnimation(dryApplied) }
        }
    }

    // The dry layer has three buffers, and one comes back only when the system has shown a
    // newer one. Sending dry frames faster than they are shown used them all up; the render
    // thread then waited for good and nothing new appeared, although every stroke was saved.
    // So one dry frame is in flight at a time and later requests are folded into the next one.
    private var dryInFlight = false
    private var dryAgain = false

    private val dryApplied: Runnable = Runnable {
        removeCallbacks(dryRetry)
        if (coverUntilShown) post(dropResizeCover)
        dryInFlight = false
        if (dryAgain) {
            dryAgain = false
            renderDry()
        }
    }

    /** In case a frame is never reported as shown (the surface went away). */
    private val dryRetry: Runnable = Runnable { dryApplied.run() }

    private fun renderDry() {
        if (holdDryRender) return
        val r = frontRenderer
        if (r == null || !r.isValid()) {
            drawFallback()
            return
        }
        if (dryInFlight) {
            if (!dryAgain) {
                dryAgain = true
                postDelayed(dryRetry, DRY_TIMEOUT_MS)
            }
            return
        }
        dryInFlight = true
        r.renderMultiBufferedLayer(emptyList())
    }

    private fun renderWet(frame: WetFrame) {
        lastWet = frame
        val r = frontRenderer
        if (r != null && r.isValid()) r.renderFrontBufferedLayer(frame) else drawFallback()
    }

    /** Moves the wet layer into the dry one in a single step (pen-up). */
    private fun commitWet() {
        lastWet = null
        wetGrain = null
        val r = frontRenderer
        if (r == null || !r.isValid()) {
            drawFallback()
            return
        }
        // Not commit(): it is skipped while an earlier commit's buffer has not been released
        // yet, and until then the front buffer only queues frames, so quick strokes stayed
        // invisible. Drawing the dry layer (which holds the new stroke) also hides the front
        // buffer in the same transaction.
        renderDry()
    }

    private fun clearWet() {
        lastWet = null
        wetGrain = null
        val r = frontRenderer
        if (r != null && r.isValid()) r.cancel() else drawFallback()
    }

    /** Plain double-buffered drawing for devices where the front buffer is not available. */
    private fun drawFallback() {
        if (!surfaceReady) return
        val canvas = try {
            holder.lockHardwareCanvas()
        } catch (e: RuntimeException) {
            null
        } ?: return
        try {
            dry?.let { SceneRenderer.drawDry(canvas, it) }
            lastWet?.let { wet ->
                // drawWet clears what is under it, so draw it into its own layer.
                val layer = canvas.saveLayer(null, null)
                SceneRenderer.drawWet(canvas, wet)
                canvas.restoreToCount(layer)
            }
        } finally {
            holder.unlockCanvasAndPost(canvas)
        }
    }

    // Scene

    private fun onSceneChanged() {
        // Remote changes come through here, also the arrival of a picture's file.
        val retry = images?.retryMissing() == true
        rebuildDry(force = retry)
        describe()
    }

    private fun onStateChanged() {
        // A finger held for the old tool lets go: the chip never shows the old tool's behavior (PEN-31).
        val tool = controller?.state?.tool
        if (tool != lastTool) {
            lastTool = tool
            letGoHeldFinger()
        }
        // The selection box is part of the dry layer.
        rebuildDry(force = true)
        describe()
    }

    /** The tool the last state had, to see it change. */
    private var lastTool: EditorTool? = null

    /**
     * The held finger lets go without lifting (another tool): the pen goes back to its normal
     * behavior and the finger counts as a palm until it lifts (PEN-31).
     */
    fun letGoHeldFinger() {
        val held = touchModel.letGoHeldFinger(android.os.SystemClock.uptimeMillis().toDouble())
        if (held || modifierFinger != NO_POINTER) endModifier(cancelFill = true)
    }

    // The page for TalkBack (UI-20): its number, and the handwriting the core recognized when enabled.
    private fun describe() {
        val c = controller ?: return
        val state = c.state
        val label = PageDescription.label(context, state.currentIndex + 1, state.pages.size)
        val recognized = if (org.inkstead.app.ui.AppSettings.readsHandwritingAloud(context)) c.recognizedText() else null
        val what = PageDescription.state(context, c.scene.size, recognized)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            contentDescription = label
            stateDescription = what
        } else {
            contentDescription = "$label, $what"
        }
        describeObjects(c)
    }

    // Text boxes and images as their own TalkBack elements, after the page; and the page's
    // actions: Recognize this page, Undo, Redo (UI-20 items 8 and 10).
    private var pageObjects: List<Pair<InkRect, PageObjectA11y>> = emptyList()
    private var focusedObject = NO_OBJECT
    private val recognizeAction by lazy { generateViewId() }
    private val undoAction by lazy { generateViewId() }
    private val redoAction by lazy { generateViewId() }
    private val nodeProvider by lazy { PageNodeProvider() }

    override fun getAccessibilityNodeProvider(): AccessibilityNodeProvider = nodeProvider

    private fun describeObjects(c: EditorController) {
        val open = canvasController?.state?.openTape.orEmpty()
        val tapes = c.scene.strokes().filter { it.style.tool == org.inkstead.app.ink.PenTool.Tape }
            .map { it.bbox to PageObjectA11y.tape(it.id, it.id in open) }
        val items = c.scene.objects().mapNotNull { o -> PageObjectA11y.of(o.kind, o.json)?.let { o.visualBounds to it } } + tapes
        val order = PageObjectA11y.readingOrder(items.map { it.first }, layoutDirection == LAYOUT_DIRECTION_RTL)
        val next = order.map { items[it] }
        // The ruler, set square or protractor is an element too (PEN-21): TalkBack hears it come,
        // go, turn and move.
        val ruler = canvasController?.state?.ruler
        if (next != pageObjects || ruler != a11yRuler) {
            pageObjects = next
            a11yRuler = ruler
            if (focusedObject > next.size || (focusedObject == next.size && ruler == null)) focusedObject = NO_OBJECT
            sendAccessibilityEvent(AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED)
        }
    }

    /** The ruler as TalkBack last heard of it, and its virtual child's id (after the objects). */
    private var a11yRuler: org.inkstead.app.ink.RulerPose? = null
    private val rulerNode get() = if (a11yRuler != null) pageObjects.size else NO_OBJECT

    /** The label next to a dragged shape handle (PEN-33): "60 % · 40 %" or "Corner 40". */
    private fun shapeHandleLabel(kind: String, value: Float): String? = when (kind) {
        "percent" -> Math.round(value).let { context.getString(R.string.cv_shape_pie_share, it, 100 - it) }
        "cornerRadius" -> context.getString(R.string.cv_shape_corner, Math.round(value))
        else -> null
    }

    private fun rulerName(kind: String): String = context.getString(
        when (kind) {
            "setsquare" -> R.string.cv_set_square
            "protractor" -> R.string.cv_protractor
            else -> R.string.cv_ruler
        },
    )

    private fun rulerAngle(pose: org.inkstead.app.ink.RulerPose): String =
        org.inkstead.app.canvas.RulerMath.formatAngle(pose.angleDeg, canvasController?.state?.prefs?.easternDigits == true)

    /** The ruler for TalkBack: a seek bar named for the tool, its value the angle, 15° a step. */
    @Suppress("DEPRECATION")
    private fun rulerNodeInfo(virtualViewId: Int, pose: org.inkstead.app.ink.RulerPose): AccessibilityNodeInfo {
        val info = AccessibilityNodeInfo.obtain(this, virtualViewId)
        info.setParent(this)
        info.packageName = context.packageName
        info.className = "android.widget.SeekBar"
        val name = rulerName(pose.kind)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            info.contentDescription = name
            info.stateDescription = rulerAngle(pose)
        } else {
            info.contentDescription = name + ", " + rulerAngle(pose)
        }
        info.rangeInfo = AccessibilityNodeInfo.RangeInfo.obtain(
            AccessibilityNodeInfo.RangeInfo.RANGE_TYPE_FLOAT, 0f, 360f, org.inkstead.app.canvas.RulerMath.normalize(pose.angleDeg),
        )
        info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_FORWARD)
        info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_BACKWARD)
        val body = org.inkstead.app.canvas.RulerMath.outline(pose)
        var l = Float.MAX_VALUE; var t = Float.MAX_VALUE; var r = -Float.MAX_VALUE; var b = -Float.MAX_VALUE
        var i = 0
        while (i + 1 < body.size) {
            val (x, y) = transform.toScreen(body[i], body[i + 1])
            l = minOf(l, x); r = maxOf(r, x); t = minOf(t, y); b = maxOf(b, y)
            i += 2
        }
        // The part on screen: the ruler reaches past the view's edges.
        val local = Rect(l.toInt(), t.toInt(), r.toInt(), b.toInt())
        info.isVisibleToUser = local.intersect(0, 0, width, height)
        val origin = IntArray(2).also { getLocationOnScreen(it) }
        local.offset(origin[0], origin[1])
        info.setBoundsInScreen(local)
        info.isEnabled = true
        info.isAccessibilityFocused = focusedObject == virtualViewId
        info.addAction(
            if (focusedObject == virtualViewId) AccessibilityNodeInfo.AccessibilityAction.ACTION_CLEAR_ACCESSIBILITY_FOCUS
            else AccessibilityNodeInfo.AccessibilityAction.ACTION_ACCESSIBILITY_FOCUS,
        )
        return info
    }

    /** TalkBack's swipe up or down (or a volume key) on the ruler turns it 15° about its middle. */
    private fun turnRuler(step: Float): Boolean {
        val canvas = canvasController ?: return false
        val pose = canvas.state.ruler ?: return false
        canvas.setRulerAngle(pose.angleDeg + step)
        canvas.state.ruler?.let { Announcer.say(this, rulerAngle(it)) }
        return true
    }

    private fun pageActions(): List<Pair<Int, String>> {
        val c = controller ?: return emptyList()
        return buildList {
            if (c.canRecognizePage) add(recognizeAction to context.getString(R.string.a11y_recognize_page))
            if (c.state.canUndo) add(undoAction to context.getString(R.string.undo))
            if (c.state.canRedo) add(redoAction to context.getString(R.string.redo))
        }
    }

    private fun performPageAction(id: Int): Boolean {
        val c = controller ?: return false
        when (id) {
            undoAction -> c.undo()
            redoAction -> c.redo()
            recognizeAction -> c.recognizePage()
            else -> return false
        }
        return true
    }

    /** "Recognize this page", from TalkBack or the menu: says that it runs, then what it found. */
    private fun onRecognition(event: PageRecognition) {
        val c = controller ?: return
        if (event !is PageRecognition.Started) {
            if (event.pageId != c.state.currentPage.id) return
            describe()
        }
        Announcer.say(this, PageDescription.recognition(context, event))
    }

    /** The page node, with the objects as virtual children. */
    private inner class PageNodeProvider : AccessibilityNodeProvider() {
        @Suppress("DEPRECATION") // obtain() is the call that works on API 29.
        override fun createAccessibilityNodeInfo(virtualViewId: Int): AccessibilityNodeInfo? {
            val view = this@InkSurfaceView
            if (virtualViewId == AccessibilityNodeProvider.HOST_VIEW_ID) {
                val info = AccessibilityNodeInfo.obtain(view)
                onInitializeAccessibilityNodeInfo(info)
                pageObjects.indices.forEach { info.addChild(view, it) }
                if (rulerNode != NO_OBJECT) info.addChild(view, rulerNode)
                pageActions().forEach { (id, label) -> info.addAction(AccessibilityNodeInfo.AccessibilityAction(id, label)) }
                return info
            }
            a11yRuler?.let { pose -> if (virtualViewId == rulerNode) return rulerNodeInfo(virtualViewId, pose) }
            val (rect, item) = pageObjects.getOrNull(virtualViewId) ?: return null
            val info = AccessibilityNodeInfo.obtain(view, virtualViewId)
            info.setParent(view)
            info.packageName = context.packageName
            info.className = when {
                item.isTape -> "android.widget.Button"
                item.isImage -> "android.widget.ImageView"
                else -> "android.widget.TextView"
            }
            info.contentDescription = when {
                item.isTape -> context.getString(R.string.cv_tool_tape)
                // "Video, 12:14, <title>" (PAG-27).
                item.isVideo -> if (item.title.isEmpty()) context.getString(R.string.m12_video_a11y, item.text) else context.getString(R.string.m12_video_a11y_title, item.text, item.title)
                // "Sticky note: <first line>, folded" (PAG-26).
                item.isSticky -> context.getString(
                    if (item.open) R.string.m12_sticky_open_a11y else R.string.m12_sticky_folded_a11y,
                    item.text.ifEmpty { context.getString(R.string.m12_sticky_empty) },
                )
                !item.isImage -> context.getString(R.string.a11y_text_box, item.text)
                item.text.isEmpty() -> context.getString(R.string.a11y_image_no_alt)
                else -> context.getString(R.string.a11y_image, item.text)
            }
            val onScreen = transform.toScreenRect(rect)
            val local = Rect(onScreen.x.toInt(), onScreen.y.toInt(), onScreen.right.toInt(), onScreen.bottom.toInt())
            if (item.isTape) {
                // Covered or revealed for TalkBack; a tap reveals or covers it; 48 dp even for a thin strip.
                val (top, bottom) = PageObjectA11y.touchSpan(local.top, local.bottom, (48 * density).toInt())
                local.top = top
                local.bottom = bottom
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    info.stateDescription = context.getString(if (item.open) R.string.a11y_tape_revealed else R.string.a11y_tape_covered)
                } else {
                    info.contentDescription = context.getString(R.string.cv_tool_tape) + ", " +
                        context.getString(if (item.open) R.string.a11y_tape_revealed else R.string.a11y_tape_covered)
                }
                info.isClickable = true
                info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_CLICK)
            }
            val shown = local.intersect(0, 0, width, height)
            info.isVisibleToUser = shown
            val origin = IntArray(2).also { getLocationOnScreen(it) }
            local.offset(origin[0], origin[1])
            info.setBoundsInScreen(local)
            info.isEnabled = true
            info.isAccessibilityFocused = focusedObject == virtualViewId
            info.addAction(
                if (focusedObject == virtualViewId) AccessibilityNodeInfo.AccessibilityAction.ACTION_CLEAR_ACCESSIBILITY_FOCUS
                else AccessibilityNodeInfo.AccessibilityAction.ACTION_ACCESSIBILITY_FOCUS,
            )
            return info
        }

        override fun performAction(virtualViewId: Int, action: Int, arguments: Bundle?): Boolean {
            val view = this@InkSurfaceView
            if (virtualViewId == AccessibilityNodeProvider.HOST_VIEW_ID) return performPageAction(action) || view.performAccessibilityAction(action, arguments)
            val isRuler = virtualViewId == rulerNode && rulerNode != NO_OBJECT
            if (virtualViewId !in pageObjects.indices && !isRuler) return false
            if (isRuler && action == AccessibilityNodeInfo.ACTION_SCROLL_FORWARD) return turnRuler(15f)
            if (isRuler && action == AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD) return turnRuler(-15f)
            return when (action) {
                AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS -> {
                    focusedObject = virtualViewId
                    sendObjectEvent(virtualViewId, AccessibilityEvent.TYPE_VIEW_ACCESSIBILITY_FOCUSED)
                    true
                }
                AccessibilityNodeInfo.ACTION_CLEAR_ACCESSIBILITY_FOCUS -> {
                    if (focusedObject == virtualViewId) focusedObject = NO_OBJECT
                    sendObjectEvent(virtualViewId, AccessibilityEvent.TYPE_VIEW_ACCESSIBILITY_FOCUS_CLEARED)
                    true
                }
                AccessibilityNodeInfo.ACTION_CLICK -> {
                    if (isRuler) return false
                    val id = pageObjects[virtualViewId].second.tapeId ?: return false
                    canvasController?.toggleTape(id) ?: return false
                    true
                }
                else -> false
            }
        }

        @Suppress("DEPRECATION")
        private fun sendObjectEvent(virtualViewId: Int, type: Int) {
            val event = AccessibilityEvent.obtain(type)
            event.packageName = context.packageName
            event.setSource(this@InkSurfaceView, virtualViewId)
            parent?.requestSendAccessibilityEvent(this@InkSurfaceView, event)
        }
    }

    private fun rebuildDry(force: Boolean) {
        val c = controller ?: return
        val scene = c.scene
        val page = scene.summary ?: return
        if (width == 0 || height == 0) return
        layOutFlow(c, page)
        val fitKey = FitKey(page.id, width, flow?.isRow)
        val fixed = fixedTransform
        if (fixed != null) {
            transform = fixed()
            fitScale = transform.scale
            fittedFor = fitKey
        } else if (fittedFor != fitKey) {
            fittedFor = fitKey
            val kept = keepTransformFor == page.id
            keepTransformFor = null
            val widthFit = ViewTransform.fitWidth(width.toFloat(), page.turn.width, sideMarginPx, topMarginPx)
            transform = when {
                // Made live by the page flow: the page stays where it is on screen.
                kept -> transform
                page.isWhiteboard -> WhiteboardMath.fitContent(scene.contentBounds(), width.toFloat(), height.toFloat(), 48f * density, density)
                flow?.isRow == true -> rowFit(page)
                else -> widthFit
            }
            fitScale = if (page.isWhiteboard) transform.scale else widthFit.scale
        }
        gestures?.scale = transform.scale
        if (!force && builtVersion == scene.version && !inkChanging) return
        builtVersion = scene.version
        dryBuilds++
        val ordered = scene.renderOrder()
        // The watercolor paint of new strokes, from the core, before the render thread draws them (PEN-34).
        WatercolorRenderer.prefetch(ordered, c.canvasPage, c.canvas?.geometry, LaserLook.isDark(colors.page), eInk)
        val keep = HashMap<StrokeView, RenderStroke>(ordered.size * 2)
        val strokes = ordered.map { v -> pathCache[v] ?: SceneRenderer.renderStroke(v, eInk) }.onEach { keep[it.view] = it }
        pathCache.clear()
        pathCache.putAll(keep)
        val moving = mode == Mode.MoveSelection || mode == Mode.ScaleSelection || mode == Mode.RotateSelection
        dry = DrySnapshot(
            transform = transform,
            pageWidth = page.width,
            pageHeight = page.height,
            pattern = Templates.pattern(page.template, page.width, page.height, colors.rtl),
            strokes = strokes,
            colors = colors,
            hidden = when (mode) {
                Mode.Erase -> HashSet(eraseHidden)
                // The dragged shape stands in for its stroke (PEN-33).
                Mode.ShapeHandle -> setOfNotNull(gestures?.draggedShape)
                else -> emptySet()
            },
            movingIds = if (moving) c.state.selection?.ids?.toSet().orEmpty() else emptySet(),
            moving = dragMatrix,
            eraseTrail = if (mode == Mode.Erase) eraseTrail?.let { Path(it) } else null,
            eraseWidth = c.state.eraserSize,
            selection = c.state.selection?.bounds,
            density = density,
            backdrop = backdrop?.frame(transform, width, height),
            canvas = canvasLayer(c),
            replay = replay,
            tapMarks = tapMarks,
            flowPictures = flowPicturesNow(),
        )
        reportTransform()
        renderDry()
    }

    private fun canvasLayer(c: EditorController): CanvasLayer? {
        val cc = canvasController ?: return null
        if (!cc.isAvailable) return null
        val st = cc.state
        val layers = c.scene.renderItems().map { li ->
            LayerDraw(
                opacity = li.layer?.opacity ?: 1f,
                items = li.order.map { item -> if (item is StrokeView) pathCache[item] ?: SceneRenderer.renderStroke(item, eInk).also { pathCache[item] = it } else item as CanvasObject },
            )
        }
        val guides = (gestures?.guides() ?: Overlay.Empty) + extraGuides?.invoke()
        return CanvasLayer(
            layers = layers,
            openTape = st.openTape,
            art = st.art,
            events = st.events,
            guides = guides,
            preview = st.restylePreview.map { SceneRenderer.renderStroke(it, eInk) },
            images = images,
            whiteboard = c.state.currentPage.isWhiteboard,
        )
    }

    // Input

    /** Hover (PEN-06): a dot the size of the pen tip, and the side button's click. */
    override fun onHoverEvent(e: MotionEvent): Boolean {
        val c = controller ?: return super.onHoverEvent(e)
        if (!isPen(e.getToolType(0))) return super.onHoverEvent(e)
        when (e.actionMasked) {
            MotionEvent.ACTION_HOVER_ENTER, MotionEvent.ACTION_HOVER_MOVE -> shieldEdges(e.y)
            MotionEvent.ACTION_HOVER_EXIT -> if (penPointerId == NO_POINTER) unshieldEdges()
        }
        when (e.actionMasked) {
            MotionEvent.ACTION_HOVER_ENTER, MotionEvent.ACTION_HOVER_MOVE -> {
                if (penPointerId == NO_POINTER) presence?.pointer(pageX(e.x, e.y), pageY(e.x, e.y), presenceTool(c.state.tool))
                val cc = canvasController
                // Not in e-ink mode: every hover move would be a refresh of the panel, also between strokes.
                val preview = cc?.state?.prefs?.hoverPreview == true && !eInk
                val showTip = preview && c.state.tool.pen != null && !cc.state.readMode
                val g = gestures
                if (c.state.tool == EditorTool.Laser && g != null && penPointerId == NO_POINTER) {
                    // The laser's dot follows the hovering pen (Laser T5).
                    val dot = g.laserHover(pageX(e.x, e.y), pageY(e.x, e.y), e.eventTime)
                    if (!dot.isEmpty) {
                        hover = dot
                        renderWet(WetFrame(transform, colors = colors, density = density, overlay = hover))
                    }
                } else if (showTip && penPointerId == NO_POINTER) {
                    val style = c.state.penStyle
                    // A tilted pencil shows the wider line the tilt will give (Pencil T4).
                    val altitude = if (hasTilt(e)) StrokeInput.altitudeAzimuth(e.getAxisValue(MotionEvent.AXIS_TILT), e.orientation).first else StrokeInput.UNKNOWN
                    val width = PencilTilt.hoverWidth(c.state.tool.pen, style.width, altitude)
                    val dot = HoverPreview.dot(pageX(e.x, e.y), pageY(e.x, e.y), width, wetArgb(InkColor.toArgb(style.color), style.tool) and 0x99FFFFFF.toInt(), transform.scale, density)
                    hover = Overlay(listOf(dot))
                    renderWet(WetFrame(transform, colors = colors, density = density, overlay = hover))
                } else if (preview && c.state.tool == EditorTool.Eraser && !cc.state.readMode && penPointerId == NO_POINTER) {
                    // The eraser shows its circle before it touches (Eraser T5).
                    val ring = HoverPreview.eraserRing(pageX(e.x, e.y), pageY(e.x, e.y), c.state.eraserSize, colors.accent, transform.scale, density)
                    hover = Overlay(listOf(ring))
                    renderWet(WetFrame(transform, colors = colors, density = density, overlay = hover))
                }
            }
            MotionEvent.ACTION_HOVER_EXIT -> if (penPointerId == NO_POINTER) presence?.pointerGone()
        }
        when (e.actionMasked) {
            MotionEvent.ACTION_HOVER_EXIT -> if (hover != null) {
                hover = null
                if (penPointerId == NO_POINTER) clearWet()
            }
        }
        return true
    }

    override fun onGenericMotionEvent(e: MotionEvent): Boolean {
        if (isPen(e.getToolType(0))) {
            when (e.actionMasked) {
                MotionEvent.ACTION_BUTTON_PRESS -> if ((e.actionButton and MotionEvent.BUTTON_STYLUS_PRIMARY) != 0) {
                    sideButtonDownAt = e.eventTime
                    return true
                }
                MotionEvent.ACTION_BUTTON_RELEASE -> if ((e.actionButton and MotionEvent.BUTTON_STYLUS_PRIMARY) != 0) {
                    val short = e.eventTime - sideButtonDownAt < SIDE_CLICK_MS
                    if (short && penPointerId == NO_POINTER) onSideButtonClick?.invoke()
                    return true
                }
            }
        }
        if (e.actionMasked == MotionEvent.ACTION_SCROLL && controller != null && fixedTransform == null) {
            // A mouse wheel or a trackpad's two-finger scroll moves the page; with Ctrl it zooms
            // around the pointer (#197).
            val v = e.getAxisValue(MotionEvent.AXIS_VSCROLL)
            val h = e.getAxisValue(MotionEvent.AXIS_HSCROLL)
            stopFling()
            if ((e.metaState and KeyEvent.META_CTRL_ON) != 0) {
                updateTouchRules()
                val limits = zoomLimits()
                setTransform(transform.zoom(Math.pow(WHEEL_ZOOM, v.toDouble()).toFloat(), e.x, e.y, limits.start, limits.endInclusive))
            } else {
                setTransform(transform.pan(-h * WHEEL_STEP_DP * density, v * WHEEL_STEP_DP * density))
            }
            // When the wheel stops, the page flow rests (#198, #199).
            removeCallbacks(wheelRest)
            postDelayed(wheelRest, WHEEL_REST_MS)
            return true
        }
        return super.onGenericMotionEvent(e)
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(e: MotionEvent): Boolean {
        val c = controller ?: return false
        if (isPen(e.getToolType(e.actionIndex))) {
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN, MotionEvent.ACTION_POINTER_DOWN, MotionEvent.ACTION_MOVE -> shieldEdges(e.getY(e.actionIndex))
                // Hover follows a lift and puts the band back where the pen is.
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> unshieldEdges()
            }
        }
        if (mode == Mode.Ink && penPointerId != NO_POINTER && e.actionMasked == MotionEvent.ACTION_MOVE) org.inkstead.app.perf.PerfFrames.inkEvent(e.eventTime)
        if (passFingers && penPointerId == NO_POINTER && e.getToolType(e.actionIndex) == MotionEvent.TOOL_TYPE_FINGER) {
            // The lift of a finger the model knows still counts, so it is not kept as down.
            val lift = e.actionMasked == MotionEvent.ACTION_UP || e.actionMasked == MotionEvent.ACTION_POINTER_UP
            if (lift) report(e, e.actionIndex, TouchPhase.Up)
            return false
        }
        when (e.actionMasked) {
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_POINTER_DOWN -> {
                val i = e.actionIndex
                val type = e.getToolType(i)
                // Only a primary click draws (#197).
                if (e.isFromSource(InputDevice.SOURCE_MOUSE) && (e.buttonState and MotionEvent.BUTTON_PRIMARY.inv()) != 0) return true
                // A touch stops the glide of a fling or a zoom.
                stopFling()
                if (e.actionMasked == MotionEvent.ACTION_DOWN) {
                    velocity.clear()
                    // The first touch of a new gesture: nothing is down any more, also when a lift was missed.
                    touchModel.reset()
                    reported.clear()
                }
                if (isTrackpadGesture(e)) {
                    // A trackpad's two-finger scroll or pinch moves the page, it never draws (#197).
                    if (penPointerId == NO_POINTER) fingerDown(e, i)
                    return true
                }
                updateTouchRules()
                val wasHeld = touchModel.heldFinger != null
                // The core says what the touch is (ADR 0001, #179).
                when (report(e, i, TouchPhase.Down)) {
                    TouchMeaning.DrawingStroke -> if (type == MotionEvent.TOOL_TYPE_FINGER) fingerLands(c, e, i, draws = true) else penLands(c, e, i, type, wasHeld)
                    TouchMeaning.Scroll -> if (type == MotionEvent.TOOL_TYPE_FINGER) {
                        fingerLands(c, e, i, draws = false)
                    } else if (penPointerId == NO_POINTER && fingers.isEmpty()) {
                        // Read mode (PAG-20): the pen and the mouse scroll and tap like a finger.
                        fingerDown(e, i)
                    }
                    TouchMeaning.HeldFinger -> if (penPointerId != NO_POINTER && !penIsFinger && modifierFinger == NO_POINTER) {
                        // A finger landing while the pen writes is the held finger (PEN-31).
                        modifierFinger = e.getPointerId(i)
                        startModifier(c, e)
                    }
                    // A palm, or a pointer the rules don't read.
                    else -> Unit
                }
            }
            MotionEvent.ACTION_MOVE -> {
                velocity.addMovement(e)
                reportMoves(e)
                if (rulerDrag) {
                    for (k in 0 until e.pointerCount) fingers[e.getPointerId(k)]?.let { it[0] = e.getX(k); it[1] = e.getY(k) }
                    gestures?.rulerDrag(rulerFingers(), visiblePage())
                    return true
                }
                if (penPointerId != NO_POINTER) {
                    val i = e.findPointerIndex(penPointerId)
                    if (i >= 0) penMove(c, e, i)
                }
                if (fingers.isNotEmpty()) fingerMove(e)
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP -> {
                val i = e.actionIndex
                val id = e.getPointerId(i)
                val canceled = CancelledPointer.isCancelled(e.actionMasked, e.flags, Build.VERSION.SDK_INT)
                velocity.addMovement(e)
                val meaning = report(e, i, if (canceled) TouchPhase.Cancel else TouchPhase.Up)
                if (meaning == TouchMeaning.ObjectTap && fingers.keys.singleOrNull() == id && gestureMaxFingers == 1 && gestureByFinger) {
                    // A quick tap on an object acts on it, by the core's rule (#193): up to 500 ms.
                    lastTap = null
                    onTap?.invoke(pageX(startCx, startCy), pageY(startCx, startCy))
                    endFingerGesture(cancelled = false)
                } else if (rulerDrag && fingers.containsKey(id)) {
                    fingers.remove(id)
                    if (fingers.isEmpty()) {
                        rulerDrag = false
                        if (gestures?.rulerDragEnd() == true) performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                    } else {
                        gestures?.rulerDragStart(rulerFingers())
                    }
                } else if (id == penPointerId) {
                    // The system took the pointer back (a palm): its stroke goes (Pen T4).
                    if (canceled) abandonPen() else penUp(c, e, i)
                } else if (id == modifierFinger) {
                    endModifier()
                } else if (fingers.containsKey(id)) {
                    if (canceled) endFingerGesture(cancelled = true) else fingerUp(c, e, id)
                }
            }
            MotionEvent.ACTION_CANCEL -> {
                touchModel.reset()
                reported.clear()
                endModifier()
                if (rulerDrag) { rulerDrag = false; gestures?.rulerDragEnd() }
                // The system took the touch back: the stroke so far is dropped and the page drawn
                // again (Pen T4, the core's a_cancelled_touch_ends_like_a_lift).
                abandonPen()
                endFingerGesture(cancelled = true)
            }
        }
        // Toasts wait while the pen writes (design/motion.md, rule 4).
        val writing = penPointerId != NO_POINTER
        if (InkPen.down != writing) InkPen.down = writing
        return true
    }

    private fun rulerFingers(): List<Pair<Float, Float>> = fingers.values.map { pageX(it[0], it[1]) to pageY(it[0], it[1]) }

    /** The part of the page on screen, in page pt. */
    private fun visiblePage(): org.inkstead.app.ink.InkRect {
        return transform.toPageRect(0f, 0f, width.toFloat(), height.toFloat())
    }

    /** The pen (or the mouse) lands and draws; a finger resting still as it lands is the held finger (PEN-31). */
    private fun penLands(c: EditorController, e: MotionEvent, i: Int, type: Int, wasHeld: Boolean) {
        // The pen wins over a finger that writes (PEN-04); a second pen or mouse waits.
        if (penPointerId != NO_POINTER && penIsFinger) abandonPen()
        if (penPointerId != NO_POINTER) return
        if (isPen(type) && !settings.penSeen) {
            settings.penSeen = true
            settings.onFirstPen()
        }
        // An undo tap waiting for a possible double tap no longer counts (the core's rule).
        cancelPendingUndo()
        stopFling()
        activateFlowPageAt(e.getX(i), e.getY(i))
        // The held finger: one still held from the stroke before, or a finger resting as the pen lands.
        val restingFinger = when {
            modifierFinger != NO_POINTER -> modifierFinger
            !wasHeld && touchModel.heldFinger != null -> fingers.keys.singleOrNull()
            else -> null
        }
        // A pen down stops any finger scroll (PEN-04).
        endFingerGesture(cancelled = true)
        requestUnbufferedDispatch(e)
        penDown(c, e, i, type, isFinger = false)
        if (restingFinger != null) {
            modifierFinger = restingFinger
            startModifier(c, e)
        }
    }

    /** A finger lands that the rules let draw ([draws]) or scroll. */
    private fun fingerLands(c: EditorController, e: MotionEvent, i: Int, draws: Boolean) {
        val reading = canvasController?.state?.readMode == true
        val selection = c.state.selection
        val g = gestures
        if (g != null && penPointerId == NO_POINTER && (rulerDrag || (fingers.isEmpty() && g.rulerHit(pageX(e.getX(i), e.getY(i)), pageY(e.getX(i), e.getY(i)))))) {
            // Fingers on the ruler move and turn it (PEN-21).
            fingers[e.getPointerId(i)] = floatArrayOf(e.getX(i), e.getY(i))
            rulerDrag = true
            g.rulerDragStart(rulerFingers())
            return
        }
        when {
            // The mouse draws on; fingers leave it alone (#197).
            penPointerId != NO_POINTER && !penIsFinger -> Unit
            penPointerId != NO_POINTER -> {
                // A second finger turns finger writing into a scroll or zoom.
                val first = e.findPointerIndex(penPointerId)
                abandonPen()
                if (first >= 0) fingerDown(e, first)
                fingerDown(e, i)
            }
            // Read mode (PAG-20): a finger only scrolls and taps, it never writes or drags.
            !reading && fingers.isEmpty() && selection != null && (hitsSelection(selection.bounds, e.getX(i), e.getY(i)) || hitsRotateHandle(selection.bounds, e.getX(i), e.getY(i))) -> {
                requestUnbufferedDispatch(e)
                penDown(c, e, i, e.getToolType(i), isFinger = true)
            }
            draws && fingers.isEmpty() -> {
                cancelPendingUndo()
                activateFlowPageAt(e.getX(i), e.getY(i))
                requestUnbufferedDispatch(e)
                penDown(c, e, i, e.getToolType(i), isFinger = true)
            }
            else -> fingerDown(e, i)
        }
    }

    /** Hands the rules their settings before a touch or tap counts, so a change applies at once. */
    private fun updateTouchRules() {
        val reading = canvasController?.state?.readMode == true
        touchModel.setRules(
            PageTouchRules(
                fingerDrawing = settings.fingerWrites && !reading,
                palmRadius = settings.palmRadius,
                undoTap = settings.twoFingerUndo,
                redoTap = settings.threeFingerRedo,
                readMode = reading,
                // Hold to shape (PEN-18, #196) is a canvas setting.
                holdToShape = canvasController?.state?.prefs?.holdToShape ?: HoldToShape.Short,
                // A finger in the palm area next to the pen is the writing hand's palm (UI-06); with no
                // hand set the area covers both sides of the pen.
                writingHand = settings.writingHand,
            ),
        )
        touchModel.setWhiteboard(controller?.state?.currentPage?.isWhiteboard == true)
    }

    /** Reports a touch to the touch model and answers what it is; null for pointers it doesn't read. */
    private fun report(e: MotionEvent, i: Int, phase: TouchPhase): TouchMeaning? {
        val pointer = touchPointer(e, i) ?: return null
        val id = e.getPointerId(i)
        when (phase) {
            TouchPhase.Down -> reported += id
            TouchPhase.Move -> if (id !in reported) return null
            TouchPhase.Up, TouchPhase.Cancel -> if (!reported.remove(id)) return null
        }
        // Screen dp: the move and palm limits are sizes on the glass.
        val radius = if (pointer == TouchPointer.Finger) e.getTouchMajor(i).takeIf { it > 0f }?.let { it / 2f / density } else null
        val onObject = phase == TouchPhase.Down && hasTapTarget?.invoke(pageX(e.getX(i), e.getY(i)), pageY(e.getX(i), e.getY(i))) == true
        return touchModel.touch(id.toLong(), pointer, phase, e.getX(i) / density, e.getY(i) / density, radius, e.eventTime.toDouble(), onObject)
    }

    /**
     * Reports every moving touch. A held finger that moved off ends the second behavior (the
     * stroke goes on as it was, PEN-31); a finger that grew into a palm leaves the scroll.
     */
    private fun reportMoves(e: MotionEvent) {
        for (k in 0 until e.pointerCount) {
            val id = e.getPointerId(k)
            val meaning = report(e, k, TouchPhase.Move) ?: continue
            if (id == modifierFinger && meaning != TouchMeaning.HeldFinger) endModifier(cancelFill = true)
            if (meaning == TouchMeaning.Palm && fingers.remove(id) != null) {
                if (fingers.isEmpty()) settleDry() else resetGestureBaseline()
            }
        }
    }

    /** The modifier finger is held: the pen switches to the tool's second behavior (PEN-31). */
    private fun startModifier(c: EditorController, e: MotionEvent) {
        val reading = canvasController?.state?.readMode == true
        val tool = when (mode) {
            Mode.Erase -> EditorTool.Eraser
            Mode.Lasso -> EditorTool.Lasso
            Mode.Ink -> c.state.tool.takeIf { it.pen != null } ?: return
            // The shape panel: keep proportions or grow from the center (PEN-31).
            Mode.Canvas -> c.state.tool.takeIf { it == EditorTool.Shapes && shapeTakesFinger() } ?: return
            else -> return
        }
        val b = c.modifierFor(tool, settings.fingerWrites, reading)
        if (b == org.inkstead.app.inktools.FingerModifiers.NOTHING) return
        behavior = b
        when (b) {
            org.inkstead.app.inktools.FingerModifiers.FILL -> startFill(c, wholeStroke = true)
            org.inkstead.app.inktools.FingerModifiers.STRAIGHT_LINE -> straightFrom = (input.points.size - 1).coerceAtLeast(0)
        }
        val at = touchModel.heldFinger
        val k = e.findPointerIndex(modifierFinger)
        val sx = if (k >= 0) e.getX(k) else at?.first?.let { it * density } ?: 0f
        val sy = if (k >= 0) e.getY(k) else at?.second?.let { it * density } ?: 0f
        onModifierChip?.invoke(b, sx, sy)
        performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
        if (mode == Mode.Canvas) {
            // The shape being dragged takes the behavior from now on, until pen-up.
            val g = gestures ?: return
            g.shapeBehavior = b
            renderWet(WetFrame(transform, colors = colors, density = density, overlay = g.refresh(e.eventTime)))
            return
        }
        updateWet(c)
    }

    /** Panel shapes take a held finger; free drawing ("auto") and connectors don't. */
    private fun shapeTakesFinger(): Boolean {
        val kind = canvasController?.state?.shapeKind ?: return false
        return kind != "auto" && kind != "connector" && kind !in CanvasGestures.LINE_KINDS
    }

    /** The modifier finger lifted: the pen goes back for the next stroke; the chip fades. */
    private fun endModifier(cancelFill: Boolean = false) {
        modifierFinger = NO_POINTER
        onModifierChip?.invoke(null, 0f, 0f)
        if (cancelFill && fill != null && penPointerId != NO_POINTER) {
            fill = null
            fillPath = null
            behavior = org.inkstead.app.inktools.FingerModifiers.NOTHING
            controller?.let { updateWet(it) }
        }
    }

    /** Starts the wet fill with the stroke's points so far (the whole stroke becomes a fill). */
    private fun startFill(c: EditorController, wholeStroke: Boolean) {
        val pts = input.points
        val first = pts.firstOrNull() ?: return
        val view = transform.toPageRect(0f, 0f, width.toFloat(), height.toFloat())
        val session = c.beginFill(first.x, first.y, view)
        if (session == null || !session.canPaint) {
            behavior = org.inkstead.app.inktools.FingerModifiers.NOTHING
            return
        }
        fill = session
        fillSent = 0
        if (wholeStroke) feedFill()
    }

    private fun feedFill() {
        val f = fill ?: return
        val pts = input.points
        if (pts.size <= fillSent) return
        val outline = f.addPoints(pts.subList(fillSent, pts.size).toList())
        fillSent = pts.size
        fillPath = ringsPath(outline)
    }

    private fun ringsPath(flat: FloatArray): Path = Path().apply {
        fillType = Path.FillType.WINDING
        for (r in org.inkstead.app.inktools.outlineRings(flat)) {
            moveTo(r[0], r[1])
            var k = 2
            while (k + 1 < r.size) { lineTo(r[k], r[k + 1]); k += 2 }
            close()
        }
    }

    /** The stroke with its straight part from the core: from [straightFrom] to the last point, a sample every 2 pt. */
    private fun straightened(c: EditorController, pts: List<InkPoint>): List<InkPoint> {
        return org.inkstead.app.inktools.straightenFrom(pts, straightFrom) { start, last ->
            runCatching { c.inkTools.straightTail(start, last, 2f) }
                .getOrElse { org.inkstead.app.inktools.straightTailOf(start, last, 2f) }
        }
    }

    private fun resetBehavior() {
        behavior = org.inkstead.app.inktools.FingerModifiers.NOTHING
        straightFrom = -1
        fill = null
        fillPath = null
        fillSent = 0
    }

    private fun isPen(type: Int) = type == MotionEvent.TOOL_TYPE_STYLUS || type == MotionEvent.TOOL_TYPE_ERASER

    private fun touchPointer(e: MotionEvent, i: Int): TouchPointer? = when (e.getToolType(i)) {
        MotionEvent.TOOL_TYPE_STYLUS, MotionEvent.TOOL_TYPE_ERASER -> TouchPointer.Pen
        // A trackpad's click and drag reports a finger from a mouse source: it is the mouse.
        MotionEvent.TOOL_TYPE_FINGER -> if (e.isFromSource(InputDevice.SOURCE_MOUSE)) TouchPointer.Mouse else TouchPointer.Finger
        MotionEvent.TOOL_TYPE_MOUSE -> TouchPointer.Mouse
        else -> null
    }

    /** A trackpad's two-finger scroll or pinch, which Android 14 sends as made-up fingers. */
    private fun isTrackpadGesture(e: MotionEvent): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return false
        return e.classification == MotionEvent.CLASSIFICATION_TWO_FINGER_SWIPE ||
            e.classification == MotionEvent.CLASSIFICATION_PINCH
    }

    /** True when [sx], [sy] (view px) is on the grey around the page and [onlyOnPage] is on. */
    private fun offPage(sx: Float, sy: Float): Boolean {
        if (!onlyOnPage) return false
        val c = controller ?: return false
        if (c.state.currentPage.isWhiteboard) return false
        val page = c.scene.summary ?: return false
        val x = pageX(sx, sy)
        val y = pageY(sx, sy)
        return x < 0f || y < 0f || x > page.width || y > page.height
    }

    // A screen point on the page, through the live page's turn (PAG-28).
    private fun pageX(sx: Float, sy: Float) = transform.toPage(sx, sy).first
    private fun pageY(sx: Float, sy: Float) = transform.toPage(sx, sy).second

    private fun addSample(e: MotionEvent, i: Int, historical: Int) {
        val sx: Float
        val sy: Float
        val pressure: Float
        val tilt: Float
        val orientation: Float
        val time: Long
        if (historical >= 0) {
            sx = e.getHistoricalX(i, historical)
            sy = e.getHistoricalY(i, historical)
            pressure = e.getHistoricalPressure(i, historical)
            tilt = e.getHistoricalAxisValue(MotionEvent.AXIS_TILT, i, historical)
            orientation = e.getHistoricalOrientation(i, historical)
            time = e.getHistoricalEventTime(historical)
        } else {
            sx = e.getX(i)
            sy = e.getY(i)
            pressure = e.getPressure(i)
            tilt = e.getAxisValue(MotionEvent.AXIS_TILT, i)
            orientation = e.getOrientation(i)
            time = e.eventTime
        }
        val stylus = isPen(e.getToolType(i))
        val (altitude, azimuth) = if (stylus && hasTilt(e)) {
            StrokeInput.altitudeAzimuth(tilt, orientation)
        } else {
            StrokeInput.UNKNOWN to StrokeInput.UNKNOWN
        }
        // Fingers and pens without a real pressure axis report unknown pressure, so the core
        // simulates it from speed (PEN-03). A real pressure goes through this device's curve.
        val p = if (stylus && hasPressure(e)) PenPressure.map(pressure.coerceIn(0f, 1f)) else StrokeInput.UNKNOWN
        input.add(pageX(sx, sy), pageY(sx, sy), p, altitude, azimuth, time)
    }

    private fun hasPressure(e: MotionEvent): Boolean {
        val range = e.device?.getMotionRange(MotionEvent.AXIS_PRESSURE) ?: return true
        return range.max - range.min > 0.01f
    }

    private fun hasTilt(e: MotionEvent): Boolean = e.device?.getMotionRange(MotionEvent.AXIS_TILT) != null

    private fun effectiveTool(c: EditorController, e: MotionEvent, i: Int): EditorTool {
        if (e.getToolType(i) == MotionEvent.TOOL_TYPE_ERASER) return EditorTool.Eraser
        // Holding the side button while writing erases, or what the setting says (PEN-06).
        if ((e.buttonState and MotionEvent.BUTTON_STYLUS_PRIMARY) != 0) {
            when (canvasController?.state?.prefs?.sideButtonHold ?: "eraser") {
                "lasso" -> return EditorTool.Lasso
                "highlighter" -> return EditorTool.Highlighter
                "nothing" -> Unit
                else -> return EditorTool.Eraser
            }
        }
        return c.state.tool
    }

    private fun penDown(c: EditorController, e: MotionEvent, i: Int, type: Int, isFinger: Boolean) {
        penPointerId = e.getPointerId(i)
        penIsFinger = isFinger
        // A finger that draws, erases or lassos and then rests still is a long press (#194).
        removeCallbacks(fingerHold)
        if (isFinger) {
            fingerDownX = e.getX(i)
            fingerDownY = e.getY(i)
            fingerDownAt = e.eventTime
            postDelayed(fingerHold, LONG_PRESS_MS)
        }
        resetBehavior()
        // Inside a scrolling note (a handwriting block) the scroll took the stroke over after
        // the touch slop, so only its first few points were drawn. The pen keeps this view.
        parent?.requestDisallowInterceptTouchEvent(true)
        input.clear()
        val sx = e.getX(i)
        val sy = e.getY(i)
        val selection = c.state.selection
        val tool = if (isFinger && type == MotionEvent.TOOL_TYPE_FINGER) c.state.tool else effectiveTool(c, e, i)
        // The nearest handle wins: the selected shape's own, or the box's corners and rotation (PEN-33 T12).
        val shapeHandle = if (selection != null) gestures?.handleDistance(pageX(sx, sy), pageY(sx, sy)) else null
        val boxHandle = selection?.let { boxHandleDistancePx(it.bounds, sx, sy) }?.let { it / maxOf(transform.scale, 1e-3f) }
        mode = when {
            selection != null && org.inkstead.app.canvas.shapeHandleWins(shapeHandle, boxHandle) &&
                gestures?.handleDown(pageX(sx, sy), pageY(sx, sy)) == true -> Mode.ShapeHandle
            selection != null && hitsRotateHandle(selection.bounds, sx, sy) -> Mode.RotateSelection
            selection != null && hitsHandle(selection.bounds, sx, sy) != null -> Mode.ScaleSelection
            selection != null && hitsSelection(selection.bounds, sx, sy) -> Mode.MoveSelection
            tool == EditorTool.Eraser -> Mode.Erase
            tool == EditorTool.Lasso -> Mode.Lasso
            isFinger && !settings.fingerWrites -> Mode.None
            gestures?.handles(tool) == true -> Mode.Canvas
            else -> Mode.Ink
        }
        if ((mode == Mode.Ink || mode == Mode.Canvas) && offPage(sx, sy)) {
            mode = Mode.None
            penPointerId = NO_POINTER
            penIsFinger = false
            return
        }
        hover = null
        when (mode) {
            Mode.MoveSelection -> {
                dragStartX = pageX(sx, sy); dragStartY = pageY(sx, sy); dragMatrix = Affine.Identity
            }
            Mode.ScaleSelection -> {
                val (ax, ay) = oppositeCorner(selection!!.bounds, hitsHandle(selection.bounds, sx, sy)!!)
                scaleAnchorX = ax; scaleAnchorY = ay
                scaleStartDist = maxOf(1f, hypot(pageX(sx, sy) - ax, pageY(sx, sy) - ay))
                dragMatrix = Affine.Identity
            }
            Mode.ShapeHandle -> rebuildDry(force = true)
            Mode.RotateSelection -> {
                val b = selection!!.bounds
                scaleAnchorX = b.x + b.width / 2; scaleAnchorY = b.y + b.height / 2
                rotateStartAngle = atan2(pageY(sx, sy) - scaleAnchorY, pageX(sx, sy) - scaleAnchorX)
                rotateSnapped = 0f
                dragMatrix = Affine.Identity
            }
            Mode.Ink, Mode.Erase, Mode.Lasso -> {
                // A new lasso may add to the selection or take from it with a held finger (PEN-31),
                // which can come after the pen lands: keep what was selected for its lift.
                lassoBase = if (mode == Mode.Lasso) selection else null
                if (selection != null) c.clearSelection()
                eraseHidden = HashSet()
                eraseTrail = null
                addSample(e, i, -1)
                if (mode == Mode.Ink && tool == EditorTool.Highlighter && c.state.highlighterFill) {
                    // "Fill within lines" in the highlighter panel (PEN-32).
                    behavior = org.inkstead.app.inktools.FingerModifiers.FILL
                    startFill(c, wholeStroke = true)
                } else if (modifierFinger != NO_POINTER && !isFinger) {
                    // The finger is still held from the last stroke.
                    startModifier(c, e)
                }
                if (mode == Mode.Ink) {
                    // The stroke's id from pen-down on: the wet pencil shows the grain it keeps (pencil T3).
                    penStrokeId = c.canvasPage?.newStrokeId()
                    wetGrain = penStrokeId?.takeIf { c.state.penStyle.tool == PenTool.Pencil }
                        ?.let { org.inkstead.app.ink.WetPencilGrain(org.inkstead.app.ink.PencilGrain.seed(it)) }
                    presence?.let { p ->
                        val style = c.state.penStyle
                        p.strokeBegin(InkColor.toArgb(style.color), style.width)
                        presenceStroke = true
                        presenceSent = 0
                    }
                    gestures?.inkDown(pageX(sx, sy), pageY(sx, sy), e.eventTime)
                    shapeTried = false
                    removeCallbacks(holdCheck)
                    postDelayed(holdCheck, HOLD_POLL_MS)
                    // A finger that writes can still hold still on stamped ink for its menu.

                }
                reportPresence(c)
                updateWet(c)
            }
            Mode.Canvas -> {
                if (selection != null) c.clearSelection()
                removeCallbacks(laserFrame)
                val g = gestures!!
                renderWet(WetFrame(transform, colors = colors, density = density, overlay = g.down(tool, pageX(sx, sy), pageY(sx, sy), e.eventTime)))
                // The finger is still held from the last shape (PEN-31).
                if (modifierFinger != NO_POINTER && !isFinger) startModifier(c, e)
            }
            Mode.None -> Unit
        }
    }

    /** Where and when the finger that writes landed (screen px, uptime). */
    private var fingerDownX = 0f
    private var fingerDownY = 0f
    private var fingerDownAt = 0L

    /** A finger that writes and rests still: a long press (#194), as the core says; the dot goes. */
    private val fingerHold: Runnable = object : Runnable {
        override fun run() {
            val c = controller ?: return
            if (!penIsFinger || penPointerId == NO_POINTER) return
            val now = SystemClock.uptimeMillis()
            if (!touchModel.longPress(now.toDouble())) {
                if (now - fingerDownAt < LONG_PRESS_MS * 2) postDelayed(this, HOLD_POLL_MS)
                return
            }
            val x = pageX(fingerDownX, fingerDownY)
            val y = pageY(fingerDownX, fingerDownY)
            abandonPen()
            longPressed(c, x, y)
        }
    }

    /** The resting stroke was already read for a shape. */
    private var shapeTried = false

    /**
     * While the stroke rests, asks the core when it has rested long enough to become a shape
     * (PEN-18, #196: Off, Short or Long); then the shape snaps once. A move asks again.
     */
    private val holdCheck: Runnable = object : Runnable {
        override fun run() {
            val c = controller ?: return
            val g = gestures ?: return
            if (mode != Mode.Ink || penPointerId == NO_POINTER || g.holding) return
            // A held finger already makes the line straight in 15° steps (PEN-31); hold to shape would replace it
            // with a line at the hand's own angle, so it waits until the finger lets go.
            if (behavior == org.inkstead.app.inktools.FingerModifiers.STRAIGHT_LINE) return
            val wait = touchModel.shapeHoldIn(SystemClock.uptimeMillis().toDouble()) ?: return
            if (wait > 0.0) {
                // Still resting toward a shape: a new rest, which may be tried again.
                shapeTried = false
                postDelayed(this, kotlin.math.ceil(wait).toLong().coerceAtLeast(HOLD_POLL_MS))
                return
            }
            // Once per rest: a stroke that is no shape is not read again until it moves on.
            if (shapeTried) return
            shapeTried = true
            val style = canvasController?.penStyle(c.state.penStyle) ?: return
            // Circle to lasso (PEN-35): a loop around something selects it, with hold to shape's haptic;
            // the loop's ink goes and nothing is committed.
            if (g.inkCircle(input.points, style)) {
                performHapticFeedback(ShapeSnapHaptic.constant(Build.VERSION.SDK_INT))
                abandonPen()
                return
            }
            val shape = g.inkHold(input.points, style) ?: return
            // The system's confirm haptic when the shape snaps (PEN-06 haptics).
            performHapticFeedback(ShapeSnapHaptic.constant(Build.VERSION.SDK_INT))
            renderWet(WetFrame(transform, colors = colors, density = density, overlay = shape))
        }
    }

    /** Keeps the laser trail fading after pen-up (PEN-23). */
    private val laserFrame: Runnable = object : Runnable {
        override fun run() {
            val g = gestures ?: return
            if (mode == Mode.Canvas) return
            val o = g.laserOverlay(SystemClock.uptimeMillis())
            if (o.isEmpty) {
                clearWet()
            } else {
                renderWet(WetFrame(transform, colors = colors, density = density, overlay = o))
                postOnAnimation(this)
            }
        }
    }

    private fun penMove(c: EditorController, e: MotionEvent, i: Int) {
        when (mode) {
            Mode.Ink, Mode.Erase, Mode.Lasso -> {
                for (h in 0 until e.historySize) addSample(e, i, h)
                addSample(e, i, -1)
                if (fill != null) feedFill()
                reportPresence(c)
                updateWet(c)
            }
            Mode.MoveSelection -> {
                dragMatrix = Affine.translate(pageX(e.getX(i), e.getY(i)) - dragStartX, pageY(e.getX(i), e.getY(i)) - dragStartY)
                rebuildDry(force = true)
            }
            Mode.Canvas -> {
                val g = gestures ?: return
                var o: Overlay = Overlay.Empty
                for (h in 0 until e.historySize) o = g.move(pageX(e.getHistoricalX(i, h), e.getHistoricalY(i, h)), pageY(e.getHistoricalX(i, h), e.getHistoricalY(i, h)), e.getHistoricalEventTime(h))
                o = g.move(pageX(e.getX(i), e.getY(i)), pageY(e.getX(i), e.getY(i)), e.eventTime)
                renderWet(WetFrame(transform, colors = colors, density = density, overlay = o))
            }
            Mode.ShapeHandle -> {
                val g = gestures ?: return
                // A held finger gives every corner the same radius (PEN-31, PEN-33 T12).
                val step = g.handleMove(pageX(e.getX(i), e.getY(i)), pageY(e.getX(i), e.getY(i)), all = modifierFinger != NO_POINTER)
                if (step.stepped) performHapticFeedback(org.inkstead.app.canvas.SegmentHaptic.constant(Build.VERSION.SDK_INT))
                renderWet(WetFrame(transform, colors = colors, density = density, overlay = step.overlay))
            }
            Mode.ScaleSelection -> {
                // Corner handles keep proportions (PEN-13).
                dragMatrix = SelectionDrag.cornerScale(scaleAnchorX, scaleAnchorY, scaleStartDist, pageX(e.getX(i), e.getY(i)), pageY(e.getX(i), e.getY(i)))
                rebuildDry(force = true)
            }
            Mode.RotateSelection -> {
                val raw = atan2(pageY(e.getX(i), e.getY(i)) - scaleAnchorY, pageX(e.getX(i), e.getY(i)) - scaleAnchorX) - rotateStartAngle
                // Snaps every 15° with a tick unless snapping is off; a second finger rotates freely (PEN-13).
                val free = e.pointerCount > 1 || canvasController?.state?.prefs?.snapRotate == false
                val angle = SelectionDrag.rotation(raw, free)
                if (!free && angle != rotateSnapped) performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                rotateSnapped = angle
                dragMatrix = Affine.rotate(angle, scaleAnchorX, scaleAnchorY)
                rebuildDry(force = true)
            }
            Mode.None -> Unit
        }
    }

    private fun penUp(c: EditorController, e: MotionEvent, i: Int) {
        removeCallbacks(holdCheck)
        removeCallbacks(fingerHold)
        if (mode == Mode.ShapeHandle) {
            mode = Mode.None
            penPointerId = NO_POINTER
            penIsFinger = false
            clearWet()
            try {
                gestures?.handleUp()
            } catch (ex: Exception) {
                Log.e(TAG, "Reshape failed", ex)
            }
            rebuildDry(force = true)
            return
        }
        if (mode == Mode.Canvas) {
            val g = gestures
            mode = Mode.None
            penPointerId = NO_POINTER
            penIsFinger = false
            if (g != null) {
                val left = try {
                    g.up(pageX(e.getX(i), e.getY(i)), pageY(e.getX(i), e.getY(i)), e.eventTime)
                } catch (ex: Exception) {
                    Log.e(TAG, "Canvas edit failed", ex)
                    Overlay.Empty
                }
                if (left.isEmpty) clearWet() else postOnAnimation(laserFrame)
            }
            return
        }
        if (mode == Mode.Ink || mode == Mode.Erase || mode == Mode.Lasso) {
            if (e.actionMasked != MotionEvent.ACTION_CANCEL) {
                for (h in 0 until e.historySize) addSample(e, i, h)
                addSample(e, i, -1)
            }
        }
        if (fill != null) feedFill()
        val points = if (mode == Mode.Ink) straightened(c, input.snapshot()) else input.snapshot()
        val usedFill = fill
        val usedBehavior = behavior
        resetBehavior()
        reportPresence(c)
        endPresenceStroke()
        val finished = mode
        val wasFinger = penIsFinger
        mode = Mode.None
        penPointerId = NO_POINTER
        penIsFinger = false
        try {
            when (finished) {
                Mode.Ink if usedFill != null -> {
                    // The fill becomes one object under the ink (PEN-32).
                    c.commitFill(usedFill)
                    clearWet()
                    rebuildDry(force = true)
                }
                Mode.Erase if usedBehavior == org.inkstead.app.inktools.FingerModifiers.OTHER_ERASER -> {
                    c.eraseOther(points)
                    eraseHidden = HashSet()
                    eraseTrail = null
                    clearWet()
                    rebuildDry(force = true)
                }
                Mode.Lasso if usedBehavior == org.inkstead.app.inktools.FingerModifiers.ADD_TO_SELECTION ||
                    usedBehavior == org.inkstead.app.inktools.FingerModifiers.REMOVE_FROM_SELECTION -> {
                    clearWet()
                    c.lassoModify(input.toPolygon(), add = usedBehavior == org.inkstead.app.inktools.FingerModifiers.ADD_TO_SELECTION, before = lassoBase)
                }
                Mode.Ink -> {
                    // The scene listener rebuilds the dry snapshot with the new stroke; the
                    // commit then draws it and clears the wet layer in one step, so nothing
                    // flickers.
                    val cc = canvasController
                    // A pen tap on a checkbox ticks it; on a link it follows it when the setting says so.
                    val tapped = cc != null && points.isNotEmpty() && StrokeInput.length(points) * transform.scale < TAP_SLOP_DP * density &&
                        (if (wasFinger) onTap else onPenTap ?: onTap)?.invoke(points.first().x, points.first().y) == true
                    if (tapped) gestures?.inkCancel()
                    val used = tapped || (cc != null && gestures?.inkUp(points, cc.penStyle(c.state.penStyle)) == true)
                    if (used) {
                        clearWet()
                        rebuildDry(force = true)
                    } else {
                        holdDryRender = true
                        try {
                            c.commitStroke(points, penStrokeId)
                            penStrokeId = null
                        } finally {
                            holdDryRender = false
                        }
                        commitWet()
                    }
                }
                Mode.Erase -> {
                    c.erase(points)
                    eraseHidden = HashSet()
                    eraseTrail = null
                    clearWet()
                    rebuildDry(force = true)
                }
                Mode.Lasso -> {
                    clearWet()
                    c.lasso(input.toPolygon())
                }
                Mode.MoveSelection, Mode.ScaleSelection, Mode.RotateSelection -> {
                    val m = dragMatrix
                    dragMatrix = Affine.Identity
                    // Dragged past the page's edge onto the next or previous page: one undo (PEN-13).
                    val drop = if (mode == Mode.MoveSelection && !m.isIdentity) dropTarget(c, m) else null
                    val cc = canvasController
                    when {
                        drop != null && cc != null -> cc.moveToPage(drop.first, drop.second)
                        !m.isIdentity -> c.transformSelection(m)
                        else -> rebuildDry(force = true)
                    }
                }
                Mode.None, Mode.Canvas, Mode.ShapeHandle -> Unit
            }
        } catch (ex: Exception) {
            // A failed core call must not take the stroke handling down with it.
            Log.e(TAG, "Edit failed", ex)
            clearWet()
            rebuildDry(force = true)
        }
        input.clear()
    }

    /** Drops what the pointer did so far, without an edit. */
    private fun abandonPen() {
        if (penPointerId == NO_POINTER) return
        removeCallbacks(holdCheck)
        removeCallbacks(fingerHold)
        gestures?.inkCancel()
        gestures?.cancel()
        gestures?.handleCancel()
        mode = Mode.None
        penPointerId = NO_POINTER
        penIsFinger = false
        dragMatrix = Affine.Identity
        eraseHidden = HashSet()
        eraseTrail = null
        input.clear()
        endPresenceStroke()
        clearWet()
        rebuildDry(force = true)
    }

    /** The pen position, and the new points of a stroke in progress, to [presence]. */
    private fun reportPresence(c: EditorController) {
        val p = presence ?: return
        val pts = input.points
        val last = pts.lastOrNull() ?: return
        p.pointer(last.x, last.y, presenceTool(c.state.tool))
        if (!presenceStroke || pts.size <= presenceSent) return
        val from = presenceSent.coerceAtMost(pts.size)
        val out = FloatArray((pts.size - from) * 3)
        for (k in from until pts.size) {
            val q = pts[k]
            val o = (k - from) * 3
            out[o] = q.x
            out[o + 1] = q.y
            out[o + 2] = q.pressure.takeUnless { it.isNaN() } ?: 0.5f
        }
        presenceSent = pts.size
        p.strokePoints(out)
    }

    private fun endPresenceStroke() {
        if (!presenceStroke) return
        presenceStroke = false
        presenceSent = 0
        presence?.strokeEnd()
    }

    /** The tool name others see next to the pen (docs/collaboration.md 6.1). */
    private fun presenceTool(tool: EditorTool): String = when (tool) {
        EditorTool.Eraser -> "eraser"
        EditorTool.Lasso -> "lasso"
        EditorTool.Highlighter -> "highlighter"
        else -> if (tool.pen != null) "pen" else tool.name.lowercase()
    }

    /** Lets instrumentation inspect the outline sent to the wet renderer before pen-up. */
    @androidx.annotation.VisibleForTesting
    internal var onWetOutline: ((FloatArray) -> Unit)? = null

    private fun updateWet(c: EditorController) {
        val pts = input.points
        if (pts.isEmpty()) return
        when (mode) {
            Mode.Ink -> {
                val fillNow = fillPath
                if (fill != null && fillNow != null) {
                    // The wet fill, with a dashed ring at the pen tip that shows the brush (PEN-32).
                    val style = c.state.styles[PenTool.Highlighter] ?: c.state.penStyle
                    val argb = wetArgb(InkColor.toArgb(style.color), style.tool)
                    val last = pts.last()
                    renderWet(
                        WetFrame(
                            transform,
                            ink = fillNow,
                            inkArgb = ((FILL_WET_ALPHA * 255).toInt() shl 24) or (argb and 0xFFFFFF),
                            eraserX = last.x,
                            eraserY = last.y,
                            eraserRadius = style.width / 2f,
                            ringDashed = true,
                            colors = colors,
                            density = density,
                        ),
                    )
                    return
                }
                val shaped = if (straightFrom >= 0) straightened(c, pts) else pts
                val withTail = if (settings.strokePrediction && settings.penSeen && !penIsFinger && straightFrom < 0) shaped + input.predict() else shaped
                val outline = c.liveOutline(withTail)
                onWetOutline?.invoke(outline)
                val style = c.state.penStyle
                // The grain the new part reaches, made here and not on the render thread (pencil T3).
                wetGrain?.prepare(withTail, shaped.size, style.width, from = straightFrom)
                val argb = wetArgb(InkColor.toArgb(style.color), style.tool)
                val alpha = (((argb ushr 24) and 0xFF) * PenDefaults.opacity(style.tool)).toInt()
                val cc = canvasController
                val overlay = if (cc != null) gestures?.inkMove(pts, outline, cc.penStyle(style), SystemClock.uptimeMillis()) else null
                if (overlay == null || !overlay.hidesInk) {
                    // The pen moved, so the hold starts again.
                    removeCallbacks(holdCheck)
                    postDelayed(holdCheck, HOLD_POLL_MS)
                }
                val last = pts.last()
                if (fixedTransform != null) onPenNearEnd?.invoke(last.x)
                renderWet(
                    WetFrame(
                        transform,
                        ink = if (overlay?.hidesInk == true) null else SceneRenderer.pathOf(outline),
                        inkArgb = (alpha shl 24) or (argb and 0xFFFFFF),
                        inkGrain = wetGrain,
                        density = density,
                        overlay = overlay,
                    ),
                )
            }
            Mode.Erase -> {
                val last = pts.last()
                val radius = c.state.eraserSize / 2
                if (c.state.eraserMode == EraserMode.WholeStroke) {
                    val segment = pts.takeLast(2)
                    if (eraseHidden.addAll(c.scene.hitBy(segment, radius))) rebuildDry(force = true)
                } else {
                    val trail = eraseTrail ?: Path().also { it.moveTo(pts[0].x, pts[0].y); eraseTrail = it }
                    trail.lineTo(last.x, last.y)
                    rebuildDry(force = true)
                }
                renderWet(WetFrame(transform, eraserX = last.x, eraserY = last.y, eraserRadius = radius, colors = colors, density = density))
            }
            Mode.Lasso -> {
                val loop = Path()
                if (c.lassoRect) {
                    // The rectangle lasso: from where the pen went down to where it is (PEN-13).
                    val a = pts[0]
                    val b = pts.last()
                    loop.addRect(minOf(a.x, b.x), minOf(a.y, b.y), maxOf(a.x, b.x), maxOf(a.y, b.y), Path.Direction.CW)
                } else {
                    loop.moveTo(pts[0].x, pts[0].y)
                    for (k in 1 until pts.size) loop.lineTo(pts[k].x, pts[k].y)
                }
                renderWet(WetFrame(transform, lassoLoop = loop, colors = colors, density = density))
            }
            else -> Unit
        }
    }

    // Selection hit tests, in view pixels.

    private fun selectionRectPx(b: InkRect): FloatArray {
        val pad = SceneRenderer.SELECTION_PADDING_DP * density
        val shown = transform.toScreenRect(b)
        return floatArrayOf(shown.x - pad, shown.y - pad, shown.right + pad, shown.bottom + pad)
    }

    private fun hitsSelection(b: InkRect, sx: Float, sy: Float): Boolean {
        val r = selectionRectPx(b)
        return sx >= r[0] && sx <= r[2] && sy >= r[1] && sy <= r[3]
    }

    /** Index of the corner handle under the point: 0 top left, 1 top right, 2 bottom left, 3 bottom right. */
    private fun hitsHandle(b: InkRect, sx: Float, sy: Float): Int? {
        val r = selectionRectPx(b)
        val corners = listOf(r[0] to r[1], r[2] to r[1], r[0] to r[3], r[2] to r[3])
        val reach = HANDLE_TOUCH_DP * density
        return corners.indexOfFirst { (x, y) -> hypot(sx - x, sy - y) <= reach }.takeIf { it >= 0 }
    }

    /** How far (px) the nearest corner or rotation handle within reach is from the point; null when none is. */
    private fun boxHandleDistancePx(b: InkRect, sx: Float, sy: Float): Float? {
        val r = selectionRectPx(b)
        val handles = listOf(
            r[0] to r[1], r[2] to r[1], r[0] to r[3], r[2] to r[3],
            (r[0] + r[2]) / 2 to r[1] - SceneRenderer.ROTATE_HANDLE_OFFSET_DP * density,
        )
        val reach = HANDLE_TOUCH_DP * density
        return handles.map { (x, y) -> hypot(sx - x, sy - y) }.filter { it <= reach }.minOrNull()
    }

    /** Whether the point is on the rotation handle above the box. */
    private fun hitsRotateHandle(b: InkRect, sx: Float, sy: Float): Boolean {
        val r = selectionRectPx(b)
        val hx = (r[0] + r[2]) / 2
        val hy = r[1] - SceneRenderer.ROTATE_HANDLE_OFFSET_DP * density
        return hypot(sx - hx, sy - hy) <= HANDLE_TOUCH_DP * density
    }

    private fun oppositeCorner(b: InkRect, handle: Int): Pair<Float, Float> = when (handle) {
        0 -> b.right to b.bottom
        1 -> b.x to b.bottom
        2 -> b.right to b.y
        else -> b.x to b.y
    }

    // Page flow (PAG-09, #198, #199)

    /**
     * Shows the notebook's pages around the live one, below it or beside it as the notebook's page
     * flow says; the notebook editor turns this on (not the PDF reader or ink blocks).
     */
    var pageFlowEnabled = false
        set(value) {
            field = value
            flowKey = null
            rebuildDry(force = true)
        }

    /** The pages around the live one, as pictures; set with [pageFlowEnabled]. */
    var flowPictureSource: FlowPictures? = null

    /** The page the view is on while the page flow moves (its id), for the page number (PAG-09). */
    var onFlowPage: ((String) -> Unit)? = null

    private var flow: NotebookPageFlow? = null
    private var flowPages: List<PageSummary> = emptyList()
    private var flowKey: Any? = null

    /** The live page's place in the flow (pt). */
    private var liveSlot = InkRect(0f, 0f, 0f, 0f)

    /** A page the flow made live: it keeps the view as it is instead of being fitted. */
    private var keepTransformFor: String? = null

    /** The page the view was on when the swipe began (the horizontal flow turns one page from it). */
    private var flowSwipeFrom = -1

    private fun layOutFlow(c: EditorController, page: PageSummary) {
        val turn = page.turn.takeIf { it.isTurned && !page.isWhiteboard }
        if (turn != liveTurn) {
            liveTurn = turn
            transform = transform.copy(turn = turn)
        }
        val st = c.state
        if (!pageFlowEnabled || page.isWhiteboard) {
            flow = null
            flowPages = emptyList()
            flowKey = null
            liveSlot = InkRect(0f, 0f, page.turn.width, page.turn.height)
            return
        }
        // Whiteboards are not in the flow; the live page as it is now (an endless page grows).
        val pages = st.pages.filter { !it.isWhiteboard }.map { if (it.id == page.id) page else it }
        // A turned page takes its turned outline in the flow (PAG-28).
        val key = Triple(pages.map { Triple(it.id, it.turn.width, it.turn.height) }, st.flowDirection, st.direction)
        if (key != flowKey || flow == null) {
            flowKey = key
            flow = PageFlows.layout(pages.map { it.turn.width to it.turn.height }, st.flowDirection, st.direction == "rtl")
        }
        flowPages = pages
        val k = flowPages.indexOfFirst { it.id == page.id }
        liveSlot = flow?.slots?.getOrNull(k) ?: InkRect(0f, 0f, page.turn.width, page.turn.height)
    }

    /** The view in flow coordinates: `screen = flow * scale + offset`. */
    private fun flowView(t: ViewTransform = transform): ViewTransform =
        ViewTransform(t.scale, t.offsetX - liveSlot.x * t.scale, t.offsetY - liveSlot.y * t.scale)

    /** The view along the flow: where it starts and how long it is, in pt. */
    private fun alongFlow(f: NotebookPageFlow, t: ViewTransform = transform): Pair<Float, Float> {
        val v = flowView(t)
        return if (f.isRow) v.toPageX(0f) to width / v.scale else v.toPageY(0f) to height / v.scale
    }

    /** Side by side, the page fits the screen above the tool tray (PAG-09), centred, at the largest page's zoom. */
    private fun rowFit(page: PageSummary): ViewTransform {
        val w = flowPages.maxOfOrNull { it.turn.width } ?: page.turn.width
        val h = flowPages.maxOfOrNull { it.turn.height } ?: page.turn.height
        val top = topMarginPx
        val bottom = BOTTOM_MARGIN_DP * density
        val scale = ViewTransform.fitPage(width.toFloat(), height.toFloat(), w, h, sideMarginPx, top, bottom).scale
        return ViewTransform(scale, (width - page.turn.width * scale) / 2, top + (height - top - bottom - page.turn.height * scale) / 2)
    }

    /** Keeps the view on the flow: below each other as a page is kept, side by side with room to centre the outer pages. */
    private fun clampFlow(t: ViewTransform, f: NotebookPageFlow): ViewTransform {
        val s = t.scale
        val v = flowView(t)
        val side = sideMarginPx
        val top = topMarginPx
        val bottom = BOTTOM_MARGIN_DP * density
        val c = if (f.isRow) {
            val narrowest = f.slots.minOfOrNull { it.width } ?: 0f
            val room = maxOf(side, (width - narrowest * s) / 2)
            val x = v.offsetX.coerceIn(minOf(room, width - f.width * s - room), room)
            val h = f.height * s
            val avail = height - top - bottom
            val y = if (h <= avail) top + (avail - h) / 2 else v.offsetY.coerceIn(height - h - bottom, top)
            ViewTransform(s, x, y)
        } else {
            v.clamp(width.toFloat(), height.toFloat(), f.width, f.height, side, top, bottom)
        }
        return ViewTransform(s, c.offsetX + liveSlot.x * s, c.offsetY + liveSlot.y * s)
    }

    /** The pages near the view, other than the live one, as pictures in the live page's coordinates. */
    private fun flowPicturesNow(): List<FlowPicture> {
        val f = flow ?: return emptyList()
        val source = flowPictureSource ?: return emptyList()
        val live = controller?.state?.currentPage?.id
        val (start, length) = alongFlow(f)
        return f.near(start, length, length / 2).mapNotNull { k ->
            val page = flowPages.getOrNull(k) ?: return@mapNotNull null
            if (page.id == live) return@mapNotNull null
            val slot = f.slots[k]
            val st = controller?.state
            val look = colors.onPaper(st?.papers?.get(page.id)?.color.orEmpty(), eInk)
            val picture = source.get(page, st?.savedVersions?.get(page.id) ?: 0, look.page, look.templateLine, st?.direction == "rtl")
            FlowPicture(InkRect(slot.x - liveSlot.x, slot.y - liveSlot.y, slot.width, slot.height), picture, look.page)
        }
    }

    /** A picture arrived: the frame takes the pictures again, without building the page. */
    fun refreshFlowPictures() {
        val d = dry ?: return
        dry = d.copy(flowPictures = flowPicturesNow())
        renderDry()
    }

    /** The page under the view's middle. */
    private fun flowPageAtView(): Int {
        val f = flow ?: return -1
        val (start, length) = alongFlow(f)
        return f.pageAt(start, length)
    }

    /**
     * A scroll came to rest: the page the view is on becomes live, where it is on screen (#198).
     * Not while a finger, the pen or an animation is still moving.
     */
    private fun flowSettle() {
        if (flow == null || fingers.isNotEmpty() || penPointerId != NO_POINTER || animation != null) return
        activateFlowPage(flowPageAtView())
    }

    /** Makes page [k] of the flow live, keeping the view where it is; true when it is live now. */
    private fun activateFlowPage(k: Int): Boolean {
        val c = controller ?: return false
        val f = flow ?: return false
        val target = flowPages.getOrNull(k) ?: return false
        if (target.id == c.state.currentPage.id) return true
        val slot = f.slots[k]
        val s = transform.scale
        // The same flow point stays at the same place on screen.
        transform = ViewTransform(s, transform.offsetX + (slot.x - liveSlot.x) * s, transform.offsetY + (slot.y - liveSlot.y) * s)
        keepTransformFor = target.id
        val index = c.state.pages.indexOfFirst { it.id == target.id }
        c.goToPage(index)
        if (c.state.currentPage.id != target.id) {
            keepTransformFor = null
            return false
        }
        return true
    }

    /** The page a selection dragged by [m] lands on in the page flow, and its move there (lasso T4). */
    private fun dropTarget(c: EditorController, m: Affine): Pair<String, Affine>? {
        val f = flow ?: return null
        val bounds = c.state.selection?.bounds ?: return null
        val live = flowPages.indexOfFirst { it.id == c.state.currentPage.id }
        val (k, moved) = SelectionDrag.dropPage(bounds, m, live, f.slots) ?: return null
        return flowPages.getOrNull(k)?.id?.let { it to moved }
    }

    /** The pen (or a finger that draws) lands on a page around the live one: it becomes live first (#198). */
    private fun activateFlowPageAt(sx: Float, sy: Float) {
        val f = flow ?: return
        val page = controller?.scene?.summary ?: return
        val x = pageX(sx, sy)
        val y = pageY(sx, sy)
        if (x in 0f..page.width && y in 0f..page.height) return
        val fx = x + liveSlot.x
        val fy = y + liveSlot.y
        val k = f.slots.indexOfFirst { fx >= it.x && fx <= it.right && fy >= it.y && fy <= it.bottom }
        if (k >= 0) activateFlowPage(k)
    }

    /**
     * Side by side, a swipe that lifts comes to rest where the core says (#199), one page at a
     * time; false when it stays inside a zoomed page, where it may glide on.
     */
    private fun snapRow(f: NotebookPageFlow, vx: Float): Boolean {
        val (start, length) = alongFlow(f)
        val from = if (flowSwipeFrom >= 0) flowSwipeFrom else flowPageAtView()
        // The view moves against the fingers; views per second.
        val speed = -vx / width.coerceAtLeast(1)
        val (page, rest) = f.settle(from, start, start, length, speed)
        if (page == from && abs(rest - start) * transform.scale < 1f) return false
        moveToRest(rest)
        return true
    }

    /** Side by side, the view left between two pages (a turn stopped by a touch) rests on the nearer one. */
    private fun snapIfBetween(f: NotebookPageFlow) {
        if (animation != null) return
        val (start, length) = alongFlow(f)
        val rest = f.rest(f.pageAt(start, length), start, length)
        if (abs(rest - start) * transform.scale >= 1f) moveToRest(rest)
    }

    private fun moveToRest(rest: Float) {
        val s = transform.scale
        animatePan(-rest * s + liveSlot.x * s - transform.offsetX, 0f)
    }

    /** A scroll, zoom or glide ended: side by side the view rests on a page; then that page becomes live. */
    private fun flowRest() {
        val f = flow ?: return
        if (f.isRow && fingers.isEmpty() && animation == null) {
            val (start, length) = alongFlow(f)
            val rest = f.rest(f.pageAt(start, length), start, length)
            if (abs(rest - start) * transform.scale >= 1f) {
                moveToRest(rest)
                return
            }
        }
        flowSettle()
    }

    private val wheelRest = Runnable { flowRest() }

    /** Moves the view by ([dx], [dy]) px over a short animation, then settles on a page. */
    private fun animatePan(dx: Float, dy: Float) {
        stopFling()
        val from = transform
        val start = SystemClock.uptimeMillis()
        val step = object : Runnable {
            override fun run() {
                // E-ink mode: one step, as each frame of the move would be a refresh of the panel.
                val f = if (eInk) 1f else ((SystemClock.uptimeMillis() - start) / PAGE_TURN_MS.toFloat()).coerceIn(0f, 1f)
                val eased = 1f - (1f - f) * (1f - f) * (1f - f)
                setTransform(from.pan(dx * eased, dy * eased))
                if (f < 1f) {
                    postOnAnimation(this)
                } else {
                    animation = null
                    flowSettle()
                }
            }
        }
        animation = step
        postOnAnimation(step)
    }

    // Finger gestures

    private fun fingerDown(e: MotionEvent, i: Int) {
        if (fingers.isEmpty()) {
            // Event time: taps are timed as they happened, also when they arrive late.
            gestureStart = e.eventTime
            gestureStartScale = transform.scale
            gestureMaxFingers = 0
            gestureMoved = false
            gestureScrolled = false
            gestureByFinger = e.getToolType(i) == MotionEvent.TOOL_TYPE_FINGER
            flowSwipeFrom = flowPageAtView()
        }
        fingers[e.getPointerId(i)] = floatArrayOf(e.getX(i), e.getY(i))
        gestureMaxFingers = maxOf(gestureMaxFingers, fingers.size)
        resetGestureBaseline()
        startCx = lastCx
        startCy = lastCy
        // One finger resting still may become a long press (#194, the core's rule).
        removeCallbacks(longPressCheck)
        if (fingers.size == 1 && gestureByFinger) postDelayed(longPressCheck, LONG_PRESS_MS)
    }

    /** Asks the core whether the resting finger is a long press, until it moves or lifts. */
    private val longPressCheck: Runnable = object : Runnable {
        override fun run() {
            val c = controller ?: return
            if (fingers.size != 1 || gestureMoved || penPointerId != NO_POINTER) return
            val now = SystemClock.uptimeMillis()
            if (!touchModel.longPress(now.toDouble())) {
                // The core may count from a little later; it never says yes in read mode.
                if (now - gestureStart < LONG_PRESS_MS * 2) postDelayed(this, HOLD_POLL_MS)
                return
            }
            val x = pageX(startCx, startCy)
            val y = pageY(startCx, startCy)
            // The finger no longer scrolls or taps.
            fingers.clear()
            gestureMoved = true
            longPressed(c, x, y)
        }
    }

    /**
     * A long press at ([x], [y]): on stamped ink with the player open its menu (AUD-02), on a
     * locked object it unlocks (PAG-19), on another object it selects it, and on an empty spot
     * the screen shows its menu (#194).
     */
    private fun longPressed(c: EditorController, x: Float, y: Float) {
        val other = onFingerLongPress?.invoke(x, y) == true || canvasController?.unlockAt(x, y) == true
        val selected = !other && c.selectObjectAt(x, y)
        if (selected) onObjectMenu?.invoke(x, y)
        val acted = other || selected
        val menu = onLongPressMenu
        if (acted) {
            performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
        } else if (menu != null) {
            menu(x, y)
            performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
        }
    }

    private fun resetGestureBaseline() {
        val pts = fingers.values
        lastCx = pts.map { it[0] }.average().toFloat()
        lastCy = pts.map { it[1] }.average().toFloat()
        lastSpan = if (pts.size >= 2) pts.map { hypot(it[0] - lastCx, it[1] - lastCy) }.average().toFloat() else 0f
        startSpan = lastSpan
    }

    private fun fingerMove(e: MotionEvent) {
        for (k in 0 until e.pointerCount) {
            fingers[e.getPointerId(k)]?.let { it[0] = e.getX(k); it[1] = e.getY(k) }
        }
        val pts = fingers.values
        val cx = pts.map { it[0] }.average().toFloat()
        val cy = pts.map { it[1] }.average().toFloat()
        val span = if (pts.size >= 2) pts.map { hypot(it[0] - cx, it[1] - cy) }.average().toFloat() else 0f
        if (!gestureMoved && hypot(cx - startCx, cy - startCy) > TAP_SLOP_DP * density) gestureMoved = true
        // A pinch starts once the fingers' spread changed by the slop since they landed: against the last event, a
        // steady pinch never got there on a phone, whose screen reports small steps (#181).
        if (!gestureMoved && pts.size >= 2 && abs(span - startSpan) > TAP_SLOP_DP * density) gestureMoved = true
        // While the pen writes, a palm rests or a finger is held, fingers don't move the page
        // (the core's rule); the page doesn't jump when they may again.
        if (!gestureMoved || fixedTransform != null || touchModel.scrollBlocked(e.eventTime.toDouble())) {
            lastCx = cx; lastCy = cy; lastSpan = span
            return
        }
        gestureScrolled = true
        var t = transform.pan(cx - lastCx, cy - lastCy)
        if (pts.size >= 2 && lastSpan > 0f && span > 0f) {
            val limits = zoomLimits()
            t = t.zoom(span / lastSpan, cx, cy, limits.start, limits.endInclusive)
        }
        lastCx = cx; lastCy = cy; lastSpan = span
        setTransform(t)
        // What the edges of the notebook kept the scroll from: the host stretches by it.
        if (abs(t.scale - transform.scale) < 1e-4f) {
            val overX = t.offsetX - transform.offsetX
            val overY = t.offsetY - transform.offsetY
            if (abs(overX) > 0.5f || abs(overY) > 0.5f) onOverscroll?.invoke(overX, overY, cx, cy)
        }
    }

    /**
     * The core's zoom limits (#192): 50 % to 400 % of page width in a notebook, 10 % to 800 % on
     * a whiteboard (1:1 is one pt per dp there).
     */
    private fun zoomLimits(): ClosedFloatingPointRange<Float> {
        val whiteboard = controller?.state?.currentPage?.isWhiteboard == true
        val wholePage = if (flow?.isRow == true) controller?.scene?.summary?.let { rowFit(it).scale } else null
        val limits = touchModel.zoomLimits(if (whiteboard) density else fitScale, wholePage)
        return if (whiteboard) limits.start * density..limits.endInclusive * density else limits
    }

    private fun fingerUp(c: EditorController, e: MotionEvent, id: Int) {
        // The last finger lifts from a scroll that moved the page: it glides on (#192). After a
        // pinch it doesn't: that finger is still moving out or in, and the page would slide away
        // from where the fingers left it (#181).
        var glide: Pair<Float, Float>? = null
        if (fingers.size == 1 && PinchEnd.glides(gestureScrolled, gestureStartScale, transform.scale)) {
            velocity.computeCurrentVelocity(1000)
            glide = velocity.getXVelocity(id) to velocity.getYVelocity(id)
        }
        fingers.remove(id)
        if (fingers.isEmpty()) {
            val now = e.eventTime
            val quick = now - gestureStart <= settings.tapTimeoutMs
            if (quick && !gestureMoved) {
                // Read mode: a pen or mouse tap acts on what it touches, as a one-finger tap.
                if (gestureByFinger) fingerTapped(c, gestureMaxFingers, now) else onTap?.invoke(pageX(startCx, startCy), pageY(startCx, startCy))
            }
            val dx = lastCx - startCx
            val dy = lastCy - startCy
            val quickSwipe = gestureMoved && gestureMaxFingers == 1 &&
                SystemClock.uptimeMillis() - gestureStart <= SWIPE_TIMEOUT_MS
            val pageSummary = controller?.scene?.summary
            val topMargin = topMarginPx
            val bottomMargin = BOTTOM_MARGIN_DP * density
            val pageH = (pageSummary?.turn?.height ?: 0f) * transform.scale
            val fitsVertically = pageH <= height - topMargin - bottomMargin + 2f
            val atTopEdge = fitsVertically || transform.offsetY >= topMargin - 2f
            val atBottomEdge = fitsVertically || transform.offsetY + pageH <= height - bottomMargin + 2f
            val swipeStep = if (quickSwipe && onSwipePage != null) {
                org.inkstead.app.reader.PdfSwipeRule.step(
                    pageTurn = if (swipePageVertical) org.inkstead.app.reader.PdfPageTurn.Scroll else org.inkstead.app.reader.PdfPageTurn.Pages,
                    dx = dx,
                    dy = dy,
                    minDistancePx = SWIPE_MIN_DP * density,
                    atTopEdge = atTopEdge,
                    atBottomEdge = atBottomEdge,
                )
            } else {
                0
            }
            val f = flow
            val scrolled = gestureScrolled
            if (swipeStep != 0) {
                onSwipePage?.invoke(swipeStep)
            } else if (f != null && f.isRow && scrolled) {
                // Side by side: the page turns, springs back, or glides on inside a zoomed page (#199).
                if (!snapRow(f, glide?.first ?: 0f) && glide != null) startFling(glide.first, glide.second)
            } else if (glide != null && !touchModel.scrollBlocked(now.toDouble())) {
                startFling(glide.first, glide.second)
            }
            endFingerGesture(cancelled = false)
            // Only a scroll moves the live page; a tap or a long press leaves it (#198).
            if (scrolled) flowRest() else if (f != null && f.isRow) snapIfBetween(f)
        } else {
            resetGestureBaseline()
        }
    }

    /**
     * A quick tap with [count] fingers, by the core's rules (#191): two undo and three redo,
     * and a double tap (one finger, two while one finger draws) switches between page width and
     * the previous zoom, or fits everything on a whiteboard. A two-finger tap waits for a
     * possible second tap when it can be the first of a double tap, so it never undoes twice.
     */
    private fun fingerTapped(c: EditorController, count: Int, now: Long) {
        if (count == 2 && onTwoFingerTap?.invoke() == true) {
            lastTap = null
            cancelPendingUndo()
            return
        }
        val first = lastTap
        val second = first != null && first.fingers == count && now - first.at <= DOUBLE_TAP_MS &&
            hypot(startCx - first.x, startCy - first.y) <= DOUBLE_TAP_SLOP_DP * density
        if (second && count == touchModel.doubleTapFingers) {
            lastTap = null
            cancelPendingUndo()
            when (touchModel.tap(count, 2, first.start.toDouble(), now.toDouble())) {
                PageTapAction.SwitchZoom -> switchZoom(startCx, startCy)
                PageTapAction.FitEverything -> fitContent()
                else -> Unit
            }
            return
        }
        lastTap = null
        when (touchModel.tap(count, 1, gestureStart.toDouble(), now.toDouble())) {
            PageTapAction.Undo -> if (count == touchModel.doubleTapFingers) {
                lastTap = LastTap(count, now, gestureStart, startCx, startCy)
                val undo = Runnable { pendingUndo = null; c.undo() }
                pendingUndo = undo
                postDelayed(undo, DOUBLE_TAP_MS)
            } else {
                c.undo()
            }
            PageTapAction.Redo -> c.redo()
            else -> if (count == 1) {
                // A tap that acted on something (a link, a checkbox) is not the first of a double tap.
                val acted = onTap?.invoke(pageX(startCx, startCy), pageY(startCx, startCy)) == true
                if (!acted && count == touchModel.doubleTapFingers) lastTap = LastTap(count, now, gestureStart, startCx, startCy)
            } else if (count == touchModel.doubleTapFingers) {
                lastTap = LastTap(count, now, gestureStart, startCx, startCy)
            }
        }
    }

    /** The first tap of a possible double tap: its fingers, when it ended and began, and where (px). */
    private class LastTap(val fingers: Int, val at: Long, val start: Long, val x: Float, val y: Float)

    private var lastTap: LastTap? = null
    private var pendingUndo: Runnable? = null

    private fun cancelPendingUndo() {
        pendingUndo?.let { removeCallbacks(it) }
        pendingUndo = null
    }

    /** The page moved during the finger gesture (a blocked one leaves it still and doesn't glide). */
    private var gestureScrolled = false

    /** The zoom when the fingers landed: a gesture that changed it was a pinch (#181). */
    private var gestureStartScale = 1f

    /** The fingers' spread when the last of them landed, for when a pinch starts. */
    private var startSpan = 0f

    /** The gesture began with a finger (not the pen or the mouse scrolling in read mode). */
    private var gestureByFinger = true

    /** Page width, or back to the previous zoom, around the view point ([sx], [sy]), the core's choice. */
    private fun switchZoom(sx: Float, sy: Float) {
        if (fixedTransform != null) return
        val limits = zoomLimits()
        val target = touchModel.switchZoom(transform.scale, fitScale).coerceIn(limits.start, limits.endInclusive)
        if (abs(target - transform.scale) < 0.001f) return
        animateZoom(target, sx, sy)
    }

    /** Zooms to [target] around ([sx], [sy]) over a short animation. */
    private fun animateZoom(target: Float, sx: Float, sy: Float) {
        stopFling()
        val from = transform
        val start = SystemClock.uptimeMillis()
        val step = object : Runnable {
            override fun run() {
                val f = if (eInk) 1f else ((SystemClock.uptimeMillis() - start) / ZOOM_ANIMATION_MS.toFloat()).coerceIn(0f, 1f)
                val eased = 1f - (1f - f) * (1f - f) * (1f - f)
                val scale = from.scale + (target - from.scale) * eased
                setTransform(from.zoom(scale / from.scale, sx, sy, minOf(from.scale, target), maxOf(from.scale, target)))
                if (f < 1f) {
                    postOnAnimation(this)
                } else {
                    animation = null
                    settleDry()
                    flowRest()
                }
            }
        }
        animation = step
        postOnAnimation(step)
    }

    /** The glide after a scroll (#192), in px per second, slowing as a scroll view does. */
    private fun startFling(vx: Float, vy: Float) {
        stopFling()
        if (fixedTransform != null || hypot(vx, vy) < ViewConfiguration.get(context).scaledMinimumFlingVelocity) return
        var speedX = vx
        var speedY = vy
        var last = SystemClock.uptimeMillis()
        val step = object : Runnable {
            override fun run() {
                val now = SystemClock.uptimeMillis()
                val dt = (now - last).coerceAtLeast(1) / 1000f
                last = now
                val before = transform
                setTransform(transform.pan(speedX * dt, speedY * dt))
                val decay = Math.pow(FLING_DECAY_PER_S, dt.toDouble()).toFloat()
                speedX *= decay
                speedY *= decay
                val moved = transform.offsetX != before.offsetX || transform.offsetY != before.offsetY
                if (moved && hypot(speedX, speedY) > FLING_STOP_PX_S * density) {
                    postOnAnimation(this)
                } else {
                    // A glide that reached an end of the notebook: the end takes its speed.
                    if (!moved) onOverscrollRelease?.invoke(speedX, speedY)
                    animation = null
                    flowRest()
                }
            }
        }
        animation = step
        postOnAnimation(step)
    }

    /** The running fling or zoom animation. */
    private var animation: Runnable? = null

    private fun stopFling() {
        val running = animation ?: return
        removeCallbacks(running)
        animation = null
        // A zoom stopped halfway is recorded at the zoom it stopped at.
        if (fingers.isEmpty()) settleDry()
    }

    private fun endFingerGesture(cancelled: Boolean) {
        removeCallbacks(longPressCheck)
        onOverscrollRelease?.invoke(0f, 0f)
        fingers.clear()
        if (cancelled) gestureMoved = true
        settleDry()
    }

    private fun setTransform(t: ViewTransform) {
        val page = controller?.scene?.summary ?: return
        // A whiteboard has no edges to keep in view (PAG-13).
        val f = flow
        transform = when {
            page.isWhiteboard -> t
            f != null -> clampFlow(t, f)
            else -> t.clamp(
                width.toFloat(), height.toFloat(), page.turn.width, page.turn.height,
                side = sideMarginPx, top = topMarginPx, bottom = BOTTOM_MARGIN_DP * density,
            )
        }
        moveDry()
    }

    /**
     * The page scrolled or zoomed (#202): the dry frame keeps the page's recorded template, art
     * and ink and only takes the new transform, so a scroll event no longer rebuilds the page.
     * While fingers zoom or a zoom animates, the content recorded at the old zoom is scaled; it
     * is recorded again at the new zoom when the gesture ends ([settleDry]).
     */
    private fun moveDry() {
        val d = dry
        val c = controller
        val zooming = fingers.isNotEmpty() || animation != null
        if (d == null || c == null || builtVersion != c.scene.version || inkChanging || (d.content.scale != transform.scale && !zooming)) {
            rebuildDry(force = true)
            return
        }
        dry = d.copy(transform = transform, backdrop = backdrop?.frame(transform, width, height), flowPictures = flowPicturesNow())
        flowPages.getOrNull(flowPageAtView())?.let { page -> onFlowPage?.invoke(page.id) }
        reportTransform()
        renderDry()
    }

    /** The ink changes with every event while erasing or dragging a selection. */
    private val inkChanging: Boolean
        get() = mode == Mode.Erase || mode == Mode.MoveSelection || mode == Mode.ScaleSelection || mode == Mode.RotateSelection

    private fun reportTransform() {
        if (reportedTransform != transform) {
            reportedTransform = transform
            onTransformChanged?.invoke(transform)
        }
    }

    /** A zoom gesture ended: the page is recorded again at the zoom it ended at. */
    private fun settleDry() {
        val d = dry ?: return
        if (d.content.scale != transform.scale) rebuildDry(force = true)
    }


    /** Shows a page point in the middle of the view, keeping the zoom (minimap, outline). */
    fun centreOn(x: Float, y: Float) {
        setTransform(ViewTransform(transform.scale, width / 2f - x * transform.scale, height / 2f - y * transform.scale))
    }

    /** Shows the page under [t] (Follow, SYN-26: the part another person sees). */
    fun showTransform(t: ViewTransform) {
        setTransform(t)
    }

    /** Fits all content of a whiteboard on screen ("Fit content", PAG-13). */
    fun fitContent() {
        val c = controller ?: return
        transform = WhiteboardMath.fitContent(c.scene.contentBounds(), width.toFloat(), height.toFloat(), 48f * density, density)
        rebuildDry(force = true)
    }

    /** For tests: the current page-to-view transform. */
    internal val currentTransform: ViewTransform get() = transform

    companion object {
        private const val TAG = "InkSurfaceView"

        /** The longest a resize cover stays when no frame is reported as shown. */
        private const val RESIZE_COVER_MAX_MS = 1000L
        private const val NO_POINTER = -1
        private const val NO_OBJECT = -1
        /** The wet fill's opacity, close to the dry fill's (PEN-32). */
        private const val FILL_WET_ALPHA = 0.45f
        private const val DRY_TIMEOUT_MS = 1000L
        const val TAP_TIMEOUT_MS = 250L
        private const val TAP_SLOP_DP = 10f
        private const val SWIPE_TIMEOUT_MS = 600L
        private const val SWIPE_MIN_DP = 80f
        private const val HANDLE_TOUCH_DP = 22f
        private const val EDGE_EXCLUSION_DP = 24f

        /** The tallest band of an edge Android keeps from its back gesture (P7). */
        private const val EDGE_BAND_DP = 200f

        /** The band moves with the pen only once the pen moved this far, so it is not set per event. */
        private const val EDGE_BAND_STEP_DP = 24f
        const val SIDE_MARGIN_DP = 24f
        const val TOP_MARGIN_DP = 16f

        /** Room under the page for the pen tray. */
        const val BOTTOM_MARGIN_DP = 128f
        private const val WHEEL_STEP_DP = 64f
        private const val WHEEL_ZOOM = 1.1
        private const val DOUBLE_TAP_MS = 300L
        private const val DOUBLE_TAP_SLOP_DP = 40f
        private const val ZOOM_ANIMATION_MS = 220L
        private const val PAGE_TURN_MS = 260L
        private const val WHEEL_REST_MS = 250L
        /** What is left of a fling's speed after a second, as a scroll view's normal deceleration. */
        private const val FLING_DECAY_PER_S = 0.135
        private const val FLING_STOP_PX_S = 20f
        private const val HOLD_POLL_MS = 60L
        private const val SIDE_CLICK_MS = 350L
        private const val LONG_PRESS_MS = 500L
    }
}
