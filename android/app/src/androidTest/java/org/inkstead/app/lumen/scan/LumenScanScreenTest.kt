// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.scan

import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.util.Locale
import org.inkstead.app.R
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.scan.ScanFilter
import org.inkstead.app.scan.ScanFlow
import org.inkstead.app.scan.ScanOrigin
import org.inkstead.app.scan.ScanPage
import org.inkstead.app.scan.ScanReviewScreen
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

class LumenScanScreenTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val dir = File(context.cacheDir, "scan-review-${System.nanoTime()}").apply { mkdirs() }
    private val flow = ScanFlow(ScanOrigin.Library(""), dir)

    @After
    fun clean() {
        flow.clear()
    }

    private fun sample(id: Long, title: String): ScanPage {
        val file = File(dir, "$id.jpg")
        val bitmap = Bitmap.createBitmap(900, 1200, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.drawColor(Color.rgb(251, 250, 246))
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.DKGRAY; typeface = Typeface.SERIF; textSize = 58f }
        canvas.drawText(title, 80f, 160f, paint)
        paint.textSize = 34f
        canvas.drawText("Measure the period of a pendulum.", 80f, 245f, paint)
        canvas.drawText("Time ten swings and divide by ten.", 80f, 300f, paint)
        paint.color = Color.rgb(32, 80, 175)
        paint.strokeWidth = 5f
        canvas.drawLine(240f, 420f, 660f, 420f, paint)
        canvas.drawLine(450f, 420f, 620f, 820f, paint)
        canvas.drawCircle(620f, 820f, 46f, paint)
        file.outputStream().use { check(bitmap.compress(Bitmap.CompressFormat.JPEG, 95, it)) }
        bitmap.recycle()
        return ScanPage(id, file.path, 900, 1200)
    }

    private fun open(enabled: Boolean, language: String = "en", dark: Boolean = false) {
        flow.add(listOf(sample(1, "The pendulum"), sample(2, "Results")))
        flow.selected = 0
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Scan, enabled) }
        val config = Configuration(context.resources.configuration).apply { setLocale(Locale.forLanguageTag(language)) }
        val resources = context.createConfigurationContext(config).resources
        compose.setContent {
            CompositionLocalProvider(
                LocalAppSettings provides settings,
                LocalResources provides resources,
                LocalConfiguration provides config,
                LocalLayoutDirection provides if (language == "ar") LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                InksteadTheme(darkTheme = dark) {
                    ScanReviewScreen(
                        flow, pluralStringResource(R.plurals.scan_pages, flow.pages.size, flow.pages.size), null,
                        onClose = {}, onAddPages = {}, onSave = { flow.saveOpen = true }, onRetake = {}, onToast = {},
                    )
                }
            }
        }
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("scanPagePreview").fetchSemanticsNodes().isNotEmpty() }
    }

    @Test
    fun offKeepsTheClassicStrip() {
        open(false)
        compose.onNodeWithTag("scanStrip").assertIsDisplayed()
        compose.onNodeWithTag("scanFilter-Colour").assertDoesNotExist()
        compose.onNodeWithTag("lumen.scan.actions").assertDoesNotExist()
    }

    @Test
    fun onEditsTheSelectedPageAndAppliesItsFilter() {
        open(true)
        compose.onNodeWithTag("lumen.scan.actions").assertIsDisplayed()
        val control = compose.onNodeWithTag("scanStripPage-1").fetchSemanticsNode().config
        org.junit.Assert.assertEquals(androidx.compose.ui.semantics.Role.Tab, control[androidx.compose.ui.semantics.SemanticsProperties.Role])
        org.junit.Assert.assertTrue(control[androidx.compose.ui.semantics.SemanticsProperties.ContentDescription].isNotEmpty())
        compose.onNodeWithTag("scanStripPage-1").performClick().assertIsSelected()
        compose.onNodeWithTag("scanRotate").performClick()
        compose.onNodeWithTag("scanFilter-Colour").performClick().assertIsSelected()
        compose.onNodeWithTag("scanFilter-Greyscale").performClick().assertIsSelected()
        compose.onNodeWithTag("scanMore").performClick()
        compose.onNodeWithTag("scanFilterAll").performClick()
        compose.onNodeWithTag("scanSaveOpen").performClick()
        compose.runOnIdle {
            assertEquals(listOf(0, 270), flow.pages.map { it.rotation })
            assertEquals(List(2) { ScanFilter.Greyscale }, flow.pages.map { it.filter })
            assertEquals(true, flow.saveOpen)
        }
    }

    private fun shot(variant: String, language: String = "en", dark: Boolean = false) {
        open(true, language, dark)
        compose.onNodeWithTag("scanStripPage-0").assertIsSelected()
        compose.onNodeWithTag("scanPagePreview").assertIsDisplayed()
        if (InstrumentationRegistry.getArguments().getString("lumenShots") != "true") return
        compose.waitForIdle()
        val device = if (context.resources.configuration.smallestScreenWidthDp >= 600) "tablet" else "phone"
        val output = File(context.filesDir, "lumen-review/scan").apply { mkdirs() }
        val bitmap = requireNotNull(InstrumentationRegistry.getInstrumentation().uiAutomation.takeScreenshot())
        try {
            File(output, "$device-$variant.png").outputStream().use { check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)) }
        } finally {
            bitmap.recycle()
        }
    }

    @Test fun capturePresetsSelectTheirRealFilters() {
        compose.setContent { InksteadTheme(darkTheme = true) { ScanModes(flow, busy = false) } }
        compose.onNodeWithTag("scanMode-Document").assertIsSelected()
        compose.onNodeWithTag("scanMode-Whiteboard").performScrollTo().performClick().assertIsSelected()
        compose.runOnIdle { assertEquals(ScanFilter.Colour, flow.cameraFilter) }
        compose.onNodeWithTag("scanMode-Book").performScrollTo().performClick().assertIsSelected()
        compose.runOnIdle { assertEquals(ScanFilter.Original, flow.cameraFilter) }
    }

    @Test fun lightEnglish() = shot("light-en")
    @Test fun darkEnglish() = shot("dark-en", dark = true)
    @Test fun lightArabic() = shot("light-ar", language = "ar")
}
