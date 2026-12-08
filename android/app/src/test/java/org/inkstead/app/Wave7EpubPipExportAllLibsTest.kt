// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.inkstead.app.document.DocRect
import org.inkstead.app.document.Highlight
import org.inkstead.app.document.MarkKinds
import org.inkstead.app.document.StubDocuments
import org.inkstead.app.editor.NotebookExportFormat
import org.inkstead.app.editor.NotebookExportOptions
import org.inkstead.app.editor.NotebookExportPages
import org.inkstead.app.editor.NotebookExporter
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.LayerInfo
import org.inkstead.app.ink.StubCore
import org.inkstead.app.library.CrossLibrarySearcher
import org.inkstead.app.library.RegisteredLibraryTarget
import org.inkstead.app.library.ScopedSearchGroup
import org.inkstead.app.library.SearchLibraryScope
import org.inkstead.app.media.VideoPipAvailability
import org.inkstead.app.media.VideoPipController
import org.inkstead.app.media.VideoPipPlatform
import org.inkstead.app.media.VideoPipResult
import org.inkstead.app.reader.EpubInkMarginController
import org.inkstead.app.reader.EpubInkMarginTool
import org.inkstead.app.reader.ExportType
import org.inkstead.app.reader.MemoryEpubMarginPageStore
import org.inkstead.app.reader.MemoryPdfTakeoverStore
import org.inkstead.app.reader.PageRangeParser
import org.inkstead.app.reader.PdfAppendixBuilder
import org.inkstead.app.reader.PdfExportExtraMargins
import org.inkstead.app.reader.PdfExportOptions
import org.inkstead.app.reader.PdfExportPages
import org.inkstead.app.reader.PdfExternalAnnotationParser
import org.inkstead.app.reader.PdfPasswordProtector
import org.inkstead.app.reader.PdfTakeoverController
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.nio.file.Files
import java.util.zip.ZipFile

class Wave7EpubPipExportAllLibsTest {

    private fun sampleStroke(offset: Float = 0f): List<InkPoint> = listOf(
        InkPoint(10f + offset, 20f, 0.5f, 1.5f, 0f, 0),
        InkPoint(40f + offset, 35f, 0.6f, 1.5f, 0f, 16),
        InkPoint(80f + offset, 50f, 0.5f, 1.5f, 0f, 32),
    )

    // -------------------------------------------------------------------------
    // 1. Flow 4: ePub More — Ink notes beside the text
    // -------------------------------------------------------------------------

    @Test
    fun epubInkMarginNormalizesKeysAndPersistsPerChapter() {
        assertEquals("Physics — Ink notes", EpubInkMarginController.notebookTitle("Books/Physics.epub"))
        assertEquals("chapter1.xhtml", EpubInkMarginController.chapterKey("chapter1.xhtml#sec-2"))
        assertEquals("__start__", EpubInkMarginController.chapterKey("   "))

        val core = StubCore()
        val lib = core.openLibrary("epub-test-lib", null)
        val store = MemoryEpubMarginPageStore()

        val controller = EpubInkMarginController(lib, "Books/Physics.epub", store)
        controller.selectChapter("ch1.xhtml#p1", "1 · Mechanics")
        assertTrue(controller.strokes.isEmpty())

        controller.commitStroke(sampleStroke(0f))
        assertEquals(1, controller.strokes.size)
        assertTrue(controller.canUndo)

        // Switch to chapter 2 — gets its own clean page.
        controller.selectChapter("ch2.xhtml", "2 · Waves")
        assertTrue(controller.strokes.isEmpty())
        controller.commitStroke(sampleStroke(10f))
        controller.commitStroke(sampleStroke(20f))
        assertEquals(2, controller.strokes.size)

        // Switch back to chapter 1 — original stroke reloads.
        controller.selectChapter("ch1.xhtml#p4", "1 · Mechanics")
        assertEquals(1, controller.strokes.size)

        // Undo & redo work on the chapter page.
        controller.undo()
        assertEquals(0, controller.strokes.size)
        assertTrue(controller.canRedo)
        controller.redo()
        assertEquals(1, controller.strokes.size)

        // Clear chapter removes all strokes on that chapter.
        controller.clearChapter()
        assertEquals(0, controller.strokes.size)

        // A fresh controller instance reloads chapter 2's saved strokes.
        val reloaded = EpubInkMarginController(lib, "Books/Physics.epub", store)
        reloaded.selectChapter("ch2.xhtml", "2 · Waves")
        assertEquals(2, reloaded.strokes.size)

        // Tool switching updates style cleanly.
        reloaded.activeTool = EpubInkMarginTool.Highlighter
        assertEquals(EpubInkMarginController.HIGHLIGHTER_HEX, reloaded.currentStyle().color)
    }

