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

    /**
     * The places outside the first Lumen release (study, voice, graph and the rest). With the Lumen shell on they are
     * hidden from testers; a debug build can show them again from Settings › Developer.
     */
    ExtraPlaces("lumen.extraPlaces"),
}

/**
 * The Lumen flags of this device (AppSettings.lumen): local and never synced, all off by default. A debug build started
 * with the `lumen.all` launch extra turns every one but the extra places on for that run without storing it, and
 * `lumen.on` (such as `shell,today`) only the areas it names; a release build reads no launch extra (DebugExtras).
 */
@Stable
class LumenFlags(
    private val read: (String) -> String?,
    private val write: (String, String?) -> Unit,
    private val debugBuild: Boolean = BuildConfig.DEBUG,
) {
    private val stored = LumenArea.entries.associateWith { mutableStateOf(read(it.key) == "true") }

    /**
     * Whether [area] shows its Lumen design. `lumen.all` turns on every area but [LumenArea.ExtraPlaces]: checking
     * the Lumen work as a whole means checking it as testers get it, without the places outside the first release.
     * Those come back only by their own switch (Settings › Developer) or by name in `lumen.on`.
     */
    fun isOn(area: LumenArea): Boolean =
        (debugBuild && ((allForThisRun && area in ALL_FOR_THIS_RUN) || area in onForThisRun)) || stored.getValue(area).value

    /** Whether `lumen.all` is on for this run, in a debug build (Settings › Developer says so). */
    val allOnForThisRun: Boolean get() = debugBuild && allForThisRun

    /** Turns [area] on or off on this device; off removes the setting. */
    fun set(area: LumenArea, on: Boolean) {
        stored.getValue(area).value = on
        write(area.key, if (on) "true" else null)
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

    /**
     * Whether the places outside the first Lumen release show: always without the Lumen shell, as today; with it,
     * only in a debug build that has [LumenArea.ExtraPlaces] on.
     */
    val showsExtraPlaces: Boolean get() = !shell || (debugBuild && isOn(LumenArea.ExtraPlaces))

    companion object {
        /** The areas `lumen.all` turns on: all but the extra places. */
        val ALL_FOR_THIS_RUN: Set<LumenArea> = LumenArea.entries.toSet() - LumenArea.ExtraPlaces

        /**
         * Set by MainActivity from the `lumen.all` launch extra of a debug build (DebugExtras answers false in a
         * release build, and [isOn] checks the build again). Not stored: the next plain start has the stored flags.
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
