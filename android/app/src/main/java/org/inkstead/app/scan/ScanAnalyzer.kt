// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import android.graphics.Matrix
import android.os.SystemClock
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.view.PreviewView
import java.util.concurrent.Executor
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import org.inkstead.core.scanBoundary

/** CameraX keeps only the newest frame. Also bound the handoff to the UI to one result. */
internal class ScanAnalyzer {
    private val worker = Executors.newSingleThreadExecutor()
    private val pending = AtomicBoolean()
    private var last = 0L
    @Volatile var closed = false
        private set
    val analysis: ImageAnalysis = ImageAnalysis.Builder()
        .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
        .build()

    fun start(view: PreviewView, main: Executor, result: (ScanQuad?, Boolean, FloatArray?, Long) -> Unit) {
        analysis.setAnalyzer(worker) { image ->
            image.use {
                val now = SystemClock.elapsedRealtime()
                if (closed || now - last < 120 || pending.get()) return@use
                last = now
                val page = runCatching { detect(it) }.getOrNull()
                val quad = page?.quad()
                val sensor = quad?.let { q ->
                    val inverse = Matrix()
                    if (image.imageInfo.sensorToBufferTransformMatrix.invert(inverse)) {
                        val crop = image.cropRect
                        CropMath.sourcePoints(q, crop.width(), crop.height()).also { points ->
                            for (i in points.indices step 2) {
                                points[i] += crop.left.toFloat()
                                points[i + 1] += crop.top.toFloat()
                            }
                            inverse.mapPoints(points)
                        }
                    } else null
                }
                pending.set(true)
                main.execute {
                    pending.set(false)
                    if (closed || SystemClock.elapsedRealtime() - now > 300) return@execute
                    val transform = view.sensorToViewTransform
                    val outline = if (transform != null && sensor != null) sensor.also { transform.mapPoints(it) } else null
                    result(quad, page?.sharp == true, outline, now)
                }
            }
        }
    }

    private fun detect(image: ImageProxy): org.inkstead.core.ScanBoundary? {
        val plane = image.planes.first()
        val buffer = plane.buffer
        val crop = image.cropRect
        val (w, h) = CropMath.fit(crop.width(), crop.height(), 320)
        val gray = ByteArray(w * h)
        for (y in 0 until h) {
            val row = buffer.position() + (crop.top + y * crop.height() / h) * plane.rowStride
            for (x in 0 until w) {
                gray[y * w + x] = buffer.get(row + (crop.left + x * crop.width() / w) * plane.pixelStride)
            }
        }
        return scanBoundary(gray, w.toUInt(), h.toUInt(), false)
    }

    fun close() {
        closed = true
        analysis.clearAnalyzer()
        worker.shutdown()
    }
}