    // -------------------------------------------------------------------------
    // 2. Flow 4: Another app's annotations — Take over & Ask again
    // -------------------------------------------------------------------------

    @Test
    fun pdfExternalAnnotationParserFiltersSupportedSubtypes() {
        val samplePdf = """
            %PDF-1.4
            1 0 obj << /Type /Page /MediaBox [0 0 612 792] /Annots [2 0 R 3 0 R 4 0 R 5 0 R] >> endobj
            2 0 obj << /Type /Annot /Subtype /Highlight /Rect [72 600 220 620] /C [1 0.9 0.2] /Contents (Important theorem) >> endobj
            3 0 obj << /Type /Annot /Subtype /Underline /Rect [72 540 180 555] /Contents (Key term) >> endobj
            4 0 obj << /Type /Annot /Subtype /Link /Rect [72 500 180 515] >> endobj
            5 0 obj << /Type /Annot /Subtype /Ink /Rect [100 300 200 400] /InkList [[100 320 140 350 180 380]] >> endobj
            6 0 obj << /Type /Page /MediaBox [0 0 612 792] /Annots [7 0 R] >> endobj
            7 0 obj << /Type /Annot /Subtype /StrikeOut /Rect [50 700 150 715] /Contents (Removed) >> endobj
        """.trimIndent()

        val parsed = PdfExternalAnnotationParser.parseText(samplePdf)
        assertEquals(2, parsed.size)
        // Page 0 has Highlight, Underline, Ink (Link is ignored).
        assertEquals(3, parsed[0]?.size)
        assertEquals("Highlight", parsed[0]?.get(0)?.subtype)
        assertEquals("Important theorem", parsed[0]?.get(0)?.contents)
        assertEquals(MarkKinds.UNDERLINE, PdfExternalAnnotationParser.markKindFor(parsed[0]!![1].subtype))
        assertEquals(1, parsed[0]?.get(2)?.inkPaths?.size)
        assertEquals(3, parsed[0]?.get(2)?.inkPaths?.first()?.size)
        // Page 1 has StrikeOut.
        assertEquals(1, parsed[1]?.size)
        assertEquals(MarkKinds.STRIKETHROUGH, PdfExternalAnnotationParser.markKindFor(parsed[1]!![0].subtype))
    }

