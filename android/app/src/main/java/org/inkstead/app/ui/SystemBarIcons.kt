// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.view.Window
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.LocalView
import androidx.core.view.WindowCompat
import org.inkstead.app.design.LocalInkColors

/**
 * Gives the system bars of [window] icons that show on the app's own surface. enableEdgeToEdge only
 * looks at the system's dark mode, and e-ink mode or a chosen theme can differ from it.
 */
@Composable
internal fun SystemBarIcons(window: Window?) {
    val view = LocalView.current
    val light = LocalInkColors.current.surface.luminance() > 0.5f
    SideEffect {
        window?.let {
            WindowCompat.getInsetsController(it, view).apply {
                isAppearanceLightStatusBars = light
                isAppearanceLightNavigationBars = light
            }
        }
    }
}
