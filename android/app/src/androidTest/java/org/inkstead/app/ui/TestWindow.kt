// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.test.platform.app.InstrumentationRegistry
import androidx.window.core.layout.WindowSizeClass

/**
 * The window the tests run in, read from the device: the same suite runs on the phone, the tablet and the
 * foldable (folded and unfolded), and each test lays the app out as a person there would see it.
 */
internal object TestWindow {
    private val config get() = InstrumentationRegistry.getInstrumentation().targetContext.resources.configuration

    val widthDp: Int get() = config.screenWidthDp
    val heightDp: Int get() = config.screenHeightDp

    /** The layout the app picks for this window (sidebar from 840 dp, the bottom bar below). */
    val layout: AppLayout get() = AppLayout.from(WindowSizeClass(widthDp, heightDp))

    /** Under 600 dp the editors take their phone layout (title bar items in More, the phone tray). */
    val compact: Boolean get() = widthDp < 600

    override fun toString() = "${widthDp}×$heightDp dp, $layout"
}
