// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.editor.InkRepository

/** The M6 calls for the repository's library. Touches the library, so not on the main thread. */
val InkRepository.knowledge: KnowledgeLibrary get() = KnowledgeBridge.library(library)

/** Runs [block] on the M6 calls off the main thread, like [InkRepository.io]. */
suspend fun <T> InkRepository.know(block: KnowledgeLibrary.() -> T): T =
    withContext(Dispatchers.IO) { KnowledgeBridge.library(library).block() }
