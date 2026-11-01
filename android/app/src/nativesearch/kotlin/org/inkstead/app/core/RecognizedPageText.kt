// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.core.InkPage

/** The page's recognized handwriting (AUD-12) for TalkBack, while it still matches the ink (UI-20). */
internal fun InkPage.recognizedPageText(): String? =
    recognizedText(ignoreMarks = true)?.takeIf { it.current }?.text
