// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.design

import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.PixelCopy
import android.view.Window
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.ContentTransform
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.rememberSplineBasedDecay
import androidx.compose.foundation.gestures.FlingBehavior
import androidx.compose.foundation.gestures.snapping.SnapLayoutInfoProvider
import androidx.compose.foundation.gestures.snapping.SnapPosition
import androidx.compose.foundation.gestures.snapping.snapFlingBehavior
import androidx.compose.foundation.lazy.LazyItemScope
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.animation.core.AnimationVector2D
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.VectorConverter
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.keyframes
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.tween
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.lerp
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import org.inkstead.app.display.EinkMotion
import org.inkstead.app.design.InkTokens.Motion
import android.os.Build
import androidx.compose.animation.EnterExitState
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.RenderEffect
import androidx.compose.ui.unit.Dp
import kotlinx.coroutines.launch
import org.inkstead.inkdesign.LumenMotion
import org.inkstead.inkdesign.LumenMotionMode
import org.inkstead.inkdesign.inMode
import org.inkstead.inkdesign.lumenMotionMode

/*
 * Hand-written glue around the named animations in the generated Tokens.kt (design/motion.md).
 * Every animation in the app goes through here or through a Motion.<name>.spec(), so the iPad,
 * Android and HarmonyOS apps move with the same durations, curves and springs.
 *
 * Reduced motion: Android's "Remove animations" sets the animator duration scale to 0, and
 * e-ink mode turns animations off; both reach every composition through EinkMotion
 * (display/EinkMode.kt), so every change then happens at once. Nothing here has to check them.
 */

/** The edge a bar, toast or panel belongs to; Start and End follow the layout direction. */
enum class InkEdge { Top, Bottom, Start, End }

/** Slides in from [edge] and fades in, with the named animation's spec. */
@Composable
@ReadOnlyComposable
fun inkSlideIn(edge: InkEdge, named: Motion.Named = Motion.bar): EnterTransition {
    val fade = fadeIn(named.spec())
    val spec = named.spec<IntOffset>()
    val left = fromLeft(edge)
    return fade + when (edge) {
        InkEdge.Top -> slideInVertically(spec) { -it }
        InkEdge.Bottom -> slideInVertically(spec) { it }
        else -> slideInHorizontally(spec) { if (left) -it else it }
    }
}

/** Slides out to [edge] and fades out, with the named animation's exit easing. */
@Composable
@ReadOnlyComposable
fun inkSlideOut(edge: InkEdge, named: Motion.Named = Motion.bar): ExitTransition {
    val fade = fadeOut(named.exitSpec())
    val spec = named.exitSpec<IntOffset>()
    val left = fromLeft(edge)
    return fade + when (edge) {
        InkEdge.Top -> slideOutVertically(spec) { -it }
        InkEdge.Bottom -> slideOutVertically(spec) { it }
        else -> slideOutHorizontally(spec) { if (left) -it else it }
    }
}

@Composable
@ReadOnlyComposable
private fun fromLeft(edge: InkEdge): Boolean =
    (edge == InkEdge.Start) == (LocalLayoutDirection.current == LayoutDirection.Ltr)

/** Popovers and menus: fade in and grow from Motion.scaleEnter at [origin], their anchor. */
fun inkPopIn(origin: TransformOrigin = TransformOrigin.Center): EnterTransition =
    fadeIn(Motion.popover.spec()) + scaleIn(Motion.popover.spec(), initialScale = Motion.scaleEnter, transformOrigin = origin)

/** Popovers and menus leaving: fade out and shrink back toward [origin]. */
fun inkPopOut(origin: TransformOrigin = TransformOrigin.Center): ExitTransition =
    fadeOut(Motion.popover.exitSpec()) + scaleOut(Motion.popover.exitSpec(), targetScale = Motion.scaleEnter, transformOrigin = origin)

/**
 * Content that pops in when it first appears, such as the lasso menu once a selection is made;
 * it leaves at once with its state.
 */
@Composable
fun PopsIn(origin: TransformOrigin = TransformOrigin.Center, content: @Composable () -> Unit) {
    val shown = remember { MutableTransitionState(false) }.apply { targetState = true }
    AnimatedVisibility(shown, enter = inkPopIn(origin), exit = ExitTransition.None) { content() }
}

