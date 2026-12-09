// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.perf

import android.content.Intent
import org.inkstead.app.BuildConfig

/**
 * The launch extras for tests and measurements. MainActivity is exported, so any app can start it with any extra:
 * a release build, also one made for measuring, answers nothing and doesn't look at the intent. Every such extra is
 * read here; tools/design/check_android_launch_extras.py fails when one is read another way.
 */
object DebugExtras {
    fun flag(intent: Intent?, name: String): Boolean = BuildConfig.DEBUG && intent?.getBooleanExtra(name, false) == true

    fun text(intent: Intent?, name: String): String? = if (BuildConfig.DEBUG) intent?.getStringExtra(name) else null
}
