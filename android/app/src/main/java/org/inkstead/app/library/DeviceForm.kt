// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import org.inkstead.app.R

/**
 * What this device is, for the words that name it ("On this phone", "Only this tablet so far"): a Chromebook or a
 * desktop window is a computer, else the shorter side of the screen decides ([AddDeviceWay.form]).
 */
@Composable
fun deviceForm(): AddDeviceWay.Form {
    val context = LocalContext.current
    val computer = remember(context) {
        val pm = context.packageManager
        pm.hasSystemFeature("android.hardware.type.pc") || pm.hasSystemFeature("org.chromium.arc.device_management")
    }
    return AddDeviceWay.form(LocalConfiguration.current.smallestScreenWidthDp, computer)
}

/** Where a library kept on the device itself lives: "On this phone", "On this tablet" or "On this computer". */
@Composable
fun onThisDevice(): String = stringResource(
    when (deviceForm()) {
        AddDeviceWay.Form.Phone -> R.string.lib_start_place_phone
        AddDeviceWay.Form.Tablet -> R.string.lib_start_place_tablet
        AddDeviceWay.Form.Computer -> R.string.lib_start_place_computer
    },
)
