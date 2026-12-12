// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import org.inkstead.app.R
import org.inkstead.app.encryption.EncryptionStatus
import org.inkstead.app.encryption.EncryptionText
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.LinkRef
import org.inkstead.app.ui.iconFor

internal data class MentionSources(
    val linked: List<LinkRef> = emptyList(),
    val unlinked: List<LinkRef> = emptyList(),
    val icons: Map<String, Int> = emptyMap(),
)

/** Index results can outlive a lock or a move. Resolve each distinct source once, failing closed. */
internal fun visibleSources(
    linked: List<LinkRef>,
    unlinked: List<LinkRef>,
    status: EncryptionStatus,
    lookup: (String) -> LibraryItem,
): MentionSources {
    val icons = mutableMapOf<String, Int>()
    for (path in (linked + unlinked).map { it.sourcePath }.distinct()) {
        if (path in status.lockedNotebooks || LibraryPaths.ancestry(LibraryPaths.parentOf(path)).any { it in status.lockedNotebooks }) continue
        val item = runCatching { lookup(path) }.getOrNull() ?: continue
        if (item.titleHidden || item.path in status.lockedNotebooks) continue
        if (!status.unlocked && (EncryptionText.isEncryptedNote(status, path) || EncryptionText.keepsTextOnDevice(status, item))) continue
        icons[path] = when {
            item.kind == ItemKind.Notebook -> R.drawable.ic_kb_pen
            path.substringAfterLast('.').lowercase() in setOf("m4a", "wav", "mp3", "ogg", "opus") -> R.drawable.ic_waveform
            else -> iconFor(item.kind, path)
        }
    }
    return MentionSources(linked.filter { it.sourcePath in icons }, unlinked.filter { it.sourcePath in icons }, icons)
}
