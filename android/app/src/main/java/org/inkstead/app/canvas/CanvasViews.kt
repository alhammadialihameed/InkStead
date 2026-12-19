// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.encryption.CoverableAndroidView
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.CanvasColors
import org.inkstead.app.editor.InkSurfaceView
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.ViewTransform
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton

/**
 * The whiteboard minimap (PAG-13 step 4): everything on the board and the part on screen. A tap
 * or drag moves the view there. It sits at the bottom end corner, so bottom left in Arabic.
 */
@Composable
fun Minimap(canvas: CanvasController, transform: ViewTransform, viewW: Float, viewH: Float, onCentre: (Float, Float) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val scene = canvas.editor.scene
    val content = scene.contentBounds() ?: InkRect(0f, 0f, 1f, 1f)
    val view = transform.toPageRect(0f, 0f, viewW, viewH)
    val label = stringResource(R.string.cv_minimap)
    val density = LocalDensity.current
    val wPx = with(density) { 160.dp.toPx() }
    val hPx = with(density) { 110.dp.toPx() }
    val geo = MinimapGeometry(content, view, wPx, hPx)
    val geoState = rememberUpdatedState(geo)
    CvCard(modifier = modifier.testTag("minimap"), radius = 12.dp) {
        Canvas(
            Modifier
                .size(160.dp, 110.dp)
                .semantics { contentDescription = label }
                .pointerInput(Unit) {
                    detectTapGestures { p -> geoState.value.toWorld(p.x, p.y).let { (x, y) -> onCentre(x, y) } }
                }
                .pointerInput(Unit) {
                    detectDragGestures { change, _ -> geoState.value.toWorld(change.position.x, change.position.y).let { (x, y) -> onCentre(x, y) } }
                },
        ) {
            for (s in scene.strokes()) {
                val (x, y) = geo.toMap(s.bbox.x, s.bbox.y)
                drawRect(ink.onSurfaceMuted, Offset(x, y), Size(maxOf(1f, s.bbox.width * geo.scale), maxOf(1f, s.bbox.height * geo.scale)), alpha = 0.6f)
            }
            for (o in scene.objects()) {
                val (x, y) = geo.toMap(o.x, o.y)
                drawRect(ink.accent, Offset(x, y), Size(maxOf(1f, o.w * geo.scale), maxOf(1f, o.h * geo.scale)), alpha = 0.4f)
            }
            val v = geo.viewRect
            drawRect(ink.accent, Offset(v.x, v.y), Size(v.width, v.height), style = Stroke(width = 1.5.dp.toPx()))
        }
    }
}

/**
 * The zoom window (PEN-26): a magnified strip of the page to write in at a comfortable size. It
 * is a second ink surface on the same page with a fixed transform; the main view shows where the
 * strip is. It moves along as the pen reaches its end, and to the next line after the last step.
 */
@Composable
fun ZoomWindowPane(
    canvas: CanvasController,
    zoom: ZoomWindow,
    colors: CanvasColors,
    settings: InkSurfaceView.InputSettings,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val latest = rememberUpdatedState(zoom)
    Column(modifier.fillMaxWidth().testTag("zoomWindow")) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = Spacing.s2)) {
            Text(stringResource(R.string.cv_zoom_window), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted, modifier = Modifier.weight(1f))
            InkButton(stringResource(R.string.cv_zoom_next), { canvas.setZoomWindow(latest.value.advance()) }, style = InkButtonStyle.Quiet)
            InkButton(stringResource(R.string.cv_zoom_new_line), { canvas.setZoomWindow(latest.value.newLine()) }, style = InkButtonStyle.Quiet)
            InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.close), onClose)
        }
        Box(Modifier.fillMaxWidth().height(220.dp)) {
            val einkMode = org.inkstead.app.design.LocalEink.current
            CoverableAndroidView(
                factory = { ctx ->
                    InkSurfaceView(ctx, settings).apply {
                        bind(canvas.editor)
                        bindCanvas(canvas)
                        fixedTransform = { latest.value.transform(width.toFloat().coerceAtLeast(1f), height.toFloat().coerceAtLeast(1f)) }
                        onPenNearEnd = { x ->
                            val z = latest.value
                            if (canvas.state.prefs.zoomAutoAdvance && z.nearEnd(x)) canvas.setZoomWindow(z.advance())
                        }
                    }
                },
                update = { v ->
                    v.setColors(colors)
                    v.eInk = einkMode
                    v.refresh()
                },
                onRelease = { v ->
                    v.bindCanvas(null)
                    v.bind(null)
                },
                modifier = Modifier.fillMaxSize(),
            )
        }
    }
}

/** The zoom window's frame on the main page, as a guide (PEN-26). */
fun zoomFrameGuide(z: ZoomWindow, accent: Int): Overlay {
    val f = z.frame
    return Overlay(
        listOf(
            OverlayItem.Line(
                floatArrayOf(f.x, f.y, f.right, f.y, f.right, f.bottom, f.x, f.bottom),
                accent,
                widthPx = 2f,
                closed = true,
                fillArgb = (accent and 0xFFFFFF) or 0x14000000,
            ),
        ),
    )
}
