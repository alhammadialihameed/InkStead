// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.staticCompositionLocalOf
import org.inkstead.app.editor.InkRepository
import org.json.JSONObject

/**
 * The M6 settings. Most are synced settings (SYN-10) under `markdown.*`, `templates.*`, `daily.*`,
 * `tasks.*`, `todo.*`, `calendar.*`, `slides.*` and `quickCapture.*`, which the core reads too
 * (template folder, daily note format and so on). A local copy keeps them when sync is off and
 * before the library opens. Values are kept as plain strings here and as JSON in the settings
 * document.
 *
 * Settings that only make sense on this device (asked for exact alarms, reminders on this
 * device) stay local.
 */
class KnowledgeSettings(private val prefs: SharedPreferences?) {
    private val values = mutableStateMapOf<String, String>()

    /** Set by the app while a library is open: writes a synced setting (key, JSON value). */
    var syncWriter: ((String, String) -> Unit)? = null

    init {
        for ((key, default) in DEFAULTS) values[key] = prefs?.getString(key, null) ?: default
        for ((key, default) in LOCAL) values[key] = prefs?.getString(key, null) ?: default
    }

    operator fun get(key: String): String = values[key] ?: DEFAULTS[key] ?: LOCAL[key] ?: ""

    fun bool(key: String): Boolean = get(key) == "true"

    fun int(key: String): Int = get(key).toIntOrNull() ?: DEFAULTS[key]?.toIntOrNull() ?: 0

    fun set(key: String, value: String) {
        if (values[key] == value) return
        values[key] = value
        prefs?.edit()?.putString(key, value)?.apply()
        if (key in DEFAULTS) syncWriter?.invoke(key, toJson(key, value))
    }

    fun set(key: String, value: Boolean) = set(key, value.toString())

    /**
     * Settings › Markdown › Restore Markdown defaults (flow 8): every synced setting of the group
     * back to its default, except the folders' own default templates, which belong to the folders.
     */
    fun restoreDefaults() {
        for ((key, default) in DEFAULTS) {
            if (key != FOLDER_TEMPLATES) set(key, default)
        }
    }

    /** The default template of [folder] or the nearest folder above (MD-11 step 7); null if none. */
    fun folderTemplate(folder: String): String? = FolderTemplates.lookup(get(FOLDER_TEMPLATES), folder)

    /** Sets, or with null clears, the default template of exactly [folder]. */
    fun setFolderTemplate(folder: String, template: String?) = set(FOLDER_TEMPLATES, FolderTemplates.with(get(FOLDER_TEMPLATES), folder, template))

    /** Takes in the synced values (read through [read], key to JSON); unset keys are seeded from here. */
    fun applySynced(read: (String) -> String?) {
        for (key in DEFAULTS.keys) {
            val json = read(key)
            if (json == null) {
                syncWriter?.invoke(key, toJson(key, get(key)))
                continue
            }
            val value = fromJson(json) ?: continue
            values[key] = value
            prefs?.edit()?.putString(key, value)?.apply()
        }
    }

    /** Reads the synced values from the open library. Call off the main thread. */
    fun loadFrom(repository: InkRepository) {
        val synced = DEFAULTS.keys.associateWith { repository.setting(it) }
        applySynced { synced[it] }
    }

    private fun toJson(key: String, value: String): String = when {
        value == "true" || value == "false" -> value
        key in NUMBERS && value.toIntOrNull() != null -> value
        key in OBJECTS -> value.ifBlank { "{}" }
        else -> JSONObject.quote(value)
    }

    private fun fromJson(json: String): String? = runCatching {
        val t = json.trim()
        if (t.startsWith("\"")) JSONObject("{\"v\":$t}").getString("v") else t
    }.getOrNull()

