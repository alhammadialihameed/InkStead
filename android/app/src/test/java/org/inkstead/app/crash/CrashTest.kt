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

    /** One build for every store (PLT-03): the installer names the channel. */
    @Test
    fun theChannelComesFromTheStoreThatInstalledTheApp() {
        assertEquals("dev", CrashChannel.of(debug = true, installer = "com.android.vending"))
        assertEquals("play", CrashChannel.of(debug = false, installer = "com.android.vending"))
        assertEquals("fdroid", CrashChannel.of(debug = false, installer = "org.fdroid.fdroid"))
        assertEquals("fdroid", CrashChannel.of(debug = false, installer = "com.looker.droidify"))
        assertEquals("appgallery", CrashChannel.of(debug = false, installer = "com.huawei.appmarket"))
        assertEquals("github", CrashChannel.of(debug = false, installer = null))
        assertEquals("github", CrashChannel.of(debug = false, installer = "com.google.android.packageinstaller"))
    }

    @Test
    fun endpointsReadBackAsTheCoreStoresThem() {
        assertEquals(CrashEndpoint(), CrashEndpoint.parse(null))
        assertEquals("privacy.crashReports.endpoint", CrashEndpoint.KEY)
        val mail = CrashEndpoint(CrashEndpoint.Kind.Email, "me@example.org")
        assertEquals("mailto:me@example.org", mail.value())
        assertEquals(mail, CrashEndpoint.parse(mail.value()))
        assertEquals(CrashEndpoint(CrashEndpoint.Kind.Email), CrashEndpoint.parse("mailto:"))
        assertEquals(CrashEndpoint(CrashEndpoint.Kind.Email), CrashEndpoint.parse("email"))
        val custom = CrashEndpoint(CrashEndpoint.Kind.Custom, "https://key@crash.example.org/4")
        assertEquals(custom, CrashEndpoint.parse(custom.value()))
        assertTrue(custom.valid)
        assertFalse(CrashEndpoint(CrashEndpoint.Kind.Custom, "https://crash.example.org/4").valid)
        assertTrue(mail.valid)
        assertFalse(CrashEndpoint(CrashEndpoint.Kind.Email).valid)
        assertFalse(CrashEndpoint(CrashEndpoint.Kind.Email, "   ").valid)
        assertFalse(CrashEndpoint(CrashEndpoint.Kind.Email, "nobody").valid)

        val builtInEmailSupport = object : CrashSupport {
            override fun install(dir: String, context: CrashContext, nowMs: Long): CrashService = error("unused")
            override fun log(event: String, code: String?) = Unit
            override val hasBuiltInServer: Boolean = false
            override fun isEndpointValid(endpoint: CrashEndpoint): Boolean =
                endpoint.kind == CrashEndpoint.Kind.Email && (endpoint.address.isBlank() || '@' in endpoint.address)
            override fun testPanic() = Unit
        }
        assertTrue(CrashEndpoint(CrashEndpoint.Kind.Email).isValid(builtInEmailSupport))
        assertFalse(CrashEndpoint(CrashEndpoint.Kind.Email, "nobody").isValid(builtInEmailSupport))

        val brokenNativeSupport = object : CrashSupport {
            override fun install(dir: String, context: CrashContext, nowMs: Long): CrashService = error("unused")
            override fun log(event: String, code: String?) = Unit
            override val hasBuiltInServer: Boolean = false
            override fun isEndpointValid(endpoint: CrashEndpoint): Boolean = throw UnsatisfiedLinkError("no native lib")
            override fun testPanic() = Unit
        }
        assertFalse(CrashEndpoint(CrashEndpoint.Kind.Email).isValid(brokenNativeSupport))
        assertTrue(mail.isValid(brokenNativeSupport))
        assertFalse(CrashEndpoint(CrashEndpoint.Kind.Email).isValid(null))
        assertTrue(mail.isValid(null))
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

    @Test
    fun aMainThreadBlockedForFiveSecondsIsReportedOnce() {
        var now = 1_000L
        val queue = ArrayDeque<Runnable>()
        val reports = mutableListOf<Pair<List<String>, Long>>()
        val stack = arrayOf(StackTraceElement("org.inkstead.app.Slow", "load", "Slow.kt", 12))
        val dog = AnrWatchdog(
            post = { queue.addLast(it) },
            mainStack = { stack },
            uptimeMs = { now },
            onFreeze = { frames, blocked -> reports += frames to blocked },
        )
        fun runMain() = generateSequence { queue.removeFirstOrNull() }.forEach { it.run() }

        // A main thread that answers: never a report.
        repeat(5) {
            now += dog.step()
            runMain()
        }
        assertTrue(reports.isEmpty())

        // It hangs: after 5 s one report with its stack, however long it stays stuck.
        now += dog.step()
        repeat(20) { now += dog.step() }
        assertEquals(1, reports.size)
        assertEquals(listOf("org.inkstead.app.Slow.load(Slow.kt:12)"), reports[0].first)
        assertTrue(reports[0].second >= AnrWatchdog.TIMEOUT_MS)

        // It answers again, then hangs again: a second freeze, a second report.
        runMain()
        now += dog.step()
        repeat(10) { now += dog.step() }
        assertEquals(2, reports.size)
    }

    @Test
    fun aDebuggerHoldingTheAppIsNoFreeze() {
        var now = 1L
        var reported = false
        val dog = AnrWatchdog(
            post = {},
            mainStack = { emptyArray() },
            uptimeMs = { now },
            paused = { true },
            onFreeze = { _, _ -> reported = true },
        )
        repeat(10) { now += dog.step() }
        assertFalse(reported)
    }

    @Test
    fun aFreezeReportIsAnAnrWithTheMapping() {
        val images = CrashImages.proguardLines(" 6a0c2b8e-1f3d-3c55-9a7b-0123456789ab\n")
        assertEquals(listOf("image type=proguard uuid=6a0c2b8e-1f3d-3c55-9a7b-0123456789ab"), images)
        assertTrue(CrashImages.proguardLines(null).isEmpty())
        assertTrue(CrashImages.proguardLines("not a uuid").isEmpty())
        val report = AnrWatchdog.report(listOf("a.b.c(SourceFile:3)"), 6_200, 99, early = true, images = images)
        assertEquals("anr", report.kind)
        assertEquals("ANR", report.type)
        assertEquals("main thread blocked for 6 s", report.message)
        assertEquals(listOf("a.b.c(SourceFile:3)") + images, report.frames)
        // Through the pending file and back, as the next launch reads it.
        assertEquals(report, PendingCrashes.decode(PendingCrashes.encode(report)))
    }
}
