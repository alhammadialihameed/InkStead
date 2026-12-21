// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.test.assertIsSelected
import android.content.Intent
import android.os.SystemClock
import android.os.Bundle
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performImeAction
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.MainActivity
import org.inkstead.app.lumen.LumenFlags
import org.inkstead.app.lumen.ReadingShot
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.lumen.library.populateShelf
import org.inkstead.app.speech.SpeechBridge
import kotlinx.coroutines.runBlocking
import org.junit.Rule
import org.junit.Test

/** Capture the actual activity window, including its edge-to-edge system bars. */
class LaunchAppearanceTest {
    @get:Rule val compose = createEmptyComposeRule()

    @Test fun launchUsesLumenWithoutPreviewExtras() {
        val runner = InstrumentationRegistry.getInstrumentation()
        val args = InstrumentationRegistry.getArguments()
        val preview = LumenFlags.allForThisRun
        val areas = LumenFlags.onForThisRun
        val einkOff = org.inkstead.app.display.EinkMotion.off
        val einkReduce = org.inkstead.app.display.EinkMotion.reduce
        val einkAlways = org.inkstead.app.display.EinkMotion.always
        val perfDemo = org.inkstead.app.perf.PerfDemo.requested
        val handwritingDemo = org.inkstead.app.search.HandwritingDemo.requested
        val pendingLink = org.inkstead.app.knowledge.PendingLink.uri
        val appLock = org.inkstead.app.encryption.AppLockController.of(runner.targetContext)
        val lockBefore = appLock.settings
        val cold = args.getString("coldLaunch")
        // The first run shows only until it was finished once; an earlier test in the same install may have.
        val prefs = AppSettings.prefs(runner.targetContext)
        val onboardingBefore = prefs.getString(ONBOARDING, null)
        try {
            prefs.edit().remove(ONBOARDING).commit()
            // Reset process-wide state that earlier tests in the same shard can leave behind.
            LumenFlags.allForThisRun = false
            LumenFlags.onForThisRun = emptySet()
            org.inkstead.app.display.EinkMotion.off = false
            org.inkstead.app.display.EinkMotion.reduce = false
            org.inkstead.app.display.EinkMotion.always = false
            org.inkstead.app.perf.PerfDemo.requested = false
            org.inkstead.app.search.HandwritingDemo.requested = false
            org.inkstead.app.knowledge.PendingLink.uri = null
            if (lockBefore.on) {
                runner.runOnMainSync { appLock.save(org.inkstead.app.encryption.AppLockSettings()) }
            }
            runner.runOnMainSync {
                androidx.appcompat.app.AppCompatDelegate.setDefaultNightMode(
                    androidx.appcompat.app.AppCompatDelegate.MODE_NIGHT_FOLLOW_SYSTEM,
                )
            }
            args.getString("documentShot")?.let {
                capturePhoneTabs(it)
                return
            }
            val intent = Intent(runner.targetContext, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            val start = SystemClock.elapsedRealtime()
            ActivityScenario.launch<MainActivity>(intent).use { scenario ->
                scenario.onActivity { check(!LumenFlags.allForThisRun && LumenFlags.onForThisRun.isEmpty()) }
                compose.waitForTag("lumenFirstRunMark", 20_000)
                if (cold != null) {
                    compose.waitForTag("onboarding", 20_000)
                    val elapsed = SystemClock.elapsedRealtime() - start
                    val process = SystemClock.uptimeMillis() - android.os.Process.getStartUptimeMillis()
                    runner.sendStatus(2, Bundle().apply { putString("coldProcessMs", process.toString()) })
                    runner.sendStatus(2, Bundle().apply { putString("coldActivityMs", elapsed.toString()) })
                }
                if (args.getString("lumenShots") == "true") {
                    SystemClock.sleep(2500)
                    ReadingShot.Light.save("launch", "lumen")
                }
            }
            runner.waitForIdleSync()
            if (args.getString("mainTabs") == "true") capturePhoneTabs()
        } finally {
            LumenFlags.allForThisRun = preview
            LumenFlags.onForThisRun = areas
            org.inkstead.app.display.EinkMotion.off = einkOff
            org.inkstead.app.display.EinkMotion.reduce = einkReduce
            org.inkstead.app.display.EinkMotion.always = einkAlways
            org.inkstead.app.perf.PerfDemo.requested = perfDemo
            org.inkstead.app.search.HandwritingDemo.requested = handwritingDemo
            org.inkstead.app.knowledge.PendingLink.uri = pendingLink
            if (lockBefore.on) {
                runner.runOnMainSync { appLock.save(lockBefore) }
            }
            prefs.edit().apply { onboardingBefore?.let { putString(ONBOARDING, it) } ?: remove(ONBOARDING) }.commit()
        }
    }

    private companion object {
        /** AppSettings' key for a finished first run. */
        const val ONBOARDING = "ui.onboarding.completed"
    }

    /** Only requested on a clean emulator install. Keep review data out of the default library. */
    private fun capturePhoneTabs(document: String? = null) {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val settings = AppSettings.forApp(context)
        check(!settings.onboardingCompleted && TestWindow.compact)
        val repo = InkRepository.shared(context)
        val original = repo.libraryRoot
        val tab = settings.phoneTab
        val theme = settings.theme
        val fixture = FlowLibrary("review-tabs")
        try {
            fixture.populateShelf()
            val speech = checkNotNull(SpeechBridge.support?.library(fixture.repository.library))
            speech.addVoiceText(speech.voiceInbox(), "Check Thursday’s lab results.")
            for (name in listOf("Seminar notes", "Thesis", "Reading group")) {
                val conversation = speech.createVoiceConversation(name)
                speech.addVoiceText(conversation.path, "Prepare the questions for next week.")
            }
            runBlocking { repo.adopt(fixture.root, fixture.repository.library) }
            settings.updateOnboardingCompleted(true)
            settings.phoneTab = "Notes"
            val intent = Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            if (document != null) {
                val dark = document.endsWith("-dark")
                val pdf = document.startsWith("pdf-")
                val item = repo.library.listFolder("Physics 201", org.inkstead.app.library.SortOrder.Default)
                    .single { if (pdf) it.path.endsWith(".pdf") else it.notebookId != null }
                val runner = InstrumentationRegistry.getInstrumentation()
                runner.runOnMainSync { settings.updateTheme(if (dark) ThemeChoice.Dark else ThemeChoice.Light) }
                ActivityScenario.launch<MainActivity>(intent).use {
                    compose.waitForTag("home-allNotes", 20_000)
                    compose.onNodeWithTag("home-allNotes").performScrollTo().performClick()
                    compose.waitForTag("recent-${item.name}", 20_000)
                    compose.onNodeWithTag("recent-${item.name}").performScrollTo().performClick()
                    if (pdf) compose.waitForTag("pdfReader", 20_000)
                    compose.waitForTag("inkSurface", 20_000)
                    compose.waitForIdle()
                    SystemClock.sleep(1200)
                    val shot = if (dark) ReadingShot.Dark else ReadingShot.Light
                    shot.save("main-documents", if (pdf) "PDF" else "Notebook")
                }
                return
            }
            ActivityScenario.launch<MainActivity>(intent).use {
                compose.waitForTag("topSearch", 20_000)
                compose.onNodeWithTag("topSearch").performClick()
                compose.waitForTag("searchField")
                compose.onNodeWithTag("searchField").performTextInput("Thesis")
                compose.onNodeWithTag("searchField").performImeAction()
                compose.waitForTag("lumenSearchCount", 20_000)
                compose.waitForIdle()
                SystemClock.sleep(900)
                ReadingShot.Light.save("main-tabs", "Search")
                compose.onNodeWithTag("tab-Notes").assertIsSelected()
                compose.onNodeWithTag("searchBack").performClick()
                compose.waitForTag("notesHome")
                compose.onNodeWithTag("tab-Notes").assertIsSelected()
                for ((name, ready) in listOf(
                    "Notes" to "homeFolder-Physics 201", "Today" to "openDaily", "Study" to "lumenStudy",
                    "Tasks" to "tasksScreen", "Voice" to "voiceBrowser",
                )) {
                    compose.waitForTag("tab-$name", 20_000)
                    compose.onNodeWithTag("tab-$name").performClick()
                    compose.waitForTag(ready, 20_000)
                    compose.waitForIdle()
                    SystemClock.sleep(900)
                    ReadingShot.Light.save("main-tabs", name)
                }
            }
        } finally {
            settings.updateOnboardingCompleted(false)
            settings.phoneTab = tab
            if (document != null) InstrumentationRegistry.getInstrumentation().runOnMainSync { settings.updateTheme(theme) }
            runBlocking { repo.openExisting(original) }
            fixture.delete()
        }
    }
}
