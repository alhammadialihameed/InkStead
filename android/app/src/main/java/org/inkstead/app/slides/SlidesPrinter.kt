// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.slides

import android.annotation.SuppressLint
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.print.PdfPrinter
import android.print.PrintAttributes
import android.webkit.WebView
import android.webkit.WebViewClient
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.suspendCancellableCoroutine
import org.inkstead.app.design.READING_FONT_CSS
import org.inkstead.app.knowledge.SlideDeck
import org.inkstead.app.markdown.KATEX_CSS
import org.inkstead.app.markdown.RenderService
import java.io.File
import kotlin.coroutines.resume

/**
 * Prints a deck to a PDF with a page the size of one slide and no margins, through an offscreen
 * WebView, the same way the web clipper saves pages. Call on the main thread.
 */
object SlidesPrinter {
    private const val SETTLE_MS = 400L
    private const val TIMEOUT_MS = 20_000L

    @SuppressLint("SetJavaScriptEnabled")
    suspend fun print(context: Context, deck: SlideDeck, out: File, scrolling: Boolean = false, progress: ((Int) -> Unit)? = null): Boolean {
        val math = deck.slides.any { it.html.contains("class=\"math") }
        val main = Handler(Looper.getMainLooper())
        val html = withContext(Dispatchers.Default) {
            SlideHtml.document(deck, READING_FONT_CSS, if (math) KATEX_CSS else null, scrolling) { page ->
                if (progress != null) main.post { progress(page) }
            }
        }
        val (w, h) = SlideHtml.pageMils(deck.aspect)
        val attributes = PrintAttributes.Builder()
            .setMediaSize(PrintAttributes.MediaSize("inkstead-slides", "Slides", w, h))
            .setResolution(PrintAttributes.Resolution("pdf", "pdf", 300, 300))
            .setMinMargins(PrintAttributes.Margins.NO_MARGINS)
            .build()
        val view = WebView(context)
        view.settings.javaScriptEnabled = false
        view.settings.allowFileAccess = true
        return try {
            suspendCancellableCoroutine { cont ->
                var started = false
                fun finish(ok: Boolean) { if (cont.isActive) cont.resume(ok) }
                view.webViewClient = object : WebViewClient() {
                    override fun onPageFinished(v: WebView, url: String?) {
                        if (started) return
                        started = true
                        main.postDelayed({
                            runCatching {
                                PdfPrinter.print(view.createPrintDocumentAdapter(out.nameWithoutExtension), attributes, out) { ok -> finish(ok) }
                            }.onFailure { finish(false) }
                        }, SETTLE_MS)
                    }
                }
                main.postDelayed({ finish(false) }, TIMEOUT_MS)
                view.loadDataWithBaseURL(RenderService.ASSET_BASE, html, "text/html", "utf-8", null)
            }
        } finally {
            main.post { view.destroy() }
        }
    }
}
