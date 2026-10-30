// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/**
 * Opens Settings from anywhere in the app, such as a sheet in the editor that has no
 * route to the app's own Settings. [InksteadApp] watches it and shows Settings.
 */
object SettingsRequests {
    var pending by mutableStateOf(false)
        private set

    fun open() {
        pending = true
    }

    fun consume() {
        pending = false
    }
}
