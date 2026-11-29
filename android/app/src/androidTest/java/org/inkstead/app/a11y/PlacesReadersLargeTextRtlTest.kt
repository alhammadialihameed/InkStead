// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.a11y

import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.ui.hasTagStarting
import org.inkstead.app.ui.openSidebar
import org.inkstead.app.ui.waitForTag
import org.inkstead.app.ui.waitOrSay
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

/**
 * The places and readers in Arabic at the largest font size (Phase 5, checklist 61), as Apple's LargeTextRTLPlacesUITests
 * and LargeTextRTLReadersUITests check them; the editor's own parts are in EditorLargeTextRtlTest. Places: All notes, a
 * folder, the sidebar or the bottom bar, Settings with a group, Sync. Readers: a PDF, an ePub, a note's views, Study with
 * a card's answer. On each: every control has a name and a 48 dp target, no text is cut off and no node clipped, and the
 * order mirrors (the start edge's control on the right, the first tab right of the last). A problem that stays on
 * purpose is in [ALLOWED] with its reason.
 */
@RunWith(AndroidJUnit4::class)
class PlacesReadersLargeTextRtlTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val steps by lazy { AuditSteps(compose, arabic = true) }

    @Before
    fun native() = assumeTrue("needs the native core", CoreBridge.core.isNative)

    @After
    fun tearDown() = steps.delete()

    private fun audit(screen: String, atLeast: Int = 3) =
        ScreenAudit.audit(compose, screen, atLeast) { line -> ALLOWED.keys.any { line.startsWith(it) } }

    private fun assertClean(problems: List<String?>) = problems.filterNotNull().let {
        assertTrue(it.joinToString("\n", "Arabic at 200 %:\n"), it.isEmpty())
    }

    /** The places beside the library: the rail's All notes on the right, or the first tab (Notes) right of the last (Voice). */
    private fun placesMirrored(screen: String): List<String?> {
        val inBar = { id: Int -> hasText(steps.str(id)) and hasAnyAncestor(hasTestTag("bottomBar")) }
        return listOf(
            ScreenAudit.onTheRight(compose, screen, "rail-AllNotes"),
            ScreenAudit.mirrored(compose, screen, inBar(R.string.notes), inBar(R.string.voice), "the Notes tab", "the Voice tab"),
        )
    }

    @Test
    fun allNotesAFolderAndTheSidebarOrTabs() {
        steps.start("rtl-places") { root ->
            File(root, "Physics").mkdirs()
            File(root, "Physics/Forces.md").writeText("# Forces\n\nA force changes how a body moves.\n")
        }
        val problems = mutableListOf<String?>()
        steps.allNotes()
        problems += audit("All notes")
        problems += placesMirrored("All notes")

        // A folder: its breadcrumb reads from the right, All notes first. All notes lists notes only, so straight in.
        compose.runOnUiThread { org.inkstead.app.knowledge.KnowledgeNav.go(org.inkstead.app.ui.Place.Folder("Physics")) }
        val crumb = { name: String -> hasText(name) and hasAnyAncestor(hasTestTag("breadcrumb")) }
        compose.waitOrSay("the Physics folder") { compose.onAllNodes(crumb("Physics")).fetchSemanticsNodes().isNotEmpty() }
        problems += audit("a folder")
        problems += ScreenAudit.mirrored(compose, "a folder", crumb(steps.str(R.string.all_notes)), crumb("Physics"), "All notes", "Physics")

        // The sidebar beside the library (a drawer on a tablet), on the right.
        if (!steps.exists("bottomBar")) {
            compose.openSidebar()
            problems += audit("the sidebar")
            problems += ScreenAudit.onTheRight(compose, "the sidebar", "sidebarSettings")
            steps.pressBack()
        }
        assertClean(problems)
    }

    @Test
    fun settingsAndAGroup() {
        steps.start("rtl-settings")
        val problems = mutableListOf<String?>()
        steps.openSettings()
        problems += audit("Settings")
        problems += ScreenAudit.onTheRight(compose, "Settings", "settingsClose")
        compose.onNodeWithTag("settingsGroup-Accessibility").performScrollTo().performClick()
        compose.waitOrSay("the Accessibility page") { steps.exists("settingsAnnounceRemote") }
        problems += audit("Settings, Accessibility")
        problems += ScreenAudit.onTheRight(compose, "Settings, Accessibility", "settingsSubPageBack")
        assertClean(problems)
    }

    @Test
    fun sync() {
        steps.start("rtl-sync")
        steps.openSync()
        assertClean(listOf<String?>() + audit("Sync") + ScreenAudit.onTheRight(compose, "Sync", "settingsSubPageBack"))
    }

    @Test
    fun aPdf() {
        steps.start("rtl-pdf") { root -> steps.printedPdf(File(root, "Mechanics.pdf")) }
        steps.openPdf("Mechanics")
        val problems = mutableListOf<String?>()
        problems += audit("PDF reader")
        problems += ScreenAudit.onTheRight(compose, "PDF reader", "pdfBack")
        assertClean(problems)
    }

    @Test
    fun anEpub() {
        steps.start("rtl-epub") { root -> tinyEpub(File(root, "Waves.epub")) }
        steps.openItem("Waves")
        compose.waitForTag("epubReader", 20_000)
        compose.waitForIdle()
        val problems = mutableListOf<String?>()
        problems += audit("ePub reader")
        problems += ScreenAudit.onTheRight(compose, "ePub reader", "epubBack")
        assertClean(problems)
    }

    @Test
    fun aNotesViews() {
        steps.start("rtl-note") { root ->
            File(root, "Pendulum lab.md").writeText("# Pendulum lab\n\n- The period depends on the length.\n- Not on the mass.\n")
        }
        steps.openItem("Pendulum lab")
        compose.waitForTag("markdownEditor")
        // The views (Live, Reading, Source) are the Advanced editor's: More › Editor › Advanced first.
        if (!steps.exists("viewMode") && !steps.existsStarting("view-")) {
            compose.onNodeWithTag("noteMore").performClick()
            compose.waitForTag("editorMode")
            compose.onNodeWithTag("editorMode").performClick()
            compose.waitForTag("editorModeSheet")
            compose.onNode(hasText(steps.str(R.string.md_mode_advanced)) and hasAnyAncestor(hasTestTag("editorModeCards"))).performClick()
            compose.onNodeWithTag("editorModeDone").performClick()
            compose.waitForTag("formattingBar")
        }
        val problems = mutableListOf<String?>()
        problems += audit("a note")
        problems += ScreenAudit.onTheRight(compose, "a note", "noteBack")

        // Its views: in the bar beside the page (a tablet shows them as buttons), More on a phone.
        if (!steps.existsStarting("view-")) {
            // At large text the views are one bar button with a menu; its click action reaches it wherever the bar scrolled.
            compose.onNodeWithTag(if (steps.exists("viewMode")) "viewMode" else "noteMore").performSemanticsAction(SemanticsActions.OnClick)
        }
        compose.waitOrSay("the note's views") { steps.existsStarting("view-") }
        problems += audit("a note's views")
        // The last view (reading), then the note shown that way.
        val views = compose.onAllNodes(hasTagStarting("view-")).fetchSemanticsNodes()
        compose.onAllNodes(hasTagStarting("view-"))[views.size - 1].performClick()
        compose.waitForIdle()
        problems += audit("a note in another view")
        problems += ScreenAudit.onTheRight(compose, "a note in another view", "noteBack")
        assertClean(problems)
    }

    @Test
    fun studyAndACardsAnswer() {
        steps.start("rtl-study")
        steps.openStudy()
        val problems = mutableListOf<String?>()
        problems += audit("Study")
        problems += placesMirrored("Study")
        steps.newCard()
        steps.studyFirstCard()
        problems += audit("a card's answer")
        assertClean(problems)
    }

    /** A one-chapter EPUB 3: the mimetype first and stored, the container, the package, the nav and one chapter. */
    private fun tinyEpub(file: File) {
        ZipOutputStream(file.outputStream()).use { zip ->
            val mime = "application/epub+zip".toByteArray()
            zip.putNextEntry(
                ZipEntry("mimetype").apply {
                    method = ZipEntry.STORED
                    size = mime.size.toLong()
                    compressedSize = mime.size.toLong()
                    crc = CRC32().apply { update(mime) }.value
                },
            )
            zip.write(mime)
            zip.closeEntry()
            fun add(name: String, text: String) {
                zip.putNextEntry(ZipEntry(name))
                zip.write(text.toByteArray())
                zip.closeEntry()
            }
            add(
                "META-INF/container.xml",
                """<?xml version="1.0" encoding="UTF-8"?>
                |<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
                |<rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles>
                |</container>
                """.trimMargin(),
            )
            add(
                "OEBPS/content.opf",
                """<?xml version="1.0" encoding="UTF-8"?>
                |<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id">
                |<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
                |<dc:identifier id="id">inkstead-test-waves</dc:identifier><dc:title>Waves</dc:title><dc:language>en</dc:language>
                |<meta property="dcterms:modified">2026-11-29T00:00:00Z</meta>
                |</metadata>
                |<manifest>
                |<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
                |<item id="c1" href="c1.xhtml" media-type="application/xhtml+xml"/>
                |</manifest>
                |<spine><itemref idref="c1"/></spine>
                |</package>
                """.trimMargin(),
            )
            add(
                "OEBPS/nav.xhtml",
                """<?xml version="1.0" encoding="UTF-8"?>
                |<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"><head><title>Waves</title></head>
                |<body><nav epub:type="toc"><ol><li><a href="c1.xhtml">Waves</a></li></ol></nav></body></html>
                """.trimMargin(),
            )
            add(
                "OEBPS/c1.xhtml",
                """<?xml version="1.0" encoding="UTF-8"?>
                |<html xmlns="http://www.w3.org/1999/xhtml"><head><title>Waves</title></head><body><h1>Waves</h1>
                |${(1..12).joinToString("") { "<p>A wave carries energy from one place to another without carrying the water with it.</p>" }}
                |</body></html>
                """.trimMargin(),
            )
        }
    }

    private companion object {
        /**
         * Problems that stay on purpose: the start of the problem's line (the control's tag or name), and why. Filled
         * from the first run on the phone and the tablet; every other problem is fixed in the screen.
         */
        val ALLOWED: Map<String, String> = mapOf(
            "noteTitle" to "a note's title bar keeps its title to one line and ellipsizes it, like the notebook's (M3 top app bar); the full title is its label",
            "readerTitle" to "a reader's title bar keeps the book's name to one line and ellipsizes it (M3 top app bar); the full name is its label",
        )
    }
}
