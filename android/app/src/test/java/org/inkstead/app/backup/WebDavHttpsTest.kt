// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.backup

import kotlinx.coroutines.runBlocking
import org.inkstead.app.ink.StubSync
import org.inkstead.app.library.InsecureTransportException
import org.inkstead.app.library.isInsecureTransport
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/** #877: plain http:// only on the person's own network; "Edit address" is decided on the error's kind. */
class WebDavHttpsTest {

    @Test
    fun theRefusalIsKnownByItsKindNeverByItsSentence() {
        assertTrue(InsecureTransportException("x").isInsecureTransport())
        assertTrue(RuntimeException("wrapped", InsecureTransportException("x")).isInsecureTransport())
        assertFalse(IllegalStateException("Use an https:// address. Plain http:// works only for a server on your own network.").isInsecureTransport())
    }

    @Test
    fun theStubRefusesPlainHttpOutsideTheHomeNetwork() {
        val sync = StubSync()
        try {
            sync.enableWebDavSync("http://cloud.example.org/dav/", "ali", "app", "Tablet", "android")
            fail("plain http to a public server was accepted")
        } catch (e: InsecureTransportException) {
            assertTrue(e.isInsecureTransport())
        }
        assertNull(sync.webDavSyncAccount())
        try {
            sync.enableWebDavSync("https://x.org/", "ali", "wrong", "Tablet", "android")
            fail("a wrong password was accepted")
        } catch (e: IllegalStateException) {
            assertFalse(e.isInsecureTransport())
        }
        sync.enableWebDavSync("http://nas.local/dav/", "ali", "app", "Tablet", "android")
        assertEquals("http://nas.local/dav/", sync.webDavSyncAccount()?.first)
        assertFalse(sync.webDavNeedsHttps())
    }

    @Test
    fun theRunningSyncSaysWhenItNeedsHttpsUntilSetUpAgainOrOff() {
        val sync = StubSync()
        assertFalse(sync.webDavNeedsHttps())
        sync.enableWebDavSync("http://192.168.1.4/dav/", "ali", "app", "Tablet", "android")
        sync.webDavStoppedOnHttp = true
        assertTrue(sync.webDavNeedsHttps())
        sync.enableWebDavSync("https://x.org/dav/", "ali", "app", "Tablet", "android")
        assertFalse(sync.webDavNeedsHttps())
        sync.webDavStoppedOnHttp = true
        sync.disableWebDavSync()
        assertFalse(sync.webDavNeedsHttps())
    }

    @Test
    fun editAddressPutsBackTheAttemptElseTheRunningSyncs() {
        assertEquals("http://a.example/dav", WebDavEditAddress.address("http://a.example/dav", "http://b.example/dav" to "ali"))
        assertEquals("http://b.example/dav", WebDavEditAddress.address(null, "http://b.example/dav" to "ali"))
        assertNull(WebDavEditAddress.address(null, null))
    }

    @Test
    fun aNextcloudServerOnPlainHttpFailsAsInsecure() = runBlocking {
        val flow = NextcloudSignIn(
            begin = { throw InsecureTransportException("Use an https:// address.") },
            poll = { null },
            open = { true },
        )
        flow.start("http://cloud.example.org")
        val failed = flow.phase as NextcloudSignIn.Phase.Failed
        assertTrue(failed.insecure)
        val other = NextcloudSignIn(begin = { throw IllegalStateException("sync: no") }, poll = { null }, open = { true })
        other.start("https://cloud.example.org")
        assertFalse((other.phase as NextcloudSignIn.Phase.Failed).insecure)
    }
}
