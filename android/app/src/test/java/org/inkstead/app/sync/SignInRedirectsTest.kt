// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.sync

import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.mapNotNull
import kotlinx.coroutines.runBlocking
import org.inkstead.app.library.LinkQuery
import org.inkstead.app.library.OneNoteConfig
import org.inkstead.app.library.TransportText
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** A redirect anyone can send never stops, finishes or replaces the sign-in that is waiting. */
class SignInRedirectsTest {
    private val cloud = SignInRedirects(TransportText::isOAuthRedirect)
    private val oneNote = SignInRedirects(OneNoteConfig::isRedirect)

    private fun redirect(state: String) = "org.inkstead.app:/oauth?code=abc&state=$state"

    @Test
    fun aFalseRedirectLeavesTheRealOneToFinish() {
        cloud.expect("real")
        assertTrue(cloud.deliver(redirect("false")))
        assertNull(cloud.take("real"))
        assertTrue(cloud.deliver(redirect("real")))
        // Another false one after it doesn't push it out.
        repeat(50) { cloud.deliver(redirect("false$it")) }
        assertEquals(redirect("real"), cloud.take("real"))
        assertNull(cloud.take("real"))
    }

    @Test
    fun aRedirectOfAnEarlierSignInDoesNotCount() {
        cloud.deliver(redirect("old"))
        cloud.expect("new")
        assertEquals(emptyList<String>(), cloud.urls.value)
        cloud.deliver(redirect("old"))
        assertNull(cloud.take("new"))
        // The earlier screen closing doesn't stop the new sign-in.
        cloud.forget("old")
        cloud.deliver(redirect("new"))
        assertEquals(redirect("new"), cloud.take("new"))
    }

    @Test
    fun afterARestartTheRealRedirectIsStillFound() {
        // The app started because of a redirect; the screen that waits for it isn't there yet.
        cloud.deliver(redirect("false"))
        cloud.deliver(redirect("real"))
        cloud.deliver(redirect("other"))
        cloud.expect("real")
        assertEquals(redirect("real"), cloud.take("real"))
    }

    @Test
    fun damagedRedirectsNeverCount() {
        cloud.expect("real")
        for (url in listOf(
            "org.inkstead.app:/oauth",
            "org.inkstead.app:/oauth?code=abc",
            "org.inkstead.app:/oauth?state=",
            "org.inkstead.app:/oauth?state=%zz",
            "org.inkstead.app:/oauth?state=%",
            "org.inkstead.app:/oauth?state=real&state=real",
            "org.inkstead.app:/oauth?state=real&x=" + "a".repeat(LinkQuery.MAX_LENGTH),
        )) {
            assertTrue(url.take(60), cloud.deliver(url))
            assertNull(url.take(60), cloud.take("real"))
        }
        assertFalse(cloud.deliver(null))
        assertFalse(cloud.deliver("https://example.org/oauth?state=real"))
    }

    @Test
    fun oneNoteSkipsAFalseRedirectAndWaitsForItsOwn() = runBlocking {
        oneNote.expect("real")
        oneNote.deliver("org.inkstead.app://onenote?code=x&state=false")
        oneNote.deliver("org.inkstead.app://onenote?code=y&state=real")
        // As the import sheet waits.
        val url = oneNote.urls.mapNotNull { oneNote.take("real") }.first()
        assertEquals("org.inkstead.app://onenote?code=y&state=real", url)
        // A cloud redirect isn't a OneNote one.
        assertFalse(oneNote.deliver(redirect("real")))
    }
}
