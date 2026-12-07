// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.slides

import org.inkstead.app.knowledge.Slide
import org.inkstead.app.knowledge.SlideDeck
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