    @Test
    fun pdfTakeoverControllerRespectsAskAgainAndConvertsAnnotations() {
        val samplePdf = """
            %PDF-1.4
            1 0 obj << /Type /Page /MediaBox [0 0 612 792] /Annots [2 0 R 3 0 R] >> endobj
            2 0 obj << /Type /Annot /Subtype /Highlight /Rect [72 600 220 620] /Contents (Note A) >> endobj
            3 0 obj << /Type /Annot /Subtype /Ink /Rect [100 300 200 400] /InkList [[100 320 140 350]] >> endobj
            4 0 obj << /Type /Page /MediaBox [0 0 612 792] /Annots [5 0 R] >> endobj
            5 0 obj << /Type /Annot /Subtype /Text /Rect [50 700 150 715] /Contents (Note B) >> endobj
        """.trimIndent()

        val detected = PdfExternalAnnotationParser.parseText(samplePdf)
        val store = MemoryPdfTakeoverStore()
        val controller = PdfTakeoverController("doc-1.pdf", store, detected)
        val core = StubCore()
        val lib = core.openLibrary("pdf-takeover-lib", null)
        val doc = StubDocuments().openDocument(lib, "doc-1.pdf")

        // Page 0 prompts with 2 annotations.
        controller.evaluatePage(0)
        assertEquals(2, controller.prompt?.count)

        // Take over with askAgain = true -> converts 1 mark + 1 ink stroke.
        controller.askAgain = true
        val res = controller.takeOverCurrent(doc)
        assertNotNull(res)
        assertEquals(1, res!!.takenOverMarks)
        assertEquals(1, res.takenOverStrokes)
        assertNull(controller.prompt)

        // Re-visiting page 0 does not prompt again.
        controller.evaluatePage(0)
        assertNull(controller.prompt)

        // Visiting page 1 still prompts because askAgain == true.
        controller.evaluatePage(1)
        assertEquals(1, controller.prompt?.count)

        // Dismissing with askAgain = false suppresses further prompts in this document.
        controller.askAgain = false
        controller.dismissCurrent()
        assertNull(controller.prompt)
        assertFalse(store.askAgainFor("doc-1.pdf"))
        controller.evaluatePage(1)
        assertNull(controller.prompt)
    }

    // -------------------------------------------------------------------------
    // 3. Flow 4: PDF Export Completeness
    // -------------------------------------------------------------------------

    @Test
    fun pageRangeParserHandlesRangesAndRejectsInvalidInput() {
        val ok = PageRangeParser.parse("1-3, 5, 3, 7-8", totalPages = 10)
        assertTrue(ok is PageRangeParser.Result.Valid)
        assertEquals(listOf(0, 1, 2, 4, 6, 7), (ok as PageRangeParser.Result.Valid).zeroBasedPages)

        assertTrue(PageRangeParser.parse("", 10) is PageRangeParser.Result.Invalid)
        assertTrue(PageRangeParser.parse("0-2", 10) is PageRangeParser.Result.Invalid)
        assertTrue(PageRangeParser.parse("5-2", 10) is PageRangeParser.Result.Invalid)
        assertTrue(PageRangeParser.parse("1-11", 10) is PageRangeParser.Result.Invalid)
        assertTrue(PageRangeParser.parse("abc", 10) is PageRangeParser.Result.Invalid)
    }

    @Test
    fun pdfExportOptionsValidationFileNameAppendixAndSizeEstimate() {
        val opts = PdfExportOptions(
            pages = PdfExportPages.Range,
            pageRangeText = "1-2, 4",
            includeNotesAppendix = true,
            addSearchableText = true,
            extraMargins = PdfExportExtraMargins.Keep,
            protectWithPassword = true,
            password = "secret",
            confirmPassword = "secret",
            fileName = "Lecture: 4 / Final",
        )
        assertEquals(listOf(0, 1, 3), opts.resolvePages(totalPages = 6, chapterRange = 0..2, pagesWithNotes = setOf(1, 3)))
        assertTrue(opts.isPasswordValid())
        assertTrue(opts.canExport(6, 0..2, setOf(1, 3)))
        assertEquals("Lecture_ 4 _ Final.pdf", PdfExportOptions.sanitizedFileName(opts.fileName))

        // Mismatched password disables export.
        val badPw = opts.copy(confirmPassword = "other")
        assertFalse(badPw.isPasswordValid())
        assertFalse(badPw.canExport(6, 0..2, setOf(1, 3)))

        // Chapter & WithNotes page resolution.
        assertEquals(listOf(2, 3, 4), opts.copy(pages = PdfExportPages.Chapter, protectWithPassword = false).resolvePages(10, 2..4, setOf(0)))
        assertEquals(listOf(1, 5), opts.copy(pages = PdfExportPages.WithNotes, protectWithPassword = false).resolvePages(10, null, setOf(5, 1)))

        // Size estimate reacts dynamically to options.
        val baseSize = PdfExportOptions.estimateSizeBytes(10, 3, 500_000L, PdfExportOptions(includeInk = false, includeNotesAppendix = false, addSearchableText = false))
        val richerSize = PdfExportOptions.estimateSizeBytes(10, 3, 500_000L, opts, insertedPageCount = 2, highlightCount = 5)
        assertTrue(richerSize > baseSize)

        // Appendix groups highlights by 1-based page number and respects selected pages.
        val highlights = listOf(
            Highlight("h1", 0, emptyList(), null, "Quote 1", "#FFF", "Note 1", 0L),
            Highlight("h2", 2, emptyList(), null, "Quote 3", "#FFF", "Note 3", 0L),
            Highlight("h3", 3, emptyList(), null, "Quote 4", "#FFF", "", 0L),
        )
        val appendix = PdfAppendixBuilder.buildEntries(highlights, setOf(0, 3))
        assertEquals(2, appendix.size)
        assertEquals(1, appendix[0].pageNumber)
        assertEquals(4, appendix[1].pageNumber)
        val plain = PdfAppendixBuilder.formatPlainText(appendix)
        assertTrue(plain.contains("Page 1"))
        assertTrue(plain.contains("Note: Note 1"))
        assertFalse(plain.contains("Quote 3"))
    }

