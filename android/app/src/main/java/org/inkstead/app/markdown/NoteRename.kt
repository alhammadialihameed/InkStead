// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import org.inkstead.app.encryption.EncryptionText
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.LinkRef

internal fun noteRenameName(path: String): String =
    if (path.endsWith(EncryptionText.ENCRYPTED_SUFFIX)) {
        LibraryPaths.fileName(path).removeSuffix(EncryptionText.ENCRYPTED_SUFFIX)
    } else {
        LibraryPaths.stem(path)
    }

internal data class NoteRename(val oldName: String, val newName: String, val links: Int, val sourceNotes: Int) {
    val requiresConfirmation: Boolean get() = links > 0
}

internal inline fun prepareNoteRename(path: String, name: String, backlinks: () -> List<LinkRef>): NoteRename? {
    val old = noteRenameName(path)
    if (name == old) return null
    val refs = backlinks()
    return NoteRename(old, name, refs.size, refs.distinctBy { it.sourcePath }.size)
}
