// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import androidx.compose.ui.geometry.CornerRadius
import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Toast
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.rememberTransformableState
import androidx.compose.foundation.gestures.transformable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.FileProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.BlockSegments
import org.inkstead.app.knowledge.CalloutType
import org.inkstead.app.knowledge.Callouts
import org.inkstead.app.knowledge.InkBlockRef
import org.inkstead.app.knowledge.KnowledgeBridge
import org.inkstead.app.knowledge.KnowledgeLibrary
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.knowledge.MdBlock
import org.inkstead.app.knowledge.MdBlockKind
import org.inkstead.app.knowledge.StubSlides
import org.inkstead.app.knowledge.knowledge
import org.inkstead.app.library.MdSpan
import java.io.File
import org.inkstead.inkdesign.InkIconButton

/** What the rich blocks of one note need from the editor around them. */
class BlockEnv(
    val repository: InkRepository,
    val notePath: String,
    val dark: Boolean,
    val settings: KnowledgeSettings,
    val calloutTypes: List<CalloutType> = Callouts.defaults,
    /** KaTeX macros as a JSON object. */
    val macros: String = "{}",
    /** Handwriting blocks in the note, by the start of their embed line. */
    val inkBlocks: Map<Int, InkBlockRef> = emptyMap(),
    val noteRtl: Boolean = false,
    val onOpenPath: (String) -> Unit = {},
) {
    val library: KnowledgeLibrary? get() = runCatching { repository.knowledge }.getOrNull()
}

val LocalBlockEnv = staticCompositionLocalOf<BlockEnv?> { null }

/** The theme part of a render cache key. */
private fun themeKey(dark: Boolean, extra: String = "") = (if (dark) "dark" else "light") + extra

/**
 * One drawn block. [text] is the whole note, so offsets in [block] apply. [onEdit] puts the
 * cursor into the block's source (a tap does that); read-only views pass null.
 */
@Composable
fun BlockView(block: MdBlock, text: String, onEdit: (() -> Unit)?, modifier: Modifier = Modifier) {
    val content = text.substring(block.contentStart.coerceIn(0, text.length), block.contentEnd.coerceIn(block.contentStart.coerceIn(0, text.length), text.length))
    val tap = if (onEdit != null) Modifier.clickable(role = Role.Button, onClick = onEdit) else Modifier
    when (block.kind) {
        MdBlockKind.Math -> MathView(content, display = true, modifier = modifier.then(tap))
        MdBlockKind.Mermaid -> MermaidView(content, modifier = modifier, onEdit = onEdit)
        MdBlockKind.Code -> CodeView(block.info, content.trimEnd('\n'), modifier = modifier.then(tap))
        MdBlockKind.Dataview -> Column(modifier.then(tap)) {
            CodeView(block.info, content.trimEnd('\n'))
            Text(
                stringResource(R.string.kb_dataview_hint),
                style = MaterialTheme.typography.bodySmall,
                color = LocalInkColors.current.onSurfaceMuted,
                modifier = Modifier.padding(top = Spacing.s1),
            )
        }
        MdBlockKind.Callout -> CalloutView(block, text, onEdit, modifier)
        MdBlockKind.Columns -> ColumnsView(block, text, modifier.then(tap))
        MdBlockKind.Div -> DivView(block, text, modifier.then(tap))
        MdBlockKind.Base -> {
            val env = LocalBlockEnv.current
            if (env != null) {
                org.inkstead.app.knowledge.BaseEmbed(env.repository, "${env.notePath}#${org.inkstead.app.knowledge.BlockSegments.baseOrdinal(text, block.start)}", onOpen = env.onOpenPath, onEditSource = onEdit, modifier = modifier)
            } else {
                CodeView("yaml", content, modifier = modifier.then(tap))
            }
        }
        MdBlockKind.InkBlock -> {
            val env = LocalBlockEnv.current
            val ref = env?.inkBlocks?.get(block.start)
            if (env != null && ref != null) InkBlockView(env, ref, modifier) else CodeView("", text.substring(block.start, block.end), modifier = modifier.then(tap))
        }
        // The live view draws the front matter itself, as the note's chip line.
        MdBlockKind.Properties -> CodeView("yaml", content, modifier = modifier.then(tap))
    }
}

