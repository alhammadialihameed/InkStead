// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.crash

/**
 * The channel in a crash report (PLT-14). One build serves Google Play, F-Droid, BOOX and Huawei
 * (PLT-03), so the build cannot say where it came from; the app store that installed it can.
 */
object CrashChannel {
    /** F-Droid and the clients that install from its repositories. */
    private val FDROID = setOf("org.fdroid.fdroid", "org.fdroid.basic", "com.looker.droidify", "com.machiav3lli.fdroid")

    /**
     * `dev` for a debug build; otherwise `play`, `fdroid` or `appgallery` by [installer], and
     * `github` for an APK installed by hand (GitHub Releases, the website, a BOOX sideload).
     */
    fun of(debug: Boolean, installer: String?): String = when {
        debug -> "dev"
        installer == "com.android.vending" -> "play"
        installer in FDROID -> "fdroid"
        installer == "com.huawei.appmarket" -> "appgallery"
        else -> "github"
    }
}
