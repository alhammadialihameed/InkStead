// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.window.core.layout.WindowSizeClass
import org.inkstead.app.R

/** Tabs in the phone bottom bar. */
enum class PhoneTab(@StringRes val label: Int, @DrawableRes val icon: Int) {
    // Notes first, Today second (Ali 2026-11-26, as on the iPhone).
    Notes(R.string.notes, R.drawable.ic_note),
    Today(R.string.today, R.drawable.ic_today),
    Study(R.string.study, R.drawable.ic_study),
    Tasks(R.string.tasks, R.drawable.ic_tasks),
    Voice(R.string.voice, R.drawable.ic_mic),
}

/** How the app frame is laid out. */
enum class AppLayout {
    /** Permanent sidebar, for expanded widths (840dp and wider). */
    Sidebar,

    /** Bottom navigation bar, for compact and medium widths. */
    BottomBar,
    ;

    companion object {
        fun from(windowSizeClass: WindowSizeClass): AppLayout =
            if (windowSizeClass.isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_EXPANDED_LOWER_BOUND)) {
                Sidebar
            } else {
                BottomBar
            }
    }
}
