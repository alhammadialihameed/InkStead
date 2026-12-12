// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.lumen.scan.ScanModes
import org.inkstead.inkdesign.CameraControlsTokens
import org.inkstead.inkdesign.InkIconButton

private val cameraInk = InkTokens.Theme.DARK.colors
private val lensWhite = CameraControlsTokens.shutter(cameraInk)

/** Coordinates are in PreviewView pixels, already transformed for sensor rotation and mirroring. */
@Composable
internal fun ScanFrame(points: FloatArray?, searching: Boolean) {
    Canvas(Modifier.fillMaxSize().testTag("scanFrame")) {
        val shade = cameraInk.scrim
        drawRect(Brush.verticalGradient(listOf(shade, androidx.compose.ui.graphics.Color.Transparent), endY = 100.dp.toPx()))
        drawRect(Brush.verticalGradient(listOf(androidx.compose.ui.graphics.Color.Transparent, shade), startY = size.height * .68f))
        if (points == null && !searching) return@Canvas
        // A guide, never a detected boundary, until the analyzer returns corners.
        val w = minOf(size.width * .72f, size.height * .44f)
        val h = w * 1.38f
        val corners = if (points == null) listOf(
            center + Offset(-w, -h) / 2f, center + Offset(w, -h) / 2f,
            center + Offset(w, h) / 2f, center + Offset(-w, h) / 2f,
        ) else List(4) { Offset(points[it * 2], points[it * 2 + 1]) }
        val path = Path().apply {
            moveTo(corners.first().x, corners.first().y)
            for (i in 1..3) lineTo(corners[i].x, corners[i].y)
            close()
        }
        if (points == null) {
            val dash = 8.dp.toPx()
            drawPath(path, lensWhite, alpha = .5f, style = Stroke(3.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(dash, dash))))
        } else {
            drawPath(path, cameraInk.accentFill, alpha = .18f)
            drawPath(path, cameraInk.accent, style = Stroke(3.dp.toPx()))
            corners.forEach {
                drawCircle(lensWhite, 7.dp.toPx(), it)
                drawCircle(cameraInk.accentInverse, 7.dp.toPx(), it, style = Stroke(3.dp.toPx()))
            }
        }
    }
}

