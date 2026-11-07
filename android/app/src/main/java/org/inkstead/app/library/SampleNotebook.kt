// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import java.io.File
import org.json.JSONObject

/**
 * The sample notebook "Welcome to Inkstead" (UI-15 step 5, Q-UI-14): four short pages with
 * handwriting and text in the app language, made by `tools/sample/generate.py` as the plain files
 * of a notebook (`assets/sample/<lang>.json`). It goes into a new library before the core opens the
 * folder for the first time, so the core finds it like any notebook on disk. An existing folder
 * never gets it.
 */
object SampleNotebook {
    /** Stands for every id in the bundled files; each copy gets its own. */
    const val PLACEHOLDER = "SAMPLEID"
    private val LANGUAGES = setOf("en", "nl", "ar")
    private const val DIGITS = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"

    /** True when [root] has never held a library: no `.inkstead` folder and nothing but hidden files. */
    fun isNewLibrary(root: File): Boolean =
        (root.list() ?: emptyArray()).all { it.startsWith(".") && it != ".inkstead" }

    /**
     * Writes the sample from [read] (the bundle of a language, or null) into [root] when it is a
     * new library. Returns the notebook's folder name, or null when nothing was written.
     */
    fun install(root: File, language: String, read: (String) -> String?): String? {
        if (!isNewLibrary(root)) return null
        val lang = languageFor(language)
        val sample = runCatching { JSONObject(read(lang) ?: return null) }.getOrNull() ?: return null
        if (sample.optString("format") != "inkstead-sample") return null
        val id = freshId()
        val folder = File(root, sample.getString("folder"))
        return runCatching {
            folder.mkdirs()
            val files = sample.getJSONObject("files")
            for (name in files.keys()) {
                File(folder, name.replace(PLACEHOLDER, id)).writeText(files.getString(name).replace(PLACEHOLDER, id))
            }
            folder.name
        }.getOrElse {
            folder.deleteRecursively()
            null
        }
    }

    /** The bundle's language for [language]: its own when the app has one, else English. */
    fun languageFor(language: String): String = language.takeIf { it in LANGUAGES } ?: "en"

    /**
     * The bundled sample in [language] from [read], as the `inkstead-sample` JSON the core's
     * `add_sample_notebook` takes ("Add the Welcome notebook again", flow 8). Null when it is
     * missing or not a sample.
     */
    fun json(language: String, read: (String) -> String?): String? {
        val text = read(languageFor(language)) ?: return null
        val ok = runCatching { JSONObject(text).optString("format") == "inkstead-sample" }.getOrDefault(false)
        return text.takeIf { ok }
    }

    /** Sixteen characters of Crockford base 32, as in the ids the core makes. */
    fun freshId(): String = buildString { repeat(16) { append(DIGITS.random()) } }
}
