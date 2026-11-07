// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.core.InkNotebook
import org.inkstead.core.InkPage

/** Bindings without the M5 recognition API: pages have no recognized text. Compiled instead of src/nativesearch. */
@Suppress("UnusedReceiverParameter")
internal fun InkPage.recognizedPageText(): String? = null

internal val canRecognizePages: Boolean get() = false

@Suppress("UnusedReceiverParameter")
internal fun InkPage.recognizePageText(): String? = null

@Suppress("UnusedReceiverParameter")
internal fun InkNotebook.pagesToRecognizeForSearch(): List<String> = emptyList()
