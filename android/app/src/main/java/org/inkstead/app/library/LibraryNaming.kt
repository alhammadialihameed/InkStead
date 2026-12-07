// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import java.text.Normalizer

/** Names offered by the Library's create-folder and rename prompts. */
internal object LibraryNaming {
    fun clash(
        name: String,
        kind: ItemKind,
        siblings: List<LibraryItem>,
        renaming: String? = null,
    ): String? {
        val wanted = name.trim()
        val originalFile = renaming?.let(LibraryPaths::fileName).orEmpty()
        val extension = when (kind) {
            ItemKind.Note -> if (originalFile.endsWith(".md.age")) ".md.age" else ".md"
            ItemKind.Notebook, ItemKind.File -> originalFile.substringAfterLast('.', "")
                .takeIf { it.isNotEmpty() }?.let { ".$it" }.orEmpty()
            ItemKind.Folder -> ""
        }
        val stem = when {
            kind == ItemKind.Note -> wanted.removeSuffix(".md")
            kind == ItemKind.File && extension.isNotEmpty() && wanted.endsWith(extension, ignoreCase = true) ->
                wanted.dropLast(extension.length)
            else -> wanted
        }
        val others = siblings.filter { it.path != renaming }
        val takenPaths = others.mapTo(hashSetOf()) { fold(LibraryPaths.fileName(it.path)) }
        val takenNames = others.filter { it.kind == kind && !it.titleHidden }.mapTo(hashSetOf()) { fold(it.name) }
        fun label(base: String) = if (kind == ItemKind.File) base + extension else base
        fun taken(base: String): Boolean =
            fold(label(base)) in takenNames ||
                fold(diskStem(base) + extension) in takenPaths ||
                LibraryPaths.cleanName(base)?.let { fold(it + extension) in takenPaths } == true

        if (!taken(stem)) return null
        var index = 2
        while (taken("$stem ($index)")) index++
        return label("$stem ($index)")
    }

    private fun fold(name: String): String =
        Normalizer.normalize(name, Normalizer.Form.NFD).replace(Regex("\\p{M}+"), "").lowercase()

    /** Match the core's portable file names when a name contains reserved characters. */
    private fun diskStem(name: String): String {
        val safe = LibraryPaths.nfc(name.trim()).map { character ->
            when {
                character == ':' -> '\uA789'
                character in "/\\*?\"<>|" || character.isISOControl() -> '-'
                else -> character
            }
        }.joinToString("").trimEnd('.', ' ')
        return if (safe.isEmpty() || safe.startsWith('.')) "Untitled$safe" else safe
    }
}
