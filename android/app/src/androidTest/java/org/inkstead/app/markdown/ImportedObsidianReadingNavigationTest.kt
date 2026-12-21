// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.view.View
import android.view.ViewGroup
import android.webkit.WebResourceRequest
import android.webkit.WebView
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import kotlinx.coroutines.runBlocking
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.exchange.ExchangeBridge
import org.inkstead.app.exchange.ImportSource
import org.inkstead.app.library.NoteView
import org.inkstead.app.lumen.markdown.LocalNoteTabSessions
import org.inkstead.app.lumen.markdown.NoteTabSessions
import org.inkstead.app.lumen.markdown.rememberNoteTabSessions
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * End-to-end Android instrumented regression for issue #1241:
 * exercises real native Obsidian vault import, MarkdownEditorScreen's reading-mode effect,
 * ReadingView WebView link navigation, refresh after a target becomes available, and
 * Backlinks panel reverse navigation.
 */
@RunWith(AndroidJUnit4::class)
class ImportedObsidianReadingNavigationTest {
    @get:Rule
    val compose = createComposeRule()

    private val tempDirs = mutableListOf<File>()

    @After
    fun cleanUp() {
        tempDirs.forEach { it.deleteRecursively() }
        tempDirs.clear()
    }

    private fun tempDir(prefix: String): File {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        return File(context.cacheDir, "$prefix-${System.nanoTime()}").apply {
            mkdirs()
            tempDirs += this
        }
    }

    private fun newRepository(): InkRepository {
        val libDir = tempDir("inkstead-lib")
        val indexDir = tempDir("inkstead-idx")
        val main = Handler(Looper.getMainLooper())
        return InkRepository(
            core = CoreBridge.core,
            libraryPath = libDir.absolutePath,
            indexRoot = indexDir.absolutePath,
            deviceId = { null },
            mainExecutor = { main.post(it) },
        ).also { repo ->
            runBlocking { repo.prepare(firstTime = true) }
        }
    }

    private fun findWebView(view: View?): WebView? {
        if (view == null) return null
        if (view is WebView) return view
        if (view is ViewGroup) {
            for (i in 0 until view.childCount) {
                findWebView(view.getChildAt(i))?.let { return it }
            }
        }
        return null
    }

    private fun linkRequest(url: String): WebResourceRequest = object : WebResourceRequest {
        override fun getUrl(): Uri = Uri.parse(url)
        override fun isForMainFrame(): Boolean = true
        override fun isRedirect(): Boolean = false
        override fun hasGesture(): Boolean = true
        override fun getMethod(): String = "GET"
        override fun getRequestHeaders(): MutableMap<String, String> = mutableMapOf()
    }

    private fun waitForTag(tag: String, timeoutMs: Long = 10_000) = compose.waitUntil(timeoutMs) {
        compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
    }

    @Test
    fun importedObsidianLinksOpenTargetFromReadingWebViewAndBacklinkOpensSource() {
        assertTrue("native Rust core must be packaged and loaded", CoreBridge.core.isNative)
        val exchange = ExchangeBridge.support
        assertNotNull("native ExchangeBridge must be available", exchange)

        val vault = File(tempDir("obsidian-vault"), "SyntheticVault").apply { mkdirs() }
        File(vault, ".obsidian").mkdirs()
        File(vault, ".obsidian/app.json").writeText("{}")
        File(vault, "Source.md").writeText(
            "# Source\n\n[[Target]]\n\n[[Target|alias]]\n\n[Target](Target.md)\n",
        )
        File(vault, "Target.md").writeText("# Target\n\nDestination content.\n")

        val repository = newRepository()
        val report = exchange!!.importFolder(repository.library, vault.absolutePath, "")
        assertEquals(ImportSource.Obsidian, report.source)
        assertEquals("SyntheticVault", report.folder)
        assertEquals(2, report.notes)
        assertEquals(0, report.unresolvedLinks)
        compose.runOnUiThread { repository.changed() }

        val sourcePath = "SyntheticVault/Source.md"
        val targetPath = "SyntheticVault/Target.md"
        val settings = AppSettings.inMemory().also {
            it.editorModes.deviceDefault = EditorMode.Advanced
            it.setNoteView(sourcePath, NoteView.Reading)
            it.setNoteView(targetPath, NoteView.Reading)
        }

        var currentPath by mutableStateOf(sourcePath)
        var currentLine by mutableStateOf<Int?>(null)
        val opened = mutableListOf<Pair<String, Int?>>()
        var rootView: View? = null

        compose.setContent {
            rootView = LocalView.current.rootView
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme {
                    MarkdownEditorScreen(
                        repository = repository,
                        settings = settings,
                        path = currentPath,
                        line = currentLine,
                        dark = false,
                        navigation = NoteNavigation(
                            onBack = {},
                            onOpenPath = { path, line ->
                                opened += path to line
                                currentPath = path
                                currentLine = line
                            },
                            onTag = {},
                        ),
                    )
                }
            }
        }

