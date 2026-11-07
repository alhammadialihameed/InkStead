// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ui.sync.hasCameraPermission
import java.io.File

private val Rail = Color(0xFF0E1415)

/**
 * Inkstead's own camera (Capture A4), for devices without a system scanner: the preview, and a
 * side rail with the flash, the filter for new pages, the framing grid, the shutter and the
 * pages taken so far. There is no edge finding here, so each page is captured by hand and the
 * crop is fixed in the review.
 */
@Composable
internal fun ScanCameraScreen(flow: ScanFlow, onClose: () -> Unit, onReview: () -> Unit, onDenied: () -> Unit, onToast: (String) -> Unit) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val scope = rememberCoroutineScope()
    val providerFuture = remember { ProcessCameraProvider.getInstance(context) }
    val capture = remember { ImageCapture.Builder().setCaptureMode(ImageCapture.CAPTURE_MODE_MAXIMIZE_QUALITY).build() }
    var busy by remember { mutableStateOf(false) }
    var flashing by remember { mutableStateOf(false) }
    val failed = stringResource(R.string.scan_capture_failed)
    val retakenText = if (flow.retake >= 0) stringResource(R.string.scan_page_retaken, flow.retake + 1) else null

    LaunchedEffect(Unit) { if (!hasCameraPermission(context)) onDenied() }
    LaunchedEffect(flow.flash) {
        capture.flashMode = when (flow.flash) {
            ScanFlow.Flash.Auto -> ImageCapture.FLASH_MODE_AUTO
            ScanFlow.Flash.On -> ImageCapture.FLASH_MODE_ON
            ScanFlow.Flash.Off -> ImageCapture.FLASH_MODE_OFF
        }
    }
    DisposableEffect(lifecycleOwner) {
        onDispose { runCatching { if (providerFuture.isDone) providerFuture.get().unbindAll() } }
    }
    LaunchedEffect(flashing) {
        if (flashing) {
            delay(120)
            flashing = false
        }
    }

    fun shoot() {
        if (busy) return
        busy = true
        flashing = true
        val file = File(flow.dir, "shot-${System.nanoTime()}.jpg").apply { parentFile?.mkdirs() }
        capture.takePicture(
            ImageCapture.OutputFileOptions.Builder(file).build(),
            ContextCompat.getMainExecutor(context),
            object : ImageCapture.OnImageSavedCallback {
                override fun onImageSaved(output: ImageCapture.OutputFileResults) {
                    scope.launch {
                        val pages = withContext(Dispatchers.IO) {
                            flow.importPhotos(context, listOf(Uri.fromFile(file))).also { file.delete() }
                        }
                        busy = false
                        if (pages.isEmpty()) {
                            onToast(failed)
                            return@launch
                        }
                        val wasRetake = flow.retake >= 0
                        flow.add(pages)
                        if (wasRetake) {
                            retakenText?.let(onToast)
                            onReview()
                        }
                    }
                }

                override fun onError(exception: ImageCaptureException) {
                    busy = false
                    file.delete()
                    onToast(failed)
                }
            },
        )
    }

    Row(Modifier.fillMaxSize().background(Color.Black).testTag("scanCamera")) {
        Box(Modifier.weight(1f).fillMaxHeight()) {
            AndroidView(
                factory = { ctx ->
                    val view = PreviewView(ctx).apply {
                        scaleType = PreviewView.ScaleType.FIT_CENTER
                        implementationMode = PreviewView.ImplementationMode.COMPATIBLE
                    }
                    providerFuture.addListener({
                        val provider = runCatching { providerFuture.get() }.getOrNull() ?: return@addListener
                        val preview = Preview.Builder().build()
                        preview.setSurfaceProvider(view.surfaceProvider)
                        val selector = if (runCatching { provider.hasCamera(CameraSelector.DEFAULT_BACK_CAMERA) }.getOrDefault(false)) {
                            CameraSelector.DEFAULT_BACK_CAMERA
                        } else {
                            CameraSelector.DEFAULT_FRONT_CAMERA
                        }
                        runCatching {
                            provider.unbindAll()
                            provider.bindToLifecycle(lifecycleOwner, selector, preview, capture)
                        }
                    }, ContextCompat.getMainExecutor(ctx))
                    view
                },
                modifier = Modifier.fillMaxSize(),
            )
            if (flow.grid) {
                Canvas(Modifier.fillMaxSize()) {
                    val c = Color.White.copy(alpha = 0.45f)
                    for (i in 1..2) {
                        drawLine(c, Offset(size.width * i / 3, 0f), Offset(size.width * i / 3, size.height), strokeWidth = 1.dp.toPx())
                        drawLine(c, Offset(0f, size.height * i / 3), Offset(size.width, size.height * i / 3), strokeWidth = 1.dp.toPx())
                    }
                }
            }
            if (flashing) Box(Modifier.fillMaxSize().background(Color.White.copy(alpha = 0.7f)))
            Box(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing).padding(Spacing.s4)) {
                IconButton(
                    onClick = onClose,
                    modifier = Modifier.align(Alignment.TopStart).clip(CircleShape).background(Color(0x990E1415)).testTag("scanCameraClose"),
                ) {
                    Icon(painterResource(R.drawable.ic_close), contentDescription = stringResource(R.string.scan_cancel_scan), tint = Color.White)
                }
                Pill(
                    if (flow.retake >= 0) stringResource(R.string.scan_retaking, flow.retake + 1) else stringResource(R.string.scan_manual),
                    Modifier.align(Alignment.TopCenter).testTag("scanCameraStatus"),
                )
                Column(
                    verticalArrangement = Arrangement.spacedBy(Spacing.s1),
                    modifier = Modifier
                        .align(Alignment.BottomStart)
                        .widthIn(max = 420.dp)
                        .clip(RoundedCornerShape(14.dp))
                        .background(Color(0xE60E1415))
                        .padding(Spacing.s4)
                        .testTag("scanCameraHint"),
                ) {
                    Text(stringResource(R.string.scan_hint), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold, color = Color.White)
                    Text(stringResource(R.string.scan_own_camera), style = MaterialTheme.typography.bodySmall, color = Color(0xFFB8C4C5))
                }
            }
        }
        CameraRail(flow, busy, onShoot = ::shoot, onReview = onReview)
    }
}

