// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.share

import android.content.res.Configuration
import android.graphics.Bitmap
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.util.Locale
import org.inkstead.app.design.InksteadTheme

internal val exchangeReview get() = InstrumentationRegistry.getArguments().getString("exchangeReview")

@Composable
internal fun ReviewTheme(content: @Composable () -> Unit) {
    val variant = exchangeReview
    if (variant == null) {
        InksteadTheme(content = content)
        return
    }
    val config = Configuration(LocalConfiguration.current).apply {
        setLocale(if (variant == "ar") Locale.forLanguageTag("ar") else Locale.ENGLISH)
    }
    val context = LocalContext.current.createConfigurationContext(config)
    CompositionLocalProvider(
        LocalContext provides context,
        LocalConfiguration provides config,
        LocalResources provides context.resources,
        LocalLayoutDirection provides if (variant == "ar") LayoutDirection.Rtl else LayoutDirection.Ltr,
    ) { InksteadTheme(darkTheme = variant == "dark", content = content) }
}

internal fun ComposeTestRule.reviewShot(area: String) {
    val variant = exchangeReview ?: return
    waitForIdle()
    val runner = InstrumentationRegistry.getInstrumentation()
    val directory = File(runner.targetContext.filesDir, "lumen-review/exchange").apply { mkdirs() }
    // Allow the compositor to present the settled frame, including dialog windows.
    android.os.SystemClock.sleep(900)
    val image = checkNotNull(runner.uiAutomation.takeScreenshot())
    try {
        File(directory, "$area-$variant.png").outputStream().use {
            check(image.compress(Bitmap.CompressFormat.PNG, 100, it))
        }
    } finally {
        image.recycle()
    }
}
