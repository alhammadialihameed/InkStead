// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.slides

import java.io.File
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LumenSlidesTest {
    @Test fun onlyPlainSlidesUseTheLightweightPreview() {
        val html = "<h1 id='title'>Motion</h1><p>Energy</p>".replace('\'', '"')
        assertEquals(listOf("h1" to "Motion", "p" to "Energy"), org.inkstead.app.slides.simpleSlideBlocks(html))
        assertEquals(null, org.inkstead.app.slides.simpleSlideBlocks("<p><em>Energy</em></p>"))
        assertEquals(null, org.inkstead.app.slides.simpleSlideBlocks("<img src='figure.png'>"))
    }

    @Test fun captionsPreferHeadingsAndDoNotInventTitlesForImages() {
        assertEquals("Heat <em>flow</em>", slideCaptionHtml("<p>Intro</p><h2 id='heat'>Heat <em>flow</em></h2>"))
        assertEquals("First", slideCaptionHtml("<p>First</p><p>Second</p>"))
        assertEquals(null, slideCaptionHtml("<img src='plot.png'>"))
    }

    @Test
    fun onlyItsOwnSwitchEnablesTheArea() {
        val flags = LumenFlags({ "false" }, { _, _ -> }, debugBuild = false)
        flags.set(LumenArea.Pdf, true)
        assertFalse(flags.slides)
        flags.set(LumenArea.Slides, true)
        assertTrue(flags.slides)
        assertTrue(LumenArea.Slides in LumenFlags.ALL_FOR_THIS_RUN)
    }

    @Test
    fun formatsElapsedTimeInAnLtrIsolate() {
        assertEquals("\u20660:09\u2069", slideTime(9_999))
        assertEquals("\u206661:00\u2069", slideTime(3_660_000))
        assertEquals("\u20660:00\u2069", slideTime(-100))
    }

    @Test
    fun chromeDoesNotAccessStorageOrEngines() {
        val files = File("src/main/java/org/inkstead/app/lumen/slides").walkTopDown().filter { it.extension == "kt" }.toList()
        assertTrue(files.isNotEmpty())
        val forbidden = listOf(
            "java.io", "java.net", "okhttp", "SharedPreferences", "KeyStore", "SecretStore", "InkRepository",
            "CoreBridge", "org.inkstead.core", "SlidesPdf", "SlidesPrinter", "SlideHtml", "org.readium", "DocumentBridge",
            "EpubInkMarginController", "WebView", "android.hardware.display",
        )
        for (file in files) {
            val code = file.readText()
            for (api in forbidden) assertFalse("$file uses $api", api in code)
        }
    }

    @Test
    fun tabletSideSheetOpensOpaqueWithoutTranslucentFade() {
        val sheet = File("src/main/java/org/inkstead/app/lumen/reader/ReaderSheet.kt").readText()
        assertTrue(sheet.contains("setWindowAnimations(0)"))
        assertTrue(sheet.contains("tonalElevation = 0.dp"))
    }
}
