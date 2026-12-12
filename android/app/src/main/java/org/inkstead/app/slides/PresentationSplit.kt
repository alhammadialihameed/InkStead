// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.slides

import org.inkstead.app.knowledge.KnowledgeBridge
import org.inkstead.app.knowledge.KnowledgeCore
import org.inkstead.app.knowledge.Slide
import org.inkstead.app.knowledge.SlideDeck
import org.inkstead.app.knowledge.SlideSplit
import org.inkstead.app.library.TextChange
import org.inkstead.app.library.MarkdownEditing.Heading

internal enum class PresentationSplit(private val level: Int? = null) {
    Manual,
    H1(1),
    H2(2),
    Scrolling;

    fun apply(deck: SlideDeck, source: String, headings: List<Heading>, render: (String) -> SlideDeck): SlideDeck {
        if (deck.slides.isEmpty() || this == Manual) return deck
        if (this == Scrolling) {
            val slides = deck.slides
            return deck.copy(slides = listOf(Slide(
                start = slides.first().start,
                end = slides.last().end,
                html = slides.joinToString("<hr>") { it.html },
                notes = slides.map { it.notes }.filter { it.isNotBlank() }.joinToString("\n\n"),
            )))
        }
        val breaks = headings.asSequence().filter { it.level == level }.map { it.offset }.distinct().sorted().toList()
        return deck.copy(slides = deck.slides.flatMap { slide ->
            val firstContent = (slide.start until slide.end).firstOrNull { !source[it].isWhitespace() } ?: slide.end
            val inside = breaks.filter { it > firstContent && it < slide.end }
            if (inside.isEmpty()) {
                listOf(slide)
            } else {
                (listOf(slide.start) + inside + slide.end).zipWithNext().flatMap { (start, end) ->
                    render(source.substring(start, end)).slides.map {
                        it.copy(start = start + it.start, end = start + it.end)
                    }
                }
            }
        })
    }
}

internal val PresentationSplit.saved: SlideSplit
    get() = when (this) {
        PresentationSplit.Manual -> SlideSplit.Breaks
        PresentationSplit.H1 -> SlideSplit.HeadingOne
        PresentationSplit.H2 -> SlideSplit.HeadingTwo
        PresentationSplit.Scrolling -> SlideSplit.Scroll
    }

internal fun TextChange.applyTo(text: String): String = text.replaceRange(start, start + len, inserted)

/** What a note says about its slides. The core reads and writes the property; this only keeps its answer. */
internal class SplitChoice(
    val selected: PresentationSplit,
    val counts: Map<PresentationSplit, Int>?,
    /** Whether a choice can go into the note's properties: not when they hold a `slides` value of another kind. */
    val saves: Boolean,
    /** Whether the note has the choice in its properties already, or goes by the default. */
    val stated: Boolean,
) {
    companion object {
        fun of(text: String, core: KnowledgeCore = KnowledgeBridge.core): SplitChoice {
            val info = core.slideSplitInfo(text) ?: return SplitChoice(PresentationSplit.Manual, null, saves = false, stated = false)
            val same = core.slideSplitPatch(text, info.selected)
            return SplitChoice(
                PresentationSplit.entries.first { it.saved == info.selected },
                PresentationSplit.entries.associateWith { info.counts[it.saved] ?: 0 },
                saves = same != null, stated = same != null && same.len == 0 && same.inserted.isEmpty(),
            )
        }
    }
}

/** [text] with its slides at the breaks alone, for a split the app makes itself on top of them. */
internal fun atBreaks(text: String, core: KnowledgeCore = KnowledgeBridge.core): String {
    val info = core.slideSplitInfo(text) ?: return text
    if (info.selected == SlideSplit.Breaks) return text
    return core.slideSplitPatch(text, SlideSplit.Breaks)?.applyTo(text) ?: text
}