    @Test
    fun pdfPasswordProtectorEncryptsPdfWithStandardSecurityHandler() {
        val minimalPdf = (
            "%PDF-1.4\n" +
                "1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n" +
                "2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n" +
                "3 0 obj\n<< /Type /Page /Parent 2 0 R /Contents 4 0 R >>\nendobj\n" +
                "4 0 obj\n<< /Length 22 >>\nstream\nBT (Hello Secret) Tj ET\nendstream\nendobj\n" +
                "trailer\n<< /Root 1 0 R >>\n%%EOF\n"
            ).toByteArray(Charsets.ISO_8859_1)

        val encrypted = PdfPasswordProtector.encrypt(minimalPdf, "top-secret-42")
        val text = String(encrypted, Charsets.ISO_8859_1)
        assertTrue(text.startsWith("%PDF-1.4"))
        assertTrue(text.contains("/Filter /Standard"))
        assertTrue(text.contains("/V 2 /R 3 /Length 128"))
        assertTrue(text.contains("/Encrypt "))
        assertFalse("Stream payload should be encrypted", text.contains("Hello Secret"))
    }

    // -------------------------------------------------------------------------
    // 4. Flow 2 & 13: Notebook Export Sheet Completeness
    // -------------------------------------------------------------------------

    @Test
    fun notebookExportOptionsAndArchiveFilteringWorkAcrossFormats() {
        val pdfOpts = NotebookExportOptions(
            format = NotebookExportFormat.Pdf,
            pages = NotebookExportPages.ChoosePages,
            pageRangeText = "1-2, 4",
            includePageTemplate = true,
            includeLinksAndBookmarks = true,
            includeRecognizedText = true,
            includeHiddenLayers = false,
            layerIds = listOf("l1"),
        )
        assertEquals(listOf(0, 1, 3), pdfOpts.resolvePageIndices(totalPages = 5, currentPageIndex = 2))
        assertTrue(pdfOpts.canExport(5, 2, hasLayers = true))

        val layers = listOf(
            LayerInfo("l1", "Ink", visible = true, locked = false, opacity = 1f, order = 0, hiddenOnPage = false, deletedAtMs = null),
            LayerInfo("l2", "Hidden", visible = false, locked = false, opacity = 1f, order = 1, hiddenOnPage = false, deletedAtMs = null),
        )
        assertEquals(listOf("l1"), pdfOpts.effectiveLayerIds(layers))
        assertEquals(listOf("l1", "l2"), pdfOpts.copy(includeHiddenLayers = true).effectiveLayerIds(layers))

        // Images (one PNG per page) estimates larger than PDF for the same pages.
        val imgOpts = pdfOpts.copy(format = NotebookExportFormat.Images)
        assertTrue(imgOpts.estimateSizeBytes(5, 3) > pdfOpts.estimateSizeBytes(5, 3))

        // Notebook (.ink) format exports all pages and toggles recordings / named version history.
        val nbWithoutExtras = NotebookExportOptions(
            format = NotebookExportFormat.Notebook,
            includeRecordings = false,
            includeNamedVersionHistory = false,
        )
        val nbWithExtras = nbWithoutExtras.copy(includeRecordings = true, includeNamedVersionHistory = true)
        assertEquals(listOf(0, 1, 2, 3, 4), nbWithExtras.resolvePageIndices(5, 0))
        assertTrue(
            nbWithExtras.estimateSizeBytes(5, 5, hasRecordings = true, namedVersionCount = 3) >
                nbWithoutExtras.estimateSizeBytes(5, 5, hasRecordings = true, namedVersionCount = 3),
        )

        // Archive entry filter respects recordings & named-only version history.
        assertFalse(NotebookExporter.shouldIncludeArchiveEntry("audio/clip1.m4a", nbWithoutExtras))
        assertTrue(NotebookExporter.shouldIncludeArchiveEntry("audio/clip1.m4a", nbWithExtras))
        assertFalse(NotebookExporter.shouldIncludeArchiveEntry("history/named-v1.json", nbWithoutExtras))
        assertTrue(NotebookExporter.shouldIncludeArchiveEntry("history/named-v1.json", nbWithExtras))
        assertFalse(NotebookExporter.shouldIncludeArchiveEntry("history/auto-2026.json", nbWithExtras))

        // Real .ink.zip creation from a temp directory.
        val tempRoot = Files.createTempDirectory("ink-export-test").toFile()
        try {
            val nbDir = File(tempRoot, "Notes.ink").apply { mkdirs() }
            File(nbDir, "page1.inkj").writeText("""{"strokes":[]}""")
            File(nbDir, "audio").apply { mkdirs() }.let { File(it, "rec.m4a").writeText("audio") }
            File(nbDir, "history").apply { mkdirs() }.let {
                File(it, "milestone.json").writeText("{}")
                File(it, "auto-1.json").writeText("{}")
            }
            val outDir = File(tempRoot, "out").apply { mkdirs() }
            val result = NotebookExporter.exportNotebookArchive(null, outDir, "Notes", nbDir, nbWithExtras)
            assertEquals(1, result.files.size)
            ZipFile(result.files.first()).use { zip ->
                val names = zip.entries().toList().map { it.name }.toSet()
                assertTrue("export-manifest.json" in names)
                assertTrue("Notes.ink/page1.inkj" in names)
                assertTrue("Notes.ink/audio/rec.m4a" in names)
                assertTrue("Notes.ink/history/milestone.json" in names)
                assertFalse("Notes.ink/history/auto-1.json" in names)
            }
        } finally {
            tempRoot.deleteRecursively()
        }
    }

