// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.whiteboard

import android.graphics.Bitmap
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import androidx.compose.ui.test.junit4.ComposeTestRule

// The frame labels belong to Compose. Only the compositor can tell us that the separate
// SurfaceView also made it to the screen. Require ink between yellow pixels on several rows.
private fun Bitmap.hasNoteText(): Boolean {
    val row = IntArray(width)
    var lines = 0
    for (y in height / 12 until height * 4 / 5 step 2) {
        getPixels(row, 0, width, 0, y, width, 1)
        var first = -1
        var last = -1
        for (x in row.indices) {
            val pixel = row[x]
            if (android.graphics.Color.red(pixel) >= 245 && android.graphics.Color.green(pixel) in 222..243 &&
                android.graphics.Color.blue(pixel) in 156..180) {
                if (first < 0) first = x
                last = x
            }
        }
        if (last - first < width / 24) continue
        if ((first + 2 until last - 1).count { android.graphics.Color.red(row[it]) < 160 } >= 3 && ++lines >= 3) return true
    }
    return false
}

internal fun ComposeTestRule.awaitBoard(sheet: Boolean = false): Bitmap {
    waitForIdle()
    val ui = InstrumentationRegistry.getInstrumentation().uiAutomation
    var drawn: Bitmap? = null
    var previous: Int? = null
    waitUntil(timeoutMillis = 15_000) {
        val frame = ui.takeScreenshot() ?: return@waitUntil false
        // Wait out window animations, including the export sheet that may cover the notes.
        var hash = 1
        for (y in frame.height / 12 until frame.height * 19 / 20 step 17) {
            for (x in 0 until frame.width step 17) hash = hash * 31 + frame.getPixel(x, y)
        }
        if (previous == hash && (sheet || frame.hasNoteText())) drawn = frame else frame.recycle()
        previous = hash
        drawn != null
    }
    return checkNotNull(drawn)
}


/** Include the separate ink SurfaceView. Only export images when the review run requests them. */
internal fun ComposeTestRule.boardShot(variant: String) {
    if (InstrumentationRegistry.getArguments().getString("lumenShots") != "true") return
    val instrumentation = InstrumentationRegistry.getInstrumentation()
    val context = instrumentation.targetContext
    val device = if (context.resources.configuration.smallestScreenWidthDp >= 600) "tablet" else "phone"
    val dir = File(context.filesDir, "lumen-review/whiteboard").apply { mkdirs() }
    val bitmap = awaitBoard(sheet = "-export" in variant)
    try {
        File(dir, "$device-$variant.png").outputStream().use { check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)) }
    } finally {
        bitmap.recycle()
    }
}
