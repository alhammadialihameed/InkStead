// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.slides

import org.inkstead.app.knowledge.Slide
import org.inkstead.app.knowledge.SlideDeck

/**
 * The HTML of slides (MD-20): the core's HTML for each slide inside a box of the deck's aspect,
 * in the deck's theme, text scaled to the box so a slide looks the same on a phone, a tablet and
 * a projector. No JavaScript; formulas and diagrams come in already drawn from the render cache.
 */
object SlideHtml {
    data class Theme(val background: String, val text: String, val accent: String, val muted: String, val code: String)

    fun theme(name: String): Theme = when (name) {
        "dark" -> Theme("#15171C", "#ECEDEF", "#7AA7FF", "#9AA0AA", "#22252C")
        "contrast" -> Theme("#000000", "#FFFFFF", "#FFD400", "#DDDDDD", "#1A1A1A")
        else -> Theme("#FFFFFF", "#1C1D21", "#2F6BDE", "#5E636E", "#F2F3F5")
    }

    /** Width over height for "16:9", "4:3", "16:10"; 16:9 when unknown. */
    fun ratio(aspect: String): Float {
        val (w, h) = aspect.split(':').mapNotNull { it.trim().toFloatOrNull() }.let { if (it.size == 2 && it[1] > 0f) it[0] to it[1] else 16f to 9f }
        return w / h
    }

    /** The page size for PDF export in mils (thousandths of an inch): 10 inches wide. */
    fun pageMils(aspect: String): Pair<Int, Int> = 10_000 to (10_000 / ratio(aspect)).toInt()

    // @import must come before every other rule, or the browser drops it (and KaTeX then shows its
    // MathML copy next to the formula, in the wrong font).
    private fun css(deck: SlideDeck, t: Theme, fontCss: String, katexCss: String?) = """
${katexCss?.let { "@import url(\"$it\");" } ?: ""}
$fontCss
html, body { margin: 0; padding: 0; background: ${t.background}; }
.slide { box-sizing: border-box; position: relative; overflow: hidden; container-type: inline-size;
  background: ${t.background}; color: ${t.text}; font-family: "Inkstead Text", serif; }
.slide .content { position: absolute; inset: 6cqw 7cqw; display: flex; flex-direction: column; justify-content: center;
  font-size: 3.1cqw; line-height: 1.35; overflow-wrap: anywhere; }
.slide h1 { font-size: 2.1em; margin: 0 0 .4em; line-height: 1.1; }
.slide h2 { font-size: 1.6em; margin: 0 0 .4em; line-height: 1.15; }
.slide h3 { font-size: 1.25em; margin: 0 0 .3em; }
.slide p, .slide li { margin: .25em 0; unicode-bidi: plaintext; text-align: start; }
.slide a { color: ${t.accent}; text-decoration: none; }
.slide code, .slide pre { font-family: monospace; background: ${t.code}; border-radius: .3em; direction: ltr; unicode-bidi: isolate; }
.slide pre { padding: .6em; font-size: .7em; overflow: hidden; text-align: left; }
.slide img, .slide svg { max-width: 100%; max-height: 60cqw; }
.slide blockquote { margin: .4em 0; padding-inline-start: .8em; border-inline-start: .25em solid ${t.accent}; color: ${t.muted}; }
.slide .math, .slide .mermaid { direction: ltr; unicode-bidi: isolate; }
.slide .mermaid { text-align: center; }
.slide table { border-collapse: collapse; font-size: .8em; }
.slide td, .slide th { border: 1px solid ${t.muted}; padding: .2em .5em; }
.number { position: absolute; inset-inline-end: 2cqw; bottom: 1.5cqw; font: 1.4cqw sans-serif; color: ${t.muted}; }
"""

    /** One slide filling the page (the view sizes the page to the slide's aspect). */
    fun page(deck: SlideDeck, index: Int, fontCss: String, katexCss: String?, showNumber: Boolean = true, scrolling: Boolean = false): String {
        val t = theme(deck.theme)
        val slide = deck.slides.getOrNull(index) ?: Slide(0, 0, "", "")
        val dir = if (deck.rtl) "rtl" else "ltr"
        val scrollCss = if (scrolling) """
.slide { height: auto; min-height: 100vh; overflow-y: auto; }
.slide .content { position: static; display: block; padding: 6cqw 7cqw; }
""" else ""
        return """<!doctype html><html dir="$dir"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>${css(deck, t, fontCss, katexCss)}
html, body { width: 100%; height: 100%; }
.slide { width: 100vw; height: 100vh; }
$scrollCss
</style></head><body><div class="slide"><div class="content">${slide.html}</div>${if (showNumber && !scrolling) "<div class=\"number\">${index + 1}</div>" else ""}</div></body></html>"""
    }

    /** Every slide, one per printed page, for the PDF export. */
    fun document(deck: SlideDeck, fontCss: String, katexCss: String?, scrolling: Boolean = false, prepared: ((Int) -> Unit)? = null): String {
        val t = theme(deck.theme)
        val dir = if (deck.rtl) "rtl" else "ltr"
        val ratio = ratio(deck.aspect)
        val (w, h) = pageMils(deck.aspect)
        val layout = if (scrolling) """
.slide { width: 100vw; overflow: visible; }
.slide .content { position: static; display: block; padding: 6cqw 7cqw; }
.number { display: none; }
""" else """
.slide { width: 100vw; height: calc(100vw / $ratio); page-break-after: always; break-after: page; }
.slide:last-child { page-break-after: auto; break-after: auto; }
"""
        val slides = deck.slides.withIndex().joinToString("\n") { (i, s) ->
            "<section class=\"slide\"><div class=\"content\">${s.html}</div><div class=\"number\">${i + 1}</div></section>".also { prepared?.invoke(i + 1) }
        }
        return """<!doctype html><html dir="$dir"><head><meta charset="utf-8"><style>${css(deck, t, fontCss, katexCss)}
@page { size: ${w / 1000.0}in ${h / 1000.0}in; margin: 0; }
$layout
</style></head><body>$slides</body></html>"""
    }
}
