// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen

import android.app.LocaleManager
import android.os.LocaleList
import androidx.compose.material3.Text
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.test.core.app.ActivityScenario
import androidx.test.filters.SdkSuppress
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.testing.ContentFragmentActivity
import org.inkstead.app.ui.sync.relativeTime
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

class AppRelativeTimeTest {
    @get:Rule val compose = createEmptyComposeRule()

    /** The train's English system stays English. Use Android's per-app language, including activity resources. */
    @Test
    @SdkSuppress(minSdkVersion = 33)
    fun arabicAppOnEnglishSystem() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val manager = checkNotNull(context.getSystemService(LocaleManager::class.java))
        assertEquals("en", manager.systemLocales[0].language)
        val before = manager.applicationLocales
        try {
            manager.applicationLocales = LocaleList.forLanguageTags("ar")
            ContentFragmentActivity.content = {
                Text(LocalConfiguration.current.locales[0].language + " " + relativeTime(3_600_000L, 7_200_000L))
            }
            ActivityScenario.launch(ContentFragmentActivity::class.java).use {
                compose.onNodeWithText("ar ", substring = true).assertExists()
                compose.onNodeWithText("ساعة", substring = true).assertExists()
                compose.onNodeWithText("ago", substring = true).assertDoesNotExist()
                assertEquals("en", manager.systemLocales[0].language)
            }
        } finally {
            ContentFragmentActivity.content = {}
            manager.applicationLocales = before
        }
    }
}