/** The rail on the trailing side: flash, filter and grid; the shutter with "Page N"; the pages so far. */
@Composable
private fun CameraRail(flow: ScanFlow, busy: Boolean, onShoot: () -> Unit, onReview: () -> Unit) {
    val flashName = stringResource(
        when (flow.flash) {
            ScanFlow.Flash.Auto -> R.string.scan_flash_auto
            ScanFlow.Flash.On -> R.string.scan_flash_on
            ScanFlow.Flash.Off -> R.string.scan_flash_off
        },
    )
    val filterName = stringResource(
        when (flow.cameraFilter) {
            ScanFilter.Original -> R.string.scan_filter_original
            ScanFilter.Greyscale -> R.string.scan_filter_grey
            ScanFilter.BlackAndWhite -> R.string.scan_filter_bw
        },
    )
    val count = flow.pages.size
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .width(128.dp)
            .fillMaxHeight()
            .background(Rail)
            .windowInsetsPadding(WindowInsets.safeDrawing)
            .verticalScroll(rememberScrollState())
            .padding(vertical = Spacing.s4)
            .testTag("scanRail"),
    ) {
        RailButton(
            if (flow.flash == ScanFlow.Flash.Off) R.drawable.ic_flash_off else R.drawable.ic_flash,
            flashName,
            stringResource(R.string.scan_flash_state, flashName),
            "scanFlash",
        ) {
            flow.flash = when (flow.flash) {
                ScanFlow.Flash.Auto -> ScanFlow.Flash.On
                ScanFlow.Flash.On -> ScanFlow.Flash.Off
                ScanFlow.Flash.Off -> ScanFlow.Flash.Auto
            }
        }
        RailButton(R.drawable.ic_filter, filterName, stringResource(R.string.scan_filter_new, filterName), "scanCameraFilter") {
            flow.cameraFilter = when (flow.cameraFilter) {
                ScanFilter.Original -> ScanFilter.Greyscale
                ScanFilter.Greyscale -> ScanFilter.BlackAndWhite
                ScanFilter.BlackAndWhite -> ScanFilter.Original
            }
        }
        RailButton(R.drawable.ic_grid, stringResource(R.string.scan_grid), stringResource(R.string.scan_grid), "scanGrid", on = flow.grid) { flow.grid = !flow.grid }
        val shutterLabel = stringResource(R.string.scan_capture)
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .padding(top = Spacing.s6)
                .size(76.dp)
                .border(4.dp, Color.White, CircleShape)
                .padding(7.dp)
                .clip(CircleShape)
                .background(if (busy) Color(0xFFB8C4C5) else Color.White)
                .clickable(enabled = !busy, role = Role.Button, onClick = onShoot)
                .semantics { contentDescription = shutterLabel }
                .testTag("scanShutter"),
        ) {}
        val pageLabel = if (flow.retake >= 0) stringResource(R.string.scan_page, flow.retake + 1) else stringResource(R.string.scan_page, count + 1)
        Text(pageLabel, style = MaterialTheme.typography.labelLarge, color = Color.White, modifier = Modifier.padding(top = Spacing.s2))
        val last = flow.pages.lastOrNull()
        val reviewA11y = pluralStringResource(R.plurals.scan_review_a11y, count, count)
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            modifier = Modifier
                .padding(top = Spacing.s6)
                .clip(RoundedCornerShape(12.dp))
                .clickable(enabled = count > 0 || flow.retake >= 0, role = Role.Button, onClick = onReview)
                .semantics(mergeDescendants = true) { if (count > 0) contentDescription = reviewA11y }
                .padding(Spacing.s2)
                .testTag("scanStack"),
        ) {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier.size(width = 56.dp, height = 72.dp).clip(RoundedCornerShape(6.dp)).border(1.dp, Color(0x66FFFFFF), RoundedCornerShape(6.dp)),
            ) {
                if (last != null) {
                    rememberRendered(last, ScanImages.THUMB_MAX)?.let { Image(it, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize()) }
                    Text(
                        "$count",
                        style = MaterialTheme.typography.labelMedium,
                        color = Color.White,
                        modifier = Modifier.align(Alignment.TopEnd).padding(2.dp).clip(CircleShape).background(Color(0xFF00687A)).padding(horizontal = 6.dp, vertical = 1.dp),
                    )
                }
            }
            Text(
                when {
                    flow.retake >= 0 -> stringResource(R.string.scan_back)
                    count > 0 -> stringResource(R.string.scan_review_count, count)
                    else -> stringResource(R.string.scan_no_pages)
                },
                style = MaterialTheme.typography.labelMedium,
                color = Color.White,
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = Spacing.s1),
            )
        }
    }
}

