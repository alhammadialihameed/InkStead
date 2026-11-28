// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.core.CoreBridge

/**
 * The name to use for a font a note or a setting names (UI-27). An older built-in name becomes
 * today's (`mono` → `monospace`, `caveat` → `handwriting`); menus write the new names. The core
 * decides ([InkCore.fontName]); answers are kept, since the painter asks for every text box.
 */
object FontNames {
    /** The core's older built-in names, for [StubCore] only (core/src/fonts.rs `BUILT_IN_ALIASES`). */
    internal val STUB_ALIASES: Map<String, String> = mapOf("mono" to "monospace", "caveat" to "handwriting")

    private val cache = java.util.concurrent.ConcurrentHashMap<String, String>()

    /** Today's name for [name], from the core. */
    fun of(name: String, core: () -> InkCore = { CoreBridge.core }): String =
        cache[name] ?: runCatching { core().fontName(name) }.getOrDefault(name).also { cache[name] = it }

    /** The stub's answer: [STUB_ALIASES], every other name as it is. */
    internal fun stub(name: String): String = STUB_ALIASES[name] ?: name
}
