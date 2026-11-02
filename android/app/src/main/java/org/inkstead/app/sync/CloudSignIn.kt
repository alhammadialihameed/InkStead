// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.sync

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.browser.customtabs.CustomTabsIntent
import org.inkstead.app.BuildConfig
import org.inkstead.app.library.CloudProvider
import org.inkstead.app.library.TransportText

/** What this build knows about own cloud sync and Inkstead Sync (set in app/build.gradle.kts). */
object CloudConfig {
    fun clientId(provider: CloudProvider): String = when (provider) {
        CloudProvider.GoogleDrive -> BuildConfig.GOOGLE_DRIVE_CLIENT_ID
        CloudProvider.OneDrive -> BuildConfig.ONEDRIVE_CLIENT_ID
        CloudProvider.Dropbox -> BuildConfig.DROPBOX_CLIENT_ID
    }

    fun isConfigured(provider: CloudProvider): Boolean = TransportText.isConfigured(clientId(provider))

    /** The Inkstead Sync address, or null when this build has none. */
    val inksteadSyncUrl: String? get() = BuildConfig.INKSTEAD_SYNC_URL.trim().ifEmpty { null }

    const val REDIRECT_URI = TransportText.OAUTH_REDIRECT_URI
}

/** Opens a sign-in page: in a Custom Tab, or in any browser when there is none. */
object CloudSignIn {
    /** Returns false when the device has no browser at all. */
    fun open(context: Context, url: String): Boolean {
        val uri = Uri.parse(url)
        return try {
            CustomTabsIntent.Builder().setShowTitle(true).build().launchUrl(context, uri)
            true
        } catch (e: ActivityNotFoundException) {
            try {
                context.startActivity(Intent(Intent.ACTION_VIEW, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                true
            } catch (e: ActivityNotFoundException) {
                false
            }
        }
    }
}
