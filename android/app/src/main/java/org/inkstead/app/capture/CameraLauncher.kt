// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.Manifest
import android.content.pm.PackageManager
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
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
fun rememberTakePicture(onDenied: () -> Unit, onResult: (Boolean) -> Unit): (Uri) -> Unit {
    val context = LocalContext.current
    var pending by rememberSaveable { mutableStateOf<String?>(null) }
    val take = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok -> onResult(ok) }
    fun launch(uri: Uri) {
        runCatching { take.launch(uri) }.onFailure { onDenied() }
    }
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        val uri = pending?.let(Uri::parse)
        pending = null
        if (granted && uri != null) launch(uri) else onDenied()
    }
    return { uri ->
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
            launch(uri)
        } else {
            pending = uri.toString()
            ask.launch(Manifest.permission.CAMERA)
        }
    }
}
