// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.Manifest
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.canvas.CanvasImages
import java.io.File

internal val LocalActivityPhotoCapture = staticCompositionLocalOf<ActivityPhotoCapture?> { null }

internal class ActivityPhotoCapture(
    val result: State<PendingPhotos.Photo?>,
    val take: (library: String, target: String, into: String?, onError: () -> Unit) -> Unit,
    val consume: (PendingPhotos.Photo) -> Unit,
)

/**
 * The activity owns the camera result even when a resize drops the editor that launched it. Its request survives
 * recreation. Settlement runs independently of the activity, and only the intended editor can take the result.
 */
@Composable
internal fun rememberActivityPhotoCapture(): ActivityPhotoCapture {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val main = remember { Handler(Looper.getMainLooper()) }
    var request by rememberSaveable { mutableStateOf<String?>(null) }
    var starting by remember { mutableStateOf(false) }
    val result = remember { mutableStateOf<PendingPhotos.Photo?>(null) }
    var onError: (() -> Unit)? by remember { mutableStateOf<(() -> Unit)?>(null) }

    fun finish(denied: Boolean = false) {
        val error = onError
        onError = null
        val photo = PendingPhotos.decode(request)
        request = null
        if (photo != null) {
            PendingPhotos.finishCamera(context, photo) { kept -> main.post { result.value = kept } }
        }
        if (denied) error?.invoke()
    }

    val take = rememberLauncherForActivityResult(remember { ActivityResultContracts.TakePicture() }) { finish() }
    fun launch() {
        val photo = PendingPhotos.decode(request) ?: return
        runCatching {
            val uri = FileProvider.getUriForFile(context, context.packageName + ".files", File(photo.file))
            take.launch(uri)
        }.onFailure { finish(denied = true) }
    }
    val ask = rememberLauncherForActivityResult(remember { ActivityResultContracts.RequestPermission() }) { granted ->
        if (granted) launch() else finish(denied = true)
    }

    return ActivityPhotoCapture(
        result,
        take = { library, target, into, reportError ->
            scope.launch {
                if (starting || request != null) return@launch
                starting = true
                try {
                    val photo = withContext(Dispatchers.IO) {
                        runCatching {
                            PendingPhotos.begin(context, CanvasImages.cameraFile(context), target, library, into)
                        }.getOrNull()
                    }
                    if (photo == null) {
                        reportError()
                        return@launch
                    }
                    onError = reportError
                    request = PendingPhotos.encode(photo)
                    if (ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
                        launch()
                    } else {
                        runCatching { ask.launch(Manifest.permission.CAMERA) }.onFailure { finish(denied = true) }
                    }
                } finally {
                    starting = false
                }
            }
        },
        consume = { photo -> if (result.value?.id == photo.id) result.value = null },
    )
}
