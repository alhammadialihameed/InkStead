// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.inkblock

import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.encryption.CoverableAndroidView
import org.inkstead.app.R
import org.inkstead.app.canvas.CanvasBridge
import org.inkstead.app.canvas.CanvasController
import org.inkstead.app.canvas.CanvasPrefsStore
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.CanvasColors
import org.inkstead.app.editor.InkSurfaceView
import org.inkstead.app.editor.PenPrefs
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.ViewTransform

/**
 * A handwriting block inside a Markdown note (MD-18). The block is a full-width canvas: the pen
 * draws, fingers scroll the note around it. It grows when you write near its bottom edge, the
 * handle under it resizes it, and the page (with its `.svg`) is saved one second after the last
 * stroke. [width] is the block's width in pt; it is drawn scaled to the column.
 *
 * The parameters are fixed by the contract with the Markdown side (PARALLEL-RULES).
 */
@Composable
fun InkBlockEditor(
    library: InkLibraryHandle,
    notePath: String,
    svgPath: String,
    inkjPath: String,
    width: Float,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val canvasLib = remember(library) { CanvasBridge.support.library(library) }
    val session = remember(inkjPath, canvasLib) {
        canvasLib?.let { lib -> runCatching { InkBlockSession.open(library, lib, inkjPath, notePath, CanvasPrefsStore(context).load()) }.getOrNull() }
    }
    if (session == null) {
        // No canvas, or the file cannot be read: the Markdown side shows the SVG instead.
        Text(svgPath, modifier = modifier)
        return
    }
    DisposableEffect(session) { onDispose { session.close() } }
    val page = session.controller.state.currentPage
    var heightPt by remember(session) { mutableStateOf(page.height.takeIf { it > 0f } ?: InkBlockSizing.DEFAULT_HEIGHT) }
    val blockWidth = page.width.takeIf { it > 0f } ?: width
    val penSettings = remember(context) { PenPrefs(context) {} }
    val colors = CanvasColors(
        desk = ink.surface.toArgb(),
        page = ink.page.toArgb(),
        pageEdge = ink.outline.toArgb(),
        templateLine = ink.templateLine.toArgb(),
        lasso = ink.lasso.toArgb(),
        accent = ink.accent.toArgb(),
        handleFill = ink.surfaceRaised.toArgb(),
    )
    val label = stringResource(R.string.cv_inkblock_label)

    // Growth after each stroke (MD-18): the block gets taller when ink reaches its bottom.
    val heightNow by rememberUpdatedState(heightPt)
    DisposableEffect(session) {
        val l: () -> Unit = {
            val bottom = session.controller.scene.contentBounds()?.bottom ?: 0f
            val grown = InkBlockSizing.afterStroke(heightNow, bottom)
            if (grown != heightNow) {
                heightPt = grown
                session.resize(blockWidth, grown)
            }
        }
        session.controller.addSceneListener(l)
        onDispose { session.controller.removeSceneListener(l) }
    }

    BoxWithConstraints(modifier.fillMaxWidth().testTag("inkBlockEditor").semantics { contentDescription = label }) {
        val density = LocalDensity.current
        val columnPx = with(density) { maxWidth.toPx() }
        val scale = columnPx / blockWidth
        val heightDp = with(density) { (heightPt * scale).toDp() }
        Column {
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(heightDp)
                    .clip(RoundedCornerShape(8.dp)),
            ) {
                val einkMode = org.inkstead.app.design.LocalEink.current
                CoverableAndroidView(
                    factory = { ctx ->
                        InkSurfaceView(ctx, penSettings).apply {
                            bind(session.controller)
                            bindCanvas(session.canvas)
                            passFingers = true
                            // this.width: the view's pixels. A bare `width` is this function's parameter (the
                            // column in dp), which drew the block at half size on a 2x screen.
                            fixedTransform = { ViewTransform(this.width / blockWidth, 0f, 0f) }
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
            // The resize handle: never cuts off ink.
            val handleLabel = stringResource(R.string.cv_inkblock_resize)
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(20.dp)
                    .semantics { contentDescription = handleLabel }
                    .pointerInput(scale) {
                        detectVerticalDragGestures(
                            onDragEnd = { session.resize(blockWidth, heightNow) },
                        ) { _, dy ->
                            val bottom = session.controller.scene.contentBounds()?.bottom ?: 0f
                            heightPt = InkBlockSizing.resized(heightNow, dy / scale, bottom)
                        }
                    },
            ) {
                Box(Modifier.size(width = 40.dp, height = 4.dp).clip(RoundedCornerShape(2.dp)).background(ink.outlineStrong))
            }
        }
    }
}

/** The open block: its page, an editor on it and the canvas tools. Closed with the composable. */
internal class InkBlockSession(
    val controller: EditorController,
    val canvas: CanvasController,
    private val lib: org.inkstead.app.ink.CanvasLibrary,
    private val inkjPath: String,
    private val saver: org.inkstead.app.ink.ExecutorSaveScheduler,
) {
    fun resize(width: Float, height: Float) {
        runCatching { lib.setInkBlockSize(inkjPath, width, height) }
        controller.reloadPage()
    }

    fun close() {
        controller.saveAll()
        saver.shutdown()
    }

    companion object {
        private fun mainExecutor(): java.util.concurrent.Executor {
            val handler = android.os.Handler(android.os.Looper.getMainLooper())
            return java.util.concurrent.Executor { handler.post(it) }
        }

        fun open(library: InkLibraryHandle, lib: org.inkstead.app.ink.CanvasLibrary, inkjPath: String, notePath: String, prefs: org.inkstead.app.canvas.CanvasPrefs): InkBlockSession {
            val page = lib.openInkBlock(inkjPath)
            val saver = org.inkstead.app.ink.ExecutorSaveScheduler()
            val controller = EditorController(
                CoreBridge.core, library, InkBlockNotebook(page, inkjPath, notePath), saver,
                mainExecutor(), saveDelayMs = InkBlockSizing.SAVE_DELAY_MS, canvas = CanvasBridge.support,
            )
            val canvas = CanvasController(controller, prefs)
            return InkBlockSession(controller, canvas, lib, inkjPath, saver)
        }
    }
}
