// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.selection

import androidx.compose.foundation.text.contextmenu.builder.item
import androidx.compose.foundation.text.contextmenu.modifier.appendTextContextMenuComponents
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.TextFieldValue

// Look up, Translate and Search the web from a selection (UI-28, f3-m12 "Text selection: translate"), as on Apple
// (#864) and HarmonyOS (#890). The lasso reads the handwriting on the device first (as Ask does); the text menus of
// Markdown notes and text boxes add the three after the system's own items. SelectionToolsHost shows what was asked.
//
// Privacy: nothing leaves the device without a yes. Translation runs on the device (ML Kit, Play build) or in the
// person's own translation app; Search the web always asks first, then hands only the selected text to the person's
// own search app.

enum class SelectionTool { LookUp, Translate, SearchWeb }

/**
 * One of the three, asked from a selection. [replace] puts a translation in place of the selection; null where the
 * text isn't the person's own (recognized handwriting).
 */
class SelectionToolCall(val tool: SelectionTool, val text: String, val replace: ((String) -> Unit)? = null)

object SelectionText {
    /** Longest text handed to a search engine and to a translator (the core's MAX_SEARCH and MAX_TRANSLATE). */
    const val MAX_SEARCH = 300
    const val MAX_TRANSLATE = 5000

    /** Longest quote of the text in "Search the web for “…”?" (as on HarmonyOS). */
    const val MAX_QUOTE = 40

    /** [text] as one line, white space collapsed, at most [max] characters cut at a word (the core's `clean_text`). */
    fun clean(text: String, max: Int): String {
        val one = text.split(Regex("\\s+")).filter { it.isNotEmpty() }.joinToString(" ")
        if (one.length <= max) return one
        val cut = one.take(max)
        val space = cut.lastIndexOf(' ')
        return if (space > max / 2) cut.substring(0, space) else cut
    }

    /** Whether there are words to look up, translate or search (not only marks or spaces). */
    fun hasWords(text: String): Boolean = text.any { it.isLetterOrDigit() }

    /** "Look up" is for a word or a short phrase (at most four words), as the core's `tools_for`. */
    fun canLookUp(text: String): Boolean = hasWords(text) && clean(text, MAX_TRANSLATE).split(' ').size <= 4

    /** The text in the question, shortened with an ellipsis. */
    fun quote(text: String, max: Int = MAX_QUOTE): String =
        if (text.length <= max) text else text.take(max - 1).trimEnd() + "…"

    /** The selected part of a text field, empty when nothing is selected. */
    fun selected(value: TextFieldValue): String {
        val start = value.selection.min.coerceIn(0, value.text.length)
        val end = value.selection.max.coerceIn(start, value.text.length)
        return value.text.substring(start, end)
    }

    /** [value] with [replacement] in place of its selection, selected, for Translate's Replace. */
    fun replaced(value: TextFieldValue, replacement: String): TextFieldValue {
        val start = value.selection.min.coerceIn(0, value.text.length)
        val end = value.selection.max.coerceIn(start, value.text.length)
        val text = value.text.substring(0, start) + replacement + value.text.substring(end)
        return TextFieldValue(text, androidx.compose.ui.text.TextRange(start, start + replacement.length))
    }
}

/** The labels of the text menu's items, read once in composition. */
class SelectionMenuLabels(val lookUp: String, val translate: String, val searchWeb: String)

private object LookUpKey
private object TranslateKey
private object SearchWebKey

/**
 * The text menu of a Markdown note or a text box: after the system's own items (Copy, Paste and the apps that act on
 * text, a translator among them), Look up, Translate (when this build translates on the device) and Search the web,
 * which asks first. [selected] is read when the menu opens.
 */
fun Modifier.selectionTools(
    labels: SelectionMenuLabels,
    translates: Boolean,
    selected: () -> String,
    onCall: (SelectionTool, String) -> Unit,
): Modifier = appendTextContextMenuComponents {
    val raw = selected()
    if (SelectionText.hasWords(raw)) {
        separator()
        if (SelectionText.canLookUp(raw)) {
            item(LookUpKey, labels.lookUp) {
                close()
                onCall(SelectionTool.LookUp, SelectionText.clean(raw, SelectionText.MAX_SEARCH))
            }
        }
        if (translates) {
            item(TranslateKey, labels.translate) {
                close()
                onCall(SelectionTool.Translate, SelectionText.clean(raw, SelectionText.MAX_TRANSLATE))
            }
        }
        item(SearchWebKey, labels.searchWeb) {
            close()
            onCall(SelectionTool.SearchWeb, SelectionText.clean(raw, SelectionText.MAX_SEARCH))
        }
    }
}
