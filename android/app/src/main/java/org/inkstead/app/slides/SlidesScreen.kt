// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.slides

import android.annotation.SuppressLint
import android.app.Activity
import android.app.Presentation
import android.content.Context
import android.hardware.display.DisplayManager
import android.os.SystemClock
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.SecureFlagPolicy
import org.inkstead.app.design.InkDialog
import org.inkstead.app.lumen.slides.DeckOverview
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Display
import android.view.WindowManager
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.withFrameMillis
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.sp
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.LocalEink
import org.inkstead.app.lumen.library.LumenEmptyBlock
import org.inkstead.app.lumen.slides.LumenPresenter
import org.inkstead.app.lumen.slides.LumenSlideBar
import org.inkstead.app.lumen.slides.LumenSplitSheet
import org.inkstead.app.reader.ReaderButton
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.canvas.LaserTrail
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.READING_FONT_CSS
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.design.InkEdge
import org.inkstead.app.design.inkSlideIn
import org.inkstead.app.design.inkSlideOut
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.KbChip
import org.inkstead.app.knowledge.KbIconButton
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.knowledge.SlideDeck
import org.inkstead.app.knowledge.know
import org.inkstead.app.knowledge.knowledge
import org.inkstead.app.markdown.KATEX_CSS
import org.inkstead.app.markdown.ReadingRender
import org.inkstead.app.library.MarkdownEditing
import kotlin.math.abs
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.PresenterBarTokens
import org.inkstead.inkdesign.LumenMotionMode
import org.inkstead.inkdesign.lumenMotionMode
import org.inkstead.inkdesign.lumenToastRiseIn
import org.inkstead.inkdesign.lumenToastSinkOut

// Counts and slides share the exact same split, including the speaker-note safety check.
// The picker only needs the sizes, so it never renders diagrams or prepares slide images.
private suspend fun splitDecks(
    repository: InkRepository,
    path: String,
    text: String,
    modes: List<PresentationSplit>,
    protectNotes: Boolean,
    // True when the app's own choice goes before the one in the note's properties.
    chosen: Boolean,
): Map<PresentationSplit, SlideDeck> = repository.know {
    val body = if (chosen) atBreaks(text) else text
    val headings = if (PresentationSplit.H1 in modes || PresentationSplit.H2 in modes) {
        MarkdownEditing.outline(body, repository.core.markdownSpans(body))
    } else emptyList()
    val original = slides(path, body)
    modes.associateWith { mode ->
        val candidate = mode.apply(original, body, headings) { slides(path, it) }
        if (protectNotes) original.safeSplit(candidate) else candidate
    }
}

/** The deck of a note, with formulas and diagrams drawn from the render cache. */
internal suspend fun loadDeck(
    context: Context,
    repository: InkRepository,
    path: String,
    text: String?,
    split: PresentationSplit = PresentationSplit.Manual,
    protectNotes: Boolean = false,
    chosen: Boolean = false,
): SlideDeck? {
    val body = text ?: runCatching { repository.io { openNote(path).text() } }.getOrNull() ?: return null
    val deck = runCatching {
        splitDecks(repository, path, body, listOf(split), protectNotes, chosen).getValue(split)
    }.getOrNull() ?: return null
    val settings = KnowledgeSettings.forApp(context)
    val library = runCatching { repository.knowledge }.getOrNull()
    val macros = runCatching { repository.know { katexMacros() } }.getOrDefault("{}")
    val theme = SlideHtml.theme(deck.theme)
    val mermaid = org.json.JSONObject().put("background", theme.background).put("primaryTextColor", theme.text)
        .put("textColor", theme.text).put("lineColor", theme.muted).put("fontFamily", "sans-serif").toString()
    val slides = deck.slides.map { s ->
        val filled = runCatching {
            ReadingRender.fill(context, s.html, library, macros, mermaid, settings.bool(KnowledgeSettings.RENDER_MATH), settings.bool(KnowledgeSettings.RENDER_DIAGRAMS))
        }.getOrNull()
        if (filled != null) s.copy(html = filled) else s
    }
    return deck.copy(slides = slides)
}

/** Slides show on a dark stage, whatever the app's theme: their chrome takes the dark color set. */
private val SlidesDark = InkTokens.Theme.DARK.colors

/** A slide in a WebView with JavaScript and the network off; files only for the fonts. */
@SuppressLint("SetJavaScriptEnabled")
internal fun slideWebView(context: Context): WebView = WebView(context).apply {
    // Fill the given size. With the default WRAP_CONTENT height (an AndroidView) the WebView lays
    // the page out with a 0 px tall viewport, so `100vh` is 0 and the slide shows blank.
    layoutParams = android.view.ViewGroup.LayoutParams(android.view.ViewGroup.LayoutParams.MATCH_PARENT, android.view.ViewGroup.LayoutParams.MATCH_PARENT)
    settings.javaScriptEnabled = false
    settings.allowFileAccess = true
    settings.allowContentAccess = false
    settings.blockNetworkLoads = true
    isVerticalScrollBarEnabled = false
    isHorizontalScrollBarEnabled = false
    webViewClient = object : WebViewClient() {
        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean = true
    }
}

