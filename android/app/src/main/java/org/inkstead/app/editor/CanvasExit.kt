// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import org.inkstead.app.ui.TouchGate

/**
 * Closing a screen that draws on an [InkSurfaceView] (C6, C5).
 *
 * The canvas is a SurfaceView: the window has a hole where the surface shows through. When the
 * screen went away at once, the surface was destroyed while the window still showed the old
 * frame with its hole, for as long as building the library took (1 to 3 seconds on a slow
 * device): a black page. Now closing takes two steps. First the canvas is covered by a picture
 * of the page as it was, drawn in the window itself; a couple of frames later, when that cover
 * is on screen, the screen really closes. The surface then goes away under the cover.
 *
 * Touches that start in between wait for the library ([TouchGate]), so a tap right after Back
 * opens what was tapped instead of landing on the closing canvas.
 */
@Stable
class CanvasExit {
    /** The canvas, set by the screen; its picture becomes the cover. */
    var view: InkSurfaceView? = null

    var closing by mutableStateOf(false)
        private set

    var cover by mutableStateOf<ImageBitmap?>(null)
        private set

    /** Starts closing. Calling it again while closing does nothing. */
    fun close() {
        if (closing) return
        TouchGate.hold()
        cover = view?.snapshot()?.asImageBitmap()
        closing = true
    }
}

/** A [CanvasExit] that calls [onBack] once the cover is on screen. */
@Composable
fun rememberCanvasExit(onBack: () -> Unit): CanvasExit {
    val exit = remember { CanvasExit() }
    val back by rememberUpdatedState(onBack)
    LaunchedEffect(exit.closing) {
        if (!exit.closing) return@LaunchedEffect
        // The first frame draws the cover; by the second it has been shown.
        withFrameNanos { }
        withFrameNanos { }
        back()
    }
    return exit
}

/** The cover over the canvas while [exit] closes; place it above the AndroidView in the same box. */
@Composable
fun CanvasExitCover(exit: CanvasExit, desk: Color) {
    if (!exit.closing) return
    val picture = exit.cover
    if (picture != null) {
        Image(picture, contentDescription = null, contentScale = ContentScale.FillBounds, modifier = Modifier.fillMaxSize().testTag("canvasCover"))
    } else {
        Box(Modifier.fillMaxSize().background(desk).testTag("canvasCover"))
    }
}
