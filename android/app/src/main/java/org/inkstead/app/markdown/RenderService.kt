// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.util.LruCache
import android.view.ViewGroup
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import androidx.webkit.WebViewAssetLoader
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import org.inkstead.app.knowledge.KnowledgeLibrary
import org.json.JSONObject
import java.io.ByteArrayInputStream
import java.lang.ref.WeakReference
import java.security.MessageDigest
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicInteger

/** What the render service made: KaTeX HTML (with MathML) or a Mermaid SVG, or the error. */
data class RenderResult(
    val ok: Boolean,
    val html: String? = null,
    val svg: String? = null,
    /** Size in CSS pixels as laid out in the render page; 0 when unknown. */
    val width: Float = 0f,
    val height: Float = 0f,
    val error: String? = null,
    /** Inline formulas: the baseline below the top in CSS pixels, and the drawn image as base64 PNG. */
    val baseline: Float = 0f,
    val png: String? = null,
) {
    fun toJson(): String = JSONObject().apply {
        put("ok", ok)
        html?.let { put("html", it) }
        svg?.let { put("svg", it) }
        put("w", width.toDouble())
        put("h", height.toDouble())
        error?.let { put("error", it) }
        if (baseline > 0f) put("b", baseline.toDouble())
        png?.let { put("png", it) }
    }.toString()

    companion object {
        fun fromJson(json: String): RenderResult? = runCatching {
            val o = JSONObject(json)
            RenderResult(
                ok = o.optBoolean("ok"),
                html = o.optString("html").takeIf { o.has("html") },
                svg = o.optString("svg").takeIf { o.has("svg") },
                width = o.optDouble("w", 0.0).toFloat(),
                height = o.optDouble("h", 0.0).toFloat(),
                error = o.optString("error").takeIf { o.has("error") },
                baseline = o.optDouble("b", 0.0).toFloat(),
                png = o.optString("png").takeIf { o.has("png") },
            )
        }.getOrNull()

        val TooLarge = RenderResult(ok = false, error = "timeout")
    }
}

/**
 * The render service (Q-MD-3): one hidden WebView with the bundled KaTeX and Mermaid. It turns
 * LaTeX into KaTeX HTML and MathML, and Mermaid source into SVG. The page comes from the APK's
 * assets (tools/render-service, copied in by the build), served by a [WebViewAssetLoader] under
 * [PAGE_ORIGIN] so the page's policy ('self') covers its own files. It may not load anything else:
 * every other request is answered with an empty response, and network loads are blocked. Mermaid
 * runs with `securityLevel: 'strict'`.
 *
 * The WebView sits in the activity's window, off screen, because Mermaid measures text and needs
 * a real layout. Results are cached by a hash of source, size and theme (see [RenderCache]); the
 * reading view and the live blocks only ever show cached output, without JavaScript.
 */
class RenderService private constructor(private val app: Context) {
    private var web: WebView? = null
    private var host = WeakReference<Activity>(null)
    private var ready = CompletableDeferred<Boolean>()
    private val pending = ConcurrentHashMap<String, CompletableDeferred<String>>()
    private val ids = AtomicInteger()
    private val lock = Mutex()

    private inner class Bridge {
        @JavascriptInterface
        fun done(id: String, json: String) {
            pending.remove(id)?.complete(json)
        }
    }

    /** Puts the hidden WebView into [activity]'s window, once per activity. Main thread only. */
    @SuppressLint("SetJavaScriptEnabled")
    fun attach(activity: Activity) {
        if (host.get() === activity && web != null) return
        detach()
        host = WeakReference(activity)
        ready = CompletableDeferred()
        val assets = WebViewAssetLoader.Builder()
            .addPathHandler("/assets/", WebViewAssetLoader.AssetsPathHandler(activity))
            .build()
        val view = WebView(activity).apply {
            settings.javaScriptEnabled = true
            settings.blockNetworkLoads = true
            settings.allowFileAccess = false
            settings.allowContentAccess = false
            @Suppress("DEPRECATION")
            settings.allowFileAccessFromFileURLs = false
            addJavascriptInterface(Bridge(), "InksteadRender")
            webViewClient = object : WebViewClient() {
                override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? {
                    if (request.url.toString().startsWith("data:")) return null
                    val own = if (request.url.toString().startsWith(PAGE_ORIGIN)) assets.shouldInterceptRequest(request.url) else null
                    return own ?: WebResourceResponse("text/plain", "utf-8", ByteArrayInputStream(ByteArray(0)))
                }

                override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean = true

                override fun onPageFinished(view: WebView, url: String?) {
                    view.evaluateJavascript(ADAPTER_JS) { ready.complete(true) }
                }
            }
            // Transparent, so an inline formula drawn from it has no background (see mathImage).
            setBackgroundColor(android.graphics.Color.TRANSPARENT) // ink-content: the web view is see-through so the note's page shows behind it
            translationX = -100_000f
            alpha = 0f
            isFocusable = false
            importantForAccessibility = android.view.View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        }
        val decor = activity.window?.decorView as? ViewGroup ?: return
        decor.addView(view, FrameLayout.LayoutParams(PAGE_WIDTH, PAGE_HEIGHT))
        web = view
        if (hasPage(activity)) {
            view.loadUrl(PAGE_ORIGIN + "render.html")
        } else {
            view.loadDataWithBaseURL(PAGE_ORIGIN, FALLBACK_PAGE, "text/html", "utf-8", null)
        }
    }

