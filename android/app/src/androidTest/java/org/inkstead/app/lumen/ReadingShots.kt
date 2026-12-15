// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen

import android.content.res.Configuration
import android.graphics.Bitmap
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.platform.app.InstrumentationRegistry
import java.util.Locale
import org.inkstead.app.lumen.LumenTestTheme

/** Local resources keep the host FragmentActivity and the device language intact. */
internal enum class ReadingShot(val file: String) {
    Light("light-en"), Dark("dark-en"), Arabic("light-ar");

    @Composable
    fun Theme(content: @Composable () -> Unit) {
        val locale = if (this == Arabic) Locale.forLanguageTag("ar") else Locale.ENGLISH
        val config = Configuration(LocalConfiguration.current).apply { setLocale(locale) }
        val resources = LocalContext.current.createConfigurationContext(config).resources
        CompositionLocalProvider(
            LocalConfiguration provides config,
            LocalResources provides resources,
            LocalLayoutDirection provides if (this == Arabic) LayoutDirection.Rtl else LayoutDirection.Ltr,
        ) {
            LumenTestTheme(darkTheme = this == Dark, content = content)
        }
    }

    /** Include the native page and sheet windows, which can be outside the Compose root. */
    fun save(area: String, screen: String) {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val context = instrumentation.targetContext
        val device = if (context.resources.configuration.smallestScreenWidthDp >= 600) "tablet" else "phone"
        val dir = context.filesDir.resolve("lumen-review/$area").apply { mkdirs() }
        instrumentation.waitForIdleSync()
        val image = checkNotNull(instrumentation.uiAutomation.takeScreenshot())
        try {
            dir.resolve("$device-$file-$screen.png").outputStream().use { check(image.compress(Bitmap.CompressFormat.PNG, 100, it)) }
        } finally {
            image.recycle()
        }
    }
}
