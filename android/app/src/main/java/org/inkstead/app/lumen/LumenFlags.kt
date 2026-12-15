// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen

import androidx.compose.runtime.Stable
import androidx.compose.runtime.mutableStateOf
import org.inkstead.app.BuildConfig

/**
 * The parts of the app that move to the Lumen design one pull request at a time. Each area turns on by itself, so a
 * half-done area never reaches testers; until the area's own work is in, its flag does nothing.
 */
enum class LumenArea(val key: String) {
    Shell("lumen.shell"),
    FirstRun("lumen.firstRun"),
    Library("lumen.library"),
    Today("lumen.today"),
    Search("lumen.search"),
    Markdown("lumen.markdown"),
    Settings("lumen.settings"),
    Notebook("lumen.notebook"),
    Pdf("lumen.pdf"),
    Share("lumen.share"),
    Sync("lumen.sync"),
    Tasks("lumen.tasks"),
    Study("lumen.study"),
    Import("lumen.import"),
    Voice("lumen.voice"),
    Whiteboard("lumen.whiteboard"),
    Scan("lumen.scan"),
    Knowledge("lumen.knowledge"),
    Extras("lumen.extras"),
    Math("lumen.math"),
    Ai("lumen.ai"),
    Slides("lumen.slides"),
    Epub("lumen.epub"),

    /** Show Study, Tasks, Voice and Tags in Lumen navigation. */
    ExtraPlaces("lumen.extraPlaces"),
}

/**
 * AppSettings starts every area on. Developer switches are session-local. A debug build started
 * with the `lumen.all` launch extra turns every area on for that run without storing it, and
 * `lumen.on` (such as `shell,today`) only the areas it names; a release build reads no launch extra (DebugExtras).
 */
@Stable
class LumenFlags(
    read: (String) -> String? = { null },
    private val write: (String, String?) -> Unit = { _, _ -> },
    private val debugBuild: Boolean = BuildConfig.DEBUG,
) {
    private val stored = LumenArea.entries.associateWith { mutableStateOf(read(it.key)?.let { v -> v == "true" } ?: DEFAULT_ON) }

    /** Launch overrides apply only to debug builds. AppSettings supplies no persistent overrides. */
    fun isOn(area: LumenArea): Boolean =
        (debugBuild && ((allForThisRun && area in ALL_FOR_THIS_RUN) || area in onForThisRun)) || stored.getValue(area).value

    /** Whether `lumen.all` is on for this run, in a debug build (Settings › Developer says so). */
    val allOnForThisRun: Boolean get() = debugBuild && allForThisRun

    /** Turns [area] on or off for this settings instance; the default removes the setting, so a later default applies again. */
    fun set(area: LumenArea, on: Boolean) {
        stored.getValue(area).value = on
        write(area.key, if (on == DEFAULT_ON) null else on.toString())
    }

    val shell: Boolean get() = isOn(LumenArea.Shell)
    val firstRun: Boolean get() = isOn(LumenArea.FirstRun)
    val library: Boolean get() = isOn(LumenArea.Library)
    val today: Boolean get() = isOn(LumenArea.Today)
    val search: Boolean get() = isOn(LumenArea.Search)
    val markdown: Boolean get() = isOn(LumenArea.Markdown)
    val settings: Boolean get() = isOn(LumenArea.Settings)
    val notebook: Boolean get() = isOn(LumenArea.Notebook)
    val pdf: Boolean get() = isOn(LumenArea.Pdf)
    val share: Boolean get() = isOn(LumenArea.Share)
    val sync: Boolean get() = isOn(LumenArea.Sync)
    val tasks: Boolean get() = isOn(LumenArea.Tasks)
    val study: Boolean get() = isOn(LumenArea.Study)
    val importer: Boolean get() = isOn(LumenArea.Import)
    val voice: Boolean get() = isOn(LumenArea.Voice)
    val whiteboard: Boolean get() = isOn(LumenArea.Whiteboard)
    val scan: Boolean get() = isOn(LumenArea.Scan)
    val knowledge: Boolean get() = isOn(LumenArea.Knowledge)
    val extrasEnabled: Boolean get() = isOn(LumenArea.Extras)
    val math: Boolean get() = isOn(LumenArea.Math)
    val ai: Boolean get() = isOn(LumenArea.Ai)
    val slides: Boolean get() = isOn(LumenArea.Slides)
    val epub: Boolean get() = isOn(LumenArea.Epub)

    /** Whether any area shows Lumen; with all off the app keeps the classic look everywhere. */
    val anyOn: Boolean get() = LumenArea.entries.any { it != LumenArea.ExtraPlaces && isOn(it) }

    /** Classic navigation always includes all destinations. */
    val showsExtraPlaces: Boolean get() = !shell || isOn(LumenArea.ExtraPlaces)

    companion object {
        /** Lumen and the extra places are on until a developer turns an area off for the session (Settings › Developer). */
        const val DEFAULT_ON = true

        /** The areas `lumen.all` turns on. */
        val ALL_FOR_THIS_RUN: Set<LumenArea> = LumenArea.entries.toSet()

        /**
         * Set by MainActivity from the `lumen.all` launch extra of a debug build (DebugExtras answers false in a
         * release build, and [isOn] checks the build again). Not stored: the next plain start uses the defaults.
         */
        @Volatile
        var allForThisRun: Boolean = false

        /**
         * The areas the `lumen.on` launch extra of a debug build named for this run (MainActivity), such as
         * `shell` alone to check the Lumen shell without the extra places. Not stored, and a release build never
         * fills it (DebugExtras); [isOn] checks the build again.
         */
        @Volatile
        var onForThisRun: Set<LumenArea> = emptySet()

        /** The areas in a `lumen.on` value: area keys with or without their prefix, split by commas; others are left out. */
        fun areasIn(value: String?): Set<LumenArea> =
            value.orEmpty().split(',').map { it.trim() }.filter { it.isNotEmpty() }
                .mapNotNull { name ->
                    LumenArea.entries.firstOrNull { it.key.equals(name, ignoreCase = true) || it.key.substringAfter('.').equals(name, ignoreCase = true) }
                }
                .toSet()
    }
}
