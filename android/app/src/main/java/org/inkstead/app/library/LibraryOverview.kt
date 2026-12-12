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

data class DailyPreview(
    val path: String?,
    val locked: Boolean,
    val excerpt: String,
    val tasks: Int,
    val events: Int,
    val agenda: List<String>,
) {
    val canCreate get() = !locked && path == null
}

interface LibraryOverview {
    fun dayPreview(date: String): org.inkstead.app.library.DailyPreview = error("Library overview unavailable")

    fun baseSources(): org.inkstead.app.library.DatabaseList = error("Library overview unavailable")

    fun removeTagEverywhere(tag: String, subtree: Boolean, preview: Boolean): org.inkstead.app.library.TagChanges = error("Library overview unavailable")

}
