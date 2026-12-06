// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.sync

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/**
 * Regression tests for OAuth redirect routing, isolation and single-use delivery between cloud
 * sync ([OAuthRedirects]) and OneNote import ([OneNoteRedirects]).
 */
class OAuthRedirectsTest {
    @Before
    fun clearBefore() {
        OAuthRedirects.take()
        OneNoteRedirects.take()
    }

    @After
    fun clearAfter() {
        OAuthRedirects.take()
        OneNoteRedirects.take()
    }

    @Test
    fun routesCloudSyncRedirectsOnlyToOAuthChannel() {
        val urls = listOf(
            "org.inkstead.app:/oauth?code=g1&state=s1",
            "org.inkstead.app://oauth?code=m1&state=s2",
            "org.inkstead.app:///oauth/?code=d1&state=s3",
            "ORG.INKSTEAD.APP://oauth?error=access_denied&state=s4",
        )
        for (url in urls) {
            assertTrue("expected cloud redirect to be accepted: $url", routeOAuthRedirect(url))
            assertEquals(url, OAuthRedirects.urls.value)
            assertNull(OneNoteRedirects.urls.value)
            assertEquals(url, OAuthRedirects.take())
            assertNull(OAuthRedirects.urls.value)
            assertNull(OneNoteRedirects.take())
        }
    }

    @Test
    fun routesOneNoteRedirectsOnlyToOneNoteChannel() {
        val urls = listOf(
            "org.inkstead.app://onenote?code=n1&state=s1",
            "org.inkstead.app:/onenote?code=n2&state=s2",
            "ORG.INKSTEAD.APP://onenote?code=n3&state=s3",
        )
        for (url in urls) {
            assertTrue("expected OneNote redirect to be accepted: $url", routeOAuthRedirect(url))
            assertEquals(url, OneNoteRedirects.urls.value)
            assertNull(OAuthRedirects.urls.value)
            assertEquals(url, OneNoteRedirects.take())
            assertNull(OneNoteRedirects.urls.value)
            assertNull(OAuthRedirects.take())
        }
    }

    @Test
    fun rejectsStrayAndWrongSchemeOrHostUrlsWithoutPopulatingEitherChannel() {
        val rejected = listOf(
            null,
            "",
            "   ",
            "https://evil.example/oauth?code=1&state=2",
            "https://evil.example/onenote?code=1&state=2",
            "org.inkstead.app:/other?code=1&state=2",
            "org.inkstead.app://other?code=1&state=2",
            "org.other.app://oauth?code=1&state=2",
            "org.other.app://onenote?code=1&state=2",
            "inkstead://pair?v=1",
        )
        for (url in rejected) {
            assertFalse("expected rejection for $url", routeOAuthRedirect(url))
            assertFalse("expected OAuthRedirects rejection for $url", OAuthRedirects.deliver(url))
            assertFalse("expected OneNoteRedirects rejection for $url", OneNoteRedirects.deliver(url))
            assertNull(OAuthRedirects.urls.value)
            assertNull(OneNoteRedirects.urls.value)
        }
    }

    @Test
    fun channelsStayIsolatedAcrossDeliveriesAndInvalidUrls() {
        val cloudUrl = "org.inkstead.app://oauth?code=c1&state=sc1"
        val oneNoteUrl = "org.inkstead.app://onenote?code=n1&state=sn1"

        assertTrue(routeOAuthRedirect(cloudUrl))
        assertTrue(routeOAuthRedirect(oneNoteUrl))

        // Direct cross-delivery and stray URLs never overwrite a waiting redirect.
        assertFalse(OAuthRedirects.deliver(oneNoteUrl))
        assertFalse(OneNoteRedirects.deliver(cloudUrl))
        assertFalse(routeOAuthRedirect("https://evil.example/oauth?code=bad"))
        assertFalse(routeOAuthRedirect("org.inkstead.app://other?code=bad"))

        // Taking from one channel leaves the other intact.
        assertEquals(oneNoteUrl, OneNoteRedirects.take())
        assertNull(OneNoteRedirects.urls.value)
        assertEquals(cloudUrl, OAuthRedirects.urls.value)

        assertEquals(cloudUrl, OAuthRedirects.take())
        assertNull(OAuthRedirects.urls.value)
    }

    @Test
    fun redirectsAreSingleUseAndLatestWinsBeforeTake() {
        assertNull(OAuthRedirects.take())
        assertNull(OneNoteRedirects.take())

        val firstCloud = "org.inkstead.app:/oauth?code=old&state=s1"
        val secondCloud = "org.inkstead.app://oauth?code=new&state=s2"
        assertTrue(OAuthRedirects.deliver(firstCloud))
        assertTrue(OAuthRedirects.deliver(secondCloud))
        assertEquals(secondCloud, OAuthRedirects.take())
        assertNull(OAuthRedirects.take())
        assertNull(OAuthRedirects.urls.value)

        val firstOneNote = "org.inkstead.app://onenote?code=old&state=n1"
        val secondOneNote = "org.inkstead.app://onenote?code=new&state=n2"
        assertTrue(OneNoteRedirects.deliver(firstOneNote))
        assertTrue(OneNoteRedirects.deliver(secondOneNote))
        assertEquals(secondOneNote, OneNoteRedirects.take())
        assertNull(OneNoteRedirects.take())
        assertNull(OneNoteRedirects.urls.value)
    }
}
