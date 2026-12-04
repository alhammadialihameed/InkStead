// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.Manifest
import android.content.pm.PackageManager
import android.net.Uri
import androidx.activity.compose.LocalActivityResultRegistryOwner
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContract
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat

/**
 * Takes a photo with the camera app into [Uri]. The app declares the camera permission (for
 * joining a device by QR code), and then Android refuses `IMAGE_CAPTURE` until it is granted:
 * this asks for it first. [onDenied] runs when the person says no or no camera app answers. The Uri waiting for the
 * permission is kept in saved state, so an activity that is made again meanwhile still has it.
 */
@Composable
fun rememberTakePicture(
    onDenied: () -> Unit,
    notebookKey: String? = null,
    pendingOutput: () -> Uri? = { null },
    onResult: (Boolean) -> Unit,
): (Uri) -> Unit {
    val context = LocalContext.current
    var pending by rememberSaveable { mutableStateOf<String?>(null) }
    val take = rememberCameraLauncher(remember { ActivityResultContracts.TakePicture() }, notebookKey, onResult)
    fun launch(uri: Uri) {
        runCatching { take(uri) }.onFailure { onDenied() }
    }
    val ask = rememberCameraLauncher(remember { ActivityResultContracts.RequestPermission() }, notebookKey?.let { "$it:permission" }) { granted ->
        val uri = pending?.let(Uri::parse) ?: pendingOutput()
        pending = null
        if (granted && uri != null) launch(uri) else onDenied()
    }
    return { uri ->
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
            launch(uri)
        } else {
            pending = uri.toString()
            ask(Manifest.permission.CAMERA)
        }
    }
}

/** An editor can come back under a different saved workspace page key after a resize. */
@Composable
private fun <I, O> rememberCameraLauncher(
    contract: ActivityResultContract<I, O>,
    key: String?,
    onResult: (O) -> Unit,
): (I) -> Unit {
    if (key == null) {
        val launcher = rememberLauncherForActivityResult(contract, onResult)
        return { input -> launcher.launch(input) }
    }
    val registry = checkNotNull(LocalActivityResultRegistryOwner.current).activityResultRegistry
    val currentResult by rememberUpdatedState(onResult)
    val holder = remember(registry, key) { CameraLauncherHolder<I>() }
    DisposableEffect(registry, key, contract) {
        val launcher = registry.register(key, contract) { currentResult(it) }
        holder.launcher = launcher
        onDispose {
            holder.launcher = null
            launcher.unregister()
        }
    }
    return { input -> checkNotNull(holder.launcher).launch(input) }
}

private class CameraLauncherHolder<I> {
    var launcher: ActivityResultLauncher<I>? = null
}
