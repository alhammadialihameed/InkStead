// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

// AUD-23: note views, Markdown files in `<Note>.views/` next to the note. The core gathers every
// source of the note, builds the prompt, keeps the source numbers and writes the file; the app
// shows tabs (Phase 4).
//
// Privacy: views are made on this device only, by the local model or the system model (Gemini
// Nano). The core refuses an external engine for views.

data class ViewSpec(
    /** A built-in name (`overview`, `key-points`, …) or `custom`. */
    val view: String,
    /** The file and tab name. */
    val name: String,
    /** Empty for built-in views. */
    val instruction: String = "",
) {
    val isCustom: Boolean get() = view == "custom"
}

data class SavedView(
    val name: String,
    val path: String,
    val view: String,
    val made: String,
    val from: String,
    val engine: String,
    /** "Out of date · Update". */
    val outOfDate: Boolean,
)

data class ViewsSettings(
    val keepUpToDate: Boolean = true,
    /** Default views for new notes, by `view` name. */
    val defaults: List<String> = emptyList(),
)

interface AiViewsService {
    /** The built-in views, then the person's own: what "Add view" lists. */
    fun viewSpecs(): List<ViewSpec>
    fun saveCustomView(name: String, instruction: String): ViewSpec
    fun removeCustomView(name: String)

    /** Blocking: gathers the note's sources. Run the plan, then [saveView]. */
    fun prepareView(path: String, spec: ViewSpec): AiPlan

    /** Writes the last answer of [plan]; returns the view's path. */
    fun saveView(plan: AiPlan): String
    fun viewsOf(path: String): List<SavedView>
    /** Blocking: updates the note's out-of-date views when the core's rule allows. Returns how many. */
    fun updateStaleViews(path: String, quietMs: Long, charging: Boolean): Int
    val viewsSettings: ViewsSettings
    fun setViewsSettings(settings: ViewsSettings)
}
