// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.KnowledgeNav
import org.inkstead.app.listen.ListenContent
import org.inkstead.app.listen.ListenModel
import org.inkstead.app.listen.ListenPanel
import org.inkstead.app.ui.Place

// The note's side panel (Apple #873, HarmonyOS #883/#887), as f6-m12 "Cards from this note" and f5-m12 "Listen to a
// note" show it: beside the page on a tablet, a sheet on a phone, from the More menu of a notebook, a Markdown note and
// a PDF. One at a time.

/** What the side panel holds. */
sealed interface NoteSide {
    /** "Make cards from this note" (LRN-16): the drafts, made at once. */
    class Cards(val model: CardsFromNoteModel) : NoteSide

    /** "Listen" (AUD-26). */
    class Listen(val model: ListenModel) : NoteSide
}

/**
 * [beside]: in the editor's row beside the page (give it a width with [modifier]); otherwise a sheet on a phone (a
 * dialog where the editor has no room beside the page). Study now goes to Study.
 */
@Composable
fun NoteSidePanel(side: NoteSide, beside: Boolean, onClose: () -> Unit, modifier: Modifier = Modifier) {
    val onStudy: (String) -> Unit = {
        onClose()
        KnowledgeNav.go(Place.Study)
    }
    if (!beside) {
        when (side) {
            is NoteSide.Cards -> CardsFromNoteSheet(side.model, onStudy, onClose)
            is NoteSide.Listen -> ListenPanel(side.model, onClose)
        }
        return
    }
    Surface(color = LocalInkColors.current.surface, modifier = modifier.testTag("noteSidePanel")) {
        Column(Modifier.padding(top = Spacing.s4)) {
            when (side) {
                is NoteSide.Cards -> CardsFromNoteContent(side.model, onStudy, onClose, showClose = true)
                is NoteSide.Listen -> ListenContent(side.model, onClose)
            }
        }
    }
}
