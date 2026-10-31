// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.sync

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import org.inkstead.app.MainActivity

/**
 * Catches `org.inkstead.app:/oauth?...` after signing in to Google Drive, OneDrive or Dropbox in
 * a Custom Tab (SYN-29), passes the URL on through [OAuthRedirects], and brings the app back to
 * the front, which also closes the Custom Tab. It never shows anything itself.
 */
class OAuthRedirectActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handle(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handle(intent)
    }

    private fun handle(intent: Intent?) {
        OAuthRedirects.deliver(intent?.data?.toString())
        startActivity(
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        )
        finish()
    }
}
