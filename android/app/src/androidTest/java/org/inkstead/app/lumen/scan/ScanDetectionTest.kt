// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.scan

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.net.Uri
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import org.inkstead.app.scan.ScanFilter
import org.inkstead.app.scan.ScanFlow
import org.inkstead.app.scan.ScanImages
import org.inkstead.app.scan.ScanMode
import org.inkstead.app.scan.ScanOrigin
import org.junit.Assert.*
import org.junit.Test

class ScanDetectionTest {
    @Test fun splitCropsShareAnUnmodifiedPhotoAndClassicKeepsTheWholeSpread() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val dir = File(context.cacheDir, "scan-fold-${System.nanoTime()}").apply { mkdirs() }
        try {
            val file = File(dir, "spread.png")
            val bitmap = Bitmap.createBitmap(640, 400, Bitmap.Config.ARGB_8888)
            val paint = Paint().apply { color = Color.rgb(220, 210, 200) }
            val canvas = Canvas(bitmap)
            canvas.drawColor(Color.DKGRAY)
            canvas.drawRect(60f, 50f, 580f, 350f, paint)
            paint.color = Color.GRAY
            canvas.drawRect(312f, 50f, 328f, 350f, paint)
            file.outputStream().use { check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)) }
            bitmap.recycle()
            val uris = listOf(Uri.fromFile(file))
            val origin = ScanOrigin.Library("")
            val classic = ScanFlow(origin, File(dir, "classic"))
            assertTrue(classic.importPhotos(context, uris).single().quad.isWhole)
            val flow = ScanFlow(origin, File(dir, "smart"), smartScan = true)
            flow.chooseMode(ScanMode.Book)
            val pages = flow.importPhotos(context, uris)
            assertEquals(2, pages.size)
            val (left, right) = pages
            assertNotEquals(left.id, right.id)
            assertEquals(left.file, right.file)
            assertEquals(left.quad.corners[1], right.quad.corners[0])
            val before = File(left.file).readBytes()
            val original = requireNotNull(ScanImages.render(left, 320))
            val colour = requireNotNull(ScanImages.render(left.copy(filter = ScanFilter.Colour), 320))
            assertNotEquals(original.getPixel(60, 60), colour.getPixel(60, 60))
            original.recycle()
            colour.recycle()
            assertArrayEquals(before, File(left.file).readBytes())
            flow.add(pages)
            flow.retake = 0
            assertEquals(1, flow.importPhotos(context, uris).size)
        } finally {
            dir.deleteRecursively()
        }
    }
}