internal fun WebView.showSlide(deck: SlideDeck, index: Int, scrolling: Boolean = false) {
    val html = SlideHtml.page(deck, index, READING_FONT_CSS, if (deck.slides.getOrNull(index)?.html?.contains("class=\"math") == true) KATEX_CSS else null, scrolling = scrolling)
    if (tag != html) {
        tag = html
        isVerticalScrollBarEnabled = scrolling
        loadDataWithBaseURL("file:///android_asset/", html, "text/html", "utf-8", null)
    }
}

@Composable
internal fun SlideBox(deck: SlideDeck, index: Int, modifier: Modifier = Modifier, scrolling: Boolean = false) {
    AndroidView(
        factory = { slideWebView(it) },
        update = { it.showSlide(deck, index, scrolling) },
        modifier = modifier.aspectRatio(SlideHtml.ratio(deck.aspect)),
    )
}

// A grid of simple headings and paragraphs does not need a browser per cell. Keep the
// original renderer for everything with formatting, diagrams, tables, images or formulas.
private val simpleBlock = Regex("""<(h[1-3]|p)(?: id="[^"]*")?>([^<]*)</\1>""", RegexOption.IGNORE_CASE)

internal fun simpleSlideBlocks(html: String): List<Pair<String, String>>? {
    if (simpleBlock.replace(html, "").isNotBlank()) return null
    return simpleBlock.findAll(html).map { it.groupValues[1].lowercase() to it.groupValues[2] }
        .toList().takeIf { it.isNotEmpty() }
}

@Composable
private fun SlidePreview(deck: SlideDeck, index: Int, scrolling: Boolean) {
    val blocks = remember(deck, index) {
        simpleSlideBlocks(deck.slides[index].html)?.map { (tag, text) ->
            tag to android.text.Html.fromHtml(text, android.text.Html.FROM_HTML_MODE_COMPACT).toString()
        }
    }
    if (blocks == null || scrolling || deck.theme == "contrast") {
        SlideBox(deck, index, Modifier.fillMaxWidth(), scrolling)
        return
    }
    val theme = if (deck.theme == "dark") SlidesDark else InkTokens.Theme.PAPER.colors
    val color = theme.onSurface
    androidx.compose.runtime.CompositionLocalProvider(
        androidx.compose.ui.platform.LocalLayoutDirection provides if (deck.rtl) LayoutDirection.Rtl else LayoutDirection.Ltr,
    ) {
        BoxWithConstraints(
            Modifier.fillMaxWidth().aspectRatio(SlideHtml.ratio(deck.aspect)).background(if (deck.theme == "dark") theme.surfaceRaised else theme.page),
        ) {
            val width = maxWidth
            val em = width.value * .031f / androidx.compose.ui.platform.LocalDensity.current.fontScale
            Column(
                Modifier.fillMaxSize().padding(horizontal = width * .07f, vertical = width * .06f),
                verticalArrangement = Arrangement.spacedBy(width * .015f, if (index == 0) Alignment.CenterVertically else Alignment.Top),
            ) {
                blocks.forEach { (tag, text) ->
                    val size = em * when (tag) { "h1" -> 2.1f; "h2" -> 1.6f; "h3" -> 1.25f; else -> 1f }
                    Text(text, color = color, fontSize = size.sp, lineHeight = (size * 1.2f).sp,
                        fontFamily = if (tag == "p") FontFamily.SansSerif else FontFamily.Serif,
                        fontWeight = if (tag == "p") FontWeight.Normal else FontWeight.Bold)
                    if (tag != "p") Box(Modifier.size(width * .072f, width * .004f).background(theme.accent))
                }
            }
        }
    }
}

/** The slide on an external display (MD-20): only the slide, full screen. */
class SlidePresentation(
    context: Context,
    display: Display,
    private val scrolling: Boolean = false,
    private val secure: Boolean = false,
) : Presentation(context, display) {
    private var web: WebView? = null
    private var pending: Pair<SlideDeck, Int>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (secure) window?.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        val view = slideWebView(context)
        view.setBackgroundColor(SlidesDark.surfaceSunken.toArgb())
        setContentView(view)
        web = view
        pending?.let { (d, i) -> view.showSlide(d, i, scrolling) }
    }

    fun show(deck: SlideDeck, index: Int) {
        pending = deck to index
        web?.showSlide(deck, index, scrolling)
    }
}

/** A stroke of temporary ink and when it was finished. */
private class InkStroke(val points: List<Offset>, val endedAt: Long)

/**
 * Presenting (MD-20, LRN-11, LRN-12): the slides full screen. Tap or swipe to move (mirrored in
 * Arabic), arrow keys, Page Up and Page Down from clickers. With an external display the slide
 * goes there and this screen becomes the presenter view: next slide, notes and a timer. Notes
 * hide while the screen is being recorded (Android 15 and later). The pen draws temporary ink
 * that fades; the laser pointer leaves a red trail that fades after 1.5 seconds.
 */