@Composable
internal fun ScanCameraControls(
    flow: ScanFlow,
    available: Boolean,
    detected: Boolean,
    locked: Boolean,
    busy: Boolean,
    onClose: () -> Unit,
    onShoot: () -> Unit,
    onReview: () -> Unit,
    flashAvailable: Boolean = true,
    waiting: @Composable () -> Unit = {},
) {
    val view = androidx.compose.ui.platform.LocalView.current
    val window = androidx.activity.compose.LocalActivity.current?.window
    androidx.compose.runtime.DisposableEffect(window, view) {
        val bars = window?.let { androidx.core.view.WindowCompat.getInsetsController(it, view) }
        val status = bars?.isAppearanceLightStatusBars
        val navigation = bars?.isAppearanceLightNavigationBars
        onDispose {
            if (bars != null) {
                bars.isAppearanceLightStatusBars = status == true
                bars.isAppearanceLightNavigationBars = navigation == true
            }
        }
    }
    androidx.compose.runtime.SideEffect {
        window?.let {
            androidx.core.view.WindowCompat.getInsetsController(it, view).apply {
                isAppearanceLightStatusBars = false
                isAppearanceLightNavigationBars = false
            }
        }
    }
    val ink = cameraInk
    val count = flow.pages.size
    val status = when {
        flow.retake >= 0 -> stringResource(R.string.scan_retaking, flow.retake + 1)
        !available || !flow.autoCapture -> stringResource(R.string.scan_manual)
        locked -> stringResource(R.string.lumen_scan_move)
        detected -> stringResource(R.string.lumen_scan_still)
        else -> stringResource(R.string.lumen_scan_looking)
    }
    BoxWithConstraints(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing).padding(horizontal = 8.dp)) {
        val short = maxHeight < 500.dp
        val autoWidth = (maxWidth - 114.dp).coerceAtLeast(48.dp)
        Column(
            Modifier.fillMaxWidth().heightIn(max = maxHeight - minOf(maxHeight, if (short) 142.dp else 184.dp))
                .verticalScroll(rememberScrollState()).padding(top = if (short) 0.dp else 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.scan_cancel_scan), onClose,
                    modifier = Modifier.background(ink.scrim, CircleShape).testTag("scanCameraClose"), tint = lensWhite)
                Spacer(Modifier.weight(1f))
                if (flashAvailable) {
                    val flash = flow.flash
                    val label = when (flash) {
                        ScanFlow.Flash.Auto -> R.string.scan_flash_auto
                        ScanFlow.Flash.On -> R.string.scan_flash_on
                        ScanFlow.Flash.Off -> R.string.scan_flash_off
                    }
                    Box(Modifier.background(ink.scrim, CircleShape), contentAlignment = Alignment.Center) {
                        InkIconButton(
                            painterResource(if (flash == ScanFlow.Flash.Off) R.drawable.ic_flash_off else R.drawable.ic_flash),
                            stringResource(R.string.scan_flash_state, stringResource(label)),
                            { flow.flash = ScanFlow.Flash.entries[(flash.ordinal + 1) % ScanFlow.Flash.entries.size] },
                            modifier = Modifier.testTag("scanFlash"),
                            tint = if (flash == ScanFlow.Flash.On) ink.warning else lensWhite,
                        )
                        if (flash == ScanFlow.Flash.Auto) {
                            Text(stringResource(label).take(1), style = MaterialTheme.typography.labelSmall,
                                color = lensWhite, modifier = Modifier.align(Alignment.TopEnd).padding(top = 5.dp, end = 7.dp)
                                    .clearAndSetSemantics {})
                        }
                    }
                }
                if (available) {
                    val auto = flow.autoCapture
                    val tint = if (auto) ink.surface else lensWhite
                    Row(
                        Modifier.widthIn(max = autoWidth).clip(CircleShape)
                            .toggleable(auto, role = Role.Switch) { flow.stability.reset(); flow.autoCapture = it }
                            .heightIn(min = 48.dp).padding(vertical = 4.dp)
                            .background(if (auto) ink.warning else ink.scrim, CircleShape)
                            .padding(horizontal = 14.dp, vertical = 10.dp).testTag("scanAuto"),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        Icon(painterResource(R.drawable.ic_kb_timer), null, Modifier.size(18.dp), tint = tint)
                        Text(stringResource(R.string.lumen_scan_auto), style = MaterialTheme.typography.labelLarge, color = tint)
                    }
                }
            }
            Pill(status, Modifier.testTag("scanCameraStatus"))
            waiting()
        }
        Column(
            Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(bottom = if (short) 0.dp else 32.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            ScanModes(flow, busy)
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceAround, verticalAlignment = Alignment.CenterVertically) {
                val review = pluralStringResource(R.plurals.scan_review_a11y, count, count)
                val tile = Modifier.size(56.dp).clip(RoundedCornerShape(16.dp)).background(ink.scrim)
                Box(if (count == 0) tile else tile.clickable(enabled = !busy, role = Role.Button, onClick = onReview)
                    .semantics { contentDescription = review }.testTag("scanStack")) {
                    flow.pages.lastOrNull()?.let { page ->
                        val side = with(LocalDensity.current) { 56.dp.roundToPx() }
                        rememberRendered(page, side)?.let {
                            Image(it, null, Modifier.matchParentSize().padding(4.dp).clip(RoundedCornerShape(8.dp)).testTag("scanLatestImage"), contentScale = ContentScale.Crop)
                        }
                        Text("$count", color = ink.onAccentFill, style = MaterialTheme.typography.labelSmall,
                            modifier = Modifier.align(Alignment.TopEnd).background(ink.accentFill, CircleShape).padding(horizontal = 6.dp, vertical = 2.dp))
                    }
                }
                val shutter = stringResource(R.string.scan_capture)
                Box(Modifier.size(80.dp).clip(CircleShape).border(4.dp, lensWhite, CircleShape)
                    .clickable(enabled = !busy, role = Role.Button, onClick = onShoot)
                    .semantics { contentDescription = shutter }.testTag("scanShutter").padding(9.dp)
                    .background(if (busy) CameraControlsTokens.disabled(ink) else lensWhite, CircleShape))
                if (count > 0) {
                    InkIconButton(painterResource(R.drawable.ic_check), stringResource(R.string.done), onReview,
                        modifier = tile.background(ink.accentFill).testTag("scanDone"), enabled = !busy, tint = ink.onAccentFill)
                } else Spacer(tile)
            }
        }
    }
}

@Composable
internal fun ScanAccess(
    title: Int, body: Int, tag: String, icon: Int,
    actions: @Composable () -> Unit,
) {
    val ink = LocalInkColors.current
    Box(Modifier.fillMaxSize().background(ink.surface).windowInsetsPadding(WindowInsets.safeDrawing).testTag(tag),
        contentAlignment = Alignment.Center) {
        Column(
            Modifier.widthIn(max = 520.dp).verticalScroll(rememberScrollState()).padding(32.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Box(Modifier.size(72.dp).background(ink.accentContainer, RoundedCornerShape(24.dp)), contentAlignment = Alignment.Center) {
                Icon(painterResource(icon), null, Modifier.size(32.dp), tint = ink.onAccentContainer)
            }
            Text(stringResource(title), style = MaterialTheme.typography.titleLarge, color = ink.onSurface,
                textAlign = TextAlign.Center, modifier = Modifier.semantics { heading() })
            Text(stringResource(body), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted,
                textAlign = TextAlign.Center, modifier = Modifier.widthIn(max = 420.dp))
            FlowRow(Modifier.padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
                verticalArrangement = Arrangement.spacedBy(8.dp)) { actions() }
        }
    }
}
