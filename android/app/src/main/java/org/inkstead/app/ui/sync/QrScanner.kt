// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui.sync

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.LocalLifecycleOwner
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.sync.QrCodes
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/** True when the device has a camera at all; without one the join screen offers only the typed code. */
fun hasCamera(context: Context): Boolean = context.packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY)

fun hasCameraPermission(context: Context): Boolean =
    ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED

/**
 * The camera finder for pairing (SYN-06): CameraX shows the preview and hands frames to ZXing,
 * which needs no Google Play services. [onCode] gets the first QR code that reads, once.
 * The caller makes sure the camera permission is granted.
 */
@Composable
fun QrScanner(onCode: (String) -> Unit, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val callback by rememberUpdatedState(onCode)
    val analyzer = remember { Executors.newSingleThreadExecutor { r -> Thread(r, "inkstead-qr").apply { isDaemon = true } } }
    val done = remember { AtomicBoolean(false) }
    val main = remember { Handler(Looper.getMainLooper()) }
    val providerFuture = remember { ProcessCameraProvider.getInstance(context) }

    DisposableEffect(lifecycleOwner) {
        onDispose {
            runCatching { if (providerFuture.isDone) providerFuture.get().unbindAll() }
            analyzer.shutdown()
        }
    }

    val accent = LocalInkColors.current.accent
    Box(modifier) {
        AndroidView(
            factory = { ctx ->
                val view = PreviewView(ctx).apply {
                    scaleType = PreviewView.ScaleType.FILL_CENTER
                    implementationMode = PreviewView.ImplementationMode.COMPATIBLE
                }
                providerFuture.addListener({
                    val provider = runCatching { providerFuture.get() }.getOrNull() ?: return@addListener
                    val preview = Preview.Builder().build()
                    preview.setSurfaceProvider(view.surfaceProvider)
                    val analysis = ImageAnalysis.Builder()
                        .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                        .build()
                    analysis.setAnalyzer(analyzer) { image ->
                        image.use {
                            if (done.get()) return@use
                            val plane = it.planes[0]
                            val buffer = plane.buffer
                            val bytes = ByteArray(buffer.remaining())
                            buffer.get(bytes)
                            val text = QrCodes.decode(bytes, it.width, it.height, plane.rowStride)
                            if (text != null && done.compareAndSet(false, true)) main.post { callback(text) }
                        }
                    }
                    // Tablets usually have a back camera; some only have the front one.
                    val selector = if (runCatching { provider.hasCamera(CameraSelector.DEFAULT_BACK_CAMERA) }.getOrDefault(false)) {
                        CameraSelector.DEFAULT_BACK_CAMERA
                    } else {
                        CameraSelector.DEFAULT_FRONT_CAMERA
                    }
                    runCatching {
                        provider.unbindAll()
                        provider.bindToLifecycle(lifecycleOwner, selector, preview, analysis)
                    }
                }, ContextCompat.getMainExecutor(ctx))
                view
            },
            modifier = Modifier.fillMaxSize(),
        )
        // A square guide in the middle, as in the design.
        Canvas(Modifier.fillMaxSize()) {
            val side = size.minDimension * 0.6f
            val topLeft = Offset((size.width - side) / 2, (size.height - side) / 2)
            val corner = CornerRadius(16.dp.toPx())
            // The camera is always dark: the guide is the light page's white, nearly solid.
            drawRoundRect(org.inkstead.app.design.InkTokens.Theme.LIGHT.colors.page, topLeft, Size(side, side), corner, alpha = 0.9f, style = Stroke(width = 3.dp.toPx()))
            drawRoundRect(accent, topLeft, Size(side, side), corner, style = Stroke(width = 1.dp.toPx()))
        }
    }
}
