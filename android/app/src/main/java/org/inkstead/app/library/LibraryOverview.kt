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

data class DatabaseList(val sources: List<DatabaseSource>, val locked: Int, val unreadable: Int) {
    val hasSkipped get() = locked > 0 || unreadable > 0
}

data class DatabaseSource(val source: String, val views: List<String>) {
    // Core appends a numeric block index only to embedded sources. Paths can contain '#'.
    val path get() = if (source.endsWith(".base", true)) source else source.substringBeforeLast('#')
}

interface LibraryOverview {
    fun baseSources(): org.inkstead.app.library.DatabaseList = error("Library overview unavailable")

    fun removeTagEverywhere(tag: String, subtree: Boolean, preview: Boolean): org.inkstead.app.library.TagChanges = error("Library overview unavailable")

}
