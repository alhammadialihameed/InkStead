// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.launcher

import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertWidthIsAtLeast
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.lumen.settings.AppIconChoices
import org.inkstead.app.lumen.settings.LumenAppIconPicker
import org.junit.Rule
import org.junit.Test

class LauncherPickerTest {
    @get:Rule val compose = createComposeRule()

    @Test fun flagOffHidesPicker() {
        compose.setContent { InksteadTheme { LumenAppIconPicker() } }
        compose.onNodeWithTag("lumenAppIcons").assertDoesNotExist()
    }

    @Test fun eachChoiceIsNamedLargeAndSelectable() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val choice = mutableStateOf(LauncherIcon.Lumen)
        val enabled = mutableStateOf(true)
        compose.setContent {
            InksteadTheme { AppIconChoices(choice.value, enabled.value) { choice.value = it } }
        }
        for (icon in LauncherIcon.entries) {
            compose.onNodeWithTag("appIcon-${icon.alias}")
                .assertContentDescriptionEquals(context.getString(icon.label))
                .assertHeightIsAtLeast(48.dp).assertWidthIsAtLeast(48.dp)
                .performClick().assertIsSelected()
        }
        compose.runOnIdle { enabled.value = false }
        for (icon in LauncherIcon.entries) {
            compose.onNodeWithTag("appIcon-${icon.alias}").assertIsNotEnabled()
        }
    }
}
