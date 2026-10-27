// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier

/** A handwriting block to edit (MD-18): the embed's files, and the width of the text column in pt. */
data class InkBlockRequest(val notePath: String, val svgPath: String, val inkjPath: String, val width: Float)

/**
 * The hook between the Markdown editor and the handwriting block editor (MD-18). The ink side
 * registers both at app start; the Markdown side only calls them.
 *
 * With no [editor], a block shows its SVG as a read-only image. With no [create], the
 * "Handwriting block" button and pen-starts-a-block stay hidden.
 */
object InkBlockHost {
    /** Draws the editor for a block, full width; the library is the editor's current one. */
    var editor: (@Composable (InkBlockRequest, Modifier) -> Unit)? = null

    /** Makes a new block for the note at the path given and returns the embed line to insert. */
    var create: ((String) -> String)? = null
}