/** A part of a list or card opening in place: it fades in while the space for it grows. */
fun inkRevealIn(): EnterTransition = fadeIn(Motion.disclosure.spec()) + expandVertically(Motion.disclosure.spec())

fun inkRevealOut(): ExitTransition = fadeOut(Motion.disclosure.exitSpec()) + shrinkVertically(Motion.disclosure.exitSpec())

/** A change in place, by default the crossfade. */
fun inkFadeIn(named: Motion.Named = Motion.crossfade): EnterTransition = fadeIn(named.spec())

fun inkFadeOut(named: Motion.Named = Motion.crossfade): ExitTransition = fadeOut(named.exitSpec())

/** Whether animations run: not in e-ink mode or with "Remove animations" (EinkMotion). */
fun inkAnimates(): Boolean = EinkMotion.scaleFactor > 0f

/**
 * Recent shelf (design/motion.md): the library's Recent row keeps its fling and settles on the
 * leading edge of a card with `recent-shelf` (spring-smooth), so no card stops cut in half.
 */
@Composable
fun inkShelfFling(state: LazyListState): FlingBehavior {
    val decay = rememberSplineBasedDecay<Float>()
    return remember(state, decay) {
        snapFlingBehavior(SnapLayoutInfoProvider(state, SnapPosition.Start), decay, Motion.recentShelf.spec())
    }
}

/** A Recent card sliding to its new place when a notebook opened again goes to the front. */
fun LazyItemScope.inkShelfItem(): Modifier =
    Modifier.animateItem(fadeInSpec = null, placementSpec = Motion.recentShelf.spec(), fadeOutSpec = null)

/*
 * Full screens over the library (design/motion.md, "Sheet"): Settings and the screens opened
 * from the sidebar slide up over the library like a sheet, the pages of Settings come in from the
 * end edge like a push, and going back reverses it. The screen underneath stays until the move
 * has finished. [from] and [to] are depths: 0 the library or the open documents, 1 Settings,
 * 2 a page of Settings.
 */
fun inkScreenTransform(from: Int, to: Int, layoutDirection: LayoutDirection): ContentTransform {
    val sign = if (layoutDirection == LayoutDirection.Ltr) 1 else -1
    val enter = Motion.sheet.spec<IntOffset>()
    val exit = Motion.sheet.exitSpec<IntOffset>()
    val transform = when {
        from == to -> EnterTransition.None togetherWith ExitTransition.None
        to > from && from == 0 -> slideInVertically(enter) { it } togetherWith holdUnderSheet()
        to > from -> slideInHorizontally(enter) { it * sign } togetherWith holdUnderSheet()
        to == 0 -> EnterTransition.None togetherWith slideOutVertically(exit) { it }
        else -> EnterTransition.None togetherWith slideOutHorizontally(exit) { it * sign }
    }
    // The screen that leaves is drawn over the one it uncovers.
    if (to < from) transform.targetContentZIndex = -1f
    return transform
}

/**
 * Keeps a screen while a sheet moves over it: an exit that changes nothing visible and lasts as
 * long as the sheet's spring takes to settle over a tall screen.
 */
private fun holdUnderSheet(): ExitTransition =
    fadeOut(tween(sheetSettleMillis, easing = LinearEasing), targetAlpha = 0.99f)

private val sheetSettleMillis: Int by lazy {
    val nanos = Motion.sheet.spec<IntOffset>().vectorize(IntOffset.VectorConverter)
        .getDurationNanos(AnimationVector2D(0f, TALL_SCREEN_PX), AnimationVector2D(0f, 0f), AnimationVector2D(0f, 0f))
    (nanos / 1_000_000L).toInt()
}

private const val TALL_SCREEN_PX = 3000f

/*
 * Rule 4 of design/motion.md: nothing on the canvas animates while the pen is down, and toasts
 * wait. The canvases set [InkPen.down]; toasts ask [inkAwaitPenUp] before they come and go.
 */
object InkPen {
    /** True while a pen or finger is down on a canvas. */
    var down by mutableStateOf(false)
}