@Composable
fun SlidesScreen(repository: InkRepository, path: String, onClose: () -> Unit, modifier: Modifier = Modifier) {
    if (LocalAppSettings.current?.lumen?.slides == true) {
        LumenSlides(repository, path, onClose, modifier)
        return
    }
    var split by remember(path) { mutableStateOf<PresentationSplit?>(null) }
    val selected = split
    if (selected == null) {
        InkAlertDialog(
            onDismissRequest = onClose,
            title = { Text(stringResource(R.string.md_present_split)) },
            text = {
                Column(
                    Modifier.verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                ) {
                    val choices = listOf(
                        PresentationSplit.Manual to R.string.md_present_manual,
                        PresentationSplit.H1 to R.string.md_present_h1,
                        PresentationSplit.H2 to R.string.md_present_h2,
                        PresentationSplit.Scrolling to R.string.md_present_scrolling,
                    )
                    choices.forEach { (mode, label) ->
                        InkButton(
                            stringResource(label),
                            { split = mode },
                            modifier = Modifier.fillMaxWidth().testTag("presentSplit${mode.name}"),
                            style = InkButtonStyle.Secondary,
                        )
                    }
                }
            },
            confirmButton = { InkButton(stringResource(R.string.cancel), onClose, style = InkButtonStyle.Quiet) },
        )
    } else {
        PresentationStage(repository, path, selected, onClose, modifier, chosen = true, onSplit = { split = null })
    }
}

/**
 * Lumen: the note's own choice of where slides start decides, and choosing another writes it into the note's properties.
 * A value Inkstead does not know stays in the note; the choice then holds for this presentation.
 */
@Composable
private fun LumenSlides(repository: InkRepository, path: String, onClose: () -> Unit, modifier: Modifier) {
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    var own by androidx.compose.runtime.saveable.rememberSaveable(path) { mutableStateOf<PresentationSplit?>(null) }
    var choice by remember(path) { mutableStateOf<SplitChoice?>(null) }
    var choosing by remember(path) { mutableStateOf(false) }
    var counts by remember(path) { mutableStateOf<Map<PresentationSplit, Int>?>(null) }
    suspend fun read() = withContext(Dispatchers.IO) {
        runCatching { SplitChoice.of(repository.io { openNote(path).text() }) }.getOrNull()
            ?: SplitChoice(PresentationSplit.Manual, null, saves = false, stated = false)
    }
    LaunchedEffect(repository, path) { choice = read() }
    val now = choice
    if (now == null) {
        Box(modifier.fillMaxSize().background(LocalInkColors.current.surfaceGrouped))
        return
    }
    val mode = own ?: now.selected
    androidx.compose.runtime.key(path, mode) {
        PresentationStage(repository, path, mode, onClose, modifier, chosen = own != null, onSplit = { choosing = true })
    }
    if (!choosing) return
    LaunchedEffect(now) {
        // A choice that cannot be saved is presented by the app's own split: the counts come from the same split.
        counts = now.counts?.takeIf { now.saves } ?: runCatching {
            val text = repository.io { openNote(path).text() }
            splitDecks(repository, path, text, PresentationSplit.entries, protectNotes = true, chosen = true).mapValues { it.value.slides.size }
        }.getOrNull()
    }
    LumenSplitSheet(
        mode, counts,
        note = when {
            !now.saves -> stringResource(R.string.lumen_slides_kept)
            now.stated -> stringResource(R.string.lumen_slides_saved, org.inkstead.app.lumen.math.isolatedFormula("slides: ${now.selected.saved.value}"))
            else -> stringResource(R.string.lumen_slides_saves)
        },
        onSelect = { next ->
            choosing = false
            if (next == mode) return@LumenSplitSheet
            if (!now.saves) {
                own = next
                return@LumenSplitSheet
            }
            scope.launch {
                val saved = runCatching {
                    repository.io {
                        val note = openNote(path)
                        // Read and patched in one go, against the note as it is now.
                        val change = org.inkstead.app.knowledge.KnowledgeBridge.core.slideSplitPatch(note.text(), next.saved)
                        if (change != null) {
                            note.replace(change.start, change.len, change.inserted)
                            note.save()
                        }
                        change != null
                    }
                }
                saved.onSuccess { if (it) repository.changed() else own = next }
                    .onFailure { Toast.makeText(context, R.string.toast_action_failed, Toast.LENGTH_SHORT).show() }
                choice = read()
            }
        },
        onClose = { choosing = false },
    )
}

