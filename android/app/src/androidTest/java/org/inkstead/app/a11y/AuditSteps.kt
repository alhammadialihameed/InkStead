// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.a11y

import android.Manifest
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.view.KeyEvent
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.AndroidComposeTestRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.rules.ActivityScenarioRule
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.editor.SurfaceTouches
import org.inkstead.app.ui.AppFrame
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ui.TestWindow
import org.inkstead.app.ui.hasTagStarting
import org.inkstead.app.ui.openAllNotes
import org.inkstead.app.ui.openPlace
import org.inkstead.app.ui.openSidebar
import org.inkstead.app.ui.waitForNoTag
import org.inkstead.app.ui.waitForTag
import org.inkstead.app.ui.waitOrSay
import java.io.File

/**
 * The way to each screen the Phase 5 audits check, on the native core in a library of its own (or the stub library
 * for sync), the app shown by [ScreenAudit.Show]: in Arabic when [arabic], at the largest font size.
 */
internal class AuditSteps(
    private val compose: AndroidComposeTestRule<ActivityScenarioRule<ComponentActivity>, ComponentActivity>,
    private val arabic: Boolean,
) {
    private val touches by lazy { SurfaceTouches(compose) }
    var library: FlowLibrary? = null
        private set

    fun str(id: Int) = ScreenAudit.text(id, arabic)

    fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    fun existsStarting(prefix: String) = compose.onAllNodes(hasTagStarting(prefix)).fetchSemanticsNodes().isNotEmpty()

    /** The system Back, to the window in front. */
    fun pressBack() {
        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        compose.waitForIdle()
    }

    /** The microphone and the recording's notification, granted, so no system dialog covers the app. */
    fun grantRecording() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val app = instrumentation.targetContext.packageName
        instrumentation.uiAutomation.grantRuntimePermission(app, Manifest.permission.RECORD_AUDIO)
        if (android.os.Build.VERSION.SDK_INT >= 33) instrumentation.uiAutomation.grantRuntimePermission(app, Manifest.permission.POST_NOTIFICATIONS)
    }

    /** The app on a library of its own, made by [fill] first; without [native] the stub library (sync). */
    fun start(name: String, native: Boolean = true, fill: (File) -> Unit = {}) {
        val lib = if (native) FlowLibrary(name).also { library = it; fill(it.root) } else null
        compose.setContent {
            ScreenAudit.Show(arabic) {
                if (lib != null) {
                    CompositionLocalProvider(LocalInkRepository provides lib.repository) {
                        InksteadTheme { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } }
                    }
                } else {
                    InksteadTheme { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } }
                }
            }
        }
        compose.waitOrSay("the library", 15_000) { exists("library") || exists("notesHome") || exists("bottomBar") || existsStarting("rail-") || exists("scanReview") }
    }

    fun delete() {
        library?.delete()
    }

    /** The Notes tab on a phone, then All notes. */
    fun allNotes() {
        if (exists("bottomBar")) compose.onNode(hasText(str(R.string.notes)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
        compose.openAllNotes()
    }

    /** Settings: from the sidebar beside the library, from Today's bar on a phone; then the group [group] when given. */
    fun openSettings(group: String? = null) {
        if (exists("bottomBar")) {
            compose.onNode(hasText(str(R.string.today)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
            compose.waitForTag("todaySettings")
            compose.onNodeWithTag("todaySettings").performClick()
        } else {
            compose.openSidebar()
            compose.onNodeWithTag("sidebarSettings").performClick()
        }
        compose.waitOrSay("the settings groups") { existsStarting("settingsGroup-") }
        if (group != null) {
            compose.waitForTag("settingsGroup-$group")
            compose.onNodeWithTag("settingsGroup-$group").performScrollTo().performClick()
        }
    }

    /** Out of Settings: Close beside the list on a tablet, Back from a group and then Settings on a phone. */
    fun closeSettings() {
        repeat(4) {
            if (!existsStarting("settingsGroup-") && !exists("aiFeaturesSwitch")) return@repeat
            if (exists("settingsClose")) compose.onNodeWithTag("settingsClose").performClick() else pressBack()
            compose.waitForIdle()
        }
        compose.waitOrSay("out of Settings") { !existsStarting("settingsGroup-") && !exists("aiFeaturesSwitch") }
    }

    /** Settings › Audio and AI › AI features on, then out of Settings. */
    fun turnOnAI() {
        openSettings("Audio")
        compose.waitForTag("aiFeaturesSwitch")
        val on = hasTestTag("aiFeaturesSwitch") and SemanticsMatcher.expectValue(SemanticsProperties.ToggleableState, ToggleableState.On)
        if (compose.onAllNodes(on).fetchSemanticsNodes().isEmpty()) compose.onNodeWithTag("aiFeaturesSwitch").performScrollTo().performClick()
        compose.waitOrSay("AI features on") { compose.onAllNodes(on).fetchSemanticsNodes().isNotEmpty() }
        closeSettings()
    }

    /** All notes → New › Notebook → the editor (the first notebook in a library opens at once), a line written. */
    fun newNotebook() {
        allNotes()
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-Notebook").performClick()
        compose.waitOrSay("nameField or inkSurface") { exists("nameField") || exists("inkSurface") }
        if (exists("nameField")) {
            compose.onNodeWithTag("nameField").performTextReplacement("Lecture")
            compose.onNodeWithTag("nameConfirm").performClick()
        }
        compose.waitForTag("inkSurface", 20_000)
        compose.waitForIdle()
        touches.drag(touches.at(0.3f, 0.3f), touches.at(0.6f, 0.32f), tool = MotionEvent.TOOL_TYPE_STYLUS)
    }

    /** Recording: the bar under the title bar on a phone, the red capsule in the title bar beside the sidebar. */
    fun recording() = exists("recordingBar") || exists("recordingCapsule")

    /** Record in the open notebook (the Insert group, More on a phone), past the first recording's notice. */
    fun record() {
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
    }

    /** Stop: in the bar on a phone; beside the sidebar the capsule opens the card that has it. */
    fun stopRecording() {
        if (!exists("recStop")) compose.onNodeWithTag("recordingCapsule").performClick()
        compose.waitForTag("recStop")
        compose.onNodeWithTag("recStop").performClick()
        compose.waitOrSay("the recording stopped", 10_000) { !recording() }
    }

    /** One page of printed lines, so a press anywhere in the text lands on a word. */
    fun printedPdf(file: File) {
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

    /** The item [name] from All notes, open. */
    fun openItem(name: String) {
        allNotes()
        compose.waitOrSay("item-$name") { compose.onAllNodes(hasTagStarting("item-$name")).fetchSemanticsNodes().isNotEmpty() }
        compose.onNode(hasTagStarting("item-$name")).performClick()
    }

    /** The PDF [name], open in the reader with its page drawn. */
    fun openPdf(name: String) {
        openItem(name)
        compose.waitForTag("pdfReader", 20_000)
        compose.waitForTag("inkSurface", 20_000)
        compose.waitForIdle()
    }

    /** A finger's long press on the PDF's text: its word selected, the selection menu shown. */
    fun selectAWord() {
        touches.press(touches.at(0.5f, 0.35f), 900)
        compose.waitForTag("selectionMenu")
    }

    /** Study: the rail's place beside the sidebar, the tab on a phone. */
    fun openStudy() {
        compose.openPlace("Study", str(R.string.study))
        compose.waitForTag("studyScreen")
    }

    /** + New flashcard with its question and answer, open until [keepOpen] is false. */
    fun newCard(keepOpen: Boolean = false) {
        compose.onNodeWithTag("studyNewCard").performClick()
        compose.waitForTag("newCardFront")
        compose.onNodeWithTag("newCardFront").performTextInput("What sets a pendulum's period?")
        compose.onNodeWithTag("newCardBack").performTextInput("Its length")
        if (keepOpen) return
        if (exists("newCardAdd")) {
            compose.onNodeWithTag("newCardAdd").performClick()
            compose.waitForTag("newCardCount")
            compose.onNodeWithTag("newCardDone").performClick()
        } else {
            compose.onNodeWithTag("newCardSave").performClick()
        }
        compose.waitForNoTag("newCardFront")
    }

    /** Start studying, then the first card's answer. */
    fun studyFirstCard() {
        compose.waitForTag("studyStart")
        compose.onNodeWithTag("studyStart").performClick()
        compose.waitForTag("studyFlip")
        compose.onNodeWithTag("studyFlip").performClick()
        compose.waitForTag("studyRate3")
    }

    /** Tasks: the rail's place beside the sidebar, the tab on a phone. */
    fun openTasks() {
        compose.openPlace("Tasks", str(R.string.tasks))
        compose.waitForTag("tasksScreen")
    }

    /** Settings › Sync, then the sync screen itself (Sync is a row that opens it beside the list). */
    fun openSync() {
        openSettings("Sync")
        compose.waitOrSay("syncServer or settingsSync") { exists("syncServer") || exists("settingsSync") }
        if (!exists("syncServer")) compose.onNodeWithTag("settingsSync").performScrollTo().performClick()
        compose.waitForTag("syncServer")
    }
}
