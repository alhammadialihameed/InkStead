// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.reader

import android.app.UiAutomation
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.ReadingShot
import org.inkstead.app.markdown.EditorMode
import org.inkstead.app.markdown.MarkdownEditorScreen
import org.inkstead.app.markdown.NoteNavigation
import org.inkstead.app.reader.PdfReaderScreen
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.waitForTag
import org.junit.After
import org.junit.ClassRule
import org.junit.Rule
import org.junit.Test
import org.junit.rules.ExternalResource
import org.junit.runner.RunWith

/** Rotate the landscape review tablet before its test activity starts. */
class ReaderOrientation : ExternalResource() {
    private val portrait get() = InstrumentationRegistry.getArguments().getString("lumenPortrait") == "true"

    override fun before() {
        if (!portrait) return
        val runner = InstrumentationRegistry.getInstrumentation()
        check(runner.uiAutomation.setRotation(UiAutomation.ROTATION_FREEZE_90))
        runner.waitForIdleSync()
    }

    override fun after() {
        if (!portrait) return
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        try {
            automation.setRotation(UiAutomation.ROTATION_FREEZE_0)
        } finally {
            automation.setRotation(UiAutomation.ROTATION_UNFREEZE)
        }
    }
}

@RunWith(AndroidJUnit4::class)
class ReaderParityTest {
    companion object {
        @ClassRule @JvmField val orientation = ReaderOrientation()
    }

    @get:Rule val compose = createComposeRule()
    private val library = FlowLibrary("reader-layout")
    private val settings = AppSettings.inMemory()

    @After fun cleanUp() = library.delete()

    private fun capture(shot: ReadingShot, area: String, state: String) {
        if (InstrumentationRegistry.getArguments().getString("lumenShots") != "true") return
        compose.waitForIdle()
        // The native PDF surface and thumbnails finish after the Compose frame.
        android.os.SystemClock.sleep(1200)
        shot.save(area, state)
    }

    @Test fun pdfLight() = pdf(ReadingShot.Light)
    @Test fun pdfDark() = pdf(ReadingShot.Dark)
    @Test fun pdfArabic() = pdf(ReadingShot.Arabic)

