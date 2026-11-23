// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.selection

import android.app.SearchManager
import android.content.Intent

// Look up, translate and search the web from a selection (UI-28) on Android. The core decides
// what the menu offers (`selectionTools`); this is the system side. Search goes to the default
// search app (ACTION_WEB_SEARCH); look up and, in the F-Droid build, translation hand the text to
// the person's own apps (ACTION_PROCESS_TEXT). The Play build translates on the device with ML Kit
// (MlKitTranslator).
//
// Privacy: Inkstead sends nothing; ML Kit translates on the device once the language model is
// downloaded, and search goes to the person's own search app, after asking in an encrypted note.

object SelectionActions {
    /** The default search app with [text]. */
    fun webSearch(text: String): Intent =
        Intent(Intent.ACTION_WEB_SEARCH).putExtra(SearchManager.QUERY, text)

    /**
     * [text] for other apps that act on text (dictionaries, translators). [readOnly] unless the
     * text is the person's own, so a translator can only offer "Replace" there.
     */
    fun processText(text: String, readOnly: Boolean): Intent =
        Intent(Intent.ACTION_PROCESS_TEXT)
            .setType("text/plain")
            .putExtra(Intent.EXTRA_PROCESS_TEXT, text)
            .putExtra(Intent.EXTRA_PROCESS_TEXT_READONLY, readOnly)

    /** The replacement text a translator app sent back, if any. */
    fun replacement(result: Intent?): String? =
        result?.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)?.toString()?.takeIf { it.isNotBlank() }
}
