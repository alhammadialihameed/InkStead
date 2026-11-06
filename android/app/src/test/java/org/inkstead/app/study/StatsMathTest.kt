// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.LocalDate

class StatsMathTest {
    @Test
    fun rangesAreSevenAndThirtyDays() {
        assertEquals(listOf(7, 30), StatsMath.ranges)
        assertEquals(7, StatsMath.range(7))
        assertEquals(30, StatsMath.range(30))
        // The old "Year" range falls back to 30 days.
        assertEquals(30, StatsMath.range(365))
    }

    @Test
    fun monthLabelsSitInTheWeekTheMonthStarts() {
        // 2025-11-07 is the first day; a year of days in weeks of 7.
        val start = LocalDate.of(2025, 11, 7)
        val months = StatsMath.monthStarts(start, 365)
        // Every second month: Dec, Feb, Apr, Jun, Aug, Oct.
        assertEquals(listOf(12, 2, 4, 6, 8, 10), months.map { it.second.monthValue })
        // 1 December is 24 days in: the fourth column (from 0, 24 / 7 = 3).
        assertEquals(3, months.first().first)
        assertEquals((java.time.temporal.ChronoUnit.DAYS.between(start, LocalDate.of(2026, 10, 1)) / 7).toInt(), months.last().first)
        // Every month when asked, and nothing without days.
        assertEquals(12, StatsMath.monthStarts(start, 365, every = 1).size)
        assertEquals(emptyList<Pair<Int, LocalDate>>(), StatsMath.monthStarts(start, 0))
    }

    @Test
    fun heatStartFallsBackToCountingBack() {
        val today = LocalDate.of(2026, 11, 6)
        assertEquals(LocalDate.of(2025, 11, 7), StatsMath.heatStart("2025-11-07", 365, today))
        assertEquals(LocalDate.of(2025, 11, 7), StatsMath.heatStart("", 365, today))
    }

    @Test
    fun chartTotalsComeFromTheDays() {
        val t = StatsMath.reviewTotals(listOf(10, 0, 20), listOf(2, 0, 5))
        assertEquals(StatsMath.ReviewTotals(30, 7, 25), t)
        assertEquals(StatsMath.ReviewTotals(0, 0, 0), StatsMath.reviewTotals(emptyList(), emptyList()))
        val f = StatsMath.forecastTotals(listOf(3, 9, 4, 9))
        assertEquals(StatsMath.ForecastTotals(25, 1, 9), f)
        assertEquals(-1, StatsMath.forecastTotals(listOf(0, 0)).busiest)
    }

    private fun card(id: String) = Flashcard(id, "b", "n.md", 0, "d", "inline", 0, "Q", "A")

    @Test
    fun tallyCountsNewCardsAndMisses() {
        val t = SessionTally()
        t.rated(card("c1"), "new", 3)
        t.rated(card("c2"), "new", 1)
        t.rated(card("c3"), "review", 1)
        // The missed new card comes back while learning: still one new card learned.
        t.rated(card("c2"), "learning", 3)
        assertEquals(2, t.newLearned)
        assertEquals(listOf("c2", "c3"), t.missedCards.map { it.id })

        t.undo()
        assertEquals(2, t.newLearned)
        t.undo()
        assertEquals(listOf("c2"), t.missedCards.map { it.id })
        t.undo()
        assertEquals(1, t.newLearned)
        assertEquals(emptyList<String>(), t.missedCards.map { it.id })
        t.undo()
        t.undo()
        assertEquals(0, t.newLearned)
    }

    @Test
    fun sourceLinksNameTheNotebookAndPage() {
        val s = CardSource.parse("School/Physics lab.ink#page=p-AB12")
        assertEquals(CardSource("School/Physics lab.ink", "p-AB12"), s)
        assertEquals("Physics lab", s?.title)
        assertEquals("School/Physics lab.ink/p-AB12.svg", s?.svg)
        assertEquals(null, CardSource.parse("Biology/Cell.md"))
        assertEquals(null, CardSource.parse(null))
        val book = """{"pages":[{"id":"p-2","order":"a1"},{"id":"p-1","order":"a0"},{"id":"p-3","order":"a2"}]}"""
        assertEquals(1, CardSource.pageNumber(book, "p-1"))
        assertEquals(3, CardSource.pageNumber(book, "p-3"))
        assertEquals(null, CardSource.pageNumber(book, "p-9"))
        assertEquals(null, CardSource.pageNumber("not json", "p-1"))
    }
}
