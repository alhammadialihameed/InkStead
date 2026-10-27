// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Intent
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.inkstead.app.document.DocFiles

/** A link shared to the app, waiting to be saved as a PDF (DOC-12). */
object PendingShare {
    var url by mutableStateOf<String?>(null)

    /**
     * The waiting link, cleared at once, so that only one screen saves it: a share can start a
     * second activity on top of the first, and both watch [url]. Main thread.
     */
    fun claim(): String? = url.also { url = null }

    /** Takes the first web link from a share intent; false when there is none. */
    fun take(intent: Intent?): Boolean {
        if (intent?.action != Intent.ACTION_SEND) return false
        val text = intent.getStringExtra(Intent.EXTRA_TEXT) ?: return false
        url = DocFiles.urlIn(text) ?: return false
        return true
    }
}
