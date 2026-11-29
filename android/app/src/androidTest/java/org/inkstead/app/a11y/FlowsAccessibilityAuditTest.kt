// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.a11y

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.ink.StubSync
import org.inkstead.app.scan.ScanSamples
import org.inkstead.app.ui.waitForNoTag
import org.inkstead.app.ui.waitForTag
import org.inkstead.app.ui.waitOrSay
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * Phase 5's accessibility audit for the flows AccessibilityAuditTest doesn't reach (checklist 60), as Apple's
 * AccessibilityUITests does for them and the M12 sheets: the PDF reader and its selection, recording and the
 * recordings, Listen, Study with a new card and a card's answer, Tasks with a new task, Scan's review and save, Sync
 * with its recovery code and Add device, and the smart-note panels (the notebook's views, Add a view, cards from a
 * note). At the largest font size (200 %): every control has a name and a 48 dp target, no text is cut off and no node
 * clipped. A problem that stays on purpose is in [ALLOWED] with its reason.
 */
@RunWith(AndroidJUnit4::class)
class FlowsAccessibilityAuditTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val steps by lazy { AuditSteps(compose, arabic = false) }

    @After
    fun tearDown() {
        StubSync.pairingDelayMs = StubSync.PAIRING_DELAY_MS
        ScanSamples.pending = null
        steps.delete()
    }

    private fun native() = assumeTrue("needs the native core", CoreBridge.core.isNative)

    private fun audit(screen: String, atLeast: Int = 3) =
        ScreenAudit.audit(compose, screen, atLeast) { line -> ALLOWED.keys.any { line.startsWith(it) } }

    private fun assertClean(problems: List<String>) =
        assertTrue(problems.joinToString("\n", "accessibility audit at 200 %:\n"), problems.isEmpty())

    @Test
    fun pdfReaderAndItsSelection() {
        native()
        steps.start("audit-pdf") { root -> steps.printedPdf(File(root, "Mechanics.pdf")) }
        steps.openPdf("Mechanics")
        val problems = audit("PDF reader").toMutableList()
        steps.selectAWord()
        problems += audit("PDF selection")
        assertClean(problems)
    }

    @Test
    fun recordingAndTheRecordings() {
        native()
        steps.grantRecording()
        steps.start("audit-recording")
        steps.newNotebook()
        steps.record()
        val problems = audit("recording").toMutableList()
        Thread.sleep(1_500)
        steps.stopRecording()
        compose.waitOrSay("audioButton, showPlayer or playbackCapsule", 20_000) {
            steps.exists("audioButton") || steps.exists("showPlayer") || steps.exists("playbackCapsule")
        }
        problems += audit("after recording")
        if (steps.exists("audioButton")) {
            compose.onNodeWithTag("audioButton").performClick()
            compose.waitForTag("recordingsPanel")
            problems += audit("recordings")
        }
        assertClean(problems)
    }

    @Test
    fun listenToANote() {
        native()
        steps.start("audit-listen") { root ->
            File(root, "Pendulum lab.md").writeText("# Pendulum lab\n\nThe period of a pendulum depends on its length.\n")
        }
        steps.turnOnAI()
        steps.openItem("Pendulum lab")
        compose.waitForTag("markdownEditor")
        compose.onNodeWithTag("noteMore").performClick()
        compose.waitForIdle()
        assumeTrue("this build has no Listen (no AI service)", steps.exists("noteListen"))
        compose.onNodeWithTag("noteListen").performClick()
        compose.waitOrSay("listenPlay or listenFailure", 20_000) { steps.exists("listenPlay") || steps.exists("listenFailure") }
        assertClean(audit("Listen"))
    }

    @Test
    fun studyANewCardAndAnAnswer() {
        native()
        steps.start("audit-study")
        steps.openStudy()
        val problems = audit("Study").toMutableList()
        steps.newCard(keepOpen = true)
        problems += audit("New flashcard")
        if (steps.exists("newCardAdd")) {
            compose.onNodeWithTag("newCardAdd").performClick()
            compose.waitForTag("newCardCount")
            compose.onNodeWithTag("newCardDone").performClick()
        } else {
            compose.onNodeWithTag("newCardSave").performClick()
        }
        compose.waitForNoTag("newCardFront")
        steps.studyFirstCard()
        problems += audit("a card's answer")
        assertClean(problems)
    }

    @Test
    fun tasksAndANewTask() {
        native()
        steps.start("audit-tasks")
        steps.openTasks()
        val problems = audit("Tasks").toMutableList()
        compose.waitOrSay("newTask or newButton") { steps.exists("newTask") || steps.exists("newButton") }
        compose.onNodeWithTag(if (steps.exists("newTask")) "newTask" else "newButton").performClick()
        compose.waitForTag("newTaskText")
        compose.onNodeWithTag("newTaskText").performTextInput("Buy graph paper")
        problems += audit("New task")
        compose.onNodeWithTag("addTask").performClick()
        compose.waitForNoTag("newTaskText")
        problems += audit("Tasks with a task")
        assertClean(problems)
    }

    @Test
    fun scanReviewAndSave() {
        native()
        steps.start("audit-scan") { root ->
            val samples = File(root.parentFile, "samples").apply { mkdirs() }
            ScanSamples.pending = listOf(sample(File(samples, "1.jpg")), sample(File(samples, "2.jpg")))
        }
        compose.waitForTag("scanReview", 20_000)
        val problems = mutableListOf<String>()
        try {
            problems += audit("Scan review")
            compose.onNodeWithTag("scanSaveOpen").performClick()
            compose.waitForTag("scanSaveSheet")
            problems += audit("Scan save")
        } finally {
            // The scan under way outlives the test (it is kept across activity restarts): throw it away.
            if (steps.exists("scanSaveSheet")) steps.pressBack()
            compose.waitForNoTag("scanSaveSheet")
            compose.onNodeWithTag("scanClose").performClick()
            compose.waitForTag("scanDiscardConfirm")
            compose.onNodeWithTag("scanDiscardConfirm").performClick()
            compose.waitForNoTag("scanReview")
        }
        assertClean(problems)
    }

    @Test
    fun syncRecoveryCodeAndAddDevice() {
        steps.start("audit-sync", native = false)
        steps.openSync()
        val problems = audit("Sync").toMutableList()
        compose.onNodeWithTag("syncServer").performTextInput("sync.example.org")
        compose.onNodeWithTag("syncTurnOn").performScrollTo().performClick()
        compose.waitForTag("recoveryCode")
        problems += audit("recovery code")
        compose.onNodeWithTag("recoverySaved").performScrollTo().performClick()
        compose.waitForTag("syncTurnOff")
        problems += audit("sync status")
        StubSync.pairingDelayMs = 10 * 60_000L
        compose.onNodeWithTag("syncAddDeviceRow").performScrollTo().performClick()
        compose.waitForTag("pairingQr")
        problems += audit("Add device")
        compose.onNodeWithTag("pairToggle").performClick()
        compose.waitForTag("pairWords")
        problems += audit("Add device, six words")
        assertClean(problems)
    }

    @Test
    fun smartNotePanels() {
        native()
        steps.start("audit-smart") { root ->
            File(root, "Pendulum lab.md").writeText("# Pendulum lab\n\nThe period of a pendulum depends on its length.\n")
        }
        steps.turnOnAI()
        steps.newNotebook()
        val problems = mutableListOf<String>()
        // The panels show where the build has an AI engine; the emulator's build may have none.
        runCatching { compose.waitUntil(5_000) { steps.exists("viewsButton") } }
        val views = steps.exists("viewsButton")
        if (views) {
            compose.onNodeWithTag("viewsButton").performClick()
            compose.waitForTag("noteViews")
            problems += audit("the notebook's views")
            if (steps.exists("viewsAddFirst")) {
                compose.onNodeWithTag("viewsAddFirst").performClick()
                compose.waitForTag("addView")
                problems += audit("Add a view")
                steps.pressBack()
            }
            val close = hasText(steps.str(R.string.close)) and hasAnyAncestor(hasTestTag("noteViews"))
            if (compose.onAllNodes(close).fetchSemanticsNodes().isNotEmpty()) compose.onAllNodes(close)[0].performClick() else steps.pressBack()
            compose.waitForNoTag("noteViews")
        }
        // Out of the notebook, to Study › Make cards › From a note.
        compose.onNodeWithTag("notebookBack").performClick()
        steps.openStudy()
        // Study shows Make cards once there is a card.
        steps.newCard()
        compose.waitForTag("studyMakeCards")
        compose.onNodeWithTag("studyMakeCards").performClick()
        runCatching { compose.waitUntil(5_000) { steps.exists("studyCardsFromNote") } }
        val cards = steps.exists("studyCardsFromNote")
        if (cards) {
            compose.onNodeWithTag("studyCardsFromNote").performClick()
            compose.waitForTag("cardsNote")
            compose.onAllNodesWithTag("cardsNote")[0].performClick()
            problems += audit("cards from a note")
        }
        assumeTrue("this build has no AI engine: no smart-note panels to audit", views || cards)
        assertClean(problems)
    }

    /** A sheet of paper with printed lines, photographed on a dark desk. */
    private fun sample(file: File): File {
        val bitmap = Bitmap.createBitmap(1200, 1600, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.drawColor(Color.rgb(38, 43, 44))
        canvas.drawRect(120f, 100f, 1080f, 1500f, Paint().apply { color = Color.rgb(246, 243, 236) })
        val text = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.rgb(20, 20, 20); textSize = 56f; typeface = Typeface.SERIF }
        listOf("Lab 4: the pendulum", "Measure how the period", "depends on its length.").forEachIndexed { i, line ->
            canvas.drawText(line, 180f, 260f + i * 110f, text)
        }
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 92, it) }
        bitmap.recycle()
        return file
    }

    private companion object {
        /**
         * Problems that stay on purpose: the start of the problem's line (the control's tag or name), and why. Filled
         * from the first run on the phone and the tablet; every other problem is fixed in the screen.
         */
        val ALLOWED: Map<String, String> = mapOf(
            "notebookTitle" to "the notebook's title bar keeps its title to one line and ellipsizes it (M3 top app bar); the full title is its label",
            "noteTitle" to "a note's title bar keeps its title to one line and ellipsizes it, like the notebook's (M3 top app bar); the full title is its label",
            "readerTitle" to "a reader's title bar keeps the book's name to one line and ellipsizes it (M3 top app bar); the full name is its label",
            "pageContext" to "\"Page 1 of 1\" under the title is one line in the title bar and ellipsizes at 200 %, like the title",
            "? 'Recording " to "a recording's name in the recordings list is one line and ellipsizes; the full name is its row's label and its menu's title",
        )
    }
}
