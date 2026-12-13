// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.Preview
import androidx.camera.core.UseCaseGroup
import androidx.core.view.doOnLayout
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.selection.toggleable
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
import androidx.compose.ui.draw.alpha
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
import org.inkstead.app.design.LocalEink
import org.inkstead.inkdesign.LocalReduceMotion
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ui.sync.hasCameraPermission
import java.io.File
import org.inkstead.app.capture.PendingPhotos
import org.inkstead.inkdesign.CameraControlsTokens
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton

/** The camera screen is always dark (camera-controls.json): its colors come from the dark set, whatever the theme. */
private val Cam = InkTokens.Theme.DARK.colors

private val Rail = CameraControlsTokens.bar(Cam)

/**
 * Inkstead's own camera (Capture A4), the only scanner on Android (no Play services, PLT-03): the preview, and a
 * side rail with the flash, the filter for new pages, the framing grid, the shutter and the
 * pages taken so far. Final crops are measured again on the upright photo.
 */
@Composable
internal fun ScanCameraScreen(
    flow: ScanFlow,
    library: String,
    isCameraOpen: () -> Boolean,
    onClose: () -> Unit,
    onReview: () -> Unit,
    onDenied: () -> Unit,
    onUnavailable: () -> Unit,
    onToast: (String) -> Unit,
) {
    val context = LocalContext.current
    val app = context.applicationContext
    val lifecycleOwner = LocalLifecycleOwner.current
    val scope = rememberCoroutineScope()
    val providerFuture = remember { ProcessCameraProvider.getInstance(context) }
    val capture = remember { ImageCapture.Builder().setCaptureMode(ImageCapture.CAPTURE_MODE_MAXIMIZE_QUALITY).build() }
    val analyzer = remember(flow) { if (flow.smartScan) ScanAnalyzer() else null }
    val still = flow.smartScan && (LocalEink.current || LocalReduceMotion.current)
    var detected by remember { mutableStateOf<ScanQuad?>(null) }
    var outline by remember { mutableStateOf<FloatArray?>(null) }
    var flashAvailable by remember { mutableStateOf(false) }
    var available by remember { mutableStateOf(false) }
    var locked by remember { mutableStateOf(flow.stability.waitingForMovement) }
    var busy by remember { mutableStateOf(false) }
    var flashing by remember { mutableStateOf(false) }
    val resources = androidx.compose.ui.platform.LocalResources.current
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
        onDispose {
            analyzer?.close()
            flow.stability.reset()
            runCatching { if (providerFuture.isDone) providerFuture.get().unbindAll() }
        }
    }
    LaunchedEffect(flashing) {
        if (flashing) {
            delay(120)
            flashing = false
        }
    }

    // Each shot gets a record before the camera writes it (PendingPhotos), and is deleted only once a page with a
    // written picture was made from it (CAP-8). Otherwise it waits, with Try again and Remove.
    // Hide shots already added to this scan, including while their record update is queued.
    val addedShots = remember(flow) { androidx.compose.runtime.mutableStateMapOf<String, Unit>() }
    val waitingShots = org.inkstead.app.capture.rememberWaitingPhotos(library, PendingPhotos.SCAN)
        .filter { it.into != flow.dir.name && it.id !in addedShots }

    /**
     * Makes pages from a kept shot. The pages are only in this scan until it is saved, so the shot stays, marked as part
     * of this scan, and goes when the scan is saved or the person discards it (ScanHost).
     */
    suspend fun pagesFrom(shot: PendingPhotos.Photo): Boolean {
        if (shot.id in addedShots || shot.into == flow.dir.name) return true
        if (!isCameraOpen()) return false
        val pages = withContext(Dispatchers.IO) {
            val ready = if (shot.moved) shot else runCatching { PendingPhotos.retryMove(app, shot) }.getOrDefault(shot)
            flow.importPhotos(app, listOf(Uri.fromFile(File(ready.file))))
        }
        if (pages.isEmpty() || !isCameraOpen()) return false
        val wasRetake = flow.retake >= 0
        flow.add(pages)
        addedShots[shot.id] = Unit
        // Saving or discarding this scan queues cleanup on the same executor, after this association.
        PendingPhotos.cameraIo.execute { runCatching { PendingPhotos.setInto(app, shot, flow.dir.name) } }
        if (!wasRetake && flow.smartScan) onToast(resources.getString(R.string.lumen_scan_captured, flow.pages.size))
        if (wasRetake) {
            retakenText?.let(onToast)
            onReview()
        }
        return true
    }

    fun shoot() {
        if (busy) return
        busy = true
        if (flow.smartScan) flow.stability.captured(detected)
        locked = flow.stability.waitingForMovement
        flashing = !still
        val file = scanShotFile(app.cacheDir)
        scope.launch {
            val record = withContext(Dispatchers.IO) {
                runCatching { PendingPhotos.begin(app, file, PendingPhotos.SCAN, library) }.getOrNull()
            }
            if (record == null) {
                busy = false
                onToast(failed)
                return@launch
            }
            fun finish(saved: Boolean) {
                // Both callbacks settle any bytes the camera wrote. Only page import belongs to this screen.
                PendingPhotos.finishCamera(app, record) { kept ->
                    scope.launch {
                        if (!isCameraOpen()) return@launch
                        var made = false
                        if (saved && kept != null) PendingPhotos.addOnce(kept) { made = pagesFrom(kept) }
                        busy = false
                        if (!made) onToast(failed)
                    }
                }
            }

            capture.takePicture(
                ImageCapture.OutputFileOptions.Builder(file).build(),
                ContextCompat.getMainExecutor(context),
                object : ImageCapture.OnImageSavedCallback {
                    override fun onImageSaved(output: ImageCapture.OutputFileResults) = finish(saved = true)

                    override fun onError(exception: ImageCaptureException) = finish(saved = false)
                },
            )
        }
    }

    Row(Modifier.fillMaxSize().background(CameraControlsTokens.view(Cam)).testTag("scanCamera")) {
        Box(Modifier.weight(1f).fillMaxHeight()) {
            AndroidView(
                factory = { ctx ->
                    val view = PreviewView(ctx).apply {
                        scaleType = if (flow.smartScan) PreviewView.ScaleType.FILL_CENTER else PreviewView.ScaleType.FIT_CENTER
                        implementationMode = PreviewView.ImplementationMode.COMPATIBLE
                    }
                    providerFuture.addListener({
                        if (analyzer?.closed == true) return@addListener
                        val provider = runCatching { providerFuture.get() }.getOrNull() ?: run {
                            if (flow.smartScan && isCameraOpen()) onUnavailable()
                            return@addListener
                        }
                        val preview = Preview.Builder().build()
                        preview.setSurfaceProvider(view.surfaceProvider)
                        val selector = if (runCatching { provider.hasCamera(CameraSelector.DEFAULT_BACK_CAMERA) }.getOrDefault(false)) {
                            CameraSelector.DEFAULT_BACK_CAMERA
                        } else {
                            CameraSelector.DEFAULT_FRONT_CAMERA
                        }
                        fun bind() {
                            if (analyzer?.closed == true || !isCameraOpen()) return
                            runCatching {
                                provider.unbindAll()
                                if (analyzer != null) {
                                    analyzer.start(view, ContextCompat.getMainExecutor(ctx)) { quad, sharp, points, now ->
                                        if (busy || !isCameraOpen() || flow.discardOpen ||
                                            !lifecycleOwner.lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)
                                        ) {
                                            flow.stability.reset()
                                        } else {
                                            detected = quad
                                            outline = points
                                            if (flow.autoCapture && flow.stability.ready(quad, sharp, now)) shoot()
                                            locked = flow.stability.waitingForMovement
                                        }
                                    }
                                    available = runCatching {
                                        val group = UseCaseGroup.Builder()
                                            .addUseCase(preview).addUseCase(capture).addUseCase(analyzer.analysis)
                                        view.viewPort?.let { group.setViewPort(it) }
                                        flashAvailable = provider.bindToLifecycle(lifecycleOwner, selector, group.build())
                                            .cameraInfo.hasFlashUnit()
                                    }.isSuccess
                                    if (!available) analyzer.analysis.clearAnalyzer()
                                }
                                // Limited cameras may only support preview and still capture.
                                if (!available) {
                                    flashAvailable = provider.bindToLifecycle(lifecycleOwner, selector, preview, capture)
                                        .cameraInfo.hasFlashUnit()
                                }
                            }.onFailure {
                                if (flow.smartScan && isCameraOpen()) {
                                    if (hasCameraPermission(ctx)) onUnavailable() else onDenied()
                                }
                            }
                        }
                        // Preview, analysis and the stored photo share the same visible sensor rectangle.
                        if (flow.smartScan) view.doOnLayout { bind() } else bind()
                    }, ContextCompat.getMainExecutor(ctx))
                    view
                },
                modifier = Modifier.fillMaxSize(),
            )
            if (flow.smartScan) ScanFrame(outline, searching = available)
            if (flow.grid) {
                Canvas(Modifier.fillMaxSize()) {
                    val c = CameraControlsTokens.line(Cam)
                    for (i in 1..2) {
                        drawLine(c, Offset(size.width * i / 3, 0f), Offset(size.width * i / 3, size.height), strokeWidth = 1.dp.toPx())
                        drawLine(c, Offset(0f, size.height * i / 3), Offset(size.width, size.height * i / 3), strokeWidth = 1.dp.toPx())
                    }
                }
            }
            if (flashing) Box(Modifier.fillMaxSize().alpha(0.7f).background(CameraControlsTokens.shutter(Cam)))
            @Composable
            fun Waiting(modifier: Modifier) {
                org.inkstead.app.capture.WaitingPhotosLines(
                    waitingShots,
                    onTryAgain = { shot ->
                        val latest = withContext(Dispatchers.IO) { PendingPhotos.find(app, shot.id) }
                        if (latest != null && !pagesFrom(latest) && isCameraOpen()) onToast(failed)
                    },
                    onRemove = { shot -> scope.launch { withContext(Dispatchers.IO) { runCatching { PendingPhotos.remove(context, shot) } } } },
                    modifier = modifier,
                )
            }
            if (flow.smartScan) {
                ScanCameraControls(flow, available, detected != null, locked, busy, onClose, ::shoot, onReview, flashAvailable) {
                    Waiting(Modifier.widthIn(max = 420.dp))
                }
            } else Box(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing).padding(Spacing.s4)) {
                InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.scan_cancel_scan), onClose, modifier = Modifier.align(Alignment.TopStart).clip(CircleShape).background(CameraControlsTokens.bar(Cam)).testTag("scanCameraClose"), tint = CameraControlsTokens.label(Cam))
                Pill(
                    when {
                        flow.retake >= 0 -> stringResource(R.string.scan_retaking, flow.retake + 1)
                        available && flow.autoCapture && locked -> stringResource(R.string.lumen_scan_move)
                        available && flow.autoCapture && detected != null -> stringResource(R.string.lumen_scan_still)
                        available && flow.autoCapture -> stringResource(R.string.lumen_scan_auto)
                        else -> stringResource(R.string.scan_manual)
                    },
                    Modifier.align(Alignment.TopCenter).padding(horizontal = if (flow.smartScan) 48.dp else 0.dp).testTag("scanCameraStatus"),
                )
                Waiting(Modifier.align(Alignment.TopCenter).padding(top = 64.dp).widthIn(max = 420.dp))
                Column(
                    verticalArrangement = Arrangement.spacedBy(Spacing.s1),
                    modifier = Modifier
                        .align(Alignment.BottomStart)
                        .widthIn(max = 420.dp)
                        .clip(RoundedCornerShape(14.dp))
                        .background(CameraControlsTokens.bar(Cam))
                        .padding(Spacing.s4)
                        .testTag("scanCameraHint"),
                ) {
                    Text(stringResource(R.string.scan_hint), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold, color = CameraControlsTokens.label(Cam))
                    Text(stringResource(R.string.scan_own_camera), style = MaterialTheme.typography.bodySmall, color = CameraControlsTokens.line(Cam))
                }
            }
        }
        if (!flow.smartScan) CameraRail(
            flow = flow,
            busy = busy,
            available = available,
            onShoot = ::shoot,
            onReview = onReview,
        )
    }
}

