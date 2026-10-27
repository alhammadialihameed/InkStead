// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.design.InkTokens
import org.inkstead.app.knowledge.KnowledgeLibrary

/**
 * Fills the reading view's formulas and diagrams (MD-13, MD-14). The core writes each one with
 * its cache key: done ones carry the cached output, the others their source. Here the render
 * service draws the others once, the result goes into the cache under the core's key, and the
 * page shows it without JavaScript.
 */
object ReadingRender {
    private val mathTag = Regex(
        "<span class=\"(math math-(?:display|inline))\" data-key=\"([A-Za-z0-9_-]+)\" data-tex=\"([^\"]*)\" dir=\"ltr\">(.*?)</span>",
        RegexOption.DOT_MATCHES_ALL,
    )
    private val mermaidTag = Regex(
        "<div class=\"mermaid\" data-key=\"([A-Za-z0-9_-]+)\" data-theme=\"([^\"]*)\" dir=\"ltr\"><pre class=\"mermaid-source\">(.*?)</pre></div>",
        RegexOption.DOT_MATCHES_ALL,
    )

    /** Most formulas and diagrams one page fills; the rest stay source until the next time. */
    private const val MAX_PER_PAGE = 60

    /** True when [body] has formulas or diagrams that still show their source. */
    fun needsRender(body: String): Boolean = mathTag.containsMatchIn(body) || mermaidTag.containsMatchIn(body)

    /** True when the page uses KaTeX output, so the page links its CSS and fonts. */
    fun usesMath(body: String): Boolean = body.contains("class=\"math ")

