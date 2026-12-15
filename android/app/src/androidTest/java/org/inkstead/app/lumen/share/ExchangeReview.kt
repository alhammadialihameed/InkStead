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
import org.inkstead.app.lumen.LumenTestTheme

internal val exchangeReview get() = InstrumentationRegistry.getArguments().getString("exchangeReview")

@Composable
internal fun ReviewTheme(content: @Composable () -> Unit) {
    val variant = exchangeReview
    if (variant == null) {
        LumenTestTheme(content = content)
        return
    }
    val config = Configuration(LocalConfiguration.current).apply {
        setLocale(if (variant == "ar") Locale.forLanguageTag("ar") else Locale.ENGLISH)
    }
    val context = LocalContext.current.createConfigurationContext(config)
    // The localized context is no activity: launchers keep the activity's registry.
    val registry = androidx.activity.compose.LocalActivityResultRegistryOwner.current
    val keep: Array<androidx.compose.runtime.ProvidedValue<*>> =
        if (registry != null) arrayOf(androidx.activity.compose.LocalActivityResultRegistryOwner provides registry) else emptyArray()
    CompositionLocalProvider(
        *keep,
        androidx.compose.ui.platform.LocalDensity provides reviewDensity(),
        LocalContext provides context,
        LocalConfiguration provides config,
        LocalResources provides context.resources,
        LocalLayoutDirection provides if (variant == "ar") LayoutDirection.Rtl else LayoutDirection.Ltr,
    ) { LumenTestTheme(darkTheme = variant == "dark", content = content) }
}

internal fun ComposeTestRule.reviewShot(area: String) {
    val variant = exchangeReview ?: return
    waitForIdle()
    val runner = InstrumentationRegistry.getInstrumentation()
    val directory = File(runner.targetContext.filesDir, "lumen-review/exchange").apply { mkdirs() }
    // Allow the compositor to present the settled frame, including dialog windows.
    android.os.SystemClock.sleep(900)
    val image = checkNotNull(runner.uiAutomation.takeScreenshot())
    val density = runner.targetContext.resources.displayMetrics.density
    File(directory, "$area-$variant.size").writeText("${image.width} ${image.height} $density")
    try {
        File(directory, "$area-$variant.png").outputStream().use {
            check(image.compress(Bitmap.CompressFormat.PNG, 100, it))
        }
    } finally {
        image.recycle()
    }
}

/** Rotate the landscape review tablet before its first activity, including dialog hosts. */
class ExchangeOrientation : org.junit.rules.ExternalResource() {
    private val portrait get() = InstrumentationRegistry.getArguments().getString("lumenPortrait") == "true"

    override fun before() {
        if (!portrait) return
        val runner = InstrumentationRegistry.getInstrumentation()
        check(runner.uiAutomation.setRotation(android.app.UiAutomation.ROTATION_FREEZE_90))
        runner.waitForIdleSync()
    }

    override fun after() {
        if (!portrait) return
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        try {
            automation.setRotation(android.app.UiAutomation.ROTATION_FREEZE_0)
        } finally {
            automation.setRotation(android.app.UiAutomation.ROTATION_UNFREEZE)
        }
    }
}

@Composable
internal fun reviewDensity(): androidx.compose.ui.unit.Density {
    val density = androidx.compose.ui.platform.LocalDensity.current
    return if (exchangeReview == "large") androidx.compose.ui.unit.Density(density.density, 2f) else density
}
