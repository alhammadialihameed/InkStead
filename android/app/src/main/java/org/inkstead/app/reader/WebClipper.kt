// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.annotation.SuppressLint
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.print.PdfPrinter
import android.print.PrintAttributes
import android.webkit.WebView
import android.webkit.WebViewClient
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import org.inkstead.app.core.DocumentBridge
import org.inkstead.app.document.DocFiles
import org.inkstead.app.document.WebMeta
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.json.JSONTokener
import java.io.File
import java.time.Instant
import kotlin.coroutines.resume

/**
 * Saves a web page as a PDF in the `Web` folder (DOC-12). The page loads in an off-screen web
 * view and is printed to A4 through the web view's print adapter. When printing fails, the
 * page's HTML goes to the core's own route, which also records the URL in the `.pdf.md`.
 */
object WebClipper {
    private const val LOAD_TIMEOUT_MS = 30_000L
    private const val SETTLE_MS = 800L

    private class Loaded(val view: WebView, val title: String?, val html: String)

    suspend fun save(context: Context, repository: InkRepository, url: String): LibraryItem {
        val loaded = load(context.applicationContext, url)
        try {
            val name = DocFiles.webPageName(loaded.title, url)
            val dir = File(context.cacheDir, "web/${System.nanoTime()}").apply { mkdirs() }
            val pdf = File(dir, name)
            val printed = print(loaded.view, name, pdf)
            return withContext(Dispatchers.IO) {
                ensureWebFolder(repository)
                try {
                    if (printed) {
                        val item = repository.library.importFile(pdf.absolutePath, DocFiles.WEB_FOLDER)
                        // Where the PDF came from, in its `.pdf.md`, like the core's own route.
                        runCatching {
                            DocumentBridge.documents.setDocumentMeta(repository.library, item.path, WebMeta.forPage(url, loaded.html, Instant.now()))
                        }
                        item
                    } else {
                        DocumentBridge.documents.importWebPage(repository.library, url, loaded.html, DocFiles.WEB_FOLDER)
                    }
                } finally {
                    dir.deleteRecursively()
                }
            }
        } finally {
            loaded.view.destroy()
        }
    }

    private fun ensureWebFolder(repository: InkRepository) {
        val lib = repository.library
        val exists = runCatching { lib.item(DocFiles.WEB_FOLDER).kind == ItemKind.Folder }.getOrDefault(false)
        if (!exists) runCatching { lib.createFolder("", DocFiles.WEB_FOLDER) }
    }

    @SuppressLint("SetJavaScriptEnabled")
    private suspend fun load(context: Context, url: String): Loaded = withContext(Dispatchers.Main) {
        suspendCancellableCoroutine { cont ->
            val view = WebView(context)
            view.settings.javaScriptEnabled = true
            view.layout(0, 0, 1240, 1754)
            val main = Handler(Looper.getMainLooper())
            var finished = false
            fun complete(ok: Boolean) {
                if (finished) return
                finished = true
                if (!ok) {
                    view.destroy()
                    cont.resumeWith(Result.failure(IllegalStateException("The page did not load")))
                    return
                }
                view.evaluateJavascript("document.documentElement.outerHTML") { raw ->
                    val html = runCatching { JSONTokener(raw).nextValue() as? String }.getOrNull().orEmpty()
                    cont.resume(Loaded(view, view.title, html))
                }
            }
            view.webViewClient = object : WebViewClient() {
                override fun onPageFinished(v: WebView, loadedUrl: String?) {
                    // Give late scripts and images a moment before printing.
                    main.postDelayed({ complete(true) }, SETTLE_MS)
                }
            }
            main.postDelayed({ complete(false) }, LOAD_TIMEOUT_MS)
            cont.invokeOnCancellation { main.post { view.destroy() } }
            view.loadUrl(url)
        }
    }

    private suspend fun print(view: WebView, name: String, out: File): Boolean = withContext(Dispatchers.Main) {
        val attributes = PrintAttributes.Builder()
            .setMediaSize(PrintAttributes.MediaSize.ISO_A4)
            .setResolution(PrintAttributes.Resolution("pdf", "pdf", 300, 300))
            .setMinMargins(PrintAttributes.Margins.NO_MARGINS)
            .build()
        runCatching {
            suspendCancellableCoroutine { cont ->
                PdfPrinter.print(view.createPrintDocumentAdapter(name), attributes, out) { ok -> if (cont.isActive) cont.resume(ok) }
            }
        }.getOrDefault(false)
    }
}