// Math (MD-13)

/** The KaTeX CSS and fonts inside the render service's assets. */
internal const val KATEX_CSS = RenderService.ASSET_BASE + "vendor/katex/katex.min.css"

internal fun cssColor(c: Color): String = String.format("#%06X", c.toArgb() and 0xFFFFFF)

/** A formula from the cache (or rendered now), drawn without JavaScript. */
@Composable
fun MathView(source: String, display: Boolean, modifier: Modifier = Modifier) {
    val env = LocalBlockEnv.current
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val dark = env?.dark ?: false
    val enabled = env?.settings?.bool(KnowledgeSettings.RENDER_MATH) ?: true
    val fontPx = InkTokens.TypeSize.mdBody.value
    val macros = env?.macros ?: "{}"
    val key = RenderCache.key("math", "$display|$source", fontPx, themeKey(dark, macros))
    var result by remember(key) { mutableStateOf(RenderCache.peek(key)) }
    var lastGood by remember { mutableStateOf<RenderResult?>(null) }
    LaunchedEffect(key, enabled) {
        if (!enabled || result != null || source.isBlank()) return@LaunchedEffect
        result = renderCached(context, env?.library, key) { it.math(source, display, macros, fontPx) }
    }
    val r = result
    if (r?.ok == true) lastGood = r
    val shown = if (enabled) lastGood else null
    Column(modifier.fillMaxWidth().semantics(mergeDescendants = true) { contentDescription = source }) {
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
            if (shown?.html != null) {
                val height = (shown.height + 12f).coerceAtLeast(24f)
                HtmlBox(
                    html = """<link rel="stylesheet" href="$KATEX_CSS"><style>body{margin:0;padding:6px 0;color:${cssColor(ink.onSurface)};
                        |font-size:${fontPx}px;text-align:${if (display) "center" else "left"};overflow-x:auto}</style>${shown.html}""".trimMargin(),
                    modifier = Modifier.fillMaxWidth().height(height.dp).graphicsLayer { alpha = if (r?.ok == false) 0.5f else 1f },
                )
            } else {
                Text(
                    source.trim(),
                    style = TextStyle(fontFamily = FontFamily.Monospace, fontSize = InkTokens.TypeSize.code),
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.fillMaxWidth().background(ink.surfaceSunken, RoundedCornerShape(InkTokens.Radius.s)).padding(Spacing.s3),
                )
            }
        }
        if (r != null && !r.ok && r.error != "unavailable") {
            Text(
                stringResource(R.string.kb_formula_error, r.error ?: ""),
                style = MaterialTheme.typography.bodySmall,
                color = ink.danger,
            )
        }
    }
}

/** Looks in the cache, then asks the render service and caches the answer. */
private suspend fun renderCached(
    context: Context,
    library: KnowledgeLibrary?,
    key: String,
    render: suspend (RenderService) -> RenderResult,
): RenderResult {
    withContext(Dispatchers.IO) { RenderCache.get(library, key) }?.let { return it }
    val service = RenderService.get(context)
    withContext(Dispatchers.Main) { RenderService.activityOf(context)?.let { service.attach(it) } }
    val result = render(service)
    withContext(Dispatchers.IO) { RenderCache.put(library, key, result) }
    return result
}

/** Static HTML (cached KaTeX output or an SVG) in a WebView with JavaScript and links off. */
@SuppressLint("SetJavaScriptEnabled")
@Composable
fun HtmlBox(html: String, modifier: Modifier = Modifier) {
    AndroidView(
        factory = { ctx ->
            WebView(ctx).apply {
                settings.javaScriptEnabled = false
                settings.allowFileAccess = false
                settings.blockNetworkLoads = true
                isVerticalScrollBarEnabled = false
                isHorizontalScrollBarEnabled = false
                setBackgroundColor(android.graphics.Color.TRANSPARENT) // ink-content: the web view is see-through so the note's page shows behind it
                webViewClient = object : WebViewClient() {
                    override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean = true
                }
            }
        },
        update = { view ->
            if (view.tag != html) {
                view.tag = html
                view.loadDataWithBaseURL(RenderService.ASSET_BASE, "<!doctype html><html><head><meta charset=\"utf-8\"></head><body>$html</body></html>", "text/html", "utf-8", null)
            }
        },
        modifier = modifier.clipToBounds(),
    )
}

