// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.inkstead.app.library.PairingAnswers.Result
import org.junit.Assert.assertEquals
import org.junit.Test
import java.lang.reflect.Proxy

/** An answer goes only to the request the person saw, and never while the app is locked. */
class PairingAnswersTest {
    private val first = PairingRequest("Tablet A", "android", "111111")
    private val other = PairingRequest("Tablet B", "android", "222222")
    private var waiting: PairingRequest? = first
    private val answers = mutableListOf<Boolean>()

    /** Only the two calls that matter here; anything else fails the test. */
    private val sync = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(LibrarySync::class.java)) { _, method, args ->
        when (method.name) {
            "pairingRequest" -> waiting
            "answerPairing" -> {
                answers += args[0] as Boolean
                null
            }
            else -> throw AssertionError("unexpected call: ${method.name}")
        }
    } as LibrarySync

    @Test
    fun theRequestThePersonSawIsAnswered() {
        assertEquals(Result.Sent, PairingAnswers.answer(sync, first, true) { false })
        assertEquals(Result.Sent, PairingAnswers.answer(sync, first, false) { false })
        assertEquals(listOf(true, false), answers)
    }

    @Test
    fun nothingIsAnsweredWhileTheAppIsLocked() {
        assertEquals(Result.Locked, PairingAnswers.answer(sync, first, true) { true })
        assertEquals(Result.Locked, PairingAnswers.answer(sync, first, false) { true })
        assertEquals(emptyList<Boolean>(), answers)
    }

    @Test
    fun aRequestThatTookItsPlaceIsNotAnswered() {
        waiting = other
        assertEquals(Result.Gone, PairingAnswers.answer(sync, first, true) { false })
        // The same device that asks again has another code.
        waiting = first.copy(confirmCode = "333333")
        assertEquals(Result.Gone, PairingAnswers.answer(sync, first, true) { false })
        waiting = null
        assertEquals(Result.Gone, PairingAnswers.answer(sync, first, true) { false })
        assertEquals(emptyList<Boolean>(), answers)
    }

    @Test
    fun theLockIsCheckedAfterTheRequest() {
        // The app locks while the request is read: the tap doesn't get through.
        var locked = false
        val slow = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(LibrarySync::class.java)) { _, method, _ ->
            when (method.name) {
                "pairingRequest" -> first.also { locked = true }
                else -> throw AssertionError("answered while locked")
            }
        } as LibrarySync
        assertEquals(Result.Locked, PairingAnswers.answer(slow, first, true) { locked })
    }
}