    /** Takes the WebView out of the window, as when the activity goes away. */
    fun detach() {
        val view = web ?: return
        web = null
        (view.parent as? ViewGroup)?.removeView(view)
        view.destroy()
        pending.values.forEach { it.complete("""{"ok":false,"error":"detached"}""") }
        pending.clear()
        if (!ready.isCompleted) ready.complete(false)
    }

    private fun hasPage(context: Context): Boolean =
        runCatching { context.assets.list(ASSET_DIR)?.contains("render.html") == true }.getOrDefault(false)

    /** True when KaTeX and Mermaid are bundled with this build. */
    fun available(context: Context = app): Boolean =
        runCatching { context.assets.list("$ASSET_DIR/vendor")?.isNotEmpty() == true }.getOrDefault(false) || hasPage(context)

    private suspend fun call(script: (String) -> String, timeoutMs: Long): RenderResult = lock.withLock {
        val ok = withTimeoutOrNull(PAGE_TIMEOUT_MS) { ready.await() } ?: false
        if (!ok) return RenderResult(ok = false, error = "unavailable")
        val id = "r" + ids.incrementAndGet()
        val result = CompletableDeferred<String>()
        pending[id] = result
        withContext(Dispatchers.Main) { web?.evaluateJavascript(script(id), null) }
        val json = withTimeoutOrNull(timeoutMs) { result.await() }
        pending.remove(id)
        if (json == null) RenderResult.TooLarge else RenderResult.fromJson(json) ?: RenderResult(ok = false, error = "bad result")
    }

    /** KaTeX: [macros] is a JSON object; [fontPx] the font size the formula is measured at. */
    suspend fun math(source: String, display: Boolean, macros: String, fontPx: Float): RenderResult =
        call({ id -> "window.__ink.math(${q(id)}, ${q(MathSource.prepare(source))}, $display, ${q(macros)}, $fontPx)" }, MATH_TIMEOUT_MS)

