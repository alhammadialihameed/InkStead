// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.whiteboard

import android.graphics.Bitmap
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File

/** Include the separate ink SurfaceView. Only export images when the review run requests them. */
internal fun boardShot(variant: String) {
    if (InstrumentationRegistry.getArguments().getString("lumenShots") != "true") return
    val instrumentation = InstrumentationRegistry.getInstrumentation()
    val context = instrumentation.targetContext
    val device = if (context.resources.configuration.smallestScreenWidthDp >= 600) "tablet" else "phone"
    val dir = File(context.filesDir, "lumen-review/whiteboard").apply { mkdirs() }
    instrumentation.waitForIdleSync()
    // Let the window compositor present the new frame before taking a device screenshot.
    android.os.SystemClock.sleep(450)
    val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot())
    try {
        File(dir, "$device-$variant.png").outputStream().use { check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)) }
    } finally {
        bitmap.recycle()
    }
}
