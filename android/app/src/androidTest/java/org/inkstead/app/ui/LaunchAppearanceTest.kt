// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.content.Intent
import android.os.SystemClock
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.MainActivity
import org.inkstead.app.lumen.LumenFlags
import org.inkstead.app.lumen.ReadingShot
import org.junit.Test

/** Capture the actual activity window, including its edge-to-edge system bars. */
class LaunchAppearanceTest {
    @Test fun launchWithAndWithoutThePreview() {
        val runner = InstrumentationRegistry.getInstrumentation()
        val args = InstrumentationRegistry.getArguments()
        val preview = LumenFlags.allForThisRun
        try {
            for (enabled in listOf(false, true)) {
                LumenFlags.allForThisRun = false
                val intent = Intent(runner.targetContext, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    .putExtra("lumen.all", enabled)
                ActivityScenario.launch<MainActivity>(intent).use { scenario ->
                    scenario.onActivity { check(LumenFlags.allForThisRun == enabled) }
                    if (args.getString("lumenShots") == "true") {
                        SystemClock.sleep(2500)
                        ReadingShot.Light.save("launch", if (enabled) "lumen" else "classic")
                    }
                }
            }
        } finally {
            LumenFlags.allForThisRun = preview
        }
    }
}
