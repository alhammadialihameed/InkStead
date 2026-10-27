// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.inkblock

import android.content.Context
import org.inkstead.app.canvas.CanvasBridge
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.markdown.InkBlockHost

/**
 * Connects the Markdown editor's handwriting blocks (MD-18) to this folder's editor. Called once
 * at app start; the blocks use the app's library, which may still be opening at that moment.
 */
object InkBlockSetup {
    fun register(context: Context) {
        val app = context.applicationContext
        InkBlockHost.editor = { request, modifier ->
            InkBlockEditor(InkRepository.shared(app).library, request.notePath, request.svgPath, request.inkjPath, request.width, modifier)
        }
        InkBlockHost.create = { notePath ->
            val library = InkRepository.shared(app).library
            val canvas = CanvasBridge.support.library(library) ?: throw IllegalStateException("This core has no handwriting blocks")
            canvas.createInkBlock(notePath, InkBlockSizing.DEFAULT_WIDTH, InkBlockSizing.DEFAULT_HEIGHT, "blank").embed
        }
    }
}
