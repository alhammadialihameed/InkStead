// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

// AUD-23: note views, Markdown files in `<Note>.views/` next to the note. The core gathers every
// source of the note, builds the prompt, keeps the source numbers and writes the file; the app
// shows tabs (Phase 4).
//
// Privacy: views are made on this device only, by the local model. The core refuses an external
// engine for views. Android has no system model: the app carries no Google code (PLT-03).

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
    /** The notebook pages the view was made from, with their versions (flow 14); empty for other notes. */
    val pageVersions: List<PageVersion> = emptyList(),
)

data class PageVersion(val pageId: String, val version: String)

/** A source of a note's views (flow 14, S5): a page, the note, a PDF, a recording, a picture or a saved web page. */
data class NoteSource(
    /** `note`, `pdf`, `page:<page id>`, `recording:<audio path>`, `picture:<picture path>` or `web:<file name>`. */
    val id: String,
    /** `note`, `page`, `pdf`, `recording`, `picture` or `web`. */
    val kind: String,
    val title: String,
    val path: String,
    val pageId: String? = null,
    val url: String? = null,
    val addedMs: Long = 0,
) {
    val isWeb: Boolean get() = kind == "web"
}

/** One number of a view's legend: "1 · Pendulum lab, p. 2". */
data class ViewSourceRef(val n: Int, val title: String, val path: String, val pageId: String? = null)

/**
 * A view's legend, numbered 1, 2, 3 by first use, and the numbers each line cites. [lines] is keyed by the line from 0 in
 * the view's text after its properties (the `# Name` heading is line 0).
 */
data class ViewSources(val legend: List<ViewSourceRef> = emptyList(), val lines: Map<Int, List<Int>> = emptyMap()) {
    fun ref(n: Int): ViewSourceRef? = legend.firstOrNull { it.n == n }
}

/** Where "Copy to notes" put a view on a notebook page; [newPage] when it went on a new page. */
data class ViewCopy(val pageId: String, val newPage: Boolean)

/** "Page 3 changed": [kind] is `added`, `changed` or `removed`; [pageNumber] from 1. */
data class ViewChange(val pageId: String, val pageNumber: Int, val kind: String)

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

    // Flow 14: sources, source numbers, Copy to notes, which pages changed.

    /** Blocking: every source of the note's views; a notebook gives one row per page. */
    fun noteSources(path: String): List<NoteSource>

    /**
     * Blocking, up to 30 s (it fetches the page): call it on Dispatchers.IO, and only right after the person typed or pasted
     * the address under "Add a web page" and tapped Add. Never on the app's own initiative. Fails with a message starting
     * `no-readable-part` or `network:`.
     */
    fun addWebSource(path: String, url: String): NoteSource

    /** Takes a `web:` source off the note's views; its file goes to the trash. */
    fun removeSource(path: String, id: String)
    fun viewSources(viewPath: String): ViewSources

    /** "Copy to notes": null for a Markdown note (appended, one undo step), else where it went on the notebook. */
    fun copyViewToNote(viewPath: String, targetPath: String, pageId: String?, part: String?): ViewCopy?
    fun viewChanges(viewPath: String): List<ViewChange>
}
