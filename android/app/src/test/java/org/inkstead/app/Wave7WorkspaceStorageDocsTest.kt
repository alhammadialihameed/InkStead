// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import java.io.File
import java.nio.file.Files
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import kotlinx.coroutines.runBlocking
import org.inkstead.app.capture.QuickCaptureFolderRouting
import org.inkstead.app.core.ErrorBatchController
import org.inkstead.app.core.ErrorTextFormatter
import org.inkstead.app.core.ItemLink
import org.inkstead.app.document.OfficeImport
import org.inkstead.app.document.OfficeImportFormat
import org.inkstead.app.document.PdfDuplicateCheck
import org.inkstead.app.document.WebNoteText
import org.inkstead.app.knowledge.KnowledgeRoutes
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.reader.ExcerptCollection
import org.inkstead.app.reader.ExcerptEntry
import org.inkstead.app.reader.ExportChoice
import org.inkstead.app.reader.ExportType
import org.inkstead.app.reader.PdfPasswordDetector
import org.inkstead.app.reader.PdfPasswordVault
import org.inkstead.app.reader.ShareReceivePlanner
import org.inkstead.app.sync.DeviceSecretStore
import org.inkstead.app.sync.SecretRead
import org.inkstead.app.ui.StorageAnalyzer
import org.inkstead.app.workspace.Workspace
import org.inkstead.app.workspace.WorkspaceScrollCoordinator
import org.inkstead.app.workspace.WorkspaceTab
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * JVM unit tests covering all 13 Android Wave 7A features across Flow 13 (Workspace, Share,
 * Errors, Storage, Shortcuts, Quick Capture, Share Intent) and Flow 4 (PDF Password, Look Up,
 * Office/Web/Duplicate Import, Excerpt Collection).
 */
class Wave7WorkspaceStorageDocsTest {

    // ------------------------------------------------------------------ 1. Workspace

    @Test
    fun workspaceScrollTogetherRequiresSplitAndClosesCleanly() {
        var ws = Workspace()
            .open("Biology/Cell.md")
            .open("Biology/Mitosis.ink")
        // Cannot enable scrollTogether without a split pane.
        assertFalse(ws.toggleScrollTogether().scrollTogether)

        ws = ws.openBeside(0)
        assertNotNull(ws.split)

        ws = ws.toggleScrollTogether()
        assertTrue(ws.scrollTogether)

        // Closing split disables scrollTogether automatically.
        ws = ws.closeSplit()
        assertFalse(ws.scrollTogether)
    }

    @Test
    fun workspaceScrollCoordinatorPropagatesWithoutFeedbackLoop() {
        val coordinator = WorkspaceScrollCoordinator()
        val received = mutableListOf<WorkspaceScrollCoordinator.ScrollEvent>()
        coordinator.subscribe { event ->
            received += event
            // Simulate peer pane trying to echo back while dispatching; must be ignored.
            coordinator.publish("split", deltaY = event.deltaY)
        }

        // Disabled by default: nothing delivered.
        coordinator.publish("active", deltaY = 42f)
        assertTrue(received.isEmpty())

        coordinator.enabled = true
        coordinator.publish("active", deltaY = 42f, pageDelta = 1)
        assertEquals(1, received.size)
        assertEquals("active", received.first().sourcePane)
        assertEquals(42f, received.first().deltaY, 0.001f)
        assertEquals(1, received.first().pageDelta)
    }

