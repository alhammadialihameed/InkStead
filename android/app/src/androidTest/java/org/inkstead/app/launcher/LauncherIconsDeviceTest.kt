// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.launcher

import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.AdaptiveIconDrawable
import android.net.Uri
import android.os.Build
import androidx.test.filters.SdkSuppress
import androidx.test.platform.app.InstrumentationRegistry
import kotlin.math.hypot
import org.inkstead.app.R
import org.inkstead.app.reader.PendingShare
import org.junit.Assert.*
import org.junit.Test

@Suppress("DEPRECATION")
class LauncherIconsDeviceTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val manager = context.packageManager
    private val pkg = context.packageName

    private fun active(): LauncherIcon {
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER).setPackage(pkg)
        val info = manager.queryIntentActivities(intent, PackageManager.GET_META_DATA).single().activityInfo
        assertEquals("$pkg.MainActivity", info.targetActivity)
        assertEquals(R.xml.shortcuts_knowledge, info.metaData.getInt("android.app.shortcuts"))
        return LauncherIcon.entries.single { it.component(pkg).className == info.name }
    }

    private fun target(intent: Intent) =
        manager.queryIntentActivities(intent.setPackage(pkg), PackageManager.MATCH_DEFAULT_ONLY).single().activityInfo.name

    @Test @SdkSuppress(minSdkVersion = 33)
    fun eachAliasKeepsSharingFileOpenAndLinksThenFlagOffRestoresMain() {
        if (Build.VERSION.SDK_INT < 33) return
        val original = active()
        try {
            for (choice in LauncherIcon.entries) {
                LauncherIcons.applyChoice(context, choice)
                assertEquals(choice, active())
                val share = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, "Example")
                assertEquals("$pkg.MainActivity", target(share))
                assertEquals("Example", PendingShare.parseIntent(share)?.text)
                val uri = Uri.parse("content://example.org/documents/file.pdf")
                val open = Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/pdf")
                assertEquals("$pkg.MainActivity", target(open))
                assertEquals(listOf(uri), PendingShare.parseIntent(open)?.uris)
                val link = Intent(Intent.ACTION_VIEW, Uri.parse("inkstead://daily"))
                assertEquals("$pkg.knowledge.KnowledgeLinkActivity", target(link))
            }
            LauncherIcons.applyChoice(context, LauncherIcon.desired(active().alias, false, Build.VERSION.SDK_INT))
            assertEquals(LauncherIcon.Lumen, active())
        } finally {
            LauncherIcons.applyChoice(context, original)
        }
    }

    @Test fun onlyContentFilesWithSupportedTypesEnterTheShareFlow() {
        fun view(uri: String, type: String?) = Intent(Intent.ACTION_VIEW).setDataAndType(Uri.parse(uri), type)
        assertNull(PendingShare.parseIntent(view("file:///private", "application/pdf")))
        assertNull(PendingShare.parseIntent(view("inkstead://daily", "text/plain")))
        assertNull(PendingShare.parseIntent(view("content://example.org/1", "application/octet-stream")))
        assertNotNull(PendingShare.parseIntent(view("content://example.org/2", null), "text/markdown"))
    }

    @Test fun allForegroundPixelsFitTheLauncherSafeCircle() {
        val bitmap = Bitmap.createBitmap(432, 432, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val pixels = IntArray(432 * 432)
        try {
            for (id in listOf(R.mipmap.ic_launcher, R.mipmap.ic_launcher_light, R.mipmap.ic_launcher_nib,
                R.mipmap.ic_launcher_paper, R.mipmap.ic_launcher_stroke)) {
                val icon = context.getDrawable(id) as AdaptiveIconDrawable
                val layers = listOfNotNull(icon.foreground, if (Build.VERSION.SDK_INT >= 33) requireNotNull(icon.monochrome) else null)
                for (layer in layers) {
                    bitmap.eraseColor(0)
                    layer.setBounds(0, 0, 432, 432)
                    layer.draw(canvas)
                    bitmap.getPixels(pixels, 0, 432, 0, 0, 432, 432)
                    val radius = pixels.indices.filter { pixels[it] ushr 24 != 0 }
                        .maxOf { hypot(it % 432 - 215.5, it / 432 - 215.5) }
                    // 33 dp at 4x plus one antialiased pixel.
                    assertTrue("Resource $id radius $radius", radius <= 133.0)
                }
            }
        } finally {
            bitmap.recycle()
        }
    }
}
