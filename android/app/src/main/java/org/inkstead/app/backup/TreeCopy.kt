// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.backup

import java.io.File
import java.text.Normalizer

/** The documents of one picked folder, for [TreeCopy]. SafTree uses DocumentsContract; tests use a fake. */
interface TreeDocs {
    /** Every document's name to its id, read fresh. Throws when the folder can't be read. */
    fun children(): Map<String, String>

    /**
     * Makes an empty document asking for [name]: its id and the name the provider gave it (null when that can't be
     * read), or null when refused.
     */
    fun create(name: String): Pair<String, String?>?

    /** Writes [file] into the document [id]. Throws when that fails. */
    fun write(id: String, file: File)

    /** Deletes the document [id]; false when that didn't work. */
    fun delete(id: String): Boolean

    /** Renames the document [id] to [name]; false when that didn't work. */
    fun rename(id: String, name: String): Boolean
}

/** Keep the created document's ID even when the provider fails to read its name. */
internal fun createdTreeDocument(id: String, queryName: () -> String?): Pair<String, String?> =
    id to runCatching(queryName).getOrNull()

/** A name that is in the folder already: nothing was copied over it. */
class AlreadyThere(val name: String) :
    IllegalStateException("A backup with this name is already in the folder. Nothing was replaced. Try again in a minute.")

/**
 * Copies one backup into a picked folder without ever replacing or deleting a file that was there. A name that is
 * taken is refused before anything is made. When a copy fails, only the documents this run made, by the ids
 * `create` returned, are removed; one that can't be removed is renamed to "<name>.part", which no backup list reads.
 */
class TreeCopy(private val docs: TreeDocs) {
    /** The documents this run made: id to the name the provider gave it. */
    private val made = LinkedHashMap<String, String>()

    /** Refuses when any of [names] is in the folder now, also in another case or Unicode form. A failed read throws. */
    fun requireFree(names: Collection<String>) {
        val present = docs.children().keys
        for (name in names) {
            if (present.any { same(it, name) }) throw AlreadyThere(name)
        }
    }

    /** Copies [file] in as a new document named [name]; never over one that is there. */
    fun copyIn(file: File, name: String) {
        requireFree(listOf(name))
        val (id, given) = docs.create(name) ?: throw IllegalStateException("The backup folder does not take new files.")
        made[id] = given ?: name
        // Its name can't be read: not certain it's the one asked for, so this run's own document goes.
        if (given == null) {
            undo(id)
            throw IllegalStateException("The backup folder didn't say what it named the new file. Nothing was replaced.")
        }
        // The provider gave it another name ("name (1)"): the name was taken meanwhile. This run's own document goes.
        // The same name in another Unicode form (some providers answer in NFD) is still that name.
        if (nfc(given) != nfc(name)) {
            undo(id)
            throw AlreadyThere(name)
        }
        try {
            docs.write(id, file)
        } catch (e: Exception) {
            val left = undo(id)
            if (left != null) throw IllegalStateException(partMessage(e, listOf(left)), e)
            throw e
        }
    }

    /**
     * Removes every document this run made: deleted, or else renamed to ".part". Returns the names that may still be
     * in the folder (a ".part" name, or the name itself when neither worked).
     */
    fun undoAll(): List<String> = made.keys.toList().mapNotNull { undo(it) }

    private fun undo(id: String): String? {
        val name = made[id] ?: return null
        val left = when {
            runCatching { docs.delete(id) }.getOrDefault(false) -> null
            runCatching { docs.rename(id, "$name.part") }.getOrDefault(false) -> "$name.part"
            else -> name
        }
        made.remove(id)
        return left
    }

    companion object {
        /** The same name for a folder: equal after NFC, ignoring case (some providers do). */
        fun same(a: String, b: String): Boolean = nfc(a).equals(nfc(b), ignoreCase = true)

        private fun nfc(s: String): String = Normalizer.normalize(s, Normalizer.Form.NFC)

        fun partMessage(e: Exception, left: List<String>): String =
            (e.message?.takeIf { it.isNotBlank() } ?: "The backup could not be copied to the folder.") +
                " A part file may be left in the folder (" + left.joinToString(", ") + "); it isn't a backup."
    }
}