/** Returns once no pen is down on a canvas. */
suspend fun inkAwaitPenUp() {
    snapshotFlow { InkPen.down }.first { !it }
}

/** A toast's time on screen: [Motion.toastHold], then as long as the pen stays down. */
suspend fun inkToastHold() {
    delay(Motion.toastHold.toLong())
    inkAwaitPenUp()
}

/*
 * Open notebook (design/motion.md): the tile grows into the page, the toolbar and template follow
 * once it has landed, and it reverses on close.
 *
 * The page is a SurfaceView, which a graphicsLayer can neither scale nor clip, so nothing of the
 * editor moves. When a tile opens, a picture of the window is taken first (PixelCopy, one or two
 * frames); the editor then shows at once, at its full size and taking input, under an overlay
 * that draws the picture with the page growing out of the tile. The overlay takes no touches,
 * and the first touch ends it, so the pen never waits. On close the library shows at once and a
 * plain page shrinks back into the tile over it.
 */

/**
 * One run of the open notebook transition: opening [path] (over [picture]) or closing it; or,
 * with [crossfade], the theme switch fading [picture] into the new theme. A [hold] keeps the
 * picture whole until the window goes, or [THEME_PICTURE_MS] at most.
 */
class InkOpenPlay(
    val path: String,
    val opening: Boolean,
    val picture: ImageBitmap?,
    val crossfade: Boolean = false,
    val hold: Boolean = false,
)

/** The open notebook transition of one window; the library's tiles tell it where they are. */
@Stable
class InkOpenTransition {
    private val sources = HashMap<String, Rect>()

    /**
     * What plays now, or null. A theme switch recreates the activity (setDefaultNightMode), so
     * the window that comes up picks up the old theme's picture and fades it out.
     */
    var play by mutableStateOf(takeThemePicture()?.let { InkOpenPlay("", false, it, crossfade = true) })
        private set

    /** Where the tile of [path] is, in the window. */
    fun place(path: String, bounds: Rect) {
        sources[path] = bounds
    }

    fun forget(path: String) {
        sources.remove(path)
    }

    fun sourceOf(path: String): Rect? = sources[path]

    /**
     * Opens [path] from its tile: takes a picture of [window], then calls [open] and plays. Without
     * a tile, a window or animations, it just opens.
     */
    fun opening(window: Window?, path: String, open: () -> Unit) {
        val from = sources[path]
        val view = window?.decorView
        if (!inkAnimates() || from == null || from.isEmpty || view == null || view.width <= 0 || view.height <= 0) {
            play = null
            open()
            return
        }
        val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
        var done = false
        val go = { copied: Boolean ->
            if (!done) {
                done = true
                play = if (copied) InkOpenPlay(path, true, bitmap.asImageBitmap()) else null
                open()
            }
        }
        val main = Handler(Looper.getMainLooper())
        runCatching { PixelCopy.request(window, bitmap, { result -> go(result == PixelCopy.SUCCESS) }, main) }
            .onFailure { go(false) }
        // A copy that never reports does not hold the notebook back.
        main.postDelayed({ go(false) }, COPY_TIMEOUT_MS)
    }

    /**
     * Theme switch (design/motion.md): a picture of [window] in the old theme fades into the new
     * one that [change] sets. The change starts the activity again (which can take a second or
     * two) and redraws this window in the new theme meanwhile, so this window holds the picture
     * whole and the window that comes up fades it out. At once with animations off.
     */
    fun themeSwitch(window: Window?, change: () -> Unit) {
        val view = window?.decorView
        if (!inkAnimates() || view == null || view.width <= 0 || view.height <= 0) {
            change()
            return
        }
        val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
        var done = false
        val go = { copied: Boolean ->
            if (!done) {
                done = true
                val picture = if (copied) bitmap.asImageBitmap() else null
                pendingTheme = picture?.let { ThemePicture(it, SystemClock.uptimeMillis()) }
                play = picture?.let { InkOpenPlay("", false, it, crossfade = true, hold = true) }
                change()
            }
        }
        val main = Handler(Looper.getMainLooper())
        runCatching { PixelCopy.request(window, bitmap, { result -> go(result == PixelCopy.SUCCESS) }, main) }
            .onFailure { go(false) }
        main.postDelayed({ go(false) }, COPY_TIMEOUT_MS)
    }