// Mermaid (MD-14)

/** Mermaid's theme variables from the app's tokens (MD-14 step 4). */
@Composable
internal fun mermaidTheme(): String {
    val ink = LocalInkColors.current
    return org.json.JSONObject().apply {
        put("background", cssColor(ink.surface))
        put("primaryColor", cssColor(ink.accentContainer))
        put("primaryTextColor", cssColor(ink.onSurface))
        put("primaryBorderColor", cssColor(ink.accent))
        put("secondaryColor", cssColor(ink.surfaceRaised))
        put("tertiaryColor", cssColor(ink.surfaceSunken))
        put("lineColor", cssColor(ink.onSurfaceMuted))
        put("textColor", cssColor(ink.onSurface))
        put("mainBkg", cssColor(ink.accentContainer))
        put("nodeBorder", cssColor(ink.accent))
        put("fontFamily", "sans-serif")
    }.toString()
}

private val viewBox = Regex("viewBox=\"\\s*([-\\d.]+)[\\s,]+([-\\d.]+)[\\s,]+([\\d.]+)[\\s,]+([\\d.]+)\\s*\"")

/** Width over height of an SVG, from its viewBox; 4:3 when unknown. */
internal fun svgAspect(svg: String): Float =
    viewBox.find(svg)?.let { m ->
        val w = m.groupValues[3].toFloatOrNull() ?: 0f
        val h = m.groupValues[4].toFloatOrNull() ?: 0f
        if (w > 0f && h > 0f) w / h else null
    } ?: (4f / 3f)

