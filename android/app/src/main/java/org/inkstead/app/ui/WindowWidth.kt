// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * The width classes every screen lays itself out by (M9, design/phone.md): below 600dp a phone,
 * 600 to 840 a small tablet or a phone on its side, 840 and wider a tablet. The same bounds as
 * Material's window size classes and HarmonyOS's sm, md and lg breakpoints. Screens take the
 * width they are given (a pane of the workspace is narrower than the window).
 */
enum class WidthClass {
    Compact,
    Medium,
    Expanded,
    ;

    /** Phones: one pane, panels as full-width sheets, the floating tray. */
    val isCompact: Boolean get() = this == Compact

    /** Side panels (pages, outline, info) sit next to the page instead of over it. */
    val hasSidePanels: Boolean get() = this != Compact

    companion object {
        val MEDIUM_MIN: Dp = 600.dp
        val EXPANDED_MIN: Dp = 840.dp

        fun of(width: Dp): WidthClass = when {
            width < MEDIUM_MIN -> Compact
            width < EXPANDED_MIN -> Medium
            else -> Expanded
        }
    }
}

/**
 * The width class of this window (Phase 5, M3 sizes): from Material's window size class, so split screen and freeform
 * windows count, not the display. For a choice the whole window makes (a sheet or a dialog, the phone's More sheet);
 * layout inside a pane measures the width it is given instead.
 */
@androidx.compose.runtime.Composable
fun currentWidthClass(): WidthClass {
    val size = androidx.compose.material3.adaptive.currentWindowAdaptiveInfo().windowSizeClass
    return when {
        size.isWidthAtLeastBreakpoint(androidx.window.core.layout.WindowSizeClass.WIDTH_DP_EXPANDED_LOWER_BOUND) -> WidthClass.Expanded
        size.isWidthAtLeastBreakpoint(androidx.window.core.layout.WindowSizeClass.WIDTH_DP_MEDIUM_LOWER_BOUND) -> WidthClass.Medium
        else -> WidthClass.Compact
    }
}

/** The rules a phone's editors follow (M9), kept here so the tests can check them. */
object PhoneLayout {
    /** The floating tray shows at most this many tools on a phone; More tools is always there. */
    const val MAX_TOOLS = 7
}
