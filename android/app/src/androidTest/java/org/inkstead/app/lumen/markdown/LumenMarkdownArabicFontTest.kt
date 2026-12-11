// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.markdown.MarkdownBodyStyle
import org.junit.Assert.assertNotEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Arabic note text in the Lumen editor is set in Markazi Text, the Arabic half of Inkstead Text, and not in the
 * system's Arabic: the note's own font covers the Arabic script, so no system fallback takes those lines over.
 * Latin in the same paragraph stays in Literata, the serif half of the same font.
 */
@RunWith(AndroidJUnit4::class)
class LumenMarkdownArabicFontTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun arabicNoteTextUsesTheReadingFontAndNotTheSystemArabic() {
        lateinit var measurer: TextMeasurer
        compose.setContent { measurer = rememberTextMeasurer() }
        compose.waitForIdle()
        val body = LumenMarkdownText.body(MarkdownBodyStyle)
        val arabic = "الانجراف حراري، من الحامل"
        fun width(text: String, family: FontFamily?) =
            measurer.measure(text, if (family == null) body else body.copy(fontFamily = family)).size.width
        // Markazi sets the line at another width than the system's sans and serif Arabic would.
        assertNotEquals(width(arabic, FontFamily.SansSerif), width(arabic, null))
        assertNotEquals(width(arabic, FontFamily.Serif), width(arabic, null))
        // And Latin is still the reading serif, not the system's.
        assertNotEquals(width("Working title", FontFamily.Serif), width("Working title", null))
    }
}
