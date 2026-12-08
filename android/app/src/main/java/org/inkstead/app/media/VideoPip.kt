// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.media

import android.app.Activity
import android.app.AppOpsManager
import android.app.PictureInPictureParams
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Rect
import android.os.Build
import android.os.Process
import android.util.Rational
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlin.math.roundToInt

/**
 * Capability and state of Android Picture in Picture for video playback (Flow 13, `13:pip`,
 * `13:pip-window`, `13:pip-unsupported`).
 */
enum class VideoPipAvailability {
    Available,
    UnsupportedDevice,
    DisabledInSettings,
}

/** Result of requesting Picture in Picture mode. */
sealed class VideoPipResult {
    data object Entered : VideoPipResult()
    data class Unavailable(val reason: VideoPipAvailability) : VideoPipResult()
    data class Failed(val message: String) : VideoPipResult()
}

/**
 * Abstracts Android platform PiP checks and entry so the state machine can be unit-tested on JVM.
 */
interface VideoPipPlatform {
    fun availability(): VideoPipAvailability
    fun enterPip(aspectWidth: Int, aspectHeight: Int, sourceHint: Rect? = null): Boolean
}

/** Real Android implementation backed by [PackageManager.FEATURE_PICTURE_IN_PICTURE] and [PictureInPictureParams]. */
class AndroidVideoPipPlatform(private val activity: Activity) : VideoPipPlatform {
    override fun availability(): VideoPipAvailability {
        if (!activity.packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)) {
            return VideoPipAvailability.UnsupportedDevice
        }
        val appOps = activity.getSystemService(Context.APP_OPS_SERVICE) as? AppOpsManager
        if (appOps != null) {
            val mode = runCatching {
                @Suppress("DEPRECATION")
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    appOps.unsafeCheckOpNoThrow(
                        AppOpsManager.OPSTR_PICTURE_IN_PICTURE,
                        Process.myUid(),
                        activity.packageName,
                    )
                } else {
                    appOps.checkOpNoThrow(
                        AppOpsManager.OPSTR_PICTURE_IN_PICTURE,
                        Process.myUid(),
                        activity.packageName,
                    )
                }
            }.getOrDefault(AppOpsManager.MODE_ALLOWED)
            if (mode == AppOpsManager.MODE_IGNORED || mode == AppOpsManager.MODE_ERRORED) {
                return VideoPipAvailability.DisabledInSettings
            }
        }
        return VideoPipAvailability.Available
    }

    override fun enterPip(aspectWidth: Int, aspectHeight: Int, sourceHint: Rect?): Boolean {
        val (w, h) = VideoPipController.clampAspectRatio(aspectWidth, aspectHeight)
        val builder = PictureInPictureParams.Builder()
            .setAspectRatio(Rational(w, h))
        if (sourceHint != null && !sourceHint.isEmpty) {
            builder.setSourceRectHint(sourceHint)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setSeamlessResizeEnabled(true)
        }
        return runCatching { activity.enterPictureInPictureMode(builder.build()) }.getOrDefault(false)
    }
}

/**
 * Coordinates Picture in Picture transitions for video playback over notes.
 */
class VideoPipController(private val platform: VideoPipPlatform) {
    var inPipMode by mutableStateOf(false)
        private set
    var lastUnavailableReason by mutableStateOf<VideoPipAvailability?>(null)
        private set

    fun availability(): VideoPipAvailability = platform.availability()

    fun onPipModeChanged(isInPictureInPictureMode: Boolean) {
        inPipMode = isInPictureInPictureMode
    }

    /**
     * Attempts to enter Picture in Picture for a video of size [width] x [height].
     * Returns [VideoPipResult.Unavailable] when the device does not support PiP or it is disabled.
     */
    fun requestPip(width: Int, height: Int, sourceHint: Rect? = null): VideoPipResult {
        val avail = platform.availability()
        if (avail != VideoPipAvailability.Available) {
            lastUnavailableReason = avail
            return VideoPipResult.Unavailable(avail)
        }
        lastUnavailableReason = null
        val (clampedW, clampedH) = clampAspectRatio(width, height)
        val entered = runCatching { platform.enterPip(clampedW, clampedH, sourceHint) }.getOrElse { err ->
            return VideoPipResult.Failed(err.message ?: err.javaClass.simpleName)
        }
        return if (entered) {
            inPipMode = true
            VideoPipResult.Entered
        } else {
            VideoPipResult.Failed("enterPictureInPictureMode returned false")
        }
    }

    companion object {
        /** Android enforces aspect ratio between 1:2.39 and 2.39:1 for PictureInPictureParams. */
        private const val MIN_RATIO = 1f / 2.39f
        private const val MAX_RATIO = 2.39f

        fun clampAspectRatio(width: Int, height: Int): Pair<Int, Int> {
            val w = width.coerceAtLeast(1)
            val h = height.coerceAtLeast(1)
            val ratio = w.toFloat() / h.toFloat()
            return when {
                ratio < MIN_RATIO -> 100 to 239
                ratio > MAX_RATIO -> 239 to 100
                else -> {
                    // Normalize to reasonable integers for Rational.
                    val scaledW = (ratio * 1000f).roundToInt().coerceIn(419, 2390)
                    scaledW to 1000
                }
            }
        }
    }
}

/** Provides the activity's [VideoPipController] to composables like [org.inkstead.app.editor.VideoOverlay]. */
val LocalVideoPip = compositionLocalOf<VideoPipController?> { null }