    /** The documents closed with [path] in front: the page shrinks back into its tile. */
    fun closing(path: String?) {
        play = if (inkAnimates() && path != null) InkOpenPlay(path, false, null) else null
    }

    /** Ends [run] at once, such as when a touch comes. */
    fun finish(run: InkOpenPlay? = play) {
        if (play === run) play = null
    }

    /** A window's picture in the old theme, and when it was taken. */
    private class ThemePicture(val picture: ImageBitmap, val at: Long)

    private companion object {
        const val COPY_TIMEOUT_MS = 150L

        /** The picture of a theme switch, for the window the switch recreates. */
        var pendingTheme: ThemePicture? = null

        fun takeThemePicture(): ImageBitmap? {
            val pending = pendingTheme ?: return null
            pendingTheme = null
            return pending.picture.takeIf { SystemClock.uptimeMillis() - pending.at < THEME_PICTURE_MS }
        }
    }
}

val LocalInkOpen = staticCompositionLocalOf<InkOpenTransition?> { null }

/** Marks a library tile or row as where [path] opens from. */
@Composable
fun Modifier.inkOpenSource(path: String): Modifier {
    val open = LocalInkOpen.current ?: return this
    DisposableEffect(open, path) { onDispose { open.forget(path) } }
    return onGloballyPositioned { open.place(path, it.boundsInWindow()) }
}

/** Where the page is at [t] (0 to 1) of an open (or, with [opening] false, a close). */
fun inkOpenFrame(source: Rect, full: Rect, t: Float, opening: Boolean): Rect =
    if (opening) lerp(source, full, t) else lerp(full, source, t)

/** The tile's picture fades into the page over the first half of the open. */
fun inkOpenCoverAlpha(t: Float): Float = (1f - t * 2f).coerceIn(0f, 1f)

/** A closing page stays solid, then fades into its tile over the last 40%. */
fun inkCloseAlpha(t: Float): Float = ((1f - t) / 0.4f).coerceIn(0f, 1f)

/** The app content of a window, with the open notebook transition drawn over it. */
@Composable
fun InkOpenHost(transition: InkOpenTransition, page: Color, content: @Composable () -> Unit) {
    val play = transition.play
    val progress = remember { Animatable(0f) }
    val fade = remember { Animatable(1f) }
    var origin by remember { mutableStateOf(Offset.Zero) }
    LaunchedEffect(play) {
        if (play == null) return@LaunchedEffect
        progress.snapTo(0f)
        fade.snapTo(1f)
        // A window that a theme switch starts again shows the old theme until the new one is up.
        if (play.hold) delay(THEME_PICTURE_MS)
        progress.animateTo(1f, if (play.crossfade) Motion.themeSwitch.spec() else Motion.openNotebook.spec())
        // The toolbar and the page's template follow once the page has landed.
        if (play.opening && !play.crossfade) fade.animateTo(0f, Motion.crossfade.spec())
        transition.finish(play)
    }
    // The first touch ends the transition, so the pen writes on the page it sees.
    val touch = if (play == null) {
        Modifier
    } else {
        Modifier.pointerInput(play) {
            awaitPointerEventScope {
                while (true) {
                    val event = awaitPointerEvent(PointerEventPass.Initial)
                    if (event.changes.any { it.pressed }) transition.finish(play)
                }
            }
        }
    }
    Box(Modifier.fillMaxSize().then(touch).onGloballyPositioned { origin = it.positionInWindow() }) {
        CompositionLocalProvider(LocalInkOpen provides transition) { content() }
        if (play != null) {
            val radius = 12.dp
            Canvas(Modifier.fillMaxSize()) {
                drawOpen(play, transition.sourceOf(play.path)?.translate(-origin), origin, progress.value, fade.value, page, radius.toPx())
            }
        }
    }
}

