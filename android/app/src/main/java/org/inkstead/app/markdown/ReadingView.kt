// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.testTag
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.encryption.CoverableAndroidView
import org.inkstead.app.knowledge.knowledge
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.READING_FONT_CSS

/** What a tap on a link in the reading view asks for. */
sealed interface ReadingLink {
    /** [anchor] is the part after `#` in the link, such as a heading or `page=12`. */
    data class Open(val path: String, val anchor: String? = null) : ReadingLink
    data class Create(val name: String) : ReadingLink
    data class Tag(val tag: String) : ReadingLink
}

/**
 * Parses the app's own `inkstead://` links from the core's HTML. Null for other links.
 * Uses RFC 3986 percent-decoding (leaving literal `+` intact) without `android.net.Uri`,
 * so the exact URLs emitted by the Rust core can be verified on the JVM.
 */
fun parseInksteadLink(url: String): ReadingLink? {
    if (!url.startsWith("inkstead://")) return null
    val rest = url.removePrefix("inkstead://")
    val beforeQuery = rest.substringBefore('?')
    val host = beforeQuery.substringBefore('/')
    val queryPart = rest.substringAfter('?', "")
    return when (host) {
        "open" -> {
            val params = parseQueryParams(queryPart)
            params["path"]?.takeIf { it.isNotEmpty() }?.let {
                ReadingLink.Open(it, params["anchor"]?.takeIf { a -> a.isNotEmpty() })
            } ?: params["create"]?.takeIf { it.isNotEmpty() }?.let { ReadingLink.Create(it) }
        }
        // inkstead://tag/a/b
        "tag" -> {
            val rawPath = beforeQuery.substringAfter('/', "").trim('/')
            percentDecode(rawPath).takeIf { it.isNotEmpty() }?.let { ReadingLink.Tag(it) }
        }
        else -> null
    }
}

private fun parseQueryParams(query: String): Map<String, String> {
    if (query.isEmpty()) return emptyMap()
    val out = LinkedHashMap<String, String>()
    for (part in query.split('&')) {
        val eq = part.indexOf('=')
        if (eq <= 0) continue
        val key = part.substring(0, eq)
        val value = percentDecode(part.substring(eq + 1))
        out.putIfAbsent(key, value)
    }
    return out
}

internal fun percentDecode(input: String): String {
    if ('%' !in input) return input
    val out = java.io.ByteArrayOutputStream(input.length)
    var i = 0
    while (i < input.length) {
        if (input[i] == '%' && i + 2 < input.length) {
            val hi = Character.digit(input[i + 1], 16)
            val lo = Character.digit(input[i + 2], 16)
            if (hi >= 0 && lo >= 0) {
                out.write((hi shl 4) or lo)
                i += 3
                continue
            }
        }
        val cp = input.codePointAt(i)
        out.write(String(Character.toChars(cp)).toByteArray(Charsets.UTF_8))
        i += Character.charCount(cp)
    }
    return out.toString(Charsets.UTF_8.name())
}

/** Result of rendering a note's reading-view HTML fragment. */
internal data class ReadingBodyResult(val html: String, val indexFilling: Boolean)

/**
 * Renders the reading-view HTML fragment for [path] and reports whether the core's index was
 * still filling when the render started, so the caller can wait and re-render once ready.
 */
internal suspend fun loadReadingBody(
    repository: InkRepository,
    text: String,
    path: String,
    dark: Boolean,
): ReadingBodyResult {
    val indexFilling = repository.indexFilling()
    val html = withContext(Dispatchers.Default) {
        runCatching { repository.knowledge.markdownHtmlThemed(text, path, if (dark) "dark" else "light") }.getOrNull()
            ?.let(ReadingRender::uniqueDiagramIds)
            ?: runCatching { repository.core.markdownHtml(text, path) }.getOrDefault("")
    }
    return ReadingBodyResult(html = html, indexFilling = indexFilling)
}

private fun Color.css(): String {
    val argb = toArgb()
    val a = (argb ushr 24) and 0xFF
    val rgb = String.format("#%06X", argb and 0xFFFFFF)
    return if (a == 0xFF) rgb else "rgba(${(argb shr 16) and 0xFF}, ${(argb shr 8) and 0xFF}, ${argb and 0xFF}, ${a / 255f})"
}

/**
 * Wraps the core's reading view body in a page styled from the tokens. Each paragraph takes its
 * direction from its first strong character (`unicode-bidi: plaintext`); code stays left to right.
 */
