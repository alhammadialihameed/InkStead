// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.DeviceConfigurationOverride
import androidx.compose.ui.test.ForcedSize
import androidx.compose.ui.test.junit4.ComposeContentTestRule
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.InkTokens

/** The windows an element is checked in, on one device: a phone, a tablet, and a foldable's inner and outer screen. */
enum class Window(val size: DpSize) {
    PHONE(DpSize(412.dp, 915.dp)),
    TABLET(DpSize(1280.dp, 800.dp)),
    FOLDABLE_INNER(DpSize(673.dp, 841.dp)),
    FOLDABLE_OUTER(DpSize(360.dp, 748.dp)),
}

/** Shows the gallery entry [id] in [theme], in a window of [window]'s size. */
fun ComposeContentTestRule.showGallery(id: String, theme: InkTokens.Theme = InkTokens.Theme.LIGHT, window: Window = Window.PHONE) {
    setContent {
        DeviceConfigurationOverride(DeviceConfigurationOverride.ForcedSize(window.size)) { InkGallery(theme, only = id) }
    }
}

/**
 * Shows the gallery entry [id] and runs [check] in every theme and window (six themes, four windows): the content
 * is set once, and the theme and window change under it.
 */
fun ComposeContentTestRule.inEveryThemeAndWindow(id: String, check: (InkTokens.Theme, Window) -> Unit) {
    var shown by mutableStateOf(InkTokens.Theme.LIGHT to Window.PHONE)
    setContent {
        val (theme, window) = shown
        DeviceConfigurationOverride(DeviceConfigurationOverride.ForcedSize(window.size)) { InkGallery(theme, only = id) }
    }
    for (theme in InkTokens.Theme.entries) {
        for (window in Window.entries) {
            shown = theme to window
            waitForIdle()
            check(theme, window)
        }
    }
}
