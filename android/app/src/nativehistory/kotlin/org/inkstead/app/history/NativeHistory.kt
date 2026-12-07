// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.history

import org.inkstead.app.core.NativeLibrary
import org.inkstead.app.core.toApp
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.LibraryItem
import org.inkstead.core.InkLibrary
import org.inkstead.core.DiffKind as FfiDiffKind
import org.inkstead.core.NoteVersion as FfiNoteVersion
import org.inkstead.core.VersionReason as FfiVersionReason

/**
 * [HistoryApi] on top of the M8 UniFFI bindings. Only translates types. HistoryBridge finds this
 * object by name; it is compiled only when the bindings carry version history (see
 * app/build.gradle.kts).
 */
object NativeHistory : HistoryFactory {
    override fun forLibrary(library: InkLibraryHandle): HistoryApi? = (library as? NativeLibrary)?.let { Native(it.lib) }

    private class Native(private val lib: InkLibrary) : HistoryApi {
        override fun noteVersions(path: String): List<NoteVersion> = lib.noteVersions(path).map { it.toApp() }

        override fun versionText(path: String, version: String): String = lib.versionText(path, version)

        override fun versionChanges(path: String, version: String): List<DiffSpan> =
            lib.versionChanges(path, version).map {
                DiffSpan(
                    when (it.kind) {
                        FfiDiffKind.SAME -> DiffKind.SAME
                        FfiDiffKind.ADDED -> DiffKind.ADDED
                        FfiDiffKind.REMOVED -> DiffKind.REMOVED
                    },
                    it.text,
                )
            }

        override fun restoreVersion(path: String, version: String) = lib.restoreVersion(path, version)

        override fun copyVersion(path: String, version: String): LibraryItem =
            lib.copyVersion(path, version).toApp()

        override fun copyNotebookVersion(path: String, pageId: String, version: String): LibraryItem =
            lib.copyNotebookVersion(path, pageId, version).toApp()

        override fun nameVersion(path: String, version: String, name: String) = lib.nameVersion(path, version, name)

        override fun checkpointNote(path: String): Boolean = lib.checkpointNote(path)
    }

    internal fun FfiNoteVersion.toApp() = NoteVersion(
        id = id,
        timeMs = timeMs,
        deviceName = deviceName,
        thisDevice = thisDevice,
        reason = when (reason) {
            FfiVersionReason.FIRST -> VersionReason.FIRST
            FfiVersionReason.EDITED -> VersionReason.EDITED
            FfiVersionReason.BEFORE_CHANGE -> VersionReason.BEFORE_CHANGE
            FfiVersionReason.RESTORED -> VersionReason.RESTORED
            FfiVersionReason.EXTERNAL -> VersionReason.EXTERNAL
        },
        name = name,
        restoredFromMs = restoredFromMs,
        length = length.toInt(),
    )
}
