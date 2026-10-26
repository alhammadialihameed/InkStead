// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CoreBridgeTest {

    @Test
    fun fallsBackToStubWhenBindingsAreMissing() {
        val version = CoreBridge.loadVersion("uniffi.inkstead_ffi.DoesNotExist")
        assertEquals(CoreBridge.Version(CoreBridge.STUB_VERSION, isNative = false), version)
    }

    @Test
    fun fallsBackToStubWhenTheCallFails() {
        // Present, but coreVersion() throws, as when the native library cannot be loaded.
        val version = CoreBridge.loadVersion(ThrowingBindings::class.java.name)
        assertFalse(version.isNative)
    }

    @Test
    fun usesTheBindingsWhenTheyWork() {
        val version = CoreBridge.loadVersion(WorkingBindings::class.java.name)
        assertEquals("1.2.3", version.value)
        assertTrue(version.isNative)
    }

    @Test
    fun usesTheStubCoreWhenNativeCoreIsMissing() {
        val core = CoreBridge.loadCore("org.inkstead.app.core.DoesNotExist")
        assertTrue(core is StubCore)
        assertFalse(core.isNative)
    }

    @Test
    fun usesTheStubCoreWhenTheLibraryCannotLoad() {
        assertTrue(CoreBridge.loadCore(BrokenCore::class.java.name) is StubCore)
    }
}

object ThrowingBindings {
    @JvmStatic
    fun coreVersion(): String = throw UnsatisfiedLinkError("libinkstead_ffi.so not found")
}

object WorkingBindings {
    @JvmStatic
    fun coreVersion(): String = "1.2.3"
}

/** Looks like NativeCore, but its library is missing. */
object BrokenCore : org.inkstead.app.ink.InkCore by StubCore() {
    override val version: String get() = throw UnsatisfiedLinkError("libinkstead_ffi.so not found")
}
