// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.crash

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.nio.file.Files

/** Crash reporting without tracking (M9, PLT-14): the rules the app keeps itself. */
class CrashTest {
    @Test
    fun theSettingDefaultsToAskAndNeverSendsWithoutATap() {
        assertEquals(CrashSetting.Ask, CrashSetting.parse(null))
        assertEquals(CrashSetting.Ask, CrashSetting.parse("nonsense"))
        assertEquals(CrashSetting.Always, CrashSetting.parse(" always "))
        assertEquals("privacy.crashReports", CrashSetting.KEY)
        // "Not now", even with the box ticked: nothing goes, the setting stays.
        assertEquals(CrashSetting.Ask to false, CrashPromptRules.answer(CrashSetting.Ask, send = false, alwaysTicked = true))
        // Send without the box: this one only.
        assertEquals(CrashSetting.Ask to true, CrashPromptRules.answer(CrashSetting.Ask, send = true, alwaysTicked = false))
        assertEquals(CrashSetting.Always to true, CrashPromptRules.answer(CrashSetting.Ask, send = true, alwaysTicked = true))
    }

    @Test
    fun endpointsReadBackAsTheCoreStoresThem() {
        assertEquals(CrashEndpoint(), CrashEndpoint.parse(null))
        assertEquals("privacy.crashReports.endpoint", CrashEndpoint.KEY)
        val mail = CrashEndpoint(CrashEndpoint.Kind.Email, "me@example.org")
        assertEquals("mailto:me@example.org", mail.value())
        assertEquals(mail, CrashEndpoint.parse(mail.value()))
        val custom = CrashEndpoint(CrashEndpoint.Kind.Custom, "https://key@crash.example.org/4")
        assertEquals(custom, CrashEndpoint.parse(custom.value()))
        assertTrue(custom.valid)
        assertFalse(CrashEndpoint(CrashEndpoint.Kind.Custom, "https://crash.example.org/4").valid)
        assertTrue(CrashEndpoint(CrashEndpoint.Kind.Email).valid)
        assertFalse(CrashEndpoint(CrashEndpoint.Kind.Email, "nobody").valid)
    }

    @Test
    fun aCaughtCrashSurvivesAsAFileUntilTheCoreTakesIt() {
        val error = IllegalStateException("line one\nline two", RuntimeException("cause"))
        val crash = CaughtCrash("kotlin-exception", error.javaClass.name, error.message!!, PendingCrashes.frames(error), 42L, early = true)
        val back = PendingCrashes.decode(PendingCrashes.encode(crash))!!
        assertEquals("line one line two", back.message)
        assertEquals(crash.frames.size, back.frames.size)
        assertTrue(back.frames.any { it.startsWith("Caused by: java.lang.RuntimeException") })
        assertTrue(back.early)
        assertNull(PendingCrashes.decode("short"))

        val dir = Files.createTempDirectory("crash").toFile()
        PendingCrashes.write(dir, crash)
        PendingCrashes.write(dir, crash.copy(createdMs = 43L))
        val taken = mutableListOf<Long>()
        // The core refuses the first one this time: it stays for the next launch.
        PendingCrashes.drain(dir) { c -> taken += c.createdMs; c.createdMs != 42L }
        assertEquals(listOf(42L, 43L), taken)
        assertEquals(1, dir.listFiles()!!.size)
        PendingCrashes.drain(dir) { true }
        assertEquals(0, dir.listFiles()!!.size)
    }

    @Test
    fun anAnrKeepsTheMainThreadOnly() {
        val trace = """
            ----- pid 123 at 2026-11-02 -----
            "main" prio=5 tid=1 Sleeping
              | group="main" sCount=1
              at java.lang.Thread.sleep(Native method)
              at org.inkstead.app.MainActivity.onCreate(MainActivity.kt:40)
              native: #00 pc 000000000004f5c8  /apex/com.android.runtime/lib64/bionic/libc.so

            "Signal Catcher" daemon prio=10 tid=2 Runnable
              at some.Other.thread(Other.kt:1)
        """.trimIndent()
        val frames = AnrTrace.mainFrames(trace)
        assertEquals(3, frames.size)
        assertTrue(frames[1].contains("MainActivity.kt:40"))
        assertTrue(AnrTrace.mainFrames("nothing").isEmpty())
        assertEquals("abc", AnrTrace.readStart("abc".byteInputStream()))
    }

    @Test
    fun safeModeLeavesTheAiOut() {
        SafeMode.active = true
        try {
            assertNull(org.inkstead.app.ai.AiBridge.support)
        } finally {
            SafeMode.active = false
        }
    }

    @Test
    fun withoutBindingsThereIsNoCrashCore() {
        assertNull(CrashBridge.load("org.inkstead.app.core.NoSuchCrash"))
        assertFalse(SafeMode.active)
    }
}