@Composable
private fun PresentationStage(
    repository: InkRepository,
    path: String,
    split: PresentationSplit,
    onClose: () -> Unit,
    modifier: Modifier,
    chosen: Boolean,
    onSplit: () -> Unit,
) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val ink = LocalInkColors.current
    val lumen = LocalAppSettings.current?.lumen?.slides == true
    val stage = if (lumen && LocalEink.current) ink else SlidesDark
    val scope = rememberCoroutineScope()
    val settings = remember { KnowledgeSettings.forApp(context) }
    var deck by remember(path) { mutableStateOf<SlideDeck?>(null) }
    var failed by remember { mutableStateOf(false) }
    var index by remember { mutableIntStateOf(0) }
    var chrome by remember { mutableStateOf(true) }
    var penOn by remember { mutableStateOf(false) }
    var laserOn by remember { mutableStateOf(false) }
    val laser = remember { LaserTrail() }
    var fadingLaser by remember { mutableStateOf(false) }
    var laserFrame by remember { mutableLongStateOf(0L) }
    var showNotes by remember { mutableStateOf(true) }
    var recorded by remember { mutableStateOf(false) }
    val strokes = remember { mutableStateListOf<InkStroke>() }
    var current by remember { mutableStateOf<List<Offset>>(emptyList()) }
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    val started = remember { System.currentTimeMillis() }
    val focus = remember { FocusRequester() }
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val fade = settings.int(KnowledgeSettings.SLIDES_INK_FADE).coerceAtLeast(1) * 1000L
    val scrolling = split == PresentationSplit.Scrolling

    var overview by remember { mutableStateOf(lumen) }
    var startedTalk by remember { mutableStateOf(false) }
    var picker by remember { mutableStateOf(false) }
    var route by remember { mutableStateOf(SlideRoute()) }
    var screens by remember { mutableStateOf(emptyMap<Int, String>()) }
    var clock by remember { mutableStateOf(TalkClock()) }
    var exporting by remember { mutableStateOf<Int?>(null) }
    val local = LocalView.current.display?.displayId == Display.DEFAULT_DISPLAY

    LaunchedEffect(path, split) {
        val d = loadDeck(context, repository, path, null, split, protectNotes = lumen, chosen = chosen)
        withContext(Dispatchers.Main.immediate) {
            if (d == null || d.slides.isEmpty()) failed = true else deck = d
        }
    }
    LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }
    // The clock for the timer and the ink fade.
    LaunchedEffect(Unit) {
        while (true) {
            delay(250)
            now = System.currentTimeMillis()
            strokes.removeAll { now - it.endedAt > fade }
        }
    }
    LaunchedEffect(index) { strokes.clear() }
    // An idle pointer has no trail to fade and should not request frames.
    LaunchedEffect(laserOn, fadingLaser) {
        if (!laserOn) {
            laser.clear()
            fadingLaser = false
        } else if (fadingLaser) {
            do {
                withFrameMillis { laserFrame = System.currentTimeMillis() }
            } while (!laser.isEmpty(laserFrame))
            fadingLaser = false
        }
    }

    // Lumen routes only to the selected display. Classic keeps automatic attachment.
    // Follows the app lock (UI-26): dismissed while locked and never attached until unlocked.
    val presentation = remember { mutableStateOf<SlidePresentation?>(null) }
    val preference = settings[KnowledgeSettings.PRESENT_ON_EXTERNAL]
    val external = preference != "never"
    var automatic by remember { mutableStateOf(preference == "always") }
    val appLock = remember(context) { org.inkstead.app.encryption.AppLockController.of(context) }
    val appLocked = org.inkstead.app.design.LocalAppLocked.current
    val showExternal = org.inkstead.app.encryption.AppLockGuards.canShowExternalDisplay(external, appLocked)
    val secureExternal = appLock.hidesInAppSwitcher
    LaunchedEffect(automatic, screens, startedTalk, showExternal) {
        if (lumen && automatic && startedTalk && showExternal && screens.size == 1) {
            automatic = false
            route = SlideRoute(screens.keys.single(), presenter = local)
        }
    }
    DisposableEffect(showExternal, secureExternal, route.audience, lumen) {
        val displays = context.getSystemService(DisplayManager::class.java)
        fun attach() {
            val available = displays?.getDisplays(DisplayManager.DISPLAY_CATEGORY_PRESENTATION).orEmpty()
            if (lumen) {
                screens = available.associate { it.displayId to it.name }
                if (route.audience != null) route = route.refreshed(screens.keys)
            }
            if (!showExternal || presentation.value != null) return
            val display = available.firstOrNull { !lumen || it.displayId == route.audience } ?: return
            val p = runCatching { SlidePresentation(context, display, scrolling = scrolling, secure = secureExternal).also { it.show() } }.getOrNull()
            if (lumen && p == null) {
                route = SlideRoute()
                Toast.makeText(context, R.string.deck_unavailable, Toast.LENGTH_SHORT).show()
            }
            if (lumen) p?.setOnDismissListener {
                if (presentation.value === p) {
                    presentation.value = null
                    route = SlideRoute()
                }
            }
            presentation.value = p
        }
        val listener = object : DisplayManager.DisplayListener {
            override fun onDisplayAdded(displayId: Int) {
                if (lumen) route = route.copy(presenter = false)
                attach()
            }
            override fun onDisplayRemoved(displayId: Int) {
                if (lumen) {
                    screens = screens - displayId
                    route = route.refreshed(screens.keys)
                }
                val p = presentation.value ?: return
                if (p.display.displayId == displayId) {
                    runCatching { p.dismiss() }
                    presentation.value = null
                }
            }
            override fun onDisplayChanged(displayId: Int) { if (lumen) attach() }
        }
        if (showExternal || lumen) {
            attach()
            displays?.registerDisplayListener(listener, Handler(Looper.getMainLooper()))
        }
        onDispose {
            displays?.unregisterDisplayListener(listener)
            presentation.value?.let { runCatching { it.dismiss() } }
            presentation.value = null
        }
    }
    val audience = remember(deck) { deck?.audienceDeck() }
    LaunchedEffect(audience, index, presentation.value) {
        val d = audience ?: return@LaunchedEffect
        presentation.value?.show(d, index)
    }
    // Screen recording (Android 15 and later): the notes stay private.
    DisposableEffect(Unit) {
        val activity = context as? Activity
        var remove: (() -> Unit)? = null
        if (activity != null && Build.VERSION.SDK_INT >= 35) {
            runCatching {
                val wm = activity.getSystemService(WindowManager::class.java)
                val callback = java.util.function.Consumer<Int> { state -> recorded = state == WindowManager.SCREEN_RECORDING_STATE_VISIBLE }
                val state = wm.addScreenRecordingCallback(context.mainExecutor, callback)
                recorded = state == WindowManager.SCREEN_RECORDING_STATE_VISIBLE
                remove = { wm.removeScreenRecordingCallback(callback) }
            }
        }
        // Keep the screen on while presenting.
        activity?.window?.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        onDispose {
            remove?.invoke()
            activity?.window?.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }

    val d = deck
    val count = d?.slides?.size ?: 0
    fun go(step: Int) {
        if (count == 0) return
        index = (index + step).coerceIn(0, count - 1)
    }
    // In a right-to-left deck, "next" is to the left.
    val deckRtl = d?.rtl ?: rtl

    // Read the same tick as ink, while measuring elapsed time independently.
    val elapsed = remember(now, clock) { clock.elapsed(SystemClock.elapsedRealtime()) }
    val privateScreen = local && screens.keys.all { it == route.audience }
    val presenter = lumen && route.privateView(privateScreen, presentation.value?.display?.displayId, appLocked)
    val exportSlides: () -> Unit = {
        if (d != null && exporting == null) scope.launch {
            exporting = 0
            try { SlidesPdf.share(context, path, d, scrolling) { exporting = it } }
            finally { exporting = null }
        }
    }
    val controls: @Composable () -> Unit = {
        ReaderButton(R.drawable.ic_kb_present, R.string.deck_screen, tag = "slideScreen") { picker = true }
        ReaderButton(R.drawable.ic_grid, R.string.deck_overview, tag = "slideGrid") { overview = true }
        if (clock.since == null) {
            ReaderButton(R.drawable.ic_play, R.string.deck_resume) { clock = clock.toggle(SystemClock.elapsedRealtime()) }
        } else {
            ReaderButton(R.drawable.ic_pause, R.string.deck_pause) { clock = clock.toggle(SystemClock.elapsedRealtime()) }
        }
        InkButton(stringResource(R.string.deck_reset), { clock = clock.reset(SystemClock.elapsedRealtime()) }, style = InkButtonStyle.Quiet)
        ReaderButton(R.drawable.ic_kb_export, R.string.kb_export_slides, enabled = exporting == null && d != null) { exportSlides() }
    }
    BackHandler(onBack = onClose)
    val keys = Modifier.onPreviewKeyEvent { e ->
        if (overview) return@onPreviewKeyEvent false
        if (e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
        if (scrolling && e.key != Key.Escape) return@onPreviewKeyEvent false
        when (e.key) {
            Key.DirectionRight -> { go(if (deckRtl) -1 else 1); true }
            Key.DirectionLeft -> { go(if (deckRtl) 1 else -1); true }
            Key.PageDown, Key.Spacebar, Key.DirectionDown, Key.Enter -> { go(1); true }
            Key.PageUp, Key.DirectionUp, Key.Backspace -> { go(-1); true }
            Key.MoveHome -> { index = 0; true }
            Key.MoveEnd -> { index = (count - 1).coerceAtLeast(0); true }
            Key.Escape -> { onClose(); true }
            else -> false
        }
    }
    Box(
        modifier.fillMaxSize().background(stage.surfaceSunken)
            .focusRequester(focus).focusable().then(keys).testTag("slides"),
    ) {
        when {
            failed && lumen -> LumenEmptyBlock(
                stringResource(R.string.kb_no_slides),
                modifier = Modifier.background(ink.surface).safeDrawingPadding(),
                icon = R.drawable.ic_kb_present,
                body = stringResource(R.string.kb_no_slides_body),
                primary = stringResource(R.string.lumen_slides_back) to onClose,
                primaryIcon = null,
            )
            failed -> Column(Modifier.align(Alignment.Center).padding(Spacing.s6), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(stringResource(R.string.kb_no_slides), color = SlidesDark.onSurface, style = MaterialTheme.typography.titleMedium)
                Text(stringResource(R.string.kb_no_slides_body), color = SlidesDark.onSurfaceMuted, style = MaterialTheme.typography.bodyMedium)
                KbChip(stringResource(R.string.close), selected = true, onClick = onClose)
            }
            d == null -> Unit
            overview -> {
                val tips = remember(context) { context.getSharedPreferences("slide_tips", Context.MODE_PRIVATE) }
                var showTip by remember { mutableStateOf(!tips.getBoolean("source_dismissed", false)) }
                DeckOverview(
                    d, path.substringAfterLast('/').substringBeforeLast('.'), split, index, onClose, onSplit,
                    showTip = showTip,
                    onDismissTip = {
                        showTip = false
                        tips.edit().putBoolean("source_dismissed", true).apply()
                    },
                    onExport = exportSlides.takeIf { exporting == null },
                    onPresent = { at ->
                        index = at
                        if (!startedTalk) clock = TalkClock(SystemClock.elapsedRealtime())
                        startedTalk = true
                        overview = false
                        chrome = true
                    },
                ) { at -> SlidePreview(d, at, scrolling) }
            }
            presenter -> InkDialog(onClose, DialogProperties(
                securePolicy = SecureFlagPolicy.SecureOn, usePlatformDefaultWidth = false,
            )) {
                CompositionLocalProvider(LocalInkColors provides stage) {
                    val presenterFocus = remember { FocusRequester() }
                    LaunchedEffect(Unit) { presenterFocus.requestFocus() }
                    Box(Modifier.focusRequester(presenterFocus).focusable().then(keys)) {
                        LumenPresenter(
                            index, count, deckRtl, elapsed,
                            controls = { controls() },
                            notes = when {
                                recorded -> stringResource(R.string.kb_notes_hidden_recording)
                                !showNotes -> ""
                                else -> d.slides[index].notes.ifBlank { stringResource(R.string.kb_no_notes) }
                            },
                            onStep = ::go,
                            onClose = onClose,
                        ) { at, size -> SlideBox(d, at, size, scrolling) }
                    }
                }
            }
            !lumen && presentation.value != null -> PresenterView(
                deck = d,
                index = index,
                elapsedMs = now - started,
                notesVisible = showNotes && !recorded,
                recorded = recorded,
                scrolling = scrolling,
                onStep = ::go,
                onClose = onClose,
            )
            else -> BoxWithConstraints(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                Box(
                    Modifier
                        .then(
                            if (scrolling) {
                                Modifier.fillMaxSize().safeDrawingPadding().padding(bottom = Spacing.s12)
                            } else {
                                val widthLimited = maxWidth / maxHeight <= SlideHtml.ratio(d.aspect)
                                (if (widthLimited) Modifier.fillMaxWidth() else Modifier.fillMaxHeight()).aspectRatio(SlideHtml.ratio(d.aspect))
                            },
                        )
                        .semantics {
                            contentDescription = uiResources.getString(R.string.kb_slide_of, index + 1, count)
                            liveRegion = LiveRegionMode.Polite
                        },
                ) {
                    SlideBox(d, index, Modifier.fillMaxSize(), scrolling)
                    // Taps, swipes and the pen, over the slide.
                    Canvas(
                        Modifier
                            .fillMaxSize()
                            .then(if (scrolling && !penOn && !laserOn) Modifier else Modifier
                            .pointerInput(penOn, laserOn, deckRtl, count) {
                                if (laserOn) {
                                    detectDragGestures(
                                        onDragStart = { laser.add(it.x, it.y, System.currentTimeMillis()); fadingLaser = true },
                                        onDrag = { change, _ -> laser.add(change.position.x, change.position.y, System.currentTimeMillis()); fadingLaser = true },
                                        onDragEnd = { laser.lift(System.currentTimeMillis()) },
                                        onDragCancel = { laser.lift(System.currentTimeMillis()) },
                                    )
                                } else if (penOn) {
                                    detectDragGestures(
                                        onDragStart = { current = listOf(it) },
                                        onDrag = { change, _ -> current = current + change.position },
                                        onDragEnd = {
                                            strokes += InkStroke(current, System.currentTimeMillis())
                                            current = emptyList()
                                        },
                                    )
                                } else {
                                    var total = 0f
                                    detectHorizontalDragGestures(
                                        onDragStart = { total = 0f },
                                        onHorizontalDrag = { _, amount -> total += amount },
                                        onDragEnd = {
                                            if (abs(total) > 60f) {
                                                val forward = if (deckRtl) total > 0 else total < 0
                                                go(if (forward) 1 else -1)
                                            }
                                        },
                                    )
                                }
                            }
                            .pointerInput(penOn, laserOn, deckRtl, count) {
                                if (!penOn && !laserOn) {
                                    detectTapGestures { pos ->
                                        val third = size.width / 3f
                                        when {
                                            pos.x > 2 * third -> go(if (deckRtl) -1 else 1)
                                            pos.x < third -> go(if (deckRtl) 1 else -1)
                                            else -> chrome = !chrome
                                        }
                                    }
                                }
                            }),
                    ) {
                        val penColor = InkTokens.Ink.inkRed
                        fun draw(points: List<Offset>, alpha: Float) {
                            if (points.size < 2) return
                            val p = Path().apply {
                                moveTo(points[0].x, points[0].y)
                                points.drop(1).forEach { lineTo(it.x, it.y) }
                            }
                            drawPath(p, penColor, alpha = alpha, style = Stroke(width = 5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
                        }
                        strokes.forEach { s -> draw(s.points, (1f - (now - s.endedAt).toFloat() / fade).coerceIn(0f, 1f)) }
                        draw(current, 1f)
                        if (laserOn) {
                            val frame = laserFrame
                            val dots = laser.visible(if (frame == 0L) System.currentTimeMillis() else frame)
                            val width = 4.dp.toPx()
                            dots.zipWithNext().forEach { (a, b) ->
                                if (!a.first.x.isNaN() && !b.first.x.isNaN()) {
                                    drawLine(penColor, Offset(a.first.x, a.first.y), Offset(b.first.x, b.first.y), strokeWidth = width, cap = StrokeCap.Round, alpha = b.second * 0.8f)
                                }
                            }
                            val last = dots.lastOrNull()?.first
                            if (last != null && !last.x.isNaN()) {
                                val at = Offset(last.x, last.y)
                                drawCircle(penColor, radius = 12.dp.toPx(), center = at, alpha = 0.3f)
                                drawCircle(penColor, radius = 5.dp.toPx(), center = at)
                            }
                        }
                    }
                }
                val reduced = lumen && lumenMotionMode() != LumenMotionMode.Full
                AnimatedVisibility(
                    chrome, modifier = Modifier.align(Alignment.BottomCenter),
                    enter = if (reduced) lumenToastRiseIn() else inkSlideIn(InkEdge.Bottom),
                    exit = if (reduced) lumenToastSinkOut() else inkSlideOut(InkEdge.Bottom),
                ) {
                    if (lumen) {
                        CompositionLocalProvider(LocalInkColors provides stage) {
                            LumenSlideBar(index, count, deckRtl, ::go, onClose) {
                                ReaderButton(R.drawable.ic_laser, R.string.cv_tool_laser, pressed = laserOn, tag = "slidesLaser") {
                                    laserOn = !laserOn
                                    if (laserOn) penOn = false
                                }
                                ReaderButton(R.drawable.ic_kb_pen, R.string.kb_slides_pen, pressed = penOn, tag = "slidesPen") {
                                    penOn = !penOn
                                    if (penOn) laserOn = false
                                }
                                controls()
                                Text(org.inkstead.app.lumen.slides.slideTime(elapsed), Modifier.testTag("stageTimer"), color = stage.onSurface)
                            }
                        }
                    } else CompositionLocalProvider(LocalInkColors provides SlidesDark) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                        modifier = Modifier
                            .safeDrawingPadding()
                            .padding(Spacing.s3)
                            .background(PresenterBarTokens.bar(SlidesDark), androidx.compose.foundation.shape.RoundedCornerShape(InkTokens.Radius.full))
                            .border(1.dp, PresenterBarTokens.edge(SlidesDark), androidx.compose.foundation.shape.RoundedCornerShape(InkTokens.Radius.full))
                            .padding(horizontal = Spacing.s2),
                    ) {
                        KbIconButton(R.drawable.ic_close, stringResource(R.string.close), tag = "slidesClose", onClick = onClose)
                        KbIconButton(R.drawable.ic_chevron_left, stringResource(R.string.kb_previous)) { go(if (rtl == deckRtl) -1 else 1) }
                        Text("${index + 1} / $count", color = PresenterBarTokens.number(SlidesDark), style = MaterialTheme.typography.labelLarge, modifier = Modifier.testTag("slideCounter"))
                        KbIconButton(R.drawable.ic_chevron_right, stringResource(R.string.kb_next)) { go(if (rtl == deckRtl) 1 else -1) }
                        KbIconButton(R.drawable.ic_kb_pen, stringResource(R.string.kb_slides_pen), pressed = penOn, tag = "slidesPen") {
                            penOn = !penOn
                            if (penOn) laserOn = false
                        }
                        KbIconButton(R.drawable.ic_laser, stringResource(R.string.cv_tool_laser), pressed = laserOn, tag = "slidesLaser") {
                            laserOn = !laserOn
                            if (laserOn) penOn = false
                        }
                        KbIconButton(R.drawable.ic_kb_export, stringResource(R.string.kb_export_slides)) {
                            scope.launch { SlidesPdf.share(context, path, d, scrolling) }
                        }
                    }
                    }
                }
            }
        }
    }
    if (picker) InkAlertDialog(
        onDismissRequest = { picker = false },
        title = { Text(stringResource(R.string.deck_screen)) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                InkButton(stringResource(R.string.deck_here), {
                    automatic = false
                    route = SlideRoute()
                    picker = false
                }, style = InkButtonStyle.Secondary)
                if (privateScreen) InkButton(stringResource(if (presenter) R.string.deck_slide else R.string.deck_presenter), {
                    automatic = false
                    route = route.copy(presenter = !presenter)
                    picker = false
                }, Modifier.testTag("togglePresenter"), style = InkButtonStyle.Secondary)
                if (showExternal) screens.forEach { (id, name) ->
                    InkButton(name, {
                        automatic = false
                        route = SlideRoute(id, presenter = local)
                        picker = false
                    }, style = if (route.audience == id) InkButtonStyle.Primary else InkButtonStyle.Secondary)
                }
            }
        },
        confirmButton = { InkButton(stringResource(R.string.close), { picker = false }) },
    )
    exporting?.let { page ->
        InkAlertDialog({}, confirmButton = {}, text = {
            Text(stringResource(if (page < count) R.string.deck_pages else R.string.deck_writing, page, count))
        })
    }

}