/** The rail on the trailing side: capture mode, flash, filter and grid; the shutter with "Page N"; the pages so far. */
@Composable
private fun CameraRail(
    flow: ScanFlow,
    busy: Boolean,
    available: Boolean,
    onShoot: () -> Unit,
    onReview: () -> Unit,
) {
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
            ScanFilter.Colour -> R.string.lumen_scan_colour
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
        if (available) {
            Text(
                stringResource(R.string.lumen_scan_auto), color = if (flow.autoCapture) Cam.onAccentContainer else Cam.onSurface,
                style = MaterialTheme.typography.labelLarge, textAlign = TextAlign.Center,
                modifier = Modifier.clip(RoundedCornerShape(16.dp))
                    .background(if (flow.autoCapture) Cam.accentContainer else Rail)
                    .toggleable(flow.autoCapture, role = Role.Switch) {
                        flow.stability.reset()
                        flow.autoCapture = it
                    }.heightIn(min = 48.dp).padding(Spacing.s3).testTag("scanAuto"),
            )
        }
        RailButton(
            if (flow.flash == ScanFlow.Flash.Off) R.drawable.ic_flash_off else R.drawable.ic_flash,
            flashName,
            stringResource(R.string.scan_flash_state, flashName),
            "scanFlash",
            on = flow.flash == ScanFlow.Flash.On,
        ) {
            // C6 (Ali 2026-11-27): one toggle, as in the design and the element.
            flow.flash = if (flow.flash == ScanFlow.Flash.On) ScanFlow.Flash.Off else ScanFlow.Flash.On
        }
        RailButton(R.drawable.ic_filter, filterName, stringResource(R.string.scan_filter_new, filterName), "scanCameraFilter") {
            if (!busy || !flow.smartScan) flow.cameraFilter = when (flow.cameraFilter) {
                ScanFilter.Original -> if (flow.smartScan) ScanFilter.Colour else ScanFilter.Greyscale
                ScanFilter.Colour -> ScanFilter.Greyscale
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
                .border(4.dp, CameraControlsTokens.shutter(Cam), CircleShape)
                .padding(7.dp)
                .clip(CircleShape)
                .background(if (busy) CameraControlsTokens.disabled(Cam) else CameraControlsTokens.shutter(Cam))
                .clickable(enabled = !busy, role = Role.Button, onClick = onShoot)
                .semantics { contentDescription = shutterLabel }
                .testTag("scanShutter"),
        ) {}
        val pageLabel = if (flow.retake >= 0) stringResource(R.string.scan_page, flow.retake + 1) else stringResource(R.string.scan_page, count + 1)
        Text(pageLabel, style = MaterialTheme.typography.labelLarge, color = CameraControlsTokens.label(Cam), modifier = Modifier.padding(top = Spacing.s2))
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
                modifier = Modifier.size(width = 56.dp, height = 72.dp).clip(RoundedCornerShape(6.dp)).border(1.5.dp, CameraControlsTokens.thumbEdge(Cam), RoundedCornerShape(6.dp)),
            ) {
                if (last != null) {
                    rememberRendered(last, ScanImages.THUMB_MAX)?.let { Image(it, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize()) }
                    Text(
                        "$count",
                        style = MaterialTheme.typography.labelMedium,
                        color = CameraControlsTokens.countLabel(Cam),
                        modifier = Modifier.align(Alignment.TopEnd).padding(2.dp).clip(CircleShape).background(CameraControlsTokens.countFill(Cam)).padding(horizontal = 6.dp, vertical = 1.dp),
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
                color = CameraControlsTokens.label(Cam),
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
            modifier = Modifier.size(40.dp).clip(CircleShape).background(if (on) CameraControlsTokens.toolOn(Cam) else Color.Transparent),
        ) {
            Icon(painterResource(icon), contentDescription = null, tint = if (on) CameraControlsTokens.toolOnIcon(Cam) else CameraControlsTokens.label(Cam), modifier = Modifier.size(20.dp))
        }
        Text(label, style = MaterialTheme.typography.labelMedium, color = CameraControlsTokens.label(Cam), textAlign = TextAlign.Center, modifier = Modifier.padding(top = Spacing.s1))
    }
}

/**
 * Camera access is off (Result A4): why the camera is needed, the way to the system settings,
 * and a way to bring in a photo or PDF instead. Coming back with access on opens the camera.
 */
@Composable
internal fun ScanDeniedScreen(
    noCamera: Boolean, onGranted: () -> Unit, onImport: () -> Unit, onClose: () -> Unit,
    onPhotos: () -> Unit = onImport, unavailable: Boolean = false,
) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME && !noCamera && !unavailable && hasCameraPermission(context)) onGranted()
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    if (org.inkstead.app.lumen.scan.lumenScan()) {
        ScanAccess(
            when {
                noCamera -> R.string.scan_no_camera_title
                unavailable -> R.string.lumen_scan_unavailable_title
                else -> R.string.lumen_scan_off
            },
            when {
                noCamera -> R.string.scan_no_camera
                unavailable -> R.string.lumen_scan_unavailable
                else -> R.string.lumen_scan_settings_help
            },
            "scanDenied", R.drawable.ic_camera,
        ) {
            val settings = !noCamera && !unavailable
            if (settings) {
                InkButton(stringResource(R.string.scan_open_settings), {
                    val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null))
                    runCatching { context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
                }, modifier = Modifier.testTag("scanOpenSettings"), icon = painterResource(R.drawable.ic_settings))
            }
            InkButton(stringResource(R.string.lumen_scan_photos), onPhotos, modifier = Modifier.testTag("scanChoosePhotos"),
                style = if (settings) InkButtonStyle.Secondary else InkButtonStyle.Primary, icon = painterResource(R.drawable.ic_image))
            InkButton(stringResource(R.string.lumen_scan_files), onImport, modifier = Modifier.testTag("scanImportInstead"),
                style = InkButtonStyle.Quiet, icon = painterResource(R.drawable.ic_folder))
            InkButton(stringResource(R.string.close), onClose, modifier = Modifier.testTag("scanDeniedClose"), style = InkButtonStyle.Quiet)
        }
        return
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
                    // Flow 10 bug: a device without a camera is not a permission problem.
                    stringResource(if (noCamera) R.string.scan_no_camera_title else R.string.scan_denied_title),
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
                    InkButton(stringResource(R.string.scan_open_settings), {
                            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null))
                            runCatching { context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
                        }, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).testTag("scanOpenSettings"))
                }
                // Without a camera, Import is the only way on: the primary button, and Close (design).
                InkButton(
                    stringResource(R.string.scan_import_instead),
                    onImport,
                    style = if (noCamera) InkButtonStyle.Primary else InkButtonStyle.Secondary,
                    modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).testTag("scanImportInstead"),
                )
                InkButton(stringResource(if (noCamera) R.string.close else R.string.scan_not_now), onClose, style = InkButtonStyle.Quiet, modifier = Modifier.heightIn(min = 48.dp).testTag("scanDeniedClose"))
            }
        }
    }
}