    companion object {
        private const val PREFS = "inkstead.knowledge"

        // Markdown (MD-13 to MD-17)
        const val RENDER_MATH = "markdown.renderMath"
        const val RENDER_DIAGRAMS = "markdown.renderDiagrams"
        const val DIAGRAM_THEME_FOLLOWS = "markdown.diagramThemeFollowsApp"
        const val CODE_LINE_NUMBERS = "markdown.codeLineNumbers"
        const val CODE_WRAP = "markdown.codeWrap"
        const val CODE_TAB_WIDTH = "markdown.codeTabWidth"
        const val STACK_COLUMNS = "markdown.stackColumns"

        // Templates and daily notes (MD-11, MD-12)
        const val TEMPLATES_FOLDER = "templates.folder"
        const val TEMPLATES_DATE_FORMAT = "templates.dateFormat"
        const val TEMPLATES_TIME_FORMAT = "templates.timeFormat"
        /** Folder path to template path, as a JSON object (MD-11 step 7). */
        const val FOLDER_TEMPLATES = "templates.folderDefaults"
        const val DAILY_FOLDER = "daily.folder"
        const val DAILY_FORMAT = "daily.format"
        const val DAILY_TEMPLATE = "daily.template"
        const val DAILY_DAY_START = "daily.dayStart"
        const val DAILY_ON_LAUNCH = "daily.openOnLaunch"
        const val DAILY_INK_BLOCK = "daily.inkBlockAtTop"

        // Tasks and reminders (LRN-01, LRN-02)
        const val TASKS_REMINDER_TIME = "tasks.defaultReminderTime"
        const val TASKS_NATURAL_LANGUAGE = "tasks.naturalLanguage"
        const val TASKS_SYNTAX = "tasks.syntax"
        const val CHECKLIST_MOVE_CHECKED = "tasks.checklistMoveChecked"
        const val CHECKLIST_COLLAPSE_CHECKED = "tasks.checklistCollapseChecked"
        const val CHECKLIST_STRIKE = "tasks.checklistStrike"

        // todo.txt and calendar.txt (LRN-13, LRN-14)
        const val TODO_PATH = "todo.path"
        const val TODO_DONE_PATH = "todo.donePath"
        const val TODO_VIEW = "todo.defaultView"
        const val TODO_CREATION_DATE = "todo.creationDate"
        const val TODO_ARCHIVE = "todo.archive"
        const val TODO_REMIND_DUE = "todo.remindOnDue"
        const val TODO_HIDE_FUTURE = "todo.hideFuture"
        const val CALENDAR_PATH = "calendar.path"
        const val CALENDAR_VIEW = "calendar.defaultView"
        const val CALENDAR_REMINDERS = "calendar.reminders"
        const val CALENDAR_LEAD = "calendar.leadMinutes"
        const val CALENDAR_HIJRI = "calendar.hijri"

        // Slides and presenting (MD-20, LRN-11, LRN-12)
        const val SLIDES_ASPECT = "slides.aspect"
        const val SLIDES_THEME = "slides.theme"
        const val SLIDES_AUTO_FIT = "slides.autoFit"
        const val SLIDES_KEEP_INK = "slides.keepAnnotations"
        const val SLIDES_INK_FADE = "slides.inkFadeSeconds"
        const val PRESENT_ON_EXTERNAL = "slides.onExternalDisplay"

        // Quick capture (ORG-14)
        const val CAPTURE_TYPE = "quickCapture.defaultType"
        const val CAPTURE_LOCK_SCREEN = "quickCapture.lockScreen"
        const val CAPTURE_OPEN_AFTER = "quickCapture.openAfterUnlock"

        // On this device only
        const val REMIND_HERE = "local.remindOnThisDevice"
        const val EXACT_ALARMS_ASKED = "local.exactAlarmsAsked"
        const val SAVED_TASK_FILTERS = "local.savedTaskFilters"
        const val SAVED_TODO_FILTERS = "local.savedTodoFilters"
        const val TODAY_SHOW_CALENDAR = "local.todayShowCalendar"

        private val NUMBERS = setOf(CODE_TAB_WIDTH, CALENDAR_LEAD, SLIDES_INK_FADE)

        /** Settings kept as a JSON object, not as a string. */
        private val OBJECTS = setOf(FOLDER_TEMPLATES)

        val DEFAULTS: Map<String, String> = linkedMapOf(
            RENDER_MATH to "true",
            RENDER_DIAGRAMS to "true",
            DIAGRAM_THEME_FOLLOWS to "true",
            CODE_LINE_NUMBERS to "false",
            CODE_WRAP to "false",
            CODE_TAB_WIDTH to "4",
            STACK_COLUMNS to "true",
            TEMPLATES_FOLDER to "Templates",
            TEMPLATES_DATE_FORMAT to "YYYY-MM-DD",
            TEMPLATES_TIME_FORMAT to "HH:mm",
            FOLDER_TEMPLATES to "{}",
            DAILY_FOLDER to "Daily notes",
            DAILY_FORMAT to "YYYY-MM-DD",
            DAILY_TEMPLATE to "",
            DAILY_DAY_START to "00:00",
            DAILY_ON_LAUNCH to "false",
            DAILY_INK_BLOCK to "false",
            TASKS_REMINDER_TIME to "09:00",
            TASKS_NATURAL_LANGUAGE to "true",
            TASKS_SYNTAX to "emoji",
            CHECKLIST_MOVE_CHECKED to "true",
            CHECKLIST_COLLAPSE_CHECKED to "false",
            CHECKLIST_STRIKE to "true",
            TODO_PATH to "todo.txt",
            TODO_DONE_PATH to "done.txt",
            TODO_VIEW to "list",
            TODO_CREATION_DATE to "true",
            TODO_ARCHIVE to "manual",
            TODO_REMIND_DUE to "false",
            TODO_HIDE_FUTURE to "true",
            CALENDAR_PATH to "calendar.txt",
            CALENDAR_VIEW to "list",
            CALENDAR_REMINDERS to "false",
            CALENDAR_LEAD to "15",
            CALENDAR_HIJRI to "false",
            SLIDES_ASPECT to "16:9",
            SLIDES_THEME to "default",
            SLIDES_AUTO_FIT to "true",
            SLIDES_KEEP_INK to "false",
            SLIDES_INK_FADE to "3",
            PRESENT_ON_EXTERNAL to "ask",
            CAPTURE_TYPE to "note",
            CAPTURE_LOCK_SCREEN to "true",
            CAPTURE_OPEN_AFTER to "true",
        )

        private val LOCAL: Map<String, String> = mapOf(
            REMIND_HERE to "true",
            EXACT_ALARMS_ASKED to "false",
            SAVED_TASK_FILTERS to "[]",
            SAVED_TODO_FILTERS to "[]",
            TODAY_SHOW_CALENDAR to "false",
        )

        @Volatile
        private var shared: KnowledgeSettings? = null

        fun forApp(context: Context): KnowledgeSettings = shared ?: synchronized(this) {
            shared ?: KnowledgeSettings(context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)).also { shared = it }
        }

        /** For previews and UI tests: nothing is stored. */
        fun inMemory() = KnowledgeSettings(null)
    }
}

/**
 * The `templates.folderDefaults` map (folder path to template path) as the core reads it: the
 * folder itself or the nearest folder above with a template counts, up to the library root ("").
 */
object FolderTemplates {
    fun lookup(json: String?, folder: String): String? {
        val map = runCatching { JSONObject(json?.ifBlank { null } ?: return null) }.getOrNull() ?: return null
        var path = folder.trim('/')
        while (true) {
            map.optString(path).takeIf { it.isNotEmpty() }?.let { return it }
            if (path.isEmpty()) return null
            path = path.substringBeforeLast('/', missingDelimiterValue = "")
        }
    }

    /** [json] with exactly [folder] set to [template], or removed when it is null or empty. */
    fun with(json: String?, folder: String, template: String?): String {
        val map = runCatching { JSONObject(json?.ifBlank { null } ?: "{}") }.getOrNull() ?: JSONObject()
        val key = folder.trim('/')
        if (template.isNullOrEmpty()) map.remove(key) else map.put(key, template)
        return map.toString()
    }
}

val LocalKnowledgeSettings = staticCompositionLocalOf<KnowledgeSettings?> { null }
