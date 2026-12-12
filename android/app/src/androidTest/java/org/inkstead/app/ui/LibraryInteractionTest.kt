// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.editor.SurfaceTouches
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.perf.PerfDemo
import org.junit.After
import org.junit.Rule
import org.junit.Test
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong

/** Run in a fresh instrumentation process with interactionTheme=classic or lumen. */
class LibraryInteractionTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val fixture = FlowLibrary("interaction")

    @After fun cleanUp() = fixture.delete()

    // A main queue probe counts time spent waiting for the UI thread, independently of
    // animation duration, the test driver's waits and the duration of a pen gesture.
    private fun measure(action: String, block: () -> Unit) {
        val handler = Handler(Looper.getMainLooper())
        val longest = AtomicLong()
        val start = SystemClock.uptimeMillis()
        // A self-reposting timer on the main looper prevents Espresso from reaching idle.
        // Keep at most one sample in flight, even if a frame takes several intervals.
        val outstanding = AtomicBoolean()
        val sampler = Executors.newSingleThreadScheduledExecutor()
        sampler.scheduleWithFixedDelay({
            if (outstanding.compareAndSet(false, true)) {
                val sent = SystemClock.uptimeMillis()
                handler.post {
                    longest.set(maxOf(longest.get(), SystemClock.uptimeMillis() - sent))
                    outstanding.set(false)
                }
            }
        }, 0, 16, TimeUnit.MILLISECONDS)
        try {
            block()
            compose.waitForIdle()
        } finally {
            sampler.shutdownNow()
            sampler.awaitTermination(1, TimeUnit.SECONDS)
            compose.runOnUiThread { handler.removeCallbacksAndMessages(null) }
        }
        val elapsed = SystemClock.uptimeMillis() - start
        InstrumentationRegistry.getInstrumentation().sendStatus(2, Bundle().apply {
            putString("interaction", "$action $elapsed ${longest.get()}")
        })
    }

    @Test fun openAndWriteInAFullLibrary() {
        val repo = fixture.repository
        val lib = repo.library
        lib.attachIndex(fixture.dir.resolve("index").apply { mkdirs() }.absolutePath)
        val theme = InstrumentationRegistry.getArguments().getString("interactionTheme")
        val enabled = theme != "classic"
        val settings = AppSettings.inMemory().apply {
            if (enabled) LumenArea.entries.forEach { lumen.set(it, true) }
            updateReadyCard(false)
        }
        repeat(if (theme == null) 8 else 105) {
            lib.createFolder("", "Course $it")
            lib.createNote("", "Lecture $it")
        }
        check(lib.seedPerfNotebook(PerfDemo.PAGES))
        val book = lib.notebookItem(lib.listNotebooks().single { it.title == PerfDemo.TITLE }.id)
        lib.markOpened(book.path)
        measure("library") {
            compose.setContent {
                CompositionLocalProvider(LocalAppSettings provides settings, LocalInkRepository provides repo) {
                    InksteadTheme { AppFrame(AppLayout.BottomBar) { CoreBridge.Version("9.9.9", true) } }
                }
            }
            compose.waitForTag("homeFolder-Course 0", 20_000)
        }
        fun tab(name: String, label: Int) {
            if (enabled) compose.onNodeWithTag("tab-$name").performClick()
            else compose.onNode(hasText(text(label)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
        }
        measure("tab") {
            tab("Today", R.string.today)
            compose.waitForTag("todaySettings")
        }
        tab("Notes", R.string.notes)
        compose.waitForTag("home-allNotes")
        fun scroll(tag: String) {
            compose.onNodeWithTag(tag).performTouchInput { swipeUp(durationMillis = 450) }
            compose.waitForIdle()
            compose.onNodeWithTag(tag).performTouchInput { swipeDown(durationMillis = 450) }
        }
        measure("scrollHome") { scroll("notesHome") }
        compose.onNodeWithTag("home-allNotes").performScrollTo().performClick()
        val recent = "recent-${book.name}"
        compose.waitForTag(recent, 20_000)
        val list = if (compose.onAllNodesWithTag("libraryGrid").fetchSemanticsNodes().isEmpty()) "libraryList" else "libraryGrid"
        measure("scrollAll") { scroll(list) }
        compose.onNodeWithTag(list).performScrollToIndex(0)
        compose.waitForTag(recent)
        measure("notebook") {
            compose.onNodeWithTag(recent).performClick()
            compose.waitForTag("inkSurface", 20_000)
        }
        val touches = SurfaceTouches(compose)
        measure("zoom") { touches.pinch(touches.at(.5f, .5f), 150f, 450f) }
        measure("scrollBook") { touches.drag(touches.at(.5f, .72f), touches.at(.5f, .28f), points = 2) }
        if (enabled) compose.onNodeWithTag("lumen.tray").assertIsDisplayed()
        measure("write") {
            touches.drag(touches.at(.35f, .45f), touches.at(.65f, .5f), tool = MotionEvent.TOOL_TYPE_STYLUS)
        }
    }
}