private fun DrawScope.drawOpen(play: InkOpenPlay, source: Rect?, origin: Offset, t: Float, fade: Float, page: Color, radius: Float) {
    val full = Rect(Offset.Zero, size)
    // Without its tile on screen the page grows from (or shrinks to) the middle, like a popover.
    val inset = (1f - Motion.scaleEnter) / 2f
    val from = source?.takeIf { !it.isEmpty }
        ?: Rect(full.width * inset, full.height * inset, full.width * (1f - inset), full.height * (1f - inset))
    val r = inkOpenFrame(from, full, t, play.opening)
    val corner = CornerRadius(radius * if (play.opening) 1f - t else t)
    val picture = play.picture
    if (play.crossfade) {
        // Not a picture taken in the other orientation.
        if (picture != null && (picture.width > picture.height) == (size.width > size.height)) {
            drawImage(picture, srcOffset = IntOffset(origin.x.toInt(), origin.y.toInt()), alpha = 1f - t)
        }
    } else if (play.opening && picture != null) {
        val shift = IntOffset(origin.x.toInt(), origin.y.toInt())
        val shown = IntSize(
            minOf(size.width.toInt(), picture.width - shift.x).coerceAtLeast(1),
            minOf(size.height.toInt(), picture.height - shift.y).coerceAtLeast(1),
        )
        drawImage(picture, srcOffset = shift, srcSize = shown, alpha = fade)
        drawRoundRect(page, r.topLeft, r.size, corner, alpha = fade)
        val cover = inkOpenCoverAlpha(t) * fade
        if (cover > 0f && source != null) {
            drawImage(
                picture,
                srcOffset = IntOffset((from.left + origin.x).toInt(), (from.top + origin.y).toInt()),
                srcSize = IntSize(from.width.toInt().coerceAtLeast(1), from.height.toInt().coerceAtLeast(1)),
                dstOffset = IntOffset(r.left.toInt(), r.top.toInt()),
                dstSize = IntSize(r.width.toInt().coerceAtLeast(1), r.height.toInt().coerceAtLeast(1)),
                alpha = cover,
            )
        }
    } else if (!play.opening) {
        drawRoundRect(page, r.topLeft, r.size, corner, alpha = inkCloseAlpha(t))
    }
}

/**
 * Rolling count (design/motion.md): a number rolls up to a higher value and down to a lower one,
 * as cards due, page counts and storage change. With animations off it just changes.
 */
@Composable
fun RollingCount(value: Int, modifier: Modifier = Modifier, content: @Composable (Int) -> Unit) {
    AnimatedContent(
        targetState = value,
        transitionSpec = {
            val up = targetState > initialState
            (slideInVertically(Motion.rollingCount.spec()) { if (up) it else -it } + fadeIn(Motion.rollingCount.spec())) togetherWith
                (slideOutVertically(Motion.rollingCount.spec()) { if (up) -it else it } + fadeOut(Motion.rollingCount.spec()))
        },
        modifier = modifier.clipToBounds(),
        label = "rollingCount",
    ) { content(it) }
}

/**
 * Reminder (design/motion.md): the bell swings twice, hanging from its top, when [ringing]
 * turns true; [onRung] is called after.
 */
@Composable
fun Modifier.inkBellSwing(ringing: Boolean, onRung: () -> Unit): Modifier {
    val angle = remember { Animatable(0f) }
    val rung by rememberUpdatedState(onRung)
    LaunchedEffect(ringing) {
        if (!ringing) return@LaunchedEffect
        if (inkAnimates()) {
            val length = Motion.reminder.durationMillis
            angle.animateTo(
                0f,
                keyframes {
                    durationMillis = length
                    BELL_SWING.forEachIndexed { i, a -> a at length * (i + 1) / (BELL_SWING.size + 1) using Motion.reminder.easing }
                },
            )
        }
        rung()
    }
    return graphicsLayer {
        rotationZ = angle.value
        transformOrigin = TransformOrigin(0.5f, 0f)
    }
}

/** The bell's two swings, in degrees. */
private val BELL_SWING = floatArrayOf(14f, -12f, 8f, -5f)

/**
 * Something landing when it first appears, with a spring of its own: the streak after the last
 * card of a session (spring-bouncy). It fades in and grows from scale-enter.
 */
