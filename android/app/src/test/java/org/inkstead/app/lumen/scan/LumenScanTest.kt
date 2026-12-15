// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.scan

import java.io.File
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LumenScanTest {
    @Test
    fun independentAndOffByDefault() {
        val flags = LumenFlags({ "false" }, { _, _ -> })
        assertFalse(flags.scan)
        flags.set(LumenArea.Scan, true)
        assertTrue(flags.scan)
        assertFalse(flags.notebook)
        assertTrue(LumenArea.Scan in LumenFlags.ALL_FOR_THIS_RUN)
    }

    @Test
    fun presentationOnly() {
        val files = File("src/main/java/org/inkstead/app/lumen/scan").walk().filter { it.extension == "kt" }.toList()
        assertTrue(files.isNotEmpty())
        for (file in files) {
            val source = file.readText()
            for (api in listOf("java.io.", "java.net.", "android.security.", "KeyStore", "InkRepository", "CoreBridge", "uniffi.", "CanvasController", "ScanImages", "ScanSaver", "OcrBridge")) {
                assertFalse(api, api in source)
            }
        }
    }

    @Test
    fun isolatesDatesAndExtensionsWithoutChangingArabicWords() {
        assertEquals("مسح \u20662026-12-11.pdf\u2069", scanPath("مسح \u20662026-12-11\u2069.pdf"))
        assertEquals("\u2066Lab/04.pdf\u2069", scanPath("Lab/04.pdf"))
        assertEquals("", scanPath(""))
    }
}