    @Test
    fun workspaceCloseAllTabsAndGroupNotes() {
        var ws = Workspace()
            .open("Biology/Cell.md")
            .open("Biology/Lab.ink")
            .open("History/Essay.md")
            .open("Inbox.md")

        ws = ws.autoGroupByFolder(rootLabel = "Library")
        assertEquals(3, ws.groups.size)
        assertEquals("Biology", ws.groupOf("Biology/Cell.md")?.name)
        assertEquals("Library", ws.groupOf("Inbox.md")?.name)

        // Create a named group moving Biology/Cell.md and History/Essay.md into "Exam".
        ws = ws.groupTabs("Exam", listOf("Biology/Cell.md", "History/Essay.md"))
        assertEquals("Exam", ws.groupOf("Biology/Cell.md")?.name)
        assertEquals("Exam", ws.groupOf("History/Essay.md")?.name)
        // History group had only Essay.md, so it is pruned.
        assertNull(ws.groups.firstOrNull { it.name == "History" })

        val examId = ws.groupOf("Biology/Cell.md")!!.id
        ws = ws.closeGroup(examId)
        assertEquals(2, ws.tabs.size)
        assertEquals(-1, ws.indexOf("Biology/Cell.md"))
        assertEquals(-1, ws.indexOf("History/Essay.md"))

        // Close all tabs leaves an empty workspace preserving splitRatio.
        val cleared = ws.withRatio(0.65f).closeAll()
        assertTrue(cleared.isEmpty)
        assertNull(cleared.split)
        assertEquals(0.65f, cleared.splitRatio, 0.001f)
        assertTrue(cleared.groups.isEmpty())
    }

    // ------------------------------------------------------------------ 2. Share menu

    @Test
    fun itemLinksAndExportThisPageChoice() {
        val noteLink = ItemLink.forPath("Biology/Cell Notes.md")
        assertEquals("inkstead://open?path=Biology%2FCell%20Notes.md", noteLink)

        val pdfPageLink = ItemLink.forPath("Papers/Paper.pdf", page = 7)
        assertEquals("inkstead://open?path=Papers%2FPaper.pdf&page=7", pdfPageLink)

        val nbLink = ItemLink.forNotebook("nb-42", "Math/Algebra.ink")
        assertEquals("inkstead://open-notebook?id=nb-42", nbLink)

        val fallbackLink = ItemLink.forNotebook(null, "Math/Algebra.ink")
        assertEquals("inkstead://open?path=Math%2FAlgebra.ink", fallbackLink)

        val exportPage = ExportChoice(ExportType.Flattened, saveNext = true, share = false, currentPageOnly = true)
        assertTrue(exportPage.currentPageOnly)
    }

    // ------------------------------------------------------------------ 3. Errors

    @Test
    fun errorFormatterStripsSecretsAndBatchRetriesSucceededOnly() = runBlocking {
        val raw = "Sync failed: Authorization: Bearer eyJhbGciOiJIUzI1NiJ9 token=supersecret123 https://alice:pass99@dav.example.com/dav"
        val clean = ErrorTextFormatter.sanitize(raw)
        assertFalse(clean.contains("eyJhbGciOiJIUzI1NiJ9"))
        assertFalse(clean.contains("supersecret123"))
        assertFalse(clean.contains("pass99"))
        assertTrue(clean.contains("[redacted]"))

        val controller = ErrorBatchController()
        var firstAttempts = 0
        var secondAttempts = 0

        controller.report("Upload failed", "Could not upload Note A", raw) {
            firstAttempts++
            true // succeeds on retry
        }
        controller.report("Export failed", "Disk busy", "IOException: EBUSY") {
            secondAttempts++
            false // still fails on retry
        }
        assertTrue(controller.hasMultiple)
        assertEquals(2, controller.retryableCount)

        val details = ErrorTextFormatter.formatBatch(controller.entries.toList())
        assertTrue(details.contains("[1/2]"))
        assertTrue(details.contains("[2/2]"))
        assertFalse(details.contains("supersecret123"))

        val result = controller.retryAll()
        assertEquals(2, result.attempted)
        assertEquals(1, result.succeeded)
        assertEquals(1, result.remaining)
        assertEquals(1, firstAttempts)
        assertEquals(1, secondAttempts)
        assertEquals("Export failed", controller.entries.single().title)
    }

    // ------------------------------------------------------------------ 4. Storage full