@Composable
fun Lands(named: Motion.Named, content: @Composable () -> Unit) {
    val shown = remember { MutableTransitionState(false) }.apply { targetState = true }
    AnimatedVisibility(
        shown,
        enter = fadeIn(named.spec()) + scaleIn(named.spec(), initialScale = Motion.scaleEnter),
        exit = ExitTransition.None,
    ) { content() }
}

/** Swipe action (design/motion.md): the action's icon grows to full size once a swipe would do it. */
@Composable
fun Modifier.inkSwipeIcon(armed: Boolean): Modifier {
    val grown by androidx.compose.animation.core.animateFloatAsState(if (armed) 1f else 0f, Motion.swipeAction.spec(), label = "swipeIcon")
    return graphicsLayer {
        val scale = Motion.scaleEnter + (1f - Motion.scaleEnter) * grown
        scaleX = scale
        scaleY = scale
        alpha = 0.6f + 0.4f * grown
    }
}

/**
 * Loader (design/motion.md): the outline of the mark drawn as one stroke in 1200 ms, then the
 * door filling with yellow; again while the wait lasts. Shown only once a wait passes a second
 * (rule 5). With animations off: the mark, still.
 */
@Composable
fun InkLoader(outline: Color, door: Color, modifier: Modifier = Modifier) {
    val drawn = remember { Animatable(if (inkAnimates()) 0f else 1f) }
    val filled = remember { Animatable(if (inkAnimates()) 0f else 1f) }
    LaunchedEffect(Unit) {
        if (!inkAnimates()) return@LaunchedEffect
        while (true) {
            drawn.snapTo(0f)
            filled.snapTo(0f)
            drawn.animateTo(1f, tween(LOADER_DRAW_MS, easing = Motion.easeInOut))
            filled.animateTo(1f, tween(Motion.long, easing = Motion.easeOut))
            delay(Motion.long.toLong())
        }
    }
    val arch = remember { androidx.compose.ui.graphics.Path() }
    val doorPath = remember { androidx.compose.ui.graphics.Path() }
    val part = remember { androidx.compose.ui.graphics.Path() }
    Canvas(modifier.size(LOADER_SIZE)) {
        // The mark's paths (design/logo/inkstead-mark.svg) in a 120 by 120 box.
        val k = size.minDimension / 120f
        arch.reset()
        arch.moveTo(32f * k, 96f * k)
        arch.lineTo(32f * k, 58f * k)
        arch.arcTo(Rect(32f * k, 30f * k, 88f * k, 86f * k), 180f, 180f, false)
        arch.lineTo(88f * k, 96f * k)
        arch.close()
        doorPath.reset()
        doorPath.moveTo(52f * k, 96f * k)
        doorPath.lineTo(52f * k, 72f * k)
        doorPath.arcTo(Rect(52f * k, 64f * k, 68f * k, 80f * k), 180f, 180f, false)
        doorPath.lineTo(68f * k, 96f * k)
        doorPath.close()
        val measure = androidx.compose.ui.graphics.PathMeasure()
        measure.setPath(arch, false)
        part.reset()
        measure.getSegment(0f, measure.length * drawn.value, part, true)
        drawPath(part, outline, style = androidx.compose.ui.graphics.drawscope.Stroke(width = 4f * k, join = androidx.compose.ui.graphics.StrokeJoin.Round, cap = androidx.compose.ui.graphics.StrokeCap.Round))
        drawPath(doorPath, door, alpha = filled.value)
    }
}

private const val LOADER_DRAW_MS = 1200

/** How long the picture of a theme switch waits for the window the switch starts again. */
private const val THEME_PICTURE_MS = 3000L
private val LOADER_SIZE = 64.dp

/**
 * Sync status (design/motion.md): the syncing arrows turn while data is moving, and only then.
 * Still with animations off.
 */
@Composable
fun Modifier.inkTurning(active: Boolean): Modifier {
    if (!active || !inkAnimates()) return this
    val turning = rememberInfiniteTransition(label = "turning")
    val angle by turning.animateFloat(0f, 360f, infiniteRepeatable(tween(SYNC_TURN_MS, easing = LinearEasing)), label = "turn")
    return graphicsLayer { rotationZ = angle }
}

/** One turn of the syncing arrows. */
private const val SYNC_TURN_MS = 1200