    // -------------------------------------------------------------------------
    // 5. Flow 13: Video Picture in Picture
    // -------------------------------------------------------------------------

    @Test
    fun videoPipControllerHandlesAvailabilityClampingAndModeChanges() {
        // Aspect ratio clamping stays within Android's [1/2.39, 2.39] limits.
        val (wideW, wideH) = VideoPipController.clampAspectRatio(4000, 1000)
        assertTrue(wideW.toFloat() / wideH.toFloat() <= 2.39f + 0.001f)
        val (tallW, tallH) = VideoPipController.clampAspectRatio(100, 1000)
        assertTrue(tallW.toFloat() / tallH.toFloat() >= (1f / 2.39f) - 0.001f)

        // Supported device enters PiP.
        var lastEntered: Pair<Int, Int>? = null
        val supported = VideoPipController(
            object : VideoPipPlatform {
                override fun availability() = VideoPipAvailability.Available
                override fun enterPip(aspectWidth: Int, aspectHeight: Int, sourceHint: android.graphics.Rect?): Boolean {
                    lastEntered = aspectWidth to aspectHeight
                    return true
                }
            },
        )
        assertEquals(VideoPipResult.Entered, supported.requestPip(1920, 1080))
        assertTrue(supported.inPipMode)
        assertNotNull(lastEntered)
        supported.onPipModeChanged(false)
        assertFalse(supported.inPipMode)

        // Unsupported device returns clean fallback.
        val unsupported = VideoPipController(
            object : VideoPipPlatform {
                override fun availability() = VideoPipAvailability.UnsupportedDevice
                override fun enterPip(aspectWidth: Int, aspectHeight: Int, sourceHint: android.graphics.Rect?) = false
            },
        )
        assertEquals(
            VideoPipResult.Unavailable(VideoPipAvailability.UnsupportedDevice),
            unsupported.requestPip(1280, 720),
        )
        assertEquals(VideoPipAvailability.UnsupportedDevice, unsupported.lastUnavailableReason)

        // Disabled in settings returns DisabledInSettings.
        val disabled = VideoPipController(
            object : VideoPipPlatform {
                override fun availability() = VideoPipAvailability.DisabledInSettings
                override fun enterPip(aspectWidth: Int, aspectHeight: Int, sourceHint: android.graphics.Rect?) = false
            },
        )
        assertEquals(
            VideoPipResult.Unavailable(VideoPipAvailability.DisabledInSettings),
            disabled.requestPip(1280, 720),
        )
    }

