// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import org.inkstead.app.R
import org.inkstead.app.ink.PenPreset
import org.inkstead.app.ui.LocalAppSettings

/**
 * The names of the core's default pens (core `penbox.rs`, `default_presets`) in the app's language. The core writes
 * them into the library in English, with fixed ids; the pen box shows the translation for an id only while the
 * stored name is still that English default. A pen the user renamed keeps its name, in any language. Apple maps the
 * same ids.
 */
object LumenPenNames {
    private class Default(val english: String, @StringRes val label: Int)

    private val defaults = mapOf(
        "pen-ballpoint-black" to Default("Black ballpoint", R.string.lumen_pen_ballpoint_black),
        "pen-ballpoint-blue" to Default("Blue ballpoint", R.string.lumen_pen_ballpoint_blue),
        "pen-ballpoint-red" to Default("Red ballpoint", R.string.lumen_pen_ballpoint_red),
        "pen-fountain-black" to Default("Black fountain pen", R.string.lumen_pen_fountain_black),
        "pen-pencil-gray" to Default("Gray pencil", R.string.lumen_pen_pencil_gray),
        "pen-highlighter-yellow" to Default("Yellow highlighter", R.string.lumen_pen_highlighter_yellow),
    )

    /** The string of [id]'s translated name, or null when [id] is not a default pen or its [name] was changed. */
    @StringRes
    fun label(id: String, name: String): Int? = defaults[id]?.takeIf { it.english == name }?.label

    /** The ids of the default pens, for tests that keep this list in step with the core. */
    val ids: Set<String> get() = defaults.keys
}

/**
 * The name a pen shows: in the Lumen notebook (LumenArea.Notebook) a default pen reads in the app's language;
 * otherwise, and for every pen the user named, the name as stored.
 */
@Composable
fun shownPenName(preset: PenPreset): String {
    val lumen = LocalAppSettings.current?.lumen?.notebook == true
    val label = if (lumen) LumenPenNames.label(preset.id, preset.name) else null
    return if (label != null) stringResource(label) else preset.name
}