/*
 * Lumen motion (review/motion/HANDOFF.md), for the screens behind the Lumen flags. Each helper takes its animation from
 * the Lumen motion tokens through InkDesign's LumenMotion core, which the Lumen elements (glow, toast stack, selection
 * pill, predictive back) share: with Reduce motion a move becomes the reduced 160 ms crossfade, in e-ink nothing
 * animates. The breathe loop (Modifier.lumenBreathe) and the toast rise (lumenToastRiseIn) live in that core, as the
 * elements need them too.
 */

/**
 * Count roll (Lumen): page numbers, counts and timers roll when they change, with the quick token. The new number comes
 * up from below when it grows (or when [forward] paging says so) and drops in from above when it shrinks. With
 * [horizontal] it slides along the reading direction instead, mirrored in right-to-left. Reduce motion: crossfade.
 */
@Composable
fun LumenRoll(
    value: Int,
    modifier: Modifier = Modifier,
    horizontal: Boolean = false,
    forward: Boolean? = null,
    content: @Composable (Int) -> Unit,
) {
    val mode = lumenMotionMode()
    val layoutDirection = LocalLayoutDirection.current
    AnimatedContent(
        targetState = value,
        transitionSpec = {
            val grows = forward ?: (LumenMotion.rollSign(initialState, targetState) >= 0)
            val named = Motion.quick.inMode(mode)
            when {
                named == null -> EnterTransition.None togetherWith ExitTransition.None
                mode == LumenMotionMode.Reduced -> fadeIn(named.spec()) togetherWith fadeOut(named.exitSpec())
                horizontal -> {
                    val x = LumenMotion.readingSign(grows, layoutDirection)
                    (slideInHorizontally(named.spec()) { -x * it } + fadeIn(named.spec())) togetherWith
                        (slideOutHorizontally(named.exitSpec()) { x * it } + fadeOut(named.exitSpec()))
                }
                else -> (slideInVertically(named.spec()) { if (grows) it else -it } + fadeIn(named.spec())) togetherWith
                    (slideOutVertically(named.exitSpec()) { if (grows) -it else it } + fadeOut(named.exitSpec()))
            }
        },
        modifier = modifier.clipToBounds(),
        label = "lumenRoll",
    ) { content(it) }
}

/**
 * A Lumen card growing out of what it belongs to (the pen card out of its tray), from [origin] on that side, with the
 * standard token: fade and grow from 60 %. Reduce motion: a fade; e-ink and "Remove animations": at once.
 */
@Composable
fun lumenGrowIn(origin: TransformOrigin): EnterTransition {
    val mode = lumenMotionMode()
    val named = if (inkAnimates()) Motion.standard.inMode(mode) else null
    return when {
        named == null -> EnterTransition.None
        mode == LumenMotionMode.Reduced -> fadeIn(named.spec())
        else -> fadeIn(named.spec()) + scaleIn(named.spec(), initialScale = 0.6f, transformOrigin = origin)
    }
}

/** The way back of [lumenGrowIn]: shrink toward [origin] and fade. */
@Composable
fun lumenGrowOut(origin: TransformOrigin): ExitTransition {
    val mode = lumenMotionMode()
    val named = if (inkAnimates()) Motion.standard.inMode(mode) else null
    return when {
        named == null -> ExitTransition.None
        mode == LumenMotionMode.Reduced -> fadeOut(named.exitSpec())
        else -> fadeOut(named.exitSpec()) + scaleOut(named.exitSpec(), targetScale = 0.6f, transformOrigin = origin)
    }
}

/**
 * Text swap (Lumen): a status line, title or result that changes rises 12 dp into place from soft to sharp (the blur
 * from API 31), with the standard token; the old one fades. Reduce motion: crossfade; e-ink: at once.
 */
