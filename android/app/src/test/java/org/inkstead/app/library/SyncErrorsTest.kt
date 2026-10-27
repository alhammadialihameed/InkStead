// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SyncErrorsTest {
    @Test
    fun anExpiredCodeIsRecognised() {
        val raw = "detail=sync: This code is no longer valid. Show a new code on your other device. (HTTP error: 429 Too Many Requests)"
        assertEquals(SyncErrors.Kind.CodeExpired, SyncErrors.kind(raw))
        assertEquals(SyncErrors.Kind.CodeExpired, SyncErrors.kind("sync: This code is no longer valid. Show a new code on your other device."))
    }

    @Test
    fun otherErrorsStayOther() {
        assertEquals(SyncErrors.Kind.Other, SyncErrors.kind("sync: The other device did not add this one."))
        assertEquals(SyncErrors.Kind.Other, SyncErrors.kind(null))
    }

    @Test
    fun cleanDropsTheWrapping() {
        assertEquals("The other device did not add this one.", SyncErrors.clean("detail=sync: The other device did not add this one."))
        assertEquals("enter the server address too", SyncErrors.clean("detail=enter the server address too"))
        assertEquals("plain", SyncErrors.clean("plain"))
        assertNull(SyncErrors.clean("detail=  "))
        assertNull(SyncErrors.clean(null))
    }
}
