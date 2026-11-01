// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import java.nio.file.Files
import java.util.concurrent.Executor
import kotlinx.coroutines.runBlocking
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class QuizTest {
    private val questions = listOf(
        QuizQuestionInfo("q1", "choice", "Which organelle makes ATP?", options = listOf("Ribosome", "Mitochondrion"), correct = listOf(1)),
        QuizQuestionInfo("q2", "true-false", "True or false?", statement = "The nucleus contains DNA.", correct = listOf(0)),
        QuizQuestionInfo("q3", "type", "What is the capital of Iraq?", accepted = listOf("Baghdad", "بغداد")),
        QuizQuestionInfo("q4", "match", "Match", left = listOf("ATP", "DNA"), right = listOf("nucleus", "mitochondrion"), pairOf = listOf(1, 0), cards = listOf("c_1", "c_2")),
        QuizQuestionInfo("q5", "write", "Draw a cell", accepted = listOf("membrane")),
    )

    private fun withModel(block: suspend (QuizModel) -> Unit) {
        val dir = Files.createTempDirectory("quiz").toFile()
        val repo = InkRepository(StubCore(), dir.absolutePath, null, { null }, Executor { it.run() })
        runBlocking { block(QuizModel(repo, QuizInfo("Quizzes/Biology Ch3.md", "Biology Ch3", questions), countsAsReview = false)) }
        dir.deleteRecursively()
    }

    @Test
    fun eachKindIsGraded() = withModel { m ->
        m.chosen = 0
        m.check()
        assertEquals(false, m.checked)
        m.next(0)

        m.chosen = 0
        m.check()
        assertEquals(true, m.checked)
        m.next(0)

        // One letter off asks the user, who counts it.
        m.typed = "Bagdad"
        m.check()
        assertTrue(m.almost)
        assertNull(m.checked)
        m.finish(true)
        assertEquals(true, m.checked)
        m.next(0)

        m.pairs[0] = 1
        m.pairs[1] = 0
        m.check()
        assertEquals(true, m.checked)
        assertEquals(listOf("c_1", "c_2"), m.answers.last().cards)
        m.next(0)

        // A written answer: show the answer, then the user grades it.
        m.check()
        assertTrue(m.revealed)
        assertNull(m.checked)
        m.finish(false)
        m.next(0)

        assertTrue(m.finished)
        assertEquals(3, m.result?.score)
        assertEquals(5, m.result?.of)
    }

    @Test
    fun practiceMistakesKeepsTheWrongQuestions() = withModel { m ->
        m.chosen = 0
        m.check()
        m.next(0)
        m.end()
        m.practiceMistakes()
        assertEquals(listOf("q1"), m.quiz.questions.map { it.id })
        assertFalse(m.finished)
        assertEquals(0, m.answers.size)
    }

    @Test
    fun theTimeLimitCountsDown() = withModel { m ->
        assertNull(m.remaining(m.startMs))
        val timed = QuizModel(InkRepository(StubCore(), Files.createTempDirectory("quiz").toFile().absolutePath, null, { null }, Executor { it.run() }), QuizInfo("deck:", "All", questions, timeLimit = 600), false)
        assertEquals(600, timed.remaining(timed.startMs))
        assertEquals(0, timed.remaining(timed.startMs + 700_000))
    }

    @Test
    fun stubChecksAnswersAndQuizzesDecks() {
        assertEquals("right", StubStudy.checkAnswer(" baghdad ", listOf("Baghdad")))
        assertEquals("almost", StubStudy.checkAnswer("Bagdad", listOf("Baghdad")))
        assertEquals("wrong", StubStudy.checkAnswer("Basra", listOf("Baghdad")))
        val study = StubStudyLibrary()
        val quiz = study.quizFromDeck("biology", QuizSettings(), 0)
        assertEquals("deck:biology", quiz.source)
        assertTrue(quiz.isDeck)
        assertEquals(2, quiz.questions.size)
        val result = study.quizFinish(quiz.source, listOf(QuizAnswerInfo("q", listOf("c_1"), true)), countsAsReview = true, nowMs = 5)
        assertEquals(1, result.score)
        assertEquals(1, study.summary("", 0).ratings)
        assertEquals(listOf(result), study.quizResults(quiz.source))
    }

    @Test
    fun answersReadAsText() {
        assertEquals("Mitochondrion", answerText(questions[0], "True", "False"))
        assertEquals("True", answerText(questions[1], "True", "False"))
        assertEquals("Baghdad | بغداد", answerText(questions[2], "True", "False"))
        assertEquals("ATP → mitochondrion\nDNA → nucleus", answerText(questions[3], "True", "False"))
    }
}
