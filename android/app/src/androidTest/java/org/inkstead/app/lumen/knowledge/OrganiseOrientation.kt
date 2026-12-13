// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.knowledge

import android.app.UiAutomation
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.AfterClass
import org.junit.BeforeClass

/** Rotate before the activity starts, leaving the normal test configuration alone. */
abstract class OrganiseOrientation {
    companion object {
        private val portrait get() = InstrumentationRegistry.getArguments().getString("lumenPortrait") == "true"

        @BeforeClass @JvmStatic
        fun rotateTablet() {
            if (portrait) {
                val runner = InstrumentationRegistry.getInstrumentation()
                check(runner.uiAutomation.setRotation(UiAutomation.ROTATION_FREEZE_90))
                runner.waitForIdleSync()
            }
        }

        @AfterClass @JvmStatic
        fun restoreTablet() {
            if (portrait) {
                val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
                try {
                    automation.setRotation(UiAutomation.ROTATION_FREEZE_0)
                } finally {
                    automation.setRotation(UiAutomation.ROTATION_UNFREEZE)
                }
            }
        }
    }
}
