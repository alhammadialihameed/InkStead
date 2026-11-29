// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.ui.AppFrame
import org.inkstead.app.ui.AppLayout
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.junit.After
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * Flow 10's owner-kept row: the save sheet's Languages line opens the recognition languages. "Saving failed: Pick another
 * folder" needs a save that fails, which a test can't bring about; it is checked by hand.
 */
@RunWith(AndroidJUnit4::class)
class OwnerKeptScanUiTest {
    @get:Rule
    val compose = createComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private lateinit var dir: File

    @After
    fun tearDown() {
        ScanSamples.pending = null
        if (::dir.isInitialized) dir.deleteRecursively()
    }

    private fun waitFor(tag: String) = compose.waitUntil(15_000) { compose.onAllNodesWithTagSafe(tag) }

    private fun androidx.compose.ui.test.junit4.ComposeContentTestRule.onAllNodesWithTagSafe(tag: String) =
        onAllNodes(androidx.compose.ui.test.hasTestTag(tag)).fetchSemanticsNodes().isNotEmpty()

    @Test
    fun theSaveSheetPicksRecognitionLanguages() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        assumeTrue("needs text recognition", OcrBridge.available)
        dir = File(context.filesDir, "scan-okr-${System.nanoTime()}").apply { mkdirs() }
        val handler = Handler(Looper.getMainLooper())
        val repository = InkRepository(CoreBridge.core, File(dir, "Library").apply { mkdirs() }.path, null, { null }, { handler.post(it) })
        val photo = File(dir, "1.jpg")
        Bitmap.createBitmap(600, 800, Bitmap.Config.ARGB_8888).apply {
            Canvas(this).drawColor(Color.WHITE)
            photo.outputStream().use { compress(Bitmap.CompressFormat.JPEG, 90, it) }
            recycle()
        }
        ScanSamples.pending = listOf(photo)
        compose.setContent {
            CompositionLocalProvider(LocalInkRepository provides repository, LocalAppSettings provides AppSettings.inMemory()) {
                InksteadTheme { AppFrame(AppLayout.Sidebar) { CoreBridge.Version("9.9.9", isNative = true) } }
            }
        }
        waitFor("scanReview")
        try {
            compose.onNodeWithTag("scanSaveOpen").performClick()
            waitFor("scanSaveSheet")
            compose.onNodeWithTag("scanLanguages").performScrollTo().performClick()
            waitFor("ocrLanguages")
            compose.onNodeWithTag("ocrLanguagesDone").performClick()
        } finally {
            // The scan under way outlives the test: throw it away.
            InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
            compose.waitForIdle()
            runCatching {
                compose.onNodeWithTag("scanClose").performClick()
                waitFor("scanDiscardConfirm")
                compose.onNodeWithTag("scanDiscardConfirm").performClick()
            }
        }
    }
}
