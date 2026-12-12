// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.graphics.Bitmap
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import kotlinx.coroutines.runBlocking
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.knowledge.know
import org.inkstead.app.lumen.LumenArea
import org.junit.After
import org.junit.Rule
import org.junit.Test

class RoundSevenADeviceTest {
    @get:Rule val compose = createComposeRule()
    private val library = FlowLibrary("round-seven-a")
    private val settings = AppSettings.inMemory().apply { LumenArea.entries.forEach { lumen.set(it, true) } }

    @After fun cleanUp() = library.delete()

    private fun shot(name: String) {
        if (InstrumentationRegistry.getArguments().getString("lumenShots") != "true") return
        compose.waitForIdle()
        val device = InstrumentationRegistry.getInstrumentation()
        val dir = File(device.targetContext.filesDir, "lumen-review/round-7a").apply { mkdirs() }
        File(dir, "$name.png").outputStream().use {
            device.uiAutomation.takeScreenshot().compress(Bitmap.CompressFormat.PNG, 100, it)
        }
    }

    @Test fun searchReturnsToOrigin() {
        runBlocking { library.repository.know { todoAdd("todo.txt", "Read") } }
        compose.setContent {
            CompositionLocalProvider(LocalInkRepository provides library.repository, LocalAppSettings provides settings) {
                InksteadTheme { AppFrame(AppLayout.BottomBar) { CoreBridge.Version("9.9.9", isNative = true) } }
            }
        }
        for (tab in listOf("Tasks", "Study", "Voice", "Today")) {
            compose.waitForTag("tab-$tab")
            val origin = compose.onNodeWithTag("tab-$tab")
            origin.performClick()
            compose.waitForTag("topSearch")
            compose.onNodeWithTag("topSearch").performClick()
            compose.waitForTag("searchField")
            shot("search-from-$tab")
            compose.onNodeWithTag("placeBack").performClick()
            compose.waitForNoTag("searchField")
            origin.assertIsSelected()
        }
    }
}
