// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.whiteboard

import java.io.File
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LumenWhiteboardTest {
    @Test
    fun independentAndOffByDefault() {
        val flags = LumenFlags({ null }, { _, _ -> })
        assertFalse(flags.whiteboard)
        flags.set(LumenArea.Whiteboard, true)
        assertTrue(flags.whiteboard)
        assertFalse(flags.notebook)
        assertTrue(LumenArea.Whiteboard in LumenFlags.ALL_FOR_THIS_RUN)
    }

    @Test
    fun presentationOnly() {
        val files = File("src/main/java/org/inkstead/app/lumen/whiteboard").walk().filter { it.extension == "kt" }.toList()
        assertTrue(files.isNotEmpty())
        for (file in files) {
            val source = file.readText()
            for (api in listOf("java.io.", "java.net.", "android.security.", "KeyStore", "InkRepository", "CoreBridge", "uniffi.", "CanvasController", "ScanImages", "ScanSaver", "OcrBridge")) {
                assertFalse(api, api in source)
            }
        }
    }

    @Test
    fun zoomUsesTheBoardsDensityAndWaitsForLayout() {
        assertEquals(100, boardZoom(3f, 3f))
        assertEquals(67, boardZoom(2f, 3f))
        assertEquals(null, boardZoom(0f, 3f))
        assertEquals(null, boardZoom(Float.NaN, 2f))
    }
}
