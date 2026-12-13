// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.epub

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import java.io.File
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import org.inkstead.app.core.DocumentBridge
import org.inkstead.app.document.EpubLocation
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
    companion object {
        @org.junit.ClassRule @JvmField val orientation = org.inkstead.app.lumen.reader.ReaderOrientation()
    }

    @get:Rule val compose = createEmptyComposeRule()
    private val library = FlowLibrary("epub")
    private var scenario: ActivityScenario<ContentFragmentActivity>? = null

    @After fun cleanUp() {
        scenario?.close()
        ContentFragmentActivity.content = {}
        library.delete()
    }

    private fun open(enabled: Boolean, shot: ReadingShot = ReadingShot.Light, resume: Boolean = false) {
        val file = library.root.resolve("The Orchard.epub")
        // The reader keeps a book's type settings by path: each test starts from the defaults, as a new book does.
        androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().targetContext
            .getSharedPreferences("inkstead-reader", android.content.Context.MODE_PRIVATE).edit().remove(file.name).commit()
        writeBook(file)
        val item = LibraryItem(file.name, file.name, ItemKind.File, "", 0L, 0L, file.length())
        if (resume) {
            val doc = DocumentBridge.documents.openDocument(library.repository.library, file.name)
            doc.setEpubPosition(EpubLocation("chapter.xhtml", "epubcfi(/6/2)", 0.4f))
            doc.save()
        }
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Epub, enabled) }
        if (shot == ReadingShot.Dark) settings.updateDarkPages(org.inkstead.app.document.DarkPages.Tinted)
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
        open(true, shot, resume = true)
        // The navigator publishes its locator before the first chapter has finished laying out.
        android.os.SystemClock.sleep(1500)
        compose.onNodeWithTag("lumen.epubTitle").assertTextContains("The Orchard").assertTextContains("First frost · Mara Reed")
        shot.save("epub", "reader")
        if (compose.onAllNodesWithTag("epubInkMargin").fetchSemanticsNodes().isEmpty()) {
            compose.onNodeWithTag("epubMore").performClick()
        }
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
        compose.onNodeWithTag("fontPercent").assertTextContains("100", substring = true)
        compose.onNodeWithTag("fontLarger").performClick()
        compose.onNodeWithTag("fontPercent").assertTextContains("110", substring = true)
        compose.onNodeWithTag("theme-Sepia").performClick().assertIsSelected()
        compose.onNodeWithTag("lineSpacing").performScrollTo().performClick()
        compose.waitForTag("lineSpacing.2")
        compose.onNodeWithTag("lineSpacing.2").performClick()
        for (row in listOf("pageMargins", "justify", "hyphenate", "twoColumns", "scrollPages")) {
            compose.onNodeWithTag(row).performScrollTo().assertIsDisplayed()
        }
        shot.save("epub", "type-sepia")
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
            <p>There was just enough room for one more year.</p>
            <p>By noon my sister would be here with her children, the car full of empty boxes and blankets.
            We had agreed to take one room each and meet again for supper. I had chosen the shed because
            it was small. Only now did I notice the drawers under the bench, the rows of envelopes and the
            careful labels on the lids of the jars.</p>
            <p>In the first drawer there was a bundle of letters. They had been folded twice and tied
            with the same green string that ran along the top of the fence. The first envelope was addressed
            to a man whose name I knew from a brass plaque in the village school.</p>
            <p>I took the letters out into the sun. A robin landed on the handle of the spade and waited
            to see what I would do. Down in the lane a tractor started, then stopped. Above us the last
            apples rocked gently on their stems.</p>
            <p>The letters were about trees. Each spring my father had sent a list of the trees that had
            survived the winter, with a sketch of the orchard on the back. The sketches grew more elaborate
            with the years. A gate appeared, then a shed, then two small figures by the stream.</p>
            <p>On the last map the stream had changed course. I followed its new line with my finger until
            it disappeared under the road. He had marked a crossing there in red. I put the map in my coat
            and set off through the grass.</p>
            <p>At the bottom of the field the ground was still hard. My boots made a dry sound on the path.
            When I reached the road I saw a row of flat stones just below the surface of the water, each
            one wide enough for a child to stand on.</p>
            <p>From the other bank I could see the house as it appeared on the maps. The kitchen window
            was open. A blue car turned into the drive and for a moment the glass caught the sun.</p>
            <p>My sister called my name. I raised a hand and watched the two children run across the field.
            They had found the old wooden basket already. Between them they carried it down to the stream,
            stopping every few steps to collect another apple.</p>
            <p>They were arguing about the colour of the fruit. The younger one said that the red apples
            were sweeter. His sister said the colour came from the sun, and offered him two halves of the
            same apple to prove it. They ate both halves before they remembered to compare them.</p>
            <p>My sister took the map from me. We stood with our backs to the wind and tried to find the
            place where the path had turned. A stand of willow had grown up on the far bank, its branches
            trailing in the water. The gate was gone, but the iron hinge was still there in the post.</p>
            <p>She remembered the crossing. In summer, she said, the stones were dry and warm enough to sit
            on. There had been a tin cup on a chain beside the spring and a little bench where the old men
            from the village left their coats when they came to help with the harvest.</p>
            <p>We walked back by the long way. At the top of the hill the children put down their basket
            and ran ahead. From the house came the sound of the kettle beginning to boil. I could smell
            the smoke from the stove before we opened the door.</p>
            <p>On the kitchen table my sister had arranged the things she had found in the car. There were
            three rolls of brown paper, a ball of string and a box of pencils sharpened at both ends.
            Between the rolls lay an envelope with my name on it in her careful hand.</p>
            <p>Inside was a photograph of the orchard taken from the roof of the shed. It must have been
            late in the season, because the ground under the trees was dotted with fallen fruit. I could
            make out the ladder against the wall and the shadow of a man standing on the lowest rung.</p>
            <p>We made tea and took the cups into the front room. The children were on the floor sorting
            buttons into the hollows of an egg carton. They had made a place for every colour except grey.
            Grey buttons went into a saucer on the windowsill, where they shone like small coins.</p>
            <p>I asked my sister about the letters. She said the schoolmaster had kept a garden behind
            the school, and that every autumn the older children came here to take cuttings. They carried
            them back in damp newspaper and planted them along the playing field.</p>
            <p>Neither of us had been back to the school in years. We found the number in the old address
            book beside the telephone. The woman who answered remembered our father. She said there were
            still six trees along the edge of the field and one beside the door to the kitchen.</p>
            <p>By four the light was going. My sister brought in another armful of wood while I put the
            letters in order. There was one for every year except the year the bridge washed away.
            In its place I found a bill from the carpenter and a sketch of a wooden arch.</p>
            <p>The children wanted to know what we would do with the fruit. We took out the largest pan
            and filled the sink with water. The apples floated to the surface, turning slowly as the
            tap ran. One by one we lifted them out and laid them on a towel to dry.</p>
            <p>My father used to cut an apple across the middle so we could see the star inside. He
            would hold the two halves together and twist them until the seeds fell into his palm.
            I tried it now and the smallest child counted seven seeds, all the same dark brown.</p>
            <p>We set the pan over a low flame. The first pieces softened almost at once. The rest
            kept their shape until the children had gone to bed and my sister and I had finished
            wrapping the cups. Then the whole kitchen filled with the smell of warm apples.</p>
            <p>In the morning I woke early to a sound at the back door. A woman in a yellow coat was
            standing on the step with a parcel under her arm. She had come from the school, she said,
            and thought we might like to see what the children had been working on.</p>
            <p>The parcel contained a book of drawings. Each child had chosen a tree and drawn it once
            a month for a year. On the first page a neat row of bare branches reached into a grey sky.
            On the last page there was the same tree again, this time with a bird in it.</p>
            <p>We turned the pages slowly. One child had drawn the entire playing field in every picture,
            including the white lines and the two goals. Another had drawn only the tip of a branch,
            following a single bud from the first hint of green to the day the last leaf fell.</p>
            <p>I went to the shed for the book of dates. We compared the first frost with the drawings
            for October, then went back through the maps until we found the year the trees had been
            planted. There was enough room on the facing page to write down all seven names.</p>
            <p>After breakfast we took the ladder out again. The children held it steady while my sister
            climbed to the highest branch she could reach. She cut three straight shoots and handed
            them down to me. I wrapped them in the last of the damp newspaper.</p></body></html>
        """)
    }
}