/** [extraCss] goes last, so it wins: the Lumen reading style while LumenFlags.markdown is on, nothing otherwise. */
fun readingPage(body: String, ink: InkTokens.Colors, dark: Boolean, extraCss: String = ""): String = """
<!doctype html>
<html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
$READING_FONT_CSS
:root { color-scheme: ${if (dark) "dark" else "light"}; }
html, body { background: ${ink.surface.css()}; }
body { margin: 0 auto; max-width: 720px; padding: 16px 24px 64px; color: ${ink.onSurface.css()};
  font-family: "Inkstead Text", serif; font-size: ${InkTokens.TypeSize.mdBody.value}px; line-height: ${InkTokens.LineHeight.mdBody.value}px;
  overflow-wrap: anywhere; }
p, li, h1, h2, h3, h4, h5, h6, blockquote, td, th, dt, dd { unicode-bidi: plaintext; text-align: start; }
h1 { font-size: ${InkTokens.TypeSize.mdH1.value}px; line-height: ${InkTokens.LineHeight.mdH1.value}px; font-weight: 600; }
h2 { font-size: ${InkTokens.TypeSize.mdH2.value}px; line-height: ${InkTokens.LineHeight.mdH2.value}px; font-weight: 600; }
h3 { font-size: ${InkTokens.TypeSize.mdH3.value}px; line-height: ${InkTokens.LineHeight.mdH3.value}px; font-weight: 600; }
a { color: ${ink.accent.css()}; text-decoration: none; }
a.unresolved { color: ${ink.onSurfaceMuted.css()}; text-decoration: underline dotted; }
a.tag { background: ${ink.accentContainer.css()}; color: ${ink.onAccentContainer.css()}; border-radius: 6px; padding: 0 4px;
  unicode-bidi: isolate; }
code, pre { font-family: monospace; font-size: ${InkTokens.TypeSize.code.value}px; background: ${ink.surfaceSunken.css()};
  border-radius: 6px; }
code { padding: 1px 4px; unicode-bidi: isolate; }
pre { padding: 12px; overflow-x: auto; direction: ltr; text-align: left; }
pre code { padding: 0; background: none; }
blockquote { margin-inline: 0; padding-inline-start: 12px; border-inline-start: 3px solid ${ink.outline.css()};
  color: ${ink.onSurfaceMuted.css()}; }
mark { background: ${MarkdownColors.from(ink, dark).highlight.css()}; color: inherit; }
img { max-width: 100%; height: auto; }
table { border-collapse: collapse; display: block; overflow-x: auto; }
td, th { border: 1px solid ${ink.outline.css()}; padding: 4px 8px; }
hr { border: 0; border-top: 1px solid ${ink.outline.css()}; }
ul.contains-task-list, ul:has(> li > input[type=checkbox]) { list-style: none; padding-inline-start: 4px; }
${ReadingRender.css(ink, dark)}
$extraCss
</style>${if (ReadingRender.usesMath(body)) "\n<link rel=\"stylesheet\" href=\"$KATEX_CSS\">" else ""}</head>
<body>
$body
</body></html>
""".trimIndent()

/** Opens a web link in the browser. */
fun openExternal(context: Context, url: String) {
    try {
        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    } catch (e: ActivityNotFoundException) {
        // No browser; nothing to do.
    }
}

/**
 * The reading view (MD-01): the core's HTML in a WebView, read-only. JavaScript stays off; file
 * access is on so that images inside the library load. Links go to [onLink] or the browser.
 */
@Composable
fun ReadingView(page: String, baseUrl: String?, background: Color, onLink: (ReadingLink) -> Unit, modifier: Modifier = Modifier) {
    val currentOnLink = rememberUpdatedState(onLink)
    CoverableAndroidView(
        factory = { context ->
            WebView(context).apply {
                settings.javaScriptEnabled = false
                settings.allowFileAccess = true
                settings.allowContentAccess = false
                isVerticalScrollBarEnabled = true
                webViewClient = object : WebViewClient() {
                    override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                        val url = request.url.toString()
                        val link = parseInksteadLink(url)
                        when {
                            link != null -> currentOnLink.value(link)
                            url.startsWith("http://") || url.startsWith("https://") || url.startsWith("mailto:") ->
                                openExternal(view.context, url)
                        }
                        return true
                    }
                }
            }
        },
        update = { view ->
            view.setBackgroundColor(background.toArgb())
            if (view.tag != page) {
                view.tag = page
                view.loadDataWithBaseURL(baseUrl, page, "text/html", "utf-8", null)
            }
        },
        // The WebView's draw functor fills the canvas clip with the page background, not just its
        // own bounds. Compose layers do not clip by default, so without this the first frames of a
        // new reading view paint over the title bar and divider above it.
        modifier = modifier.clipToBounds().testTag("readingView"),
    )
}