/** On the device while the slide shows on the external display: next slide, notes, timer. */
@Composable
private fun PresenterView(
    deck: SlideDeck,
    index: Int,
    elapsedMs: Long,
    notesVisible: Boolean,
    recorded: Boolean,
    scrolling: Boolean,
    onStep: (Int) -> Unit,
    onClose: () -> Unit,
) {
    val count = deck.slides.size
    CompositionLocalProvider(LocalInkColors provides SlidesDark) {
    Column(
        Modifier
            .fillMaxSize()
            .background(SlidesDark.surface)
            .safeDrawingPadding()
            .padding(Spacing.s4)
            .testTag("presenterView"),
        verticalArrangement = Arrangement.spacedBy(Spacing.s3),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            val minutes = elapsedMs / 60_000
            val seconds = (elapsedMs / 1000) % 60
            Text("%d:%02d".format(minutes, seconds), color = PresenterBarTokens.time(SlidesDark), style = MaterialTheme.typography.headlineSmall, modifier = Modifier.testTag("presenterTimer"))
            Text("${index + 1} / $count", color = PresenterBarTokens.number(SlidesDark), style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
            KbIconButton(R.drawable.ic_chevron_left, stringResource(R.string.kb_previous)) { onStep(-1) }
            KbIconButton(R.drawable.ic_chevron_right, stringResource(R.string.kb_next)) { onStep(1) }
            KbIconButton(R.drawable.ic_close, stringResource(R.string.close), onClick = onClose)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s4), modifier = Modifier.weight(1f)) {
            Column(Modifier.weight(1.4f), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                Text(stringResource(R.string.kb_current_slide), color = SlidesDark.onSurfaceMuted, style = MaterialTheme.typography.labelLarge)
                SlideBox(deck, index, Modifier.fillMaxWidth(), scrolling)
                if (index + 1 < count) {
                    Text(stringResource(R.string.kb_next_slide), color = SlidesDark.onSurfaceMuted, style = MaterialTheme.typography.labelLarge)
                    SlideBox(deck, index + 1, Modifier.width(260.dp))
                }
            }
            Column(Modifier.weight(1f).fillMaxHeight().verticalScroll(rememberScrollState())) {
                Text(stringResource(R.string.kb_speaker_notes), color = SlidesDark.onSurfaceMuted, style = MaterialTheme.typography.labelLarge)
                val notes = deck.slides.getOrNull(index)?.notes.orEmpty()
                Text(
                    when {
                        recorded -> stringResource(R.string.kb_notes_hidden_recording)
                        !notesVisible -> ""
                        notes.isBlank() -> stringResource(R.string.kb_no_notes)
                        else -> notes
                    },
                    color = SlidesDark.onSurface,
                    style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont),
                    modifier = Modifier.padding(top = Spacing.s2).testTag("speakerNotes"),
                )
            }
        }
    }
    }
}

/** Slides as a PDF, one slide a page (MD-20), shared from the app cache. */
object SlidesPdf {
    suspend fun export(context: Context, repository: InkRepository, path: String, text: String?) {
        val deck = loadDeck(context, repository, path, text)
        if (deck == null || deck.slides.isEmpty()) {
            Toast.makeText(context, R.string.kb_no_slides, Toast.LENGTH_SHORT).show()
            return
        }
        share(context, path, deck)
    }

    internal suspend fun share(context: Context, path: String, deck: SlideDeck, scrolling: Boolean = false, progress: ((Int) -> Unit)? = null) {
        val name = path.substringAfterLast('/').removeSuffix(".md") + ".pdf"
        val out = org.inkstead.app.markdown.exportFile(context, name)
        val ok = withContext(Dispatchers.Main) { SlidesPrinter.print(context, deck, out, scrolling, progress) }
        if (!ok) {
            Toast.makeText(context, R.string.kb_export_failed, Toast.LENGTH_SHORT).show()
            return
        }
        org.inkstead.app.markdown.shareFile(context, out, "application/pdf")
    }
}