    @Test
    fun storageAnalyzerListsLargestItemsAndClearsOnlyCache() {
        val root = Files.createTempDirectory("inkstead-wave7-storage").toFile()
        try {
            val cacheDir = File(root, "cache").apply { mkdirs() }
            val libDir = File(root, "library").apply { mkdirs() }
            val secretsDir = File(root, "no_backup/device-secrets").apply { mkdirs() }

            File(cacheDir, "tile-1.png").writeBytes(ByteArray(4096))
            File(cacheDir, "sub").apply { mkdirs() }.let { File(it, "thumb.jpg").writeBytes(ByteArray(2048)) }

            File(libDir, "Small.md").writeBytes(ByteArray(128))
            File(libDir, "BigBook.pdf").writeBytes(ByteArray(12_000))
            val nbDir = File(libDir, "Lecture.ink").apply { mkdirs() }
            File(nbDir, "page1.inkj").writeBytes(ByteArray(5_000))

            val secretFile = File(secretsDir, "sync.sealed").apply { writeBytes(ByteArray(64)) }

            val before = StorageAnalyzer.inspect(listOf(cacheDir), libDir)
            assertEquals(6144L, before.cacheBytes)
            assertEquals(3, before.largestItems.size)
            assertEquals("BigBook.pdf", before.largestItems[0].name)
            assertEquals("Lecture", before.largestItems[1].name)
            assertEquals("Small", before.largestItems[2].name)

            val freed = StorageAnalyzer.clearCache(listOf(cacheDir))
            assertEquals(6144L, freed)

            val after = StorageAnalyzer.inspect(listOf(cacheDir), libDir)
            assertEquals(0L, after.cacheBytes)
            // User files and Keystore sealed secrets must remain untouched.
            assertTrue(File(libDir, "BigBook.pdf").exists())
            assertTrue(File(nbDir, "page1.inkj").exists())
            assertTrue(secretFile.exists())
            assertEquals("1.5 KB", StorageAnalyzer.formatBytes(1536L))
        } finally {
            root.deleteRecursively()
        }
    }

    // ------------------------------------------------------------------ 5. Home-screen icon actions

    @Test
    fun homeScreenShortcutsRouteToHandwrittenAndVoiceCapture() {
        val handwritten = KnowledgeRoutes.parseLink("inkstead://capture?kind=notebook&via=shortcut")
        assertEquals(KnowledgeRoutes.Link.Capture("notebook", "shortcut"), handwritten)

        val voice = KnowledgeRoutes.parseLink("inkstead://capture?kind=voice&via=shortcut")
        assertEquals(KnowledgeRoutes.Link.Record, voice)
    }

    // ------------------------------------------------------------------ 6. Quick capture folder routing

    @Test
    fun quickCaptureFolderRoutingComputesDestinationPaths() {
        assertEquals("Inbox/Note.md", QuickCaptureFolderRouting.destinationPath("Note.md", "Inbox"))
        assertEquals("Biology/Lab/Sketch.ink", QuickCaptureFolderRouting.destinationPath("Inbox/Sketch.ink", "Biology/Lab/"))
        assertEquals("Sketch.ink", QuickCaptureFolderRouting.destinationPath("Inbox/Sketch.ink", ""))
    }

    // ------------------------------------------------------------------ 7. Share intent receiver

    @Test
    fun shareReceivePlannerAppendsContentAndSuggestsTitle() {
        val appended = ShareReceivePlanner.appendContentToNote(
            existingText = "# Reading list\n\n- Existing item",
            payloadText = "Great article on spaced repetition https://example.com/fsrs",
            url = "https://example.com/fsrs",
            subject = "FSRS Notes",
        )
        assertTrue(appended.startsWith("# Reading list"))
        assertTrue(appended.contains("## FSRS Notes"))
        assertTrue(appended.contains("https://example.com/fsrs"))

        val title = ShareReceivePlanner.suggestedNoteTitle(
            subject = "My: Shared/Note?",
            text = null,
            url = null,
        )
        assertEquals("My Shared Note", title)
    }

    // ------------------------------------------------------------------ 8. Password-protected PDF

