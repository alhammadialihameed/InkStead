// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.graphics.Color
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.looks.LooksPalette
import org.inkstead.app.looks.inkIsDark
import org.inkstead.app.ui.plainCoverColor
import org.inkstead.app.ui.shownName
import org.inkstead.inkdesign.LumenNotebookCover

internal fun jacketColor(item: LibraryItem, dark: Boolean): Color =
    LooksPalette.color(item.color, dark) ?: plainCoverColor(item)

@Composable
internal fun NotebookJacket(item: LibraryItem) {
    val dark = inkIsDark()
    val cover = remember(item.color, item.path, dark) { jacketColor(item, dark) }
    LumenNotebookCover(shownName(item), cover)
}