    fun unescape(s: String): String = s
        .replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"")
        .replace("&#39;", "'").replace("&#x27;", "'").replace("&amp;", "&")

    /**
     * [body] with the formulas and diagrams the render service could draw. Returns null when
     * nothing changed (no service, or nothing to draw).
     */
    suspend fun fill(
        context: Context,
        body: String,
        library: KnowledgeLibrary?,
        macros: String,
        mermaidTheme: String,
        mathOn: Boolean,
        diagramsOn: Boolean,
    ): String? {
        if (!needsRender(body)) return null
        val service = RenderService.get(context)
        if (!service.available()) return null
        withContext(Dispatchers.Main) { RenderService.activityOf(context)?.let { service.attach(it) } }
        val done = HashMap<String, String>()
        var count = 0
        if (mathOn) {
            for (m in mathTag.findAll(body)) {
                if (count >= MAX_PER_PAGE) break
                val key = m.groupValues[2]
                if (key in done) continue
                val display = m.groupValues[1].endsWith("display")
                val r = service.math(unescape(m.groupValues[3]), display, macros, InkTokens.TypeSize.mdBody.value)
                count++
                val html = r.html
                if (r.ok && html != null) {
                    done[key] = html
                    withContext(Dispatchers.IO) { runCatching { library?.renderCachePut(key, html) } }
                }
            }
        }
        if (diagramsOn) {
            for (m in mermaidTag.findAll(body)) {
                if (count >= MAX_PER_PAGE) break
                val key = m.groupValues[1]
                if (key in done) continue
                val r = service.mermaid(unescape(m.groupValues[3]), mermaidTheme)
                count++
                val svg = r.svg
                if (r.ok && svg != null) {
                    done[key] = svg
                    withContext(Dispatchers.IO) { runCatching { library?.renderCachePut(key, svg) } }
                }
            }
        }
        if (done.isEmpty()) return null
        var out = mathTag.replace(body) { m ->
            val html = done[m.groupValues[2]] ?: return@replace Regex.escapeReplacement(m.value)
            Regex.escapeReplacement("<span class=\"${m.groupValues[1]} rendered\" data-key=\"${m.groupValues[2]}\" dir=\"ltr\">$html</span>")
        }
        var n = 0
        out = mermaidTag.replace(out) { m ->
            val svg = done[m.groupValues[1]] ?: return@replace Regex.escapeReplacement(m.value)
            val own = uniqueSvgIds(svg, "r${n++}")
            Regex.escapeReplacement("<div class=\"mermaid rendered\" data-key=\"${m.groupValues[1]}\" dir=\"ltr\">$own</div>")
        }
        return out
    }

    private val renderedDiagram = Regex("(<div class=\"mermaid rendered\"[^>]*>)(<svg\\b.*?</svg>)", RegexOption.DOT_MATCHES_ALL)

    /** [body] with every diagram the core filled in from its cache given its own ids. */
    fun uniqueDiagramIds(body: String): String {
        var n = 0
        return renderedDiagram.replace(body) { m -> Regex.escapeReplacement(m.groupValues[1] + uniqueSvgIds(m.groupValues[2], "c${n++}")) }
    }

    private val svgRootId = Regex("<svg\\b[^>]*?\\bid=\"([^\"]+)\"")

    /**
     * [svg] with its root id (and every id, style rule and marker built from it) made unique.
     * Mermaid scopes its CSS and markers by the render id; two cached diagrams rendered in
     * different sessions can carry the same id, and inline on one page they restyle each other.
     */
    fun uniqueSvgIds(svg: String, suffix: String): String {
        val id = svgRootId.find(svg)?.groupValues?.get(1) ?: return svg
        return svg.replace(Regex("(?<![0-9A-Za-z_-])" + Regex.escape(id) + "(?![0-9A-Za-z])"), "$id-$suffix")
    }

    /** Mermaid's theme variables from the app's tokens, outside composition. */
    fun mermaidTheme(ink: InkTokens.Colors): String = org.json.JSONObject().apply {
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

    /**
     * The reading view's styles for M6 blocks: callouts with the icon on the start side (so on
     * the right in Arabic), columns that stack on narrow screens, formulas and code left to right.
     */
    fun css(ink: InkTokens.Colors, dark: Boolean): String = """
.callout { --callout-color: 8, 109, 221; margin: 12px 0; padding: 10px 12px; border-radius: 8px;
  border-inline-start: 4px solid rgb(var(--callout-color)); background: rgba(var(--callout-color), ${if (dark) 0.16 else 0.08}); }
.callout-title { display: flex; gap: 8px; align-items: center; font-weight: 600; color: rgb(var(--callout-color)); list-style: none; }
.callout-title::-webkit-details-marker { display: none; }
details.callout > summary { cursor: pointer; }
details.callout > summary::after { content: ""; margin-inline-start: auto; border: solid currentColor; border-width: 0 2px 2px 0;
  padding: 3px; transform: rotate(45deg); }
details.callout:not([open]) > summary::after { transform: rotate(-45deg); }
.callout-icon { width: 10px; height: 10px; border-radius: 50%; background: rgb(var(--callout-color)); flex: none; }
.callout-content > :first-child { margin-top: 6px; }
.callout-content > :last-child { margin-bottom: 0; }
.columns { display: flex; gap: 16px; align-items: flex-start; }
.columns > .column { min-width: 0; flex: none; }
@media (max-width: 599px) { .columns { display: block; } .columns > .column { width: auto !important; } }
.math, .mermaid, pre.code, .math-block { direction: ltr; unicode-bidi: isolate; }
.math-block, .math.math-display { display: block; text-align: center; overflow-x: auto; }
.math:not(.rendered) { font-family: monospace; color: ${ink.onSurfaceMuted.css2()}; }
.mermaid { margin: 12px 0; overflow-x: auto; text-align: center; }
.mermaid svg { max-width: 100%; height: auto; }
.mermaid-source { text-align: left; }
.base-view, .dataview { margin: 12px 0; }
.dataview::after { content: attr(data-hint); display: none; }
""".trimIndent()

    private fun androidx.compose.ui.graphics.Color.css2(): String = cssColor(this)
}