/** The diagram's own title for screen readers, else its type (MD-14 edge cases). */
internal fun mermaidLabel(source: String): Pair<String?, String> {
    val title = Regex("(?m)^\\s*(?:accTitle\\s*:|title\\s)\\s*(.+)$").find(source)?.groupValues?.get(1)?.trim()
    val type = source.lineSequence().map { it.trim() }.firstOrNull { it.isNotEmpty() && !it.startsWith("%%") && !it.startsWith("---") }
        ?.substringBefore(' ').orEmpty()
    return title to type
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun MermaidView(source: String, modifier: Modifier = Modifier, onEdit: (() -> Unit)? = null) {
    val env = LocalBlockEnv.current
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val density = LocalDensity.current.density
    val dark = env?.dark ?: false
    val enabled = env?.settings?.bool(KnowledgeSettings.RENDER_DIAGRAMS) ?: true
    val theme = mermaidTheme()
    val key = RenderCache.key("mermaid", source, 0f, themeKey(dark, theme))
    var result by remember(key) { mutableStateOf(RenderCache.peek(key)) }
    var lastGood by remember { mutableStateOf<RenderResult?>(null) }
    var bitmap by remember { mutableStateOf<ImageBitmap?>(null) }
    var menu by remember { mutableStateOf(false) }
    var fullScreen by remember { mutableStateOf(false) }
    LaunchedEffect(key, enabled) {
        if (!enabled || result != null || source.isBlank()) return@LaunchedEffect
        result = renderCached(context, env?.library, key) { it.mermaid(source, theme) }
    }
    val r = result
    if (r?.ok == true) lastGood = r
    val svg = if (enabled) lastGood?.svg else null
    LaunchedEffect(svg) {
        bitmap = svg?.let { s ->
            withContext(Dispatchers.Default) {
                runCatching {
                    val png = KnowledgeBridge.core.svgToPng(s, density.coerceAtMost(3f))
                    if (png.isEmpty()) null else BitmapFactory.decodeByteArray(png, 0, png.size)?.asImageBitmap()
                }.getOrNull()
            }
        }
    }
    val (title, type) = remember(source) { mermaidLabel(source) }
    val label = title ?: if (type.isNotEmpty()) stringResource(R.string.kb_diagram_type, type) else stringResource(R.string.kb_diagram)
    Column(modifier.fillMaxWidth()) {
        Box(
            Modifier
                .fillMaxWidth()
                .semantics(mergeDescendants = true) { contentDescription = label }
                .combinedClickable(
                    onClick = { onEdit?.invoke() },
                    onDoubleClick = { if (svg != null) fullScreen = true },
                    onLongClick = { if (svg != null) menu = true },
                ),
        ) {
            when {
                svg != null -> DiagramImage(svg, bitmap, Modifier.fillMaxWidth().graphicsLayer { alpha = if (r?.ok == false) 0.45f else 1f })
                else -> Text(
                    source.trim(),
                    style = TextStyle(fontFamily = FontFamily.Monospace, fontSize = InkTokens.TypeSize.code),
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.fillMaxWidth().background(ink.surfaceSunken, RoundedCornerShape(InkTokens.Radius.s)).padding(Spacing.s3),
                )
            }
            InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.kb_export_svg)) },
                    onClick = {
                        menu = false
                        svg?.let { shareText(context, it, "diagram.svg", "image/svg+xml") }
                    },
                )
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.kb_export_png)) },
                    onClick = {
                        menu = false
                        svg?.let { s ->
                            val png = runCatching { KnowledgeBridge.core.svgToPng(s, 2f) }.getOrDefault(ByteArray(0))
                            if (png.isNotEmpty()) shareBytes(context, png, "diagram.png", "image/png")
                        }
                    },
                )
                DropdownMenuItem(text = { Text(stringResource(R.string.kb_diagram_full_screen)) }, onClick = { menu = false; fullScreen = true })
            }
        }
        if (r != null && !r.ok && r.error != "unavailable") {
            Text(
                if (r === RenderResult.TooLarge || r.error == "timeout") stringResource(R.string.kb_diagram_too_large) else stringResource(R.string.kb_diagram_error, r.error ?: ""),
                style = MaterialTheme.typography.bodySmall,
                color = ink.danger,
            )
        }
    }
    if (fullScreen && svg != null) {
        InkDialog(onDismissRequest = { fullScreen = false }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
            Surface(color = ink.surface, modifier = Modifier.fillMaxSize()) {
                Box(Modifier.fillMaxSize()) {
                    ZoomBox(Modifier.fillMaxSize()) { DiagramImage(svg, bitmap, Modifier.fillMaxSize()) }
                    InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.kb_close), { fullScreen = false }, modifier = Modifier.align(Alignment.TopEnd).padding(Spacing.s2))
                }
            }
        }
    }
}

/** The diagram as a bitmap from the core (resvg), or the SVG itself when there is none. */
@Composable
private fun DiagramImage(svg: String, bitmap: ImageBitmap?, modifier: Modifier) {
    val aspect = remember(svg) { svgAspect(svg) }
    if (bitmap != null) {
        ZoomBox(modifier) {
            Image(bitmap, contentDescription = null, contentScale = ContentScale.Fit, modifier = Modifier.fillMaxWidth().heightIn(max = 600.dp))
        }
    } else {
        BoxWithConstraints(modifier) {
            val height = (maxWidth / aspect).coerceAtMost(600.dp)
            HtmlBox(
                html = "<style>body{margin:0}svg{width:100%;height:auto;max-height:${height.value}px}</style>$svg",
                modifier = Modifier.fillMaxWidth().height(height),
            )
        }
    }
}

