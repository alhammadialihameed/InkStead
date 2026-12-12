// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

data class TagChanges(
    val matched: Int,
    val changed: List<String>,
    val locked: List<String>,
    val failed: List<String>,
) {
    val skipped get() = locked.size + failed.size
}

interface LibraryOverview {
    fun removeTagEverywhere(tag: String, subtree: Boolean, preview: Boolean): org.inkstead.app.library.TagChanges = error("Library overview unavailable")

}