    /**
     * An inline formula (MD-13) drawn to a bitmap: KaTeX (not display mode) in [colorCss] at
     * [fontPx] CSS pixels, laid out on the hidden page and drawn from the WebView at its own
     * scale, so one CSS pixel is [density] bitmap pixels. The result has the PNG and the
     * baseline; not ok when KaTeX fails or the page could not be drawn.
     */
    suspend fun mathImage(source: String, macros: String, fontPx: Float, colorCss: String, density: Float): RenderResult = lock.withLock {
        val ok = withTimeoutOrNull(PAGE_TIMEOUT_MS) { ready.await() } ?: false
        if (!ok) return RenderResult(ok = false, error = "unavailable")
        val id = "r" + ids.incrementAndGet()
        val result = CompletableDeferred<String>()
        pending[id] = result
        val script = "window.__ink.mathInline(${q(id)}, ${q(MathSource.prepare(source))}, ${q(macros)}, $fontPx, ${q(colorCss)})"
        withContext(Dispatchers.Main) { web?.evaluateJavascript(script, null) }
        val json = withTimeoutOrNull(MATH_TIMEOUT_MS) { result.await() }
        pending.remove(id)
        val laid = json?.let { RenderResult.fromJson(it) } ?: return RenderResult.TooLarge
        if (!laid.ok || laid.width <= 0f || laid.height <= 0f) return laid
        val png = withContext(Dispatchers.Main) {
            val view = web ?: return@withContext null
            // Wait until the WebView's drawing shows the new formula.
            withTimeoutOrNull(VISUAL_TIMEOUT_MS) {
                val drawn = CompletableDeferred<Unit>()
                view.postVisualStateCallback(ids.incrementAndGet().toLong(), object : WebView.VisualStateCallback() {
                    override fun onComplete(requestId: Long) {
                        drawn.complete(Unit)
                    }
                })
                drawn.await()
            }
            val w = kotlin.math.ceil(laid.width * density).toInt().coerceIn(1, PAGE_WIDTH)
            val h = kotlin.math.ceil(laid.height * density).toInt().coerceIn(1, PAGE_HEIGHT)
            val bitmap = android.graphics.Bitmap.createBitmap(w, h, android.graphics.Bitmap.Config.ARGB_8888)
            runCatching { view.draw(android.graphics.Canvas(bitmap)) }.getOrNull() ?: return@withContext null
            if (!hasInk(bitmap)) return@withContext null
            withContext(Dispatchers.Default) {
                val out = java.io.ByteArrayOutputStream()
                bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, out)
                android.util.Base64.encodeToString(out.toByteArray(), android.util.Base64.NO_WRAP)
            }
        } ?: return RenderResult(ok = false, error = "unavailable")
        laid.copy(png = png)
    }

    /** False for a bitmap with nothing drawn on it (the page was not ready to be drawn). */
    private fun hasInk(bitmap: android.graphics.Bitmap): Boolean {
        val row = IntArray(bitmap.width)
        for (y in 0 until bitmap.height) {
            bitmap.getPixels(row, 0, bitmap.width, 0, y, bitmap.width, 1)
            if (row.any { (it ushr 24) != 0 }) return true
        }
        return false
    }

    /** Mermaid with the theme variables in [themeJson] (Mermaid's `base` theme). */
    suspend fun mermaid(source: String, themeJson: String): RenderResult =
        call({ id -> "window.__ink.mermaid(${q(id)}, ${q(source)}, ${q(themeJson)})" }, MERMAID_TIMEOUT_MS)

    companion object {
        private const val ASSET_DIR = "render-service"
        /** Base for the JavaScript-free views (reading blocks, slides) that only need the CSS and fonts. */
        const val ASSET_BASE = "file:///android_asset/$ASSET_DIR/"

        /** Where [WebViewAssetLoader] serves the same folder to the render page itself. */
        const val PAGE_ORIGIN = "https://${WebViewAssetLoader.DEFAULT_DOMAIN}/assets/$ASSET_DIR/"
        private const val PAGE_WIDTH = 1200
        private const val PAGE_HEIGHT = 900
        private const val PAGE_TIMEOUT_MS = 8_000L
        private const val MATH_TIMEOUT_MS = 2_000L
        private const val VISUAL_TIMEOUT_MS = 500L

        /** "Diagram too large to render" after 5 seconds (MD-14). */
        private const val MERMAID_TIMEOUT_MS = 5_000L

        @Volatile
        private var instance: RenderService? = null

        fun get(context: Context): RenderService =
            instance ?: synchronized(this) { instance ?: RenderService(context.applicationContext).also { instance = it } }

        fun activityOf(context: Context): Activity? {
            var c: Context? = context
            while (c is ContextWrapper) {
                if (c is Activity) return c
                c = c.baseContext
            }
            return null
        }

        /** A JavaScript string literal. */
        fun q(s: String): String = JSONObject.quote(s)

        /**
         * Used when the build has no render.html of its own: loads the vendored libraries. The
         * adapter below needs only the `katex` and `mermaid` globals.
         */
        private val FALLBACK_PAGE = """
            <!doctype html><html><head><meta charset="utf-8">
            <link rel="stylesheet" href="vendor/katex/katex.min.css">
            <script src="vendor/katex/katex.min.js"></script>
            <script src="vendor/mermaid/mermaid.min.js"></script>
            </head><body style="margin:0"><div id="ink-stage" style="position:absolute;left:0;top:0;display:inline-block;white-space:nowrap"></div></body></html>
        """.trimIndent()

        /** Our calls into KaTeX and Mermaid; results come back through `InksteadRender.done`. */
        private val ADAPTER_JS = """
            (function () {
              function reply(id, o) { InksteadRender.done(id, JSON.stringify(o)); }
              // Ids differ between sessions too, so cached SVGs never share one (MD-14).
              var SESSION = Date.now().toString(36);
              function stage() {
                var s = document.getElementById('ink-stage');
                if (!s) { s = document.createElement('div'); s.id = 'ink-stage';
                  s.style.cssText = 'position:absolute;left:0;top:0;display:inline-block;white-space:nowrap';
                  document.body.appendChild(s); }
                return s;
              }
              window.__ink = {
                math: function (id, src, display, macros, size) {
                  try {
                    var html = katex.renderToString(src, { displayMode: display, throwOnError: true, output: 'htmlAndMathml',
                      macros: JSON.parse(macros || '{}'), trust: false, strict: 'ignore' });
                    var s = stage(); s.style.fontSize = size + 'px'; s.style.padding = '0'; s.style.color = ''; s.innerHTML = html;
                    var r = s.getBoundingClientRect();
                    reply(id, { ok: true, html: html, w: r.width, h: r.height });
                  } catch (e) { reply(id, { ok: false, error: String((e && e.message) || e) }); }
                },
                // An inline formula laid out at the page's top left for the app to draw (mathImage).
                mathInline: function (id, src, macros, size, color) {
                  try {
                    var html = katex.renderToString(src, { displayMode: false, throwOnError: true, output: 'htmlAndMathml',
                      macros: JSON.parse(macros || '{}'), trust: false, strict: 'ignore' });
                    var s = stage(); s.style.fontSize = size + 'px'; s.style.color = color;
                    s.style.padding = '2px'; s.style.background = 'transparent'; s.style.direction = 'ltr';
                    s.innerHTML = html + '<span style="display:inline-block;width:0;height:0;vertical-align:baseline"></span>';
                    void s.offsetWidth;
                    // Measure once KaTeX's fonts are in, or the drawing would use a fallback font.
                    document.fonts.ready.then(function () {
                      var r = s.getBoundingClientRect();
                      var mark = s.lastChild.getBoundingClientRect();
                      reply(id, { ok: true, html: html, w: r.width, h: r.height, b: mark.top - r.top });
                    });
                  } catch (e) { reply(id, { ok: false, error: String((e && e.message) || e) }); }
                },
                mermaid: function (id, src, theme) {
                  try {
                    mermaid.initialize({ startOnLoad: false, securityLevel: 'strict', theme: 'base',
                      themeVariables: JSON.parse(theme || '{}'), htmlLabels: false, flowchart: { htmlLabels: false } });
                    mermaid.render('ink' + SESSION + '-' + id, src).then(function (out) {
                      reply(id, { ok: true, svg: out.svg });
                    }, function (e) { reply(id, { ok: false, error: String((e && e.message) || e) }); });
                  } catch (e) { reply(id, { ok: false, error: String((e && e.message) || e) }); }
                }
              };
            })();
        """.trimIndent()
    }
}

