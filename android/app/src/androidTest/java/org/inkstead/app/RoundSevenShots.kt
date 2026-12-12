// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import android.os.SystemClock
import androidx.test.platform.app.InstrumentationRegistry

/** Pass round7bShot as an instrumentation argument to hold the matching frame for capture. */
internal fun holdRoundSevenShot(name: String) {
    if (InstrumentationRegistry.getArguments().getString("round7bShot") == name) {
        SystemClock.sleep(15_000)
    }
}
