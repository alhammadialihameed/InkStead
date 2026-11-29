// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.Manifest
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.view.KeyEvent
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.editor.SurfaceTouches
import org.junit.After
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * Phase 5, whole journeys end to end (ROADMAP: whole journeys; checklist 56): what a student does across flows, as
 * Apple's Phase5JourneysUITests walks them, on the phone, the tablet and the foldable. Each journey crosses several
 * flows in one run, on the native core, in a library of its own.
 *
 * 1. First run → AI features on → a new notebook → writing → a 5 s recording → Stop → the notebook's views (the
 *    emulator has no model: the journey goes on past the engine) → back to the library → search finds it.
 * 2. A PDF → a highlight → an excerpt sent to a note → make cards from that note (the sheet; the draft list stops at the
 *    engine on the emulator) → a new card → study it.
 * 3. A Markdown note → Simple to Advanced → a link to another note → trash → Undo restores it.
 *
 * Open, so the same journeys run again in Arabic at the largest text size with reduced motion (checklist 61).
 */
@RunWith(AndroidJUnit4::class)
open class Phase5JourneysTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val touches by lazy { SurfaceTouches(compose) }

    private lateinit var library: FlowLibrary

    @Before
    fun setUp() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        library = FlowLibrary("journeys")
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val app = instrumentation.targetContext.packageName
        instrumentation.uiAutomation.grantRuntimePermission(app, Manifest.permission.RECORD_AUDIO)
        // The recording's notification asks for this on Android 13 and later; a system dialog would cover the app.
        if (android.os.Build.VERSION.SDK_INT >= 33) instrumentation.uiAutomation.grantRuntimePermission(app, Manifest.permission.POST_NOTIFICATIONS)
    }

    @After
    fun tearDown() {
        if (::library.isInitialized) library.delete()
    }

    // Journey 1

    @Test
    fun journeyFirstRunToSearch() {
        // The app as InksteadApp starts it: the first run once, then the library.
        val settings = AppSettings.inMemory()
        show(settings) {
            if (!settings.onboardingCompleted) {
                FirstRun(folderOffered = false) { settings.updateOnboardingCompleted(true) }
            } else {
                AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) }
            }
        }

        // First run: Welcome → Start → On this device → Continue → Right hand → Continue → sync: Not now.
        compose.waitForTag("onboardingStart", 15_000)
        tap("onboardingStart")
        compose.waitForTag("onboarding-device")
        tap("onboarding-device")
        tap("onboardingNext")
        compose.waitForTag("hand-Right")
        tap("hand-Right")
        tap("handContinue")
        compose.waitForTag("onboardingSync")
        tap("onboardingSkip")
        waitForLibrary()
        checkpoint("rail-AllNotes")
        turnOnAI()

        // A new notebook (the first in a library opens at once), a line with the pen.
        toNotes()
        compose.openAllNotes()
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-Notebook").performClick()
        compose.waitOrSay("nameField or inkSurface") { exists("nameField") || exists("inkSurface") }
        if (exists("nameField")) {
            compose.onNodeWithTag("nameField").performTextReplacement("Pendulum lecture")
            compose.onNodeWithTag("nameConfirm").performClick()
        }
        compose.waitForTag("inkSurface", 20_000)
        compose.waitForIdle()
        checkpoint("notebookBack")
        touches.drag(touches.at(0.3f, 0.3f), touches.at(0.6f, 0.32f), tool = MotionEvent.TOOL_TYPE_STYLUS)
        val name = textOf("notebookTitle").ifBlank { "Untitled" }

        // Record about 5 seconds, then Stop.
        if (exists("record")) {
            compose.onNodeWithTag("record").performClick()
        } else {
            compose.onNodeWithTag("more").performClick()
            compose.waitForTag("recordFromMore")
            compose.onNodeWithTag("recordFromMore").performClick()
        }
        compose.waitOrSay("recording or noticeStart") { recording() || exists("noticeStart") }
        if (exists("noticeStart")) compose.onNodeWithTag("noticeStart").performClick()
        compose.waitOrSay("recordingBar or recordingCapsule") { recording() }
        Thread.sleep(5_000)
        if (!exists("recStop")) compose.onNodeWithTag("recordingCapsule").performClick()
        compose.waitForTag("recStop")
        compose.onNodeWithTag("recStop").performClick()
        compose.waitOrSay("the recording stopped", 10_000) { !recording() }

        // The notebook's views: Add a view, a built-in one; without a model it goes no further than the engine. A build
        // without an AI engine has no Views button at all; the journey goes on (as Apple's skips the step).
        runCatching { compose.waitUntil(5_000) { exists("viewsButton") } }
        if (exists("viewsButton")) {
            compose.onNodeWithTag("viewsButton").performClick()
            compose.waitForTag("noteViews")
            if (exists("viewsAddFirst")) {
                compose.onNodeWithTag("viewsAddFirst").performClick()
                compose.waitForTag("addView")
                compose.onAllNodes(hasTagStarting("viewSpec-"))[0].performClick()
                // Making runs, or stops at once at the engine; either way the panel stays usable.
                compose.waitForIdle()
            }
            closeViews()
        }

        // Back to the library; search finds the notebook by its name.
        compose.onNodeWithTag("notebookBack").performClick()
        openSearch()
        compose.onNodeWithTag("searchField").performTextInput(name)
        compose.waitForTag("hit-$name", 15_000)
    }

    // Journey 2

    @Test
    fun journeyPdfToStudy() {
        printedPdf(File(library.root, "Mechanics.pdf"))
        File(library.root, "$NOTE.md").writeText("# $NOTE\n\nThe period of a pendulum depends on its length.\n")
        show { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } }
        waitForLibrary()
        turnOnAI()

        // The PDF, a highlight: a finger's long press on a line selects its word, a color marks it.
        toNotes()
        compose.openAllNotes()
        compose.waitOrSay("item-Mechanics") { compose.onAllNodes(hasTagStarting("item-Mechanics")).fetchSemanticsNodes().isNotEmpty() }
        compose.onNode(hasTagStarting("item-Mechanics")).performClick()
        compose.waitForTag("pdfReader", 20_000)
        compose.waitForTag("inkSurface", 20_000)
        compose.waitForIdle()
        checkpoint("pdfBack")
        touches.press(touches.at(0.5f, 0.35f), 900)
        compose.waitForTag("selectionMenu")
        compose.onNodeWithTag("highlight-Yellow").performClick()
        compose.waitForNoTag("selectionMenu")

        // An excerpt of the page, sent to the note.
        pickExcerptPen()
        compose.waitForTag("excerptOverlay")
        compose.onNodeWithTag("excerptOverlay").performTouchInput {
            swipe(Offset(width * 0.38f, height * 0.3f), Offset(width * 0.62f, height * 0.5f), 400)
        }
        compose.waitForTag("excerptMenu")
        compose.onNodeWithTag("excerptSend").performClick()
        compose.waitForTag("notePicker")
        // Empty, the picker lists recent notes; the note was never opened, so it is found by name.
        compose.onNode(hasSetTextAction() and hasAnyAncestor(hasTestTag("notePicker"))).performTextInput(NOTE.take(8))
        val inPicker = hasText(NOTE) and hasAnyAncestor(hasTestTag("notePicker"))
        compose.waitOrSay("$NOTE in the note picker") { compose.onAllNodes(inPicker).fetchSemanticsNodes().isNotEmpty() }
        compose.onNode(inPicker).performClick()
        compose.waitForNoTag("notePicker")

        compose.onNodeWithTag("pdfBack").performClick()
        compose.openPlace("Study", str(R.string.study))
        compose.waitForTag("studyScreen")
        // A card of its own, then study it: Good until it is learned, then the summary and Done.
        compose.onNodeWithTag("studyNewCard").performClick()
        compose.waitForTag("newCardFront")
        compose.onNodeWithTag("newCardFront").performTextInput("What sets a pendulum's period?")
        compose.onNodeWithTag("newCardBack").performTextInput("Its length")
        if (exists("newCardAdd")) {
            compose.onNodeWithTag("newCardAdd").performClick()
            compose.waitForTag("newCardCount")
            compose.onNodeWithTag("newCardDone").performClick()
        } else {
            compose.onNodeWithTag("newCardSave").performClick()
        }
        compose.waitForNoTag("newCardFront")
        // Make cards from a note (Study shows Make cards once there is a card): the draft list needs a model, which the emulator has not; the sheet is checked.
        checkpoint("rail-Study")
        compose.waitForTag("studyMakeCards")
        compose.onNodeWithTag("studyMakeCards").performClick()
        // From a note is offered where the build has an AI engine; without one Make cards goes to handwriting's prompt.
        runCatching { compose.waitUntil(5_000) { exists("studyCardsFromNote") } }
        if (exists("studyCardsFromNote")) {
            compose.onNodeWithTag("studyCardsFromNote").performClick()
            compose.waitForTag("cardsNote")
            compose.onAllNodesWithTag("cardsNote")[0].performClick()
            compose.onNodeWithTag("cardsClose").performClick()
            compose.waitForNoTag("cardsNote")
        } else {
            compose.waitForTag("promptField")
            pressBack()
            compose.waitForNoTag("promptField")
        }

        compose.waitForTag("studyStart")
        compose.onNodeWithTag("studyStart").performClick()
        compose.waitForTag("studySession")
        repeat(4) {
            if (exists("studySummary")) return@repeat
            compose.waitForTag("studyFlip")
            compose.onNodeWithTag("studyFlip").performClick()
            compose.waitForTag("studyRate3")
            compose.onNodeWithTag("studyRate3").performClick()
            compose.waitOrSay("studySummary or studyFlip") { exists("studySummary") || exists("studyFlip") }
        }
        compose.waitForTag("studySummary")
        compose.onNodeWithTag("studyDone").performClick()
        compose.waitForNoTag("studySession")
        compose.waitForTag("studyToday")
    }

    // Journey 3

    @Test
    fun journeyMarkdownLinkTrashUndo() {
        File(library.root, "$LINKED.md").writeText("# $LINKED\n\nTides follow the moon.\n")
        show { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } }
        waitForLibrary()
        toNotes()
        compose.openAllNotes()

        // A Markdown note.
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-Note").performClick()
        compose.waitForTag("nameField")
        compose.onNodeWithTag("nameField").performTextReplacement(JOURNEY_NOTE)
        compose.onNodeWithTag("nameConfirm").performClick()
        compose.waitForTag("markdownEditor")
        checkpoint("noteBack")
        compose.waitOrSay("simpleBar or formattingBar") { exists("simpleBar") || exists("formattingBar") }

        // Simple to Advanced: More › Editor › Advanced › Done.
        if (!exists("formattingBar")) {
            compose.onNodeWithTag("noteMore").performClick()
            compose.waitForTag("editorMode")
            compose.onNodeWithTag("editorMode").performClick()
            compose.waitForTag("editorModeSheet")
            compose.onNode(hasText(str(R.string.md_mode_advanced)) and hasAnyAncestor(hasTestTag("editorModeCards"))).performClick()
            compose.onNodeWithTag("editorModeDone").performClick()
        }
        compose.waitForTag("formattingBar")

        // A link to another note: [[ offers the notes, picking one writes the link.
        compose.onNodeWithTag("noteText").performTextInput("See [[${LINKED.take(3)}")
        compose.waitForTag("linkSuggestions")
        val suggestion = hasText(LINKED, substring = true) and hasAnyAncestor(hasTestTag("linkSuggestions"))
        compose.waitOrSay("$LINKED among the suggestions") { compose.onAllNodes(suggestion).fetchSemanticsNodes().isNotEmpty() }
        compose.onAllNodes(suggestion)[0].performClick()
        compose.waitOrSay("the link written") { textOf("noteText").contains("[[$LINKED") && textOf("noteText").contains("]]") }

        // Trash, then Undo puts it back.
        openNoteMore("noteTrash")
        // The menu's last item: its click action, wherever the menu scrolled to.
        compose.onNodeWithTag("noteTrash").performSemanticsAction(SemanticsActions.OnClick)
        compose.waitForNoTag("markdownEditor")
        val undo = str(R.string.undo)
        compose.waitForText(undo)
        compose.onNode(hasText(undo)).performClick()
        toNotes()
        compose.openAllNotes()
        // A grid composes only what is in view: at large text on a phone the note is further down.
        runCatching { compose.waitUntil(5_000) { exists("libraryGrid") } }
        runCatching { compose.onNodeWithTag("libraryGrid").performScrollToNode(hasTagStarting("item-$JOURNEY_NOTE")) }
        compose.waitOrSay("item-$JOURNEY_NOTE back") {
            compose.onAllNodes(hasTagStarting("item-$JOURNEY_NOTE")).fetchSemanticsNodes().isNotEmpty()
        }
    }

    // Hooks for the same journeys in another language, text size or motion

    /** A text of the app as the journeys show it (the device's language here). */
    protected open fun str(id: Int): String = text(id)

    /** Wraps the app: here as it is; in Arabic, larger and still elsewhere. */
    @Composable
    protected open fun Wrap(content: @Composable () -> Unit) = content()

    /** A screen the journey crossed, named by a control at its start edge (a Back, the rail's place) when it shows. */
    protected open fun checkpoint(startTag: String) {}

    /** The app on this journey's library, as [Wrap] shows it. */
    private fun show(settings: AppSettings = AppSettings.inMemory(), content: @Composable () -> Unit) = compose.setContent {
        Wrap {
            CompositionLocalProvider(LocalInkRepository provides library.repository, LocalAppSettings provides settings) {
                InksteadTheme { content() }
            }
        }
    }

    // Steps

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun existsStarting(prefix: String) = compose.onAllNodes(hasTagStarting(prefix)).fetchSemanticsNodes().isNotEmpty()

    /** Recording: the bar under the title bar on a phone, the red capsule in the title bar beside the sidebar. */
    private fun recording() = exists("recordingBar") || exists("recordingCapsule")

    /** The text of the node tagged [tag] (a label or a field), or "" while it isn't there. */
    private fun textOf(tag: String): String {
        val node = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().firstOrNull() ?: return ""
        node.config.getOrNull(SemanticsProperties.EditableText)?.let { return it.text }
        return node.config.getOrNull(SemanticsProperties.Text)?.joinToString("") { it.text }.orEmpty()
    }

    /** A tap on [tag], scrolled into view first where it is in a list (the first run at the largest text). */
    private fun tap(tag: String) {
        compose.waitForTag(tag)
        runCatching { compose.onNodeWithTag(tag).performScrollTo() }
        compose.onNodeWithTag(tag).performClick()
    }

    /** The note's More, open until [item] shows. */
    private fun openNoteMore(item: String) {
        compose.waitForIdle()
        Thread.sleep(500)
        repeat(2) {
            if (exists(item)) return
            // More's own click action: where the bar puts the button (scrolled sideways, under a popup) doesn't matter.
            compose.onNodeWithTag("noteMore").performSemanticsAction(SemanticsActions.OnClick)
            runCatching { compose.waitUntil(6_000) { exists(item) } }
        }
        compose.waitForTag(item)
    }

    /** The excerpt pen: the reader opens to reading, so Annotate first (in the bar, or More on a phone). */
    private fun pickExcerptPen() {
        if (!exists("tool-Excerpt")) {
            if (!exists("toolAnnotate")) {
                compose.onNodeWithTag("pdfMoreButton").performClick()
                compose.waitForTag("toolAnnotate")
            }
            compose.onNodeWithTag("toolAnnotate").performClick()
            compose.waitForTag("tool-Excerpt")
        }
        compose.onNodeWithTag("tool-Excerpt").performClick()
    }

    /** The system Back, to the window in front. */
    private fun pressBack() {
        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        compose.waitForIdle()
    }

    /** The library is there: the rail beside the sidebar, the bottom bar on a phone. */
    private fun waitForLibrary() {
        compose.waitOrSay("the library", 15_000) { exists("library") || exists("notesHome") || exists("bottomBar") || existsStarting("rail-") }
    }

    /** The Notes tab on a phone; beside the sidebar All notes is a place of its own. */
    private fun toNotes() {
        if (exists("bottomBar")) {
            compose.onNode(hasText(str(R.string.notes)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
        }
    }

    /** Settings › Audio and AI › AI features on, then out of Settings again. */
    private fun turnOnAI() {
        if (exists("bottomBar")) {
            compose.onNode(hasText(str(R.string.today)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
            compose.waitForTag("todaySettings")
            compose.onNodeWithTag("todaySettings").performClick()
        } else {
            compose.openSidebar()
            compose.onNodeWithTag("sidebarSettings").performClick()
        }
        compose.waitForTag("settingsGroup-Audio")
        compose.onNodeWithTag("settingsGroup-Audio").performScrollTo().performClick()
        compose.waitForTag("aiFeaturesSwitch")
        val on = SemanticsMatcher.expectValue(SemanticsProperties.ToggleableState, ToggleableState.On)
        val isOn = { compose.onAllNodes(hasTestTag("aiFeaturesSwitch") and on).fetchSemanticsNodes().isNotEmpty() }
        // The switch's own click action, once more if the first lands while the group still settles (a phone run).
        repeat(2) {
            if (isOn()) return@repeat
            compose.onNodeWithTag("aiFeaturesSwitch").performSemanticsAction(SemanticsActions.OnClick)
            runCatching { compose.waitUntil(3_000) { isOn() } }
        }
        compose.waitOrSay("AI features on") { isOn() }
        // Close beside the list on a tablet; Back from the group, then from Settings, on a phone.
        repeat(4) {
            if (!existsStarting("settingsGroup-") && !exists("aiFeaturesSwitch")) return@repeat
            if (exists("settingsClose")) compose.onNodeWithTag("settingsClose").performClick() else pressBack()
            compose.waitForIdle()
        }
        compose.waitOrSay("out of Settings") { !existsStarting("settingsGroup-") && !exists("aiFeaturesSwitch") }
    }

    /** The views panel's Close (beside the page on a tablet, a sheet on a phone), or Back. */
    private fun closeViews() {
        val close = hasText(str(R.string.close)) and hasAnyAncestor(hasTestTag("noteViews"))
        if (compose.onAllNodes(close).fetchSemanticsNodes().isNotEmpty()) compose.onAllNodes(close)[0].performClick() else pressBack()
        compose.waitForNoTag("noteViews")
    }

    /** Search: in the top bar where there is one, Notes' home on a phone, the sidebar beside the library. */
    private fun openSearch() {
        compose.waitOrSay("the library after Back") { exists("library") || exists("topSearch") || exists("bottomBar") || existsStarting("rail-") }
        when {
            exists("topSearch") -> compose.onNodeWithTag("topSearch").performClick()
            exists("bottomBar") -> {
                toNotes()
                compose.waitForTag("homeSearch")
                compose.onNodeWithTag("homeSearch").performClick()
            }
            else -> {
                compose.openSidebar()
                compose.onNodeWithTag("sidebarSearch").performClick()
            }
        }
        compose.waitForTag("searchField")
    }

    /** One page of printed lines from top to bottom, so a press anywhere in the text lands on a word. */
    private fun printedPdf(file: File) {
        val doc = PdfDocument()
        val page = doc.startPage(PdfDocument.PageInfo.Builder(612, 792, 1).create())
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.BLACK; textSize = 30f; typeface = Typeface.SERIF }
        var y = 60f
        while (y < 760f) {
            page.canvas.drawText("pendulum period depends on length", 40f, y, paint)
            y += 36f
        }
        doc.finishPage(page)
        file.outputStream().use { doc.writeTo(it) }
        doc.close()
    }

    private companion object {
        const val NOTE = "Pendulum notes"
        const val LINKED = "Waves"
        const val JOURNEY_NOTE = "Journey note"
    }
}
