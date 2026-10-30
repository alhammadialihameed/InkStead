// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

/** Pure helpers for the AI screens; unit tested on the JVM. */
object AiLogic {
    /**
     * Where "Insert" puts a summary in a Markdown note: after the front matter and a first
     * `# Title` line, as the core does. A UTF-16 offset, like the text field's.
     */
    fun insertOffset(text: String): Int {
        val lines = splitKeepingEnds(text)
        var offset = 0
        var i = 0
        if (lines.isNotEmpty() && lines[0].trimEnd('\n', '\r') == "---") {
            offset += lines[0].length
            i = 1
            while (i < lines.size) {
                val line = lines[i]
                offset += line.length
                i++
                val t = line.trimEnd('\n', '\r')
                if (t == "---" || t == "...") break
            }
        }
        if (i < lines.size && lines[i].startsWith("# ")) offset += lines[i].length
        return offset
    }

    /** The text to insert at [offset] of [text]. */
    fun insertBlock(markdown: String, text: String, offset: Int): String {
        val sb = StringBuilder()
        if (offset > 0) {
            if (!text.substring(0, offset).endsWith("\n")) sb.append('\n')
            sb.append('\n')
        }
        sb.append(markdown.trim()).append("\n\n")
        return sb.toString()
    }

    private fun splitKeepingEnds(text: String): List<String> {
        val out = ArrayList<String>()
        var start = 0
        for (i in text.indices) {
            if (text[i] == '\n') {
                out.add(text.substring(start, i + 1))
                start = i + 1
            }
        }
        if (start < text.length) out.add(text.substring(start))
        return out
    }

    /** Right to left when most letters are Arabic or Hebrew (AUD-16). */
    fun isMostlyRtl(text: String): Boolean {
        var rtl = 0
        var ltr = 0
        var i = 0
        while (i < text.length) {
            val cp = text.codePointAt(i)
            if (Character.isLetter(cp)) {
                when (Character.getDirectionality(cp)) {
                    Character.DIRECTIONALITY_RIGHT_TO_LEFT, Character.DIRECTIONALITY_RIGHT_TO_LEFT_ARABIC -> rtl++
                    else -> ltr++
                }
            }
            i += Character.charCount(cp)
        }
        return rtl > ltr
    }

    /** The name of an item path: the file name without `.md` or `.ink`. */
    fun stem(path: String): String {
        val name = path.substringAfterLast('/')
        return name.removeSuffix(".md").removeSuffix(".ink")
    }

    /** Folder of an item path, `""` for the root. */
    fun parent(path: String): String = path.substringBeforeLast('/', "")

    /** `m:ss` for a moment in a recording. */
    fun clock(ms: Long): String {
        val s = (ms / 1000).coerceAtLeast(0)
        return if (s >= 3600) {
            "%d:%02d:%02d".format(s / 3600, (s % 3600) / 60, s % 60)
        } else {
            "%d:%02d".format(s / 60, s % 60)
        }
    }

    /** Tags typed as `#private, #work` become `private`, `work`. */
    fun parseTags(text: String): List<String> =
        text.split(' ', ',', '\n').map { it.trim().trimStart('#') }.filter { it.isNotEmpty() }.distinct()

    fun parseFolders(text: String): List<String> =
        text.split(',', '\n').map { it.trim().trim('/') }.filter { it.isNotEmpty() }.distinct()

    /**
     * Where a source card opens: a notebook page, a spot in a document, or a note (with its
     * heading). A moment in a recording opens the notebook it belongs to.
     */
    fun linkOf(p: Passage): org.inkstead.app.ink.LinkTarget = when (p.anchor.kind) {
        AnchorKind.Page -> org.inkstead.app.ink.LinkTarget(kind = "page", path = p.path, pageId = p.anchor.pageId)
        AnchorKind.DocPage -> org.inkstead.app.ink.LinkTarget(kind = "document", path = p.path, page = p.anchor.page)
        AnchorKind.Time -> {
            val notebook = notebookOfRecording(p.anchor.recording ?: p.path) ?: p.path
            org.inkstead.app.ink.LinkTarget(kind = "page", path = notebook, pageId = p.anchor.pageId)
        }
        AnchorKind.Line, AnchorKind.Selection -> org.inkstead.app.ink.LinkTarget(kind = "note", path = p.path, heading = p.anchor.heading)
    }

    /** The notebook a recording belongs to: `Biology.ink/audio/r_….m4a` gives `Biology.ink`. */
    fun notebookOfRecording(path: String): String? {
        val at = path.indexOf(".ink/")
        return if (at < 0) null else path.substring(0, at + 4)
    }
}