/** Pinch to zoom and pan (MD-14 step 5). */
@Composable
private fun ZoomBox(modifier: Modifier, content: @Composable () -> Unit) {
    var scale by remember { mutableFloatStateOf(1f) }
    var offset by remember { mutableStateOf(Offset.Zero) }
    val state = rememberTransformableState { zoom, pan, _ ->
        scale = (scale * zoom).coerceIn(1f, 6f)
        offset = if (scale == 1f) Offset.Zero else offset + pan
    }
    Box(
        modifier
            .clipToBounds()
            .transformable(state, lockRotationOnZoomPan = true)
            .graphicsLayer {
                scaleX = scale
                scaleY = scale
                translationX = offset.x
                translationY = offset.y
            },
    ) { content() }
}

internal fun exportFile(context: Context, name: String): File =
    File(context.cacheDir, "export").apply { mkdirs() }.resolve(name)

/** Hands a file from the export folder to the share sheet. */
internal fun shareFile(context: Context, file: File, mime: String) {
    runCatching {
        val uri = FileProvider.getUriForFile(context, context.packageName + ".files", file)
        val send = Intent(Intent.ACTION_SEND).apply {
            type = mime
            putExtra(Intent.EXTRA_STREAM, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        context.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }
}

internal fun shareText(context: Context, text: String, name: String, mime: String) =
    shareBytes(context, text.toByteArray(), name, mime)

internal fun shareBytes(context: Context, bytes: ByteArray, name: String, mime: String) {
    runCatching {
        val file = exportFile(context, name)
        file.writeBytes(bytes)
        val uri = FileProvider.getUriForFile(context, context.packageName + ".files", file)
        val send = Intent(Intent.ACTION_SEND).apply {
            type = mime
            putExtra(Intent.EXTRA_STREAM, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        context.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }
}

// Code (MD-15)

/** A code block: highlighted by the core, always left to right, with Copy and optional line numbers. */
@Composable
fun CodeView(lang: String, code: String, modifier: Modifier = Modifier) {
    val env = LocalBlockEnv.current
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    val dark = env?.dark ?: false
    // Block options (owner-kept rows, flow 3, `3:md-code`) change these for every code block, so they are kept here too.
    var lineNumbers by remember(env) { mutableStateOf(env?.settings?.bool(KnowledgeSettings.CODE_LINE_NUMBERS) ?: false) }
    var wrap by remember(env) { mutableStateOf(env?.settings?.bool(KnowledgeSettings.CODE_WRAP) ?: false) }
    var options by remember { mutableStateOf(false) }
    val tab = (env?.settings?.int(KnowledgeSettings.CODE_TAB_WIDTH) ?: 4).coerceIn(1, 8)
    val shown = remember(code, tab) { code.replace("\t", " ".repeat(tab)) }
    var styled by remember(shown) { mutableStateOf(AnnotatedString(shown)) }
    LaunchedEffect(shown, lang, dark) {
        if (lang.isBlank()) return@LaunchedEffect
        styled = withContext(Dispatchers.Default) {
            // Very long blocks: only the first part is highlighted (MD-15 edge cases).
            val lines = shown.count { it == '\n' } + 1
            val spans = runCatching { KnowledgeBridge.core.highlightCode(lang, shown, dark, 0, minOf(lines, MAX_HIGHLIGHT_LINES) - 1) }.getOrDefault(emptyList())
            highlighted(shown, spans)
        }
    }
    val copied = stringResource(R.string.kb_copied)
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        Surface(color = ink.surfaceSunken, shape = RoundedCornerShape(InkTokens.Radius.m), modifier = modifier.fillMaxWidth().testTag("codeBlock")) {
            Column {
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(start = Spacing.s3)) {
                    Text(
                        lang.ifBlank { stringResource(R.string.kb_code) },
                        style = MaterialTheme.typography.labelMedium,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.weight(1f),
                    )
                    InkIconButton(painterResource(R.drawable.ic_copy), stringResource(R.string.kb_copy), {
                            clipboard.setText(AnnotatedString(code))
                            Toast.makeText(context, copied, Toast.LENGTH_SHORT).show()
                        }, modifier = Modifier.testTag("codeCopy"), tint = ink.onSurfaceMuted, iconModifier = Modifier.size(18.dp))
                    if (env != null) {
                        androidx.compose.foundation.layout.Box {
                            InkIconButton(painterResource(R.drawable.ic_more), stringResource(R.string.md_code_options), { options = true }, modifier = Modifier.testTag("codeOptions"), tint = ink.onSurfaceMuted, iconModifier = Modifier.size(18.dp))
                            org.inkstead.app.design.InkDropdownMenu(expanded = options, onDismissRequest = { options = false }) {
                                androidx.compose.material3.DropdownMenuItem(
                                    text = { Text(stringResource(R.string.md_code_wrap)) },
                                    leadingIcon = { org.inkstead.inkdesign.InkCheckbox(checked = wrap, onCheckedChange = null) },
                                    onClick = { wrap = !wrap; env.settings.set(KnowledgeSettings.CODE_WRAP, wrap) },
                                    modifier = Modifier.testTag("codeWrap"),
                                )
                                androidx.compose.material3.DropdownMenuItem(
                                    text = { Text(stringResource(R.string.md_code_line_numbers)) },
                                    leadingIcon = { org.inkstead.inkdesign.InkCheckbox(checked = lineNumbers, onCheckedChange = null) },
                                    onClick = { lineNumbers = !lineNumbers; env.settings.set(KnowledgeSettings.CODE_LINE_NUMBERS, lineNumbers) },
                                    modifier = Modifier.testTag("codeLineNumbers"),
                                )
                            }
                        }
                    }
                }
                val style = TextStyle(fontFamily = FontFamily.Monospace, fontSize = InkTokens.TypeSize.code, lineHeight = InkTokens.LineHeight.code, color = ink.onSurface)
                Row(Modifier.padding(start = Spacing.s3, end = Spacing.s3, bottom = Spacing.s3)) {
                    if (lineNumbers) {
                        Text(
                            (1..(shown.count { it == '\n' } + 1)).joinToString("\n"),
                            style = style.copy(color = ink.onSurfaceMuted),
                            modifier = Modifier.padding(end = Spacing.s3),
                        )
                    }
                    Text(
                        styled,
                        style = style,
                        softWrap = wrap,
                        modifier = if (wrap) Modifier.weight(1f) else Modifier.weight(1f).horizontalScroll(rememberScrollState()),
                    )
                }
            }
        }
    }
}

private const val MAX_HIGHLIGHT_LINES = 10_000

internal fun highlighted(code: String, spans: List<org.inkstead.app.knowledge.CodeSpan>): AnnotatedString {
    val b = AnnotatedString.Builder(code)
    for (s in spans) {
        val start = s.start.coerceIn(0, code.length)
        val end = s.end.coerceIn(start, code.length)
        if (start == end) continue
        val color = Callouts.parseColor(s.color)?.let { Color(it) } ?: Color.Unspecified
        b.addStyle(
            SpanStyle(
                color = color,
                fontWeight = if (s.bold) FontWeight.Bold else null,
                fontStyle = if (s.italic) FontStyle.Italic else null,
            ),
            start,
            end,
        )
    }
    return b.toAnnotatedString()
}

// Callouts (MD-16)

/** The drawable for a callout type's Material Symbol name. */
internal fun calloutIcon(symbol: String): Int = when (symbol) {
    // The core sends Lucide names (as Obsidian); the Material names are the stub's.
    "assignment", "clipboard-list" -> R.drawable.ic_callout_clipboard
    "info" -> R.drawable.ic_info
    "check_circle", "circle-check" -> R.drawable.ic_callout_todo
    "local_fire_department", "flame" -> R.drawable.ic_callout_flame
    "check" -> R.drawable.ic_check
    "help", "circle-help" -> R.drawable.ic_callout_help
    "warning", "triangle-alert" -> R.drawable.ic_alert
    "close", "x" -> R.drawable.ic_close
    "bolt", "zap" -> R.drawable.ic_callout_zap
    "bug_report", "bug" -> R.drawable.ic_callout_bug
    "list" -> R.drawable.ic_list
    "format_quote", "quote" -> R.drawable.ic_callout_quote
    else -> R.drawable.ic_callout_pencil
}

@Composable
fun CalloutView(block: MdBlock, text: String, onEdit: (() -> Unit)?, modifier: Modifier = Modifier) {
    val env = LocalBlockEnv.current
    val ink = LocalInkColors.current
    val (type, known) = remember(block.info, env?.calloutTypes) { Callouts.resolve(block.info, env?.calloutTypes ?: Callouts.defaults) }
    val color = Color(block.color?.let { Callouts.parseColor(it) } ?: Callouts.parseColor(type.color) ?: ink.accent.toArgb())
    val title = block.title.ifEmpty { Callouts.defaultTitle(if (known) block.info else block.info) }
    var open by remember(block.start, block.fold) { mutableStateOf(block.fold >= 0) }
    val body = remember(text, block) { BlockSegments.calloutBody(text, block) }
    val rtl = remember(title, body) { StubSlides.isRtl(title + "\n" + body) }
    val collapsed = stringResource(R.string.kb_callout_collapsed)
    val expanded = stringResource(R.string.kb_callout_expanded)
    val typeName = Callouts.defaultTitle(type.name)
    CompositionLocalProvider(LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr) {
        val dir = LocalLayoutDirection.current
        Column(
            modifier
                .fillMaxWidth()
                .drawBehind { drawRoundRect(color, cornerRadius = CornerRadius(InkTokens.Radius.s.toPx()), alpha = 0.1f) }
                .drawBehind {
                    // The border on the start side: right in right-to-left text (MD-16).
                    val x = if (dir == LayoutDirection.Rtl) size.width - 1.5.dp.toPx() else 1.5.dp.toPx()
                    drawLine(color, Offset(x, 0f), Offset(x, size.height), strokeWidth = 3.dp.toPx())
                }
                .padding(start = Spacing.s4, end = Spacing.s3, top = Spacing.s2, bottom = Spacing.s2)
                .testTag("callout-${type.name}"),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 32.dp)
                    .clickable(role = Role.Button) { if (block.fold != 0) open = !open else onEdit?.invoke() }
                    .semantics(mergeDescendants = true) {
                        contentDescription = "$typeName: $title"
                        if (block.fold != 0) stateDescription = if (open) expanded else collapsed
                    },
            ) {
                Icon(painterResource(calloutIcon(type.icon)), contentDescription = null, tint = color, modifier = Modifier.size(20.dp))
                Text(title, style = MaterialTheme.typography.titleSmall.copy(fontFamily = ReadingFont), color = color, modifier = Modifier.weight(1f))
                if (block.fold != 0) {
                    Icon(
                        painterResource(R.drawable.ic_chevron_down),
                        contentDescription = null,
                        tint = color,
                        modifier = Modifier.size(18.dp).rotate(if (open) 0f else if (dir == LayoutDirection.Rtl) 90f else -90f),
                    )
                }
            }
            if (open && body.isNotBlank()) {
                val tap = if (onEdit != null) Modifier.clickable(onClick = onEdit) else Modifier
                RichMarkdownView(body, Modifier.padding(top = Spacing.s1).then(tap))
            }
        }
    }
}

