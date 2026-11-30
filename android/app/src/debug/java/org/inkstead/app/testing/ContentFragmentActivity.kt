// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.testing

import android.os.Bundle
import androidx.activity.compose.setContent
import androidx.compose.runtime.Composable
import androidx.fragment.app.FragmentActivity

/**
 * Shows [content] for tests, in debug builds only, and shows it again when Android makes the activity
 * again (a rotation, or after the system ended it). The app lock needs a FragmentActivity.
 */
class ContentFragmentActivity : FragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { content() }
    }

    companion object {
        var content: @Composable () -> Unit = {}
    }
}