        // Wait for ReadingView's WebView to load all 3 resolved links from the imported note.
        val expectedHref = "href=\"inkstead://open?path=SyntheticVault%2FTarget.md\""
        var loadedHtml = ""
        compose.waitUntil(10_000) {
            val wv = findWebView(rootView)
            val html = wv?.tag as? String ?: return@waitUntil false
            loadedHtml = html
            Regex(Regex.escape(expectedHref)).findAll(html).count() == 3
        }
        val bodyHtml = loadedHtml.substringAfter("<body>")
        assertFalse("imported links must not be unresolved:\n$bodyHtml", bodyHtml.contains("unresolved"))
        assertFalse("imported links must not emit create=:\n$bodyHtml", bodyHtml.contains("create="))

        // Dispatch all 3 rendered links through ReadingView's WebViewClient and verify each opens Target.md.
        val hrefs = Regex("href=\"(inkstead://open\\?path=[^\"]+)\"").findAll(loadedHtml)
            .map { it.groupValues[1] }
            .toList()
        assertEquals("expected 3 resolved reading links", 3, hrefs.size)

        for ((index, href) in hrefs.withIndex()) {
            compose.runOnUiThread { currentPath = sourcePath; currentLine = null }
            compose.waitUntil(10_000) {
                val html = findWebView(rootView)?.tag as? String ?: return@waitUntil false
                html.contains(expectedHref)
            }
            val webView = requireNotNull(findWebView(rootView))
            compose.runOnUiThread {
                webView.webViewClient.shouldOverrideUrlLoading(webView, linkRequest(href))
            }
            compose.waitUntil(10_000) { currentPath == targetPath }
            assertEquals("link #$index should open Target.md", targetPath, opened.last().first)
        }

        // On Target.md, open Note info -> Links tab and tap Source in Backlinks to navigate back.
        waitForTag("toggleInfo")
        compose.onNodeWithTag("toggleInfo").performClick()
        waitForTag("infoTab-Links")
        compose.onNodeWithTag("infoTab-Links").performClick()
        waitForTag("ref-Source")
        assertEquals(3, compose.onAllNodesWithTag("ref-Source").fetchSemanticsNodes().size)
        compose.onAllNodesWithTag("ref-Source")[0].performClick()

