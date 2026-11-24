// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.json.JSONObject
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The recorded touches through NativePageTouch, the adapter the app uses, on the core built for
 * this computer (see TouchReplayTest). Gradle runs it in a task of its own
 * (testDebugTouchReplayOnCore, after testDebugUnitTest), the only one that loads the core.
 */
class TouchReplayOnCoreTest {
    /**
     * The adapter the app uses (NativePageTouch on the core's touch model, through the bindings),
     * found by name as the app finds it. Without the core's bindings in this build there is none.
     */
    private fun nativeFactory(): PageTouchFactory? = runCatching {
        Class.forName(PageTouches.NATIVE_CLASS).getField("INSTANCE").get(null) as PageTouchFactory
    }.getOrNull()

    @Test
    fun everyRecordedTouchMeansWhatItMeansInTheCoreThroughTheAppsAdapter() {
        val factory = nativeFactory()
        org.junit.Assume.assumeTrue("this build has no core bindings", factory != null)
        val host = System.getProperty("inkstead.hostCore")
        val failures = TouchReplayTest().replays().flatMap { f ->
            val model = runCatching { factory!!.newModel(null) }.getOrElse {
                throw AssertionError("the core for this computer did not load from $host: $it", it)
            }
            TouchReplayTest().differences(model, JSONObject(f.readText())).take(3).map { "${f.nameWithoutExtension}: $it" }
        }
        assertTrue(failures.joinToString("\n"), failures.isEmpty())
    }

}