    private fun pdf(shot: ReadingShot) {
        settings.lumen.set(LumenArea.Pdf, true)
        val name = "Ch. 3 — Kinetic theory.pdf"
        val file = library.root.resolve("Physics 201/$name")
        file.parentFile!!.mkdirs()
        val document = PdfDocument()
        try {
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.SERIF }
            for (page in 1..38) {
                val sheet = document.startPage(PdfDocument.PageInfo.Builder(600, 830, page).create())
                val canvas = sheet.canvas
                paint.textSize = 11f
                canvas.drawText("CHAPTER 3    /    KINETIC THEORY", 58f, 64f, paint)
                canvas.drawText(page.toString(), 520f, 64f, paint)
                paint.textSize = 23f
                paint.isFakeBoldText = true
                canvas.drawText("3.2   The pressure of an ideal gas", 58f, 106f, paint)
                paint.isFakeBoldText = false
                paint.textSize = 16f
                var y = 142f
                fun paragraph(text: String) {
                    var rest = text
                    while (rest.isNotEmpty()) {
                        val fit = paint.breakText(rest, true, 484f, null)
                        val end = if (fit == rest.length) fit else rest.lastIndexOf(' ', fit).takeIf { it > 0 } ?: fit
                        canvas.drawText(rest.substring(0, end), 58f, y, paint)
                        rest = rest.substring(end).trimStart()
                        y += 24f
                    }
                    y += 14f
                }
                paragraph("A gas presses on its container because the molecules inside it are in motion. Each time a molecule strikes the wall it changes direction. The wall receives an equal and opposite impulse.")
                paragraph("Imagine a single molecule crossing a box of length L. It returns to the same wall after travelling twice the length of the box. Only the component of its velocity perpendicular to the wall matters.")
                paragraph("Now consider a large number of molecules. The directions are equally likely, so the three components contribute equally to the mean square speed. Adding the forces gives a relation between pressure, volume and molecular motion.")
                canvas.drawText("pV  =  ⅓ N m ⟨v²⟩", 216f, y, paint)
                y += 42f
                paragraph("Heating the gas increases its mean kinetic energy. At constant volume, molecules hit the walls more often and deliver a larger impulse on each collision. Both effects increase the pressure.")
                paragraph("Exercise $page. A sealed chamber holds nitrogen at ${270 + page} K. Predict the new pressure if its temperature rises by ten degrees. Explain why the mass of the gas does not change.")
                document.finishPage(sheet)
            }
            file.outputStream().use { document.writeTo(it) }
        } finally {
            document.close()
        }
        val item = LibraryItem("Physics 201/$name", name, ItemKind.File, "Physics 201", 0, 0, file.length())
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings, LocalInkRepository provides library.repository) {
                shot.Theme { PdfReaderScreen(library.repository, item, 0) {} }
            }
        }
        compose.waitForTag("inkSurface", 20_000)
        compose.onNodeWithTag("lumen.pdfTitle").assertTextContains(name).assertTextContains("Physics 201", substring = true)
        // Navigate through the file title, then check that the grid follows the displayed page.
        compose.onNodeWithTag("lumen.pdfTitle").performClick()
        compose.waitForTag("goToPageField")
        compose.onNodeWithTag("goToPageField").performTextReplacement("12")
        compose.onNodeWithTag("goToPageField").performImeAction()
        compose.waitForIdle()
        compose.onNodeWithTag("pdfBookmark").performClick()
        capture(shot, "pdf", "reader")
        compose.onNodeWithTag("lumen.pagePill").performClick()
        compose.waitForTag("pdf.grid.11")
        compose.onNodeWithTag("tab-Pages").assertIsSelected()
        compose.onNodeWithTag("tab-Bookmarks").assertDoesNotExist()
        capture(shot, "pdf", "pages")
        compose.onNodeWithTag("pdf.filter.Bookmarked").performClick()
        compose.waitForIdle()
        compose.waitForTag("pdf.grid.11")
        compose.onNodeWithTag("pdf.grid.10").assertDoesNotExist()
        val sheet = compose.onAllNodesWithTag("pdfPanelClose").fetchSemanticsNodes().isNotEmpty()
        compose.onNodeWithTag(if (sheet) "pdfPanelClose" else "pdfSidebarButton").performClick()
        compose.waitForTag("inkSurface")
        compose.waitForIdle()
        val mode = if (compose.onAllNodesWithTag("pdf.mode.write").fetchSemanticsNodes().isEmpty()) "toolAnnotate" else "pdf.mode.write"
        compose.onNodeWithTag(mode).performClick()
        compose.waitForTag("lumen.tray")
        if (sheet) {
            compose.onNodeWithTag("lumen.pdfBar").assertDoesNotExist()
            compose.onNodeWithTag("pdf.mode.write").assertIsSelected()
        }
        capture(shot, "pdf", "writing")
        compose.onNodeWithTag("toolAnnotate").performClick()
        compose.waitForIdle()
        compose.onNodeWithTag("lumen.tray").assertDoesNotExist()
    }

    @Test fun markdownLight() = markdown(ReadingShot.Light)
    @Test fun markdownDark() = markdown(ReadingShot.Dark)
    @Test fun markdownArabic() = markdown(ReadingShot.Arabic)

    private fun markdown(shot: ReadingShot) {
        settings.lumen.set(LumenArea.Markdown, true)
        settings.editorModes.deviceDefault = EditorMode.Advanced
        val path = "Thesis/Thesis outline.md"
        library.root.resolve("Thesis").mkdirs()
        library.root.resolve("Thesis/Lab meeting 3 Dec.md").writeText("See [[Thesis outline]] for the chapter plan.")
        library.root.resolve("Thesis/Reading list.md").writeText("Check the sources in [[Thesis outline]].")
        library.root.resolve(path).writeText("""
            ---
            status: Drafting
            due: 2027-02-01
            supervisor: Dr. Okafor
            tags: [thesis, outline]
            ---
            # Thesis outline
            Working title: *Finite-time Carnot engines with a single trapped bead*. Main question: does the **Carnot bound** still hold when the cycle runs in seconds? See [[Lab meeting 3 Dec]] and [[Reading list]].
            ## Chapters

            | Chapter | Status | Words |
            | --- | --- | --- |
            | Introduction | Draft | 2410 |
            | Theory | Draft | 3880 |
            | Setup | Notes | 410 |
            | Results | Waiting for data | 0 |

            ## This week

            - [x] Re-run the drift check on the new trace
            - [ ] Book the trap for Thursday
            - [ ] Plot the efficiency spread
        """.trimIndent())
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings, LocalInkRepository provides library.repository) {
                shot.Theme {
                    MarkdownEditorScreen(library.repository, settings, path, null, shot == ReadingShot.Dark, NoteNavigation({}, { _, _ -> }, {}))
                }
            }
        }
        compose.waitForTag("lumenProperties")
        compose.onNodeWithTag("noteTitle").assertTextContains("Thesis outline")
        compose.onNodeWithTag("formattingBar").assertIsDisplayed()
        compose.onNodeWithTag("propertyTag-thesis").assertExists()
        capture(shot, "markdown", "editor")
        compose.onNodeWithTag("toggleInfo").performClick()
        compose.waitForTag("infoTab-Links")
        compose.onNodeWithTag("infoTab-Links").performClick()
        compose.onNodeWithTag("infoTab-Links").assertIsSelected()
        capture(shot, "markdown", "links")
    }
}