@Composable
fun <T> LumenSwap(target: T, modifier: Modifier = Modifier, content: @Composable (T) -> Unit) {
    val mode = lumenMotionMode()
    val blurs = mode == LumenMotionMode.Full && LumenMotion.blursIn(Build.VERSION.SDK_INT)
    val rise = with(LocalDensity.current) { LumenMotion.riseDistance.roundToPx() }
    AnimatedContent(
        targetState = target,
        transitionSpec = {
            val named = Motion.standard.inMode(mode)
            when {
                named == null -> EnterTransition.None togetherWith ExitTransition.None
                mode == LumenMotionMode.Reduced -> fadeIn(named.spec()) togetherWith fadeOut(named.exitSpec())
                else -> (slideInVertically(named.spec()) { rise } + fadeIn(named.spec())) togetherWith
                    fadeOut(Motion.fade.named.exitSpec())
            }
        },
        modifier = modifier,
        label = "lumenSwap",
    ) { value ->
        val sharp by transition.animateFloat(
            transitionSpec = { Motion.standard.named.spec() },
            label = "lumenSwapSharp",
        ) { if (it == EnterExitState.Visible) 1f else 0f }
        Box(Modifier.graphicsLayer { if (blurs) renderEffect = lumenBlur(LumenMotion.revealBlur.toPx() * (1f - sharp)) }) {
            content(value)
        }
    }
}

/**
 * Stagger (Lumen): the first six items of a list arrive one after another, Motion.stagger apart, from soft to sharp
 * (fade only below API 31); the rest arrive with the sixth. Use it on the first load of a list or on search results,
 * with each item's [index]. Reduce motion: all fade in together; e-ink and "Remove animations": they are just there.
 */
@Composable
fun Modifier.lumenStagger(index: Int): Modifier {
    val mode = lumenMotionMode()
    val named = Motion.standard.inMode(mode)?.takeIf { inkAnimates() }
    val shown = remember { Animatable(if (named == null) 1f else 0f) }
    LaunchedEffect(Unit) {
        if (named == null) return@LaunchedEffect
        delay(LumenMotion.staggerDelayMillis(index, mode).toLong())
        shown.animateTo(1f, named.spec())
    }
    val blurs = mode == LumenMotionMode.Full && LumenMotion.blursIn(Build.VERSION.SDK_INT)
    return graphicsLayer {
        alpha = shown.value
        if (blurs) renderEffect = lumenBlur(LumenMotion.revealBlur.toPx() * (1f - shown.value))
    }
}

/** Reveal (Lumen): one block arriving from soft to sharp, as the first item of a stagger. */
@Composable
fun Modifier.lumenReveal(): Modifier = lumenStagger(0)

/**
 * Strike (Lumen): when [done], a line in [color] draws through the text from the reading start (the right in
 * right-to-left) and the row fades to half; undone, it draws back. Reduce motion: the line is there at once and the
 * row crossfades; e-ink: both at once.
 */
@Composable
fun Modifier.lumenStrike(done: Boolean, color: Color, thickness: Dp = 1.5.dp): Modifier {
    val mode = lumenMotionMode()
    val drawn = remember { Animatable(if (done) 1f else 0f) }
    val faded = remember { Animatable(if (done) 1f else 0f) }
    LaunchedEffect(done, mode) {
        val to = if (done) 1f else 0f
        when (mode) {
            LumenMotionMode.Full -> {
                launch { faded.animateTo(to, Motion.standard.named.spec()) }
                drawn.animateTo(to, Motion.standard.named.spec())
            }
            LumenMotionMode.Reduced -> {
                drawn.snapTo(to)
                faded.animateTo(to, Motion.reducedFade.spec())
            }
            LumenMotionMode.Eink -> {
                drawn.snapTo(to)
                faded.snapTo(to)
            }
        }
    }
    val fromRight = LumenMotion.strikeOrigin(LocalLayoutDirection.current).pivotFractionX == 1f
    return graphicsLayer { alpha = 1f - (1f - LumenMotion.DONE_ALPHA) * faded.value }
        .drawWithContent {
            drawContent()
            val length = size.width * drawn.value
            if (length > 0f) {
                val y = size.height * 0.52f
                val start = if (fromRight) size.width else 0f
                val end = if (fromRight) size.width - length else length
                drawLine(color, Offset(start, y), Offset(end, y), thickness.toPx())
            }
        }
}

/** A blur of [radius] px for blur-to-sharp, or none once it is sharp. */
private fun lumenBlur(radius: Float): RenderEffect? = if (radius > 0.5f) BlurEffect(radius, radius) else null