// Columns and other fenced divs (MD-17)

@Composable
fun ColumnsView(block: MdBlock, text: String, modifier: Modifier = Modifier) {
    val env = LocalBlockEnv.current
    val widths = remember(block.columns) { BlockSegments.widths(block.columns) }
    val stack = env?.settings?.bool(KnowledgeSettings.STACK_COLUMNS) ?: true
    val rtl = env?.noteRtl ?: false
    CompositionLocalProvider(LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LocalLayoutDirection.current) {
        BoxWithConstraints(modifier.fillMaxWidth()) {
            if (stack && maxWidth < 600.dp) {
                Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                    block.columns.forEach { c -> ColumnCell(text, c.start, c.end, Modifier.fillMaxWidth()) }
                }
            } else {
                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s4)) {
                    block.columns.forEachIndexed { i, c -> ColumnCell(text, c.start, c.end, Modifier.weight(widths[i].coerceAtLeast(0.05f))) }
                }
            }
        }
    }
}

@Composable
private fun ColumnCell(text: String, start: Int, end: Int, modifier: Modifier) {
    val s = start.coerceIn(0, text.length)
    RichMarkdownView(text.substring(s, end.coerceIn(s, text.length)), modifier)
}

/** A fenced div that is not columns: a neutral box, so it does not look broken (MD-17 step 6). */
@Composable
fun DivView(block: MdBlock, text: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val s = block.contentStart.coerceIn(0, text.length)
    Column(
        modifier
            .fillMaxWidth()
            .border(1.dp, ink.outline, RoundedCornerShape(InkTokens.Radius.m))
            .padding(Spacing.s3),
    ) {
        if (block.info.isNotEmpty()) {
            Text(block.info, style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
        }
        RichMarkdownView(text.substring(s, block.contentEnd.coerceIn(s, text.length)))
        if (block.end >= text.length && !text.trimEnd().endsWith(":::")) {
            Text(stringResource(R.string.kb_div_unclosed), style = MaterialTheme.typography.bodySmall, color = ink.warning)
        }
    }
}

// Handwriting blocks (MD-18)

@Composable
fun InkBlockView(env: BlockEnv, ref: InkBlockRef, modifier: Modifier = Modifier) {
    val editor = InkBlockHost.editor
    BoxWithConstraints(modifier.fillMaxWidth().testTag("inkBlock")) {
        val width = maxWidth
        if (editor != null && ref.editable) {
            editor(InkBlockRequest(env.notePath, ref.svgPath, ref.inkjPath, width.value), Modifier.fillMaxWidth())
        } else {
            val ink = LocalInkColors.current
            var svg by remember(ref.svgPath) { mutableStateOf<String?>(null) }
            LaunchedEffect(ref.svgPath) {
                svg = withContext(Dispatchers.IO) { runCatching { env.repository.fileOf(ref.svgPath)?.readText() }.getOrNull() }
            }
            Column {
                svg?.let { s ->
                    val aspect = svgAspect(s)
                    HtmlBox("<style>body{margin:0}svg{width:100%;height:auto}</style>$s", Modifier.fillMaxWidth().height(width / aspect))
                }
                if (!ref.editable) {
                    Text(stringResource(R.string.kb_ink_missing), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                }
            }
        }
    }
}

// Read-only rich Markdown, for callout bodies, columns and divs

/** Markdown styled like the live view, with its blocks drawn; read only. */
@Composable
fun RichMarkdownView(text: String, modifier: Modifier = Modifier) {
    val env = LocalBlockEnv.current
    val ink = LocalInkColors.current
    val dark = env?.dark ?: false
    val blocks = remember(text) { runCatching { KnowledgeBridge.core.markdownBlocks(text) }.getOrDefault(emptyList()) }
    var spans by remember(text) { mutableStateOf<List<MdSpan>>(emptyList()) }
    LaunchedEffect(text) {
        spans = withContext(Dispatchers.Default) {
            runCatching { env?.repository?.core?.markdownSpans(text) }.getOrNull() ?: emptyList()
        }
    }
    val colors = MarkdownColors.from(ink, dark)
    val styled = remember(text, spans, colors) { styleMarkdown(text, spans, colors, live = true, selection = -1..-1) }
    val segments = remember(text, blocks) { BlockSegments.segments(text, BlockSegments.topLevel(blocks)) }
    Column(modifier, verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        for (seg in segments) {
            when (seg) {
                is BlockSegments.Text -> if (seg.end > seg.start) {
                    Text(styled.subSequence(seg.start, seg.end), style = MarkdownBodyStyle.copy(color = ink.onSurface))
                }
                is BlockSegments.Block -> BlockView(seg.block, text, onEdit = null)
            }
        }
    }
}

/** The width a block may take in the editor column, for previews in dialogs. */
internal val BlockMaxWidth = 720.dp

@Suppress("unused")
private val keepImports = listOf(Modifier.width(0.dp), Modifier.widthIn(max = BlockMaxWidth))