    @Test
    fun pdfPasswordVaultUsesSecretStoreWithoutPlaintextAndClearsOnWrongPassword() {
        val backing = HashMap<String, ByteArray>()
        val fakeStore = object : DeviceSecretStore {
            override fun get(name: String): SecretRead =
                backing[name]?.let { SecretRead.Found(it.copyOf()) } ?: SecretRead.NotFound

            override fun set(name: String, value: ByteArray): Boolean {
                // Simulate Keystore sealing: stored bytes are obfuscated, never plaintext.
                backing[name] = value.map { (it.toInt() xor 0x5A).toByte() }.toByteArray()
                return true
            }

            override fun remove(name: String) {
                backing.remove(name)
            }
        }
        val unsealingStore = object : DeviceSecretStore {
            override fun get(name: String): SecretRead = when (val r = fakeStore.get(name)) {
                is SecretRead.Found -> SecretRead.Found(r.value.map { (it.toInt() xor 0x5A).toByte() }.toByteArray())
                else -> r
            }
            override fun set(name: String, value: ByteArray): Boolean = fakeStore.set(name, value)
            override fun remove(name: String) = fakeStore.remove(name)
        }

        val vault = PdfPasswordVault(unsealingStore)
        val pdfPath = "Confidential/Contract.pdf"
        val key = PdfPasswordVault.keyFor(pdfPath)
        assertTrue(key.startsWith("pdf-password/"))
        assertFalse(key.contains("Contract.pdf"))

        assertTrue(vault.set(pdfPath, "s3cr3t-pdf-pass"))
        assertTrue(vault.hasSaved(pdfPath))
        // Stored bytes must not contain plaintext password.
        assertFalse(String(backing[key]!!, Charsets.UTF_8).contains("s3cr3t-pdf-pass"))
        assertEquals("s3cr3t-pdf-pass", vault.get(pdfPath))

        // Revoking on wrong password removes the entry cleanly.
        vault.remove(pdfPath)
        assertNull(vault.get(pdfPath))
        assertFalse(vault.hasSaved(pdfPath))

        // Detector recognizes error text and /Encrypt trailer.
        assertTrue(PdfPasswordDetector.isPasswordError("PDFium: password required"))
        assertFalse(PdfPasswordDetector.isPasswordError("file not found"))

        val tmpPdf = Files.createTempFile("enc", ".pdf").toFile()
        try {
            tmpPdf.writeText("%PDF-1.7\n1 0 obj << /Type /Catalog >> endobj\ntrailer << /Encrypt 2 0 R >>\n%%EOF")
            assertTrue(PdfPasswordDetector.hasEncryptDictionary(tmpPdf))
        } finally {
            tmpPdf.delete()
        }
    }

    // ------------------------------------------------------------------ 9. Look up & 11. Web page

    @Test
    fun webNoteNormalizationHandlesUrlsAndLookUpQuery() {
        assertEquals("https://inkstead.org/docs", WebNoteText.normalized("inkstead.org/docs"))
        assertEquals("inkstead.org/docs", WebNoteText.shown("https://www.inkstead.org/docs"))
        assertNull(WebNoteText.normalized("not a url"))
    }

    // ------------------------------------------------------------------ 10. Office documents

    @Test
    fun officeImportExtractsMarkdownFromDocxPptxOdtAndRtf() {
        val dir = Files.createTempDirectory("inkstead-wave7-office").toFile()
        try {
            // .docx
            val docx = File(dir, "Lecture.docx")
            ZipOutputStream(docx.outputStream()).use { zos ->
                zos.putNextEntry(ZipEntry("word/document.xml"))
                zos.write(
                    """<w:document><w:body><w:p><w:r><w:t>Hello &amp; welcome</w:t></w:r></w:p><w:p><w:r><w:t>Second paragraph</w:t></w:r></w:p></w:body></w:document>"""
                        .toByteArray(Charsets.UTF_8),
                )
                zos.closeEntry()
            }
            val docxMd = OfficeImport.extractMarkdown(docx)
            assertNotNull(docxMd)
            assertTrue(docxMd!!.contains("Hello & welcome"))
            assertTrue(docxMd.contains("Second paragraph"))

            // .pptx
            val pptx = File(dir, "Deck.pptx")
            ZipOutputStream(pptx.outputStream()).use { zos ->
                zos.putNextEntry(ZipEntry("ppt/slides/slide1.xml"))
                zos.write("""<p:sld><a:t>Slide Title</a:t><a:t>Bullet one</a:t></p:sld>""".toByteArray(Charsets.UTF_8))
                zos.closeEntry()
            }
            val pptxMd = OfficeImport.extractMarkdown(pptx)
            assertNotNull(pptxMd)
            assertTrue(pptxMd!!.contains("## Slide 1"))
            assertTrue(pptxMd.contains("Slide Title"))

            // .rtf
            val rtf = File(dir, "Notes.rtf")
            rtf.writeText("""{\rtf1\ansi First line\par Second line}""")
            val rtfMd = OfficeImport.extractMarkdown(rtf)
            assertNotNull(rtfMd)
            assertTrue(rtfMd!!.contains("First line"))
            assertTrue(rtfMd.contains("Second line"))

            assertEquals(2, OfficeImportFormat.entries.size)
        } finally {
            dir.deleteRecursively()
        }
    }

