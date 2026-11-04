// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import androidx.compose.runtime.staticCompositionLocalOf

/**
 * Side by side (flow 4, Read A3): a reader opens a note beside itself in the workspace's split
 * view, swaps the two sides or closes the note. [besideNote] is true while this reader shares the
 * screen with another tab. Null where there is no workspace (a phone, a window of its own).
 */
class ReaderSplit(
    val besideNote: Boolean,
    val openBeside: (notePath: String) -> Unit,
    val swap: () -> Unit,
    val close: () -> Unit,
)

val LocalReaderSplit = staticCompositionLocalOf<ReaderSplit?> { null }