@Composable
private fun RailButton(icon: Int, label: String, description: String, tag: String, on: Boolean = false, onClick: () -> Unit) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .padding(vertical = Spacing.s1)
            .clip(RoundedCornerShape(12.dp))
            .clickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {
                contentDescription = description
                if (on) stateDescription = description
            }
            .widthIn(min = 72.dp)
            .heightIn(min = 56.dp)
            .padding(Spacing.s2)
            .testTag(tag),
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier.size(40.dp).clip(CircleShape).background(if (on) Color.White else Color(0x33FFFFFF)),
        ) {
            Icon(painterResource(icon), contentDescription = null, tint = if (on) Rail else Color.White, modifier = Modifier.size(20.dp))
        }
        Text(label, style = MaterialTheme.typography.labelMedium, color = Color.White, textAlign = TextAlign.Center, modifier = Modifier.padding(top = Spacing.s1))
    }
}

/**
 * Camera access is off (Result A4): why the camera is needed, the way to the system settings,
 * and a way to bring in a photo or PDF instead. Coming back with access on opens the camera.
 */
@Composable
internal fun ScanDeniedScreen(noCamera: Boolean, onGranted: () -> Unit, onImport: () -> Unit, onClose: () -> Unit) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME && !noCamera && hasCameraPermission(context)) onGranted()
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier.fillMaxSize().background(ink.scrim).windowInsetsPadding(WindowInsets.safeDrawing).padding(Spacing.s6).testTag("scanDenied"),
    ) {
        Surface(color = ink.surfaceRaised, shape = RoundedCornerShape(24.dp), modifier = Modifier.widthIn(max = 480.dp)) {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                modifier = Modifier.verticalScroll(rememberScrollState()).padding(Spacing.s6),
            ) {
                Box(Modifier.size(56.dp).clip(CircleShape).background(ink.accentContainer), contentAlignment = Alignment.Center) {
                    Icon(painterResource(R.drawable.ic_camera), contentDescription = null, tint = ink.accent, modifier = Modifier.size(28.dp))
                }
                Text(
                    stringResource(R.string.scan_denied_title),
                    style = MaterialTheme.typography.titleLarge,
                    fontWeight = FontWeight.SemiBold,
                    color = ink.onSurface,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.semantics { heading() },
                )
                Text(
                    stringResource(if (noCamera) R.string.scan_no_camera else R.string.scan_denied_body),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurface,
                    textAlign = TextAlign.Center,
                )
                if (!noCamera) {
                    Text(stringResource(R.string.scan_denied_note), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, textAlign = TextAlign.Center)
                    Button(
                        onClick = {
                            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null))
                            runCatching { context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
                        },
                        shape = RoundedCornerShape(12.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                        modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).testTag("scanOpenSettings"),
                    ) { Text(stringResource(R.string.scan_open_settings), fontWeight = FontWeight.SemiBold) }
                }
                OutlinedButton(
                    onClick = onImport,
                    shape = RoundedCornerShape(12.dp),
                    border = BorderStroke(1.dp, ink.outline),
                    modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).testTag("scanImportInstead"),
                ) { Text(stringResource(R.string.scan_import_instead), color = ink.onSurface) }
                TextButton(onClick = onClose, modifier = Modifier.heightIn(min = 48.dp).testTag("scanDeniedClose")) {
                    Text(stringResource(R.string.scan_not_now), color = ink.onSurface)
                }
            }
        }
    }
}