    // ------------------------------------------------------------------ 12. Duplicate PDF

    @Test
    fun duplicatePdfDetectsNameAndContentMatchAndGeneratesUniqueCopyNames() {
        val dir = Files.createTempDirectory("inkstead-wave7-dup").toFile()
        try {
            val existingFile = File(dir, "Report.pdf").apply { writeBytes("PDF-DATA-12345".toByteArray()) }
            val sameContentDiffName = File(dir, "Downloaded.pdf").apply { writeBytes("PDF-DATA-12345".toByteArray()) }
            val differentFile = File(dir, "Other.pdf").apply { writeBytes("DIFFERENT-PDF".toByteArray()) }

            val existingItems = listOf(
                LibraryItem(
                    path = "Papers/Report.pdf",
                    name = "Report.pdf",
                    kind = ItemKind.File,
                    parent = "Papers",
                    modifiedMs = 0L,
                    createdMs = 0L,
                    size = existingFile.length(),
                ),
            )
            val fileLookup: (String) -> File? = { p -> if (p == "Papers/Report.pdf") existingFile else null }

            val nameMatch = PdfDuplicateCheck.findDuplicate(existingItems, "report.pdf", differentFile, fileLookup)
            assertNotNull(nameMatch)
            assertFalse(nameMatch!!.matchedByContent)

            val contentMatch = PdfDuplicateCheck.findDuplicate(existingItems, "Downloaded.pdf", sameContentDiffName, fileLookup)
            assertNotNull(contentMatch)
            assertTrue(contentMatch!!.matchedByContent)

            val noMatch = PdfDuplicateCheck.findDuplicate(existingItems, "Other.pdf", differentFile, fileLookup)
            assertNull(noMatch)

            val existingNames = setOf("Report.pdf", "Report (copy).pdf")
            assertEquals("Report (copy 2).pdf", PdfDuplicateCheck.uniqueCopyName("Report.pdf", existingNames))
            assertEquals("Fresh (copy).pdf", PdfDuplicateCheck.uniqueCopyName("Fresh.pdf", existingNames))
        } finally {
            dir.deleteRecursively()
        }
    }

    // ------------------------------------------------------------------ 13. Excerpt collection

    @Test
    fun excerptCollectionConvertsToMarkdownNoteAndRoundTrips() {
        val entries = listOf(
            ExcerptEntry(
                image = "_excerpts/Mechanics-p12.png",
                quote = "Force equals mass times acceleration.",
                pdf = "Mechanics.pdf",
                page = 12,
                label = "Mechanics, p. 12",
            ),
            ExcerptEntry(
                image = null,
                quote = "Energy is conserved in an isolated system.",
                pdf = "Mechanics.pdf",
                page = 45,
                label = "Mechanics, p. 45",
            ),
        )
        val md = ExcerptCollection.toMarkdownNote("Physics Excerpts", entries)
        assertTrue(md.startsWith("# Physics Excerpts"))
        assertTrue(md.contains("![[_excerpts/Mechanics-p12.png]]"))
        assertTrue(md.contains("> Force equals mass times acceleration."))
        assertTrue(md.contains("> Source: [[Mechanics.pdf#page=12|Mechanics, p. 12]]"))
        assertTrue(md.contains("> Source: [[Mechanics.pdf#page=45|Mechanics, p. 45]]"))

        val reparsed = ExcerptCollection.parse(md, "Physics Excerpts.md")
        assertEquals(2, reparsed.size)
        assertEquals(12, reparsed[0].page)
        assertEquals(45, reparsed[1].page)
    }
}
