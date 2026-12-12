// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.knowledge

import android.content.res.Configuration
import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.util.Locale
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.StubCore
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

class LumenKnowledgeScreenTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val folder = File(context.filesDir, "knowledge-${System.nanoTime()}").apply { mkdirs() }

    @After
    fun cleanUp() {
        folder.deleteRecursively()
    }

    private fun show(enabled: Boolean, language: String = "en", dark: Boolean = false) {
        val handler = Handler(Looper.getMainLooper())
        val repository = InkRepository(StubCore(), folder.path, null, { null }, { handler.post(it) })
        val library = repository.library
        fun note(name: String, text: String) {
            library.openNote(library.createNote("", name).path).apply { setText(text); save() }
        }
        note("Waves", "[[Frequency]] [[Amplitude]] [[Phase]] [[Oscillations]]")
        note("Frequency", "[[Waves]] [[Period]]")
        note("Period", "")
        note("Amplitude", "")
        note("Phase", "")
        note("Lecture 9", "[[Waves]]")
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Knowledge, enabled) }
        val config = Configuration(context.resources.configuration).apply { setLocale(Locale.forLanguageTag(language)) }
        val localized = context.createConfigurationContext(config)
        compose.setContent {
            CompositionLocalProvider(
                LocalAppSettings provides settings,
                LocalConfiguration provides config,
                LocalResources provides localized.resources,
                LocalContext provides localized,
                LocalLayoutDirection provides if (language == "ar") LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                InksteadTheme(darkTheme = dark) {
                    org.inkstead.app.graph.GraphPanel(repository, "Waves.md", onOpen = {}, modifier = Modifier.fillMaxSize())
                }
            }
        }
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("graphCenter").fetchSemanticsNodes().isNotEmpty() }
    }

    @Test
    fun classic() {
        show(false)
        compose.onNodeWithTag("graphCenter").assertIsDisplayed()
        compose.onNodeWithTag("lumenGraph").assertDoesNotExist()
    }

    @Test
    fun theDepthControlStillOpensTheSecondRing() {
        show(true)
        compose.onNodeWithTag("graphDepth2").performClick()
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("graphNode-Period").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("graphCenter").assertIsDisplayed()
    }

    @Test fun lightEnglish() = review("en", false)
    @Test fun darkEnglish() = review("en", true)
    @Test fun lightArabic() = review("ar", false)

    private fun review(language: String, dark: Boolean) {
        show(true, language, dark)
        compose.onNodeWithTag("lumenGraph").assertIsDisplayed()
        // The stub places the first link east of the centre even in Arabic.
        val centre = compose.onNodeWithTag("graphCenter").fetchSemanticsNode().boundsInRoot
        val link = compose.onNodeWithTag("graphNode-Frequency").fetchSemanticsNode().boundsInRoot
        assertTrue(link.center.x > centre.center.x)
        if (InstrumentationRegistry.getArguments().getString("lumenShots") == "true") {
            val mode = if (dark) "dark" else "light"
            val output = File(context.filesDir, "lumen-review/knowledge").apply { mkdirs() }
            val image = compose.onRoot().captureToImage().asAndroidBitmap()
            File(output, "$mode-$language.png").outputStream().use { assertTrue(image.compress(Bitmap.CompressFormat.PNG, 100, it)) }
        }
    }
}