    // -------------------------------------------------------------------------
    // 6. Flow 5: Search — All libraries + App Lock guard
    // -------------------------------------------------------------------------

    @Test
    fun crossLibrarySearchQueriesAllLibrariesAndRespectsAppLock() {
        val core = StubCore()
        val ownLib = core.openLibrary("lib-own", null)
        val sharedLib = core.openLibrary("lib-shared", null)

        val n1 = ownLib.createNote("", "Thermodynamics")
        ownLib.openNote(n1.path).apply { setText("Entropy increases in closed systems."); save() }
        val n2 = sharedLib.createNote("", "Thermodynamics")
        sharedLib.openNote(n2.path).apply { setText("Entropy and lab measurements."); save() }

        val targets = listOf(
            RegisteredLibraryTarget("own", "My library", "lib-own", isOwnLibrary = true, isCurrent = true, isLocked = false),
            RegisteredLibraryTarget("shared-1", "Physics Lab", "lib-shared", isOwnLibrary = false, isCurrent = false, isLocked = false),
        )
        val handles = mapOf("own" to ownLib, "shared-1" to sharedLib)

        // Scope = ThisLibrary searches only the current library.
        val thisOnly = CrossLibrarySearcher.search(targets, SearchLibraryScope.ThisLibrary, "Entropy") { handles[it.id] }
        assertEquals(1, thisOnly.searchedLibraryCount)
        assertEquals(0, thisOnly.skippedLockedLibraries)
        assertTrue(thisOnly.hits.all { it.libraryId == "own" })

        // Scope = AllLibraries searches both libraries and keeps same-named items grouped per library.
        val all = CrossLibrarySearcher.search(targets, SearchLibraryScope.AllLibraries, "Entropy") { handles[it.id] }
        assertEquals(2, all.searchedLibraryCount)
        assertEquals(0, all.skippedLockedLibraries)
        val groups = ScopedSearchGroup.group(all.hits)
        assertEquals(2, groups.size)
        assertEquals(setOf("My library", "Physics Lab"), groups.map { it.libraryName }.toSet())

        // App Lock guard: locked libraries are skipped and never leak hits.
        val lockedTargets = targets.map { it.copy(isLocked = true) }
        val lockedOutcome = CrossLibrarySearcher.search(lockedTargets, SearchLibraryScope.AllLibraries, "Entropy") { handles[it.id] }
        assertEquals(0, lockedOutcome.searchedLibraryCount)
        assertEquals(2, lockedOutcome.skippedLockedLibraries)
        assertTrue(lockedOutcome.hits.isEmpty())
    }
}
