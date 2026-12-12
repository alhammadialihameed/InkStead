// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import androidx.compose.runtime.*
import kotlinx.coroutines.CancellationException
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkLibraryHandle

/** Drop the old value immediately, even while the next native read is still running. */
@Composable
internal fun <T> InkRepository.overview(
    vararg inputs: Any?,
    read: InkLibraryHandle.() -> T,
): Result<T>? {
    val libraryId = librarySwitches
    val root = libraryRoot
    val lock = encryptionRevision
    val version = revision
    return key(this, libraryId, root, lock, version, *inputs) {
        var result by remember { mutableStateOf<Result<T>?>(null) }
        LaunchedEffect(Unit) {
            val loaded = try {
                Result.success(io(read))
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Exception) {
                Result.failure(error)
            }
            if (libraryId == librarySwitches && root == libraryRoot && lock == encryptionRevision && version == revision) result = loaded
        }
        result
    }
}
