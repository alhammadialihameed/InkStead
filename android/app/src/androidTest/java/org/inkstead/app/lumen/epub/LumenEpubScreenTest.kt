// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.epub

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import java.io.File
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.ReadingShot
import org.inkstead.app.reader.EpubReaderScreen
import org.inkstead.app.testing.ContentFragmentActivity
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.waitForTag
import org.junit.After
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class LumenEpubScreenTest {
    @get:Rule val compose = createEmptyComposeRule()
    private val library = FlowLibrary("epub")
    private var scenario: ActivityScenario<ContentFragmentActivity>? = null

    @After fun cleanUp() {
        scenario?.close()
        ContentFragmentActivity.content = {}
        library.delete()
    }

    private fun open(enabled: Boolean, shot: ReadingShot = ReadingShot.Light) {
        val file = library.root.resolve("The Orchard.epub")
        writeBook(file)
        val item = LibraryItem(file.name, file.name, ItemKind.File, "", 0L, 0L, file.length())
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Epub, enabled) }
        ContentFragmentActivity.content = {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                shot.Theme { EpubReaderScreen(library.repository, item, onBack = {}) }
            }
        }
        scenario = ActivityScenario.launch(ContentFragmentActivity::class.java)
        compose.waitForTag("epubNavigator", 20_000)
        compose.waitForTag("epubProgress", 20_000)
    }

    @Test fun classicReaderKeepsItsToolbar() {
        open(false)
        compose.onNodeWithTag("lumen.epubTitle").assertDoesNotExist()
        compose.onNodeWithTag("lumen.epubTools").assertDoesNotExist()
        compose.onNodeWithTag("epubBookmark").assertExists()
    }

    @Test fun playerClosesWithItsControls() {
        open(true)
        compose.onNodeWithTag("epubMore").performClick()
        compose.waitForTag("epubListen")
        compose.onNodeWithTag("epubListen").performClick()
        compose.waitForTag("epubPlayer")
        compose.onNodeWithTag("epubPlayerClose").performClick()
        compose.onNodeWithTag("epubPlayer").assertDoesNotExist()
    }

    @Test fun lumenOpensTheContentsDrawer() {
        open(true)
        compose.onNodeWithTag("lumen.epubTitle").assertExists()
        compose.onNodeWithTag("epubContents").performClick()
        compose.waitForTag("epubSidebar")
    }

    private fun capture(shot: ReadingShot) {
        open(true, shot)
        // The navigator publishes its locator before the first chapter has finished laying out.
        android.os.SystemClock.sleep(1500)
        shot.save("epub", "reader")
        compose.onNodeWithTag("epubMore").performClick()
        compose.onNodeWithTag("epubInkMargin").performClick()
        compose.waitForTag("epubInkMarginLasso")
        compose.onNodeWithTag("epubInkMarginLasso").performScrollTo().performClick()
        compose.waitForIdle()
        shot.save("epub", "lasso")
        compose.onNodeWithTag("epubInkMarginClose").performClick()
        compose.onNodeWithTag("epubType").performClick()
        compose.waitForTag("typographySheet")
        compose.waitForIdle()
        shot.save("epub", "type")
    }

    @Test fun lightEnglish() = capture(ReadingShot.Light)
    @Test fun darkEnglish() = capture(ReadingShot.Dark)
    @Test fun lightArabic() = capture(ReadingShot.Arabic)

    /** A local, reflowable book, with no external resources or personal library data. */
    private fun writeBook(file: File) = ZipOutputStream(file.outputStream()).use { zip ->
        fun entry(path: String, text: String) {
            val bytes = text.trimIndent().toByteArray()
            val entry = ZipEntry(path).apply {
                method = ZipEntry.STORED
                size = bytes.size.toLong()
                crc = CRC32().apply { update(bytes) }.value
            }
            zip.putNextEntry(entry)
            zip.write(bytes)
            zip.closeEntry()
        }
        entry("mimetype", "application/epub+zip")
        entry("META-INF/container.xml", """
            <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
              <rootfiles><rootfile full-path="book.opf" media-type="application/oebps-package+xml"/></rootfiles>
            </container>
        """)
        entry("book.opf", """
            <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id">
              <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
                <dc:identifier id="id">urn:example:orchard</dc:identifier><dc:title>The Orchard</dc:title>
                <dc:creator>Mara Reed</dc:creator><dc:language>en</dc:language>
                <meta property="dcterms:modified">2026-01-01T00:00:00Z</meta>
              </metadata>
              <manifest>
                <item id="nav" properties="nav" href="nav.xhtml" media-type="application/xhtml+xml"/>
                <item id="chapter" href="chapter.xhtml" media-type="application/xhtml+xml"/>
              </manifest>
              <spine page-progression-direction="ltr"><itemref idref="chapter"/></spine>
            </package>
        """)
        entry("nav.xhtml", """
            <html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
              <head><title>Contents</title></head><body><nav epub:type="toc"><ol>
                <li><a href="chapter.xhtml">First frost</a></li>
              </ol></nav></body>
            </html>
        """)
        entry("chapter.xhtml", """
            <html xmlns="http://www.w3.org/1999/xhtml" lang="en"><head><title>First frost</title></head>
            <body><h1>First frost</h1>
            <p>At the edge of the orchard, the grass was white. The old gate swung open before I touched it.
            On the far side of the wall a robin hopped from stone to stone, watching me arrive.</p>
            <p>We had left the last few apples for the birds. They hung high above the ladder, red against
            the pale sky. Every now and then one fell softly into the grass.</p>
            <p>I found the notebook in the shed, on the shelf where we kept the string. My sister had written
            down the date of the first frost every year since we were children. The first entry was in pencil.</p>
            <p>Outside, the sun reached the lower branches. Water ran in thin lines down the trunks and
            dripped from the tips of the leaves. I opened the book at the last page.</p>
            <p>There was just enough room for one more year.</p></body></html>
        """)
    }
}