/** Whether "Start a scan" was shown on this device (C2): it comes once, before the first camera request. */
internal object ScanStart {
    private const val KEY = "scan.startShown"
    private const val REFUSED = "scan.cameraRefused"

    fun refused(context: android.content.Context): Boolean =
        context.getSharedPreferences("inkstead", android.content.Context.MODE_PRIVATE).getBoolean(REFUSED, false)

    fun markRefused(context: android.content.Context, refused: Boolean) {
        context.getSharedPreferences("inkstead", android.content.Context.MODE_PRIVATE).edit().putBoolean(REFUSED, refused).apply()
    }

    fun shown(context: android.content.Context): Boolean =
        context.getSharedPreferences("inkstead", android.content.Context.MODE_PRIVATE).getBoolean(KEY, false)

    fun markShown(context: android.content.Context) {
        context.getSharedPreferences("inkstead", android.content.Context.MODE_PRIVATE).edit().putBoolean(KEY, true).apply()
    }
}

/**
 * "Start a scan" (flow 10, Ali 2026-11-27 C2): what the camera is for, before the system asks for it. Only on the own
 * camera; the system scanner needs no permission.
 */
@Composable
internal fun ScanStartScreen(onContinue: () -> Unit, onImport: () -> Unit, onClose: () -> Unit) {
    if (org.inkstead.app.lumen.scan.lumenScan()) {
        ScanAccess(R.string.lumen_scan_intro, R.string.lumen_scan_privacy, "scanStart", R.drawable.ic_scan) {
            InkButton(stringResource(R.string.scan_start_continue), onContinue, modifier = Modifier.testTag("scanStartContinue"))
            InkButton(stringResource(R.string.scan_not_now), onClose, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("scanStartClose"))
        }
        return
    }
    val ink = LocalInkColors.current
    val phone = org.inkstead.app.ui.currentWidthClass().isCompact
    Column(Modifier.fillMaxSize().background(ink.surface).windowInsetsPadding(WindowInsets.safeDrawing).testTag("scanStart")) {
        // The design's bar: Not now and the title Scan.
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(horizontal = Spacing.s3)) {
            InkButton(stringResource(R.string.scan_not_now), onClose, style = InkButtonStyle.Quiet, modifier = Modifier.heightIn(min = 48.dp).testTag("scanStartClose"))
            Text(
                stringResource(R.string.scan_new),
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.SemiBold,
                color = ink.onSurface,
                textAlign = TextAlign.Center,
                modifier = Modifier.weight(1f).semantics { heading() },
            )
            Spacer(Modifier.widthIn(min = 72.dp))
        }
        Box(contentAlignment = Alignment.Center, modifier = Modifier.weight(1f).fillMaxWidth()) {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                modifier = Modifier.widthIn(max = 480.dp).verticalScroll(rememberScrollState()).padding(Spacing.s6),
            ) {
                Box(Modifier.size(56.dp).clip(CircleShape).background(ink.accentContainer), contentAlignment = Alignment.Center) {
                    Icon(painterResource(R.drawable.ic_camera), contentDescription = null, tint = ink.accent, modifier = Modifier.size(28.dp))
                }
                Text(
                    stringResource(R.string.scan_start_title),
                    style = MaterialTheme.typography.titleLarge,
                    fontWeight = FontWeight.SemiBold,
                    color = ink.onSurface,
                    textAlign = TextAlign.Center,
                )
                Text(stringResource(R.string.scan_start_body), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, textAlign = TextAlign.Center)
                listOf(
                    R.drawable.ic_crop to if (org.inkstead.app.lumen.scan.lumenScan()) R.string.lumen_scan_edges else R.string.scan_start_point1,
                    R.drawable.ic_search to if (phone) R.string.scan_start_point2_phone else R.string.scan_start_point2,
                    R.drawable.ic_lock to if (phone) R.string.scan_start_point3_phone else R.string.scan_start_point3,
                ).forEach { (icon, point) ->
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.fillMaxWidth()) {
                        Icon(painterResource(icon), contentDescription = null, tint = ink.accent, modifier = Modifier.size(20.dp))
                        Text(stringResource(point), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, modifier = Modifier.weight(1f))
                    }
                }
                InkButton(stringResource(R.string.scan_start_continue), onContinue, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).testTag("scanStartContinue"))
                InkButton(stringResource(R.string.scan_import_instead), onImport, style = InkButtonStyle.Quiet, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).testTag("scanStartImport"))
            }
        }
    }
}
