// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.pdf

import android.graphics.Bitmap
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File

/** Include the separate ink SurfaceView. Only export images when the review run requests them. */
internal fun pdfShot(variant: String) {
    if (InstrumentationRegistry.getArguments().getString("lumenShots") != "true") return
    val instrumentation = InstrumentationRegistry.getInstrumentation()
    val context = instrumentation.targetContext
    val device = if (context.resources.configuration.smallestScreenWidthDp >= 600) "tablet" else "phone"
    val dir = File(context.filesDir, "lumen-review/pdf").apply { mkdirs() }
    instrumentation.waitForIdleSync()
    // The ink surface and page thumbnails finish drawing outside the Compose frame.
    if (variant.endsWith("-annotated")) android.os.SystemClock.sleep(900)
    val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot())
    try {
        File(dir, "$device-$variant.png").outputStream().use { check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)) }
    } finally {
        bitmap.recycle()
    }
}