        compose.waitUntil(10_000) { currentPath == sourcePath }
        assertEquals(sourcePath, opened.last().first)
        assertNotNull("backlink navigation should carry the source line", opened.last().second)
    }

    @Test
    fun readingViewRefreshesWhenTargetNoteArrivesAfterOpen() {
        assertTrue("native Rust core must be packaged and loaded", CoreBridge.core.isNative)
        val repository = newRepository()
        val source = repository.library.createNote("", "Source")
        val handle = repository.library.openNote(source.path)
        handle.setText("# Source\n\n[[LateTarget]]\n\n[[LateTarget|alias]]\n\n[LateTarget](LateTarget.md)\n")
        handle.save()
        compose.runOnUiThread { repository.changed() }

        val settings = AppSettings.inMemory().also {
            it.editorModes.deviceDefault = EditorMode.Advanced
            it.setNoteView(source.path, NoteView.Reading)
        }

        var currentPath by mutableStateOf(source.path)
        var rootView: View? = null

        compose.setContent {
            rootView = LocalView.current.rootView
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme {
                    MarkdownEditorScreen(
                        repository = repository,
                        settings = settings,
                        path = currentPath,
                        line = null,
                        dark = false,
                        navigation = NoteNavigation(
                            onBack = {},
                            onOpenPath = { path, _ -> currentPath = path },
                            onTag = {},
                        ),
                    )
                }
            }
        }

        // Initially LateTarget.md does not exist, so ReadingView renders create=LateTarget.
        compose.waitUntil(10_000) {
            val html = findWebView(rootView)?.tag as? String ?: return@waitUntil false
            html.contains("inkstead://open?create=LateTarget")
        }

        // Now create LateTarget.md and signal a library revision; MarkdownEditorScreen's reading
        // effect must re-render ReadingView automatically to live inkstead://open?path= links.
        val lateTarget = repository.library.createNote("", "LateTarget")
        compose.runOnUiThread { repository.changed() }

        val expectedHref = "href=\"inkstead://open?path=LateTarget.md\""
        compose.waitUntil(10_000) {
            val html = findWebView(rootView)?.tag as? String ?: return@waitUntil false
            Regex(Regex.escape(expectedHref)).findAll(html).count() == 3 && !html.contains("create=LateTarget")
        }

        val webView = requireNotNull(findWebView(rootView))
        compose.runOnUiThread {
            webView.webViewClient.shouldOverrideUrlLoading(webView, linkRequest("inkstead://open?path=LateTarget.md"))
        }
        compose.waitUntil(10_000) { currentPath == lateTarget.path }
    }

    @Test
    fun readingViewReResolvesSameTextWhenNoteMovesToAnotherFolder() {
        assertTrue("native Rust core must be packaged and loaded", CoreBridge.core.isNative)
        val repository = newRepository()
        repository.library.createFolder("", "FolderA")
        repository.library.createFolder("", "FolderB")
        val targetA = repository.library.createNote("FolderA", "Target")
        val targetB = repository.library.createNote("FolderB", "Target")
        val source = repository.library.createNote("FolderA", "Source")
        val handle = repository.library.openNote(source.path)
        handle.setText("# Source\n\n[[Target]]\n")
        handle.save()
        compose.runOnUiThread { repository.changed() }

        lateinit var tabSessions: NoteTabSessions
        val settings = AppSettings.inMemory().also {
            it.editorModes.deviceDefault = EditorMode.Advanced
            it.setNoteView(source.path, NoteView.Reading)
            it.setNoteView("FolderB/Source.md", NoteView.Reading)
        }

        var currentPath by mutableStateOf(source.path)
        var openedTarget by mutableStateOf<String?>(null)
        var rootView: View? = null

        compose.setContent {
            rootView = LocalView.current.rootView
            tabSessions = rememberNoteTabSessions(repository, listOf(currentPath), enabled = true)
            CompositionLocalProvider(
                LocalAppSettings provides settings,
                LocalNoteTabSessions provides tabSessions,
            ) {
                InksteadTheme {
                    MarkdownEditorScreen(
                        repository = repository,
                        settings = settings,
                        path = currentPath,
                        line = null,
                        dark = false,
                        navigation = NoteNavigation(
                            onBack = {},
                            onOpenPath = { path, _ -> openedTarget = path },
                            onTag = {},
                        ),
                    )
                }
            }
        }

        val hrefA = "href=\"inkstead://open?path=FolderA%2FTarget.md\""
        val hrefB = "href=\"inkstead://open?path=FolderB%2FTarget.md\""
        compose.waitUntil(10_000) {
            val html = findWebView(rootView)?.tag as? String ?: return@waitUntil false
            html.contains(hrefA)
        }

        // Relocate the same NoteSession from FolderA to FolderB without changing text or
        // bumping repository.revision: only `path` changes, so the reading effect must key on it.
        compose.runOnUiThread {
            val liveSession = requireNotNull(tabSessions.acquire(source.path)).session
            val moved = liveSession.relocate(source.path) {
                repository.library.moveItem(source.path, "FolderB")
            }
            tabSessions.relocated(source.path, moved.path, liveSession)
            currentPath = moved.path
        }

        compose.waitUntil(5_000) {
            val html = findWebView(rootView)?.tag as? String ?: return@waitUntil false
            html.contains(hrefB) && !html.contains(hrefA)
        }

        val webView = requireNotNull(findWebView(rootView))
        compose.runOnUiThread {
            webView.webViewClient.shouldOverrideUrlLoading(webView, linkRequest("inkstead://open?path=FolderB%2FTarget.md"))
        }
        compose.waitUntil(10_000) { openedTarget == targetB.path }
        assertEquals(targetB.path, openedTarget)
        assertFalse(targetA.path == openedTarget)
    }
}
