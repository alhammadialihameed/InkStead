// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.epub

import java.io.File
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LumenEpubTest {
    @Test
    fun onlyItsOwnSwitchEnablesTheArea() {
        val flags = LumenFlags({ "false" }, { _, _ -> }, debugBuild = false)
        flags.set(LumenArea.Pdf, true)
        assertFalse(flags.epub)
        flags.set(LumenArea.Epub, true)
        assertTrue(flags.epub)
        assertTrue(LumenArea.Epub in LumenFlags.ALL_FOR_THIS_RUN)
    }

    @Test
    fun formatsOnlyTheAvailableBookDetails() {
        assertEquals("Chapter 1 · Author", bookSubtitle("Chapter 1", "Author"))
        assertEquals("Author", bookSubtitle(" ", "Author"))
        assertEquals("", bookSubtitle(null, null))
        assertEquals("First frost · Mara Reed", bookSubtitle(" First frost ", " Mara Reed\n"))
        assertEquals("Mara Reed", bookSubtitle("Mara Reed", "Mara Reed"))
    }

    @Test
    fun chromeDoesNotAccessStorageOrEngines() {
        val files = File("src/main/java/org/inkstead/app/lumen/epub").walkTopDown().filter { it.extension == "kt" }.toList()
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
}
