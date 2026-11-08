// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

/** An image embedded in a note: its link target and the embed's range in UTF-16 units. */
data class ImageEmbed(val target: String, val start: Int, val end: Int)

/** Images embedded in a note, without the core (the core's rule is the same). */
object NoteImages {
    private const val EXT = "png|jpe?g|gif|webp|heic|avif|bmp|svg"
    private val pattern = Regex(
        """!\[\[([^\]|#\n]+\.(?:$EXT))(?:[#|][^\]\n]*)?\]\]|!\[[^\]\n]*\]\(<?([^)>\n]+\.(?:$EXT))>?\)""",
        RegexOption.IGNORE_CASE,
    )

    fun embedAt(text: String, offset: Int): ImageEmbed? =
        pattern.findAll(text).firstOrNull { offset in it.range.first..it.range.last + 1 }?.let { m ->
            val target = m.groups[1]?.value ?: m.groups[2]?.value ?: return null
            ImageEmbed(target, m.range.first, m.range.last + 1)
        }

    /** The MIME type of an image file by its name, or null. */
    fun mimeType(name: String): String? = when (name.substringAfterLast('.', "").lowercase()) {
        "png" -> "image/png"
        "jpg", "jpeg" -> "image/jpeg"
        "gif" -> "image/gif"
        "webp" -> "image/webp"
        "heic" -> "image/heic"
        "avif" -> "image/avif"
        "bmp" -> "image/bmp"
        "svg" -> "image/svg+xml"
        else -> null
    }
}