/** MathJax-only commands that KaTeX does not know, rewritten first (MD-13). */
object MathSource {
    private val require = Regex("\\\\require\\{[^}]*\\}")

    fun prepare(source: String): String = source
        .replace(require, "")
        .replace("\\begin{align*}", "\\begin{aligned}").replace("\\end{align*}", "\\end{aligned}")
        .replace("\\begin{align}", "\\begin{aligned}").replace("\\end{align}", "\\end{aligned}")
        .replace("\\displaylines", "\\begin{gathered}")
        .trim()
}

/**
 * The render cache (Q-MD-3): results by a hash of kind, source, size and theme. A small memory
 * cache in front of the core's app-private cache, which survives restarts.
 */
object RenderCache {
    private val memory = LruCache<String, RenderResult>(256)

    fun key(kind: String, source: String, size: Float, theme: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest("$kind\u0000$source\u0000$size\u0000$theme".toByteArray())
        return digest.joinToString("") { "%02x".format(it) }.take(40)
    }

    fun peek(key: String): RenderResult? = memory.get(key)

    fun get(library: KnowledgeLibrary?, key: String): RenderResult? =
        memory.get(key) ?: library?.let { lib -> runCatching { lib.renderCacheGet(key) }.getOrNull()?.let(RenderResult::fromJson) }
            ?.also { memory.put(key, it) }

    fun put(library: KnowledgeLibrary?, key: String, result: RenderResult) {
        memory.put(key, result)
        if (result.ok) runCatching { library?.renderCachePut(key, result.toJson()) }
    }
}
