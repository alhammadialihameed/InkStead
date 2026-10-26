// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.window.core.layout.WindowSizeClass
import org.inkstead.app.R

/** Places in the tablet sidebar, in the order of design/app-frame.md. */
enum class SidebarDestination(@StringRes val label: Int, @DrawableRes val icon: Int) {
    Search(R.string.search, R.drawable.ic_search),
    Recent(R.string.recent, R.drawable.ic_recent),
    Pinned(R.string.pinned, R.drawable.ic_pin),
    AllNotes(R.string.all_notes, R.drawable.ic_note),
    Tags(R.string.tags, R.drawable.ic_tag),
    VoiceNotes(R.string.voice_notes, R.drawable.ic_mic),
    Study(R.string.study, R.drawable.ic_study),
    Tasks(R.string.tasks, R.drawable.ic_tasks),
    Trash(R.string.trash, R.drawable.ic_trash),
}

/** Tabs in the phone bottom bar. */
enum class PhoneTab(@StringRes val label: Int, @DrawableRes val icon: Int) {
    Today(R.string.today, R.drawable.ic_today),
    Notes(R.string.notes, R.drawable.ic_note),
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
