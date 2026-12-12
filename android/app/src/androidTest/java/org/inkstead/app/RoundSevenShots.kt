// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import android.os.SystemClock
import androidx.test.platform.app.InstrumentationRegistry

/** Pass round7bShot as an instrumentation argument to hold the matching frame for capture. */
internal fun holdRoundSevenShot(name: String) {
    val args = InstrumentationRegistry.getArguments()
    if (args.getString("round7bShot") != name) return
    if (args.getString("lumenShots") == "true") {
        val variant = if (name == "formula") "$name-${args.getString("mathLanguage") ?: "ar"}" else name
        SystemClock.sleep(600)
        org.inkstead.app.lumen.ReadingShot.Light.save("round-7b", variant)
    } else {
        SystemClock.sleep(15_000)
    }
}
