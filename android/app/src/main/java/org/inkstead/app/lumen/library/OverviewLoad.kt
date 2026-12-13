// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import androidx.compose.runtime.*
import kotlinx.coroutines.CancellationException
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkLibraryHandle

/**
 * Drop the old value immediately, even while the next native read is still running. With [index],
 * the read uses the core's index (links, mentions, tags, databases): a read made while the core was
 * still filling it is shown, then read again once [InkRepository.awaitIndex] says the index is ready.
 */
@Composable
internal fun <T> InkRepository.overview(
    vararg inputs: Any?,
    index: Boolean = false,
    read: InkLibraryHandle.() -> T,
): Result<T>? {
    val libraryId = librarySwitches
    val root = libraryRoot
    val lock = encryptionRevision
    val version = revision
    val indexed = if (index) indexRevision else 0
    return key(this, libraryId, root, lock, version, indexed, *inputs) {
        var result by remember { mutableStateOf<Result<T>?>(null) }
        LaunchedEffect(Unit) {
            val filling = index && indexFilling()
            val loaded = try {
                Result.success(io(read))
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Exception) {
                Result.failure(error)
            }
            if (libraryId == librarySwitches && root == libraryRoot && lock == encryptionRevision && version == revision) {
                result = loaded
                if (filling) awaitIndex()
            }
        }
        result
    }
}
