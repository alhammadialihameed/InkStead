// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

/** Only the native password signals enter the retry flow. Format errors pass through. */
internal sealed class PdfOpenException : Exception() {
    class Required : PdfOpenException()
    class Incorrect : PdfOpenException()
    class Cancelled : PdfOpenException()
    class Locked : PdfOpenException()
}

/** A manual retry goes directly to the same library document, including its annotation sidecar. */
internal fun <T> openReaderPdf(
    path: String,
    submitted: String?,
    open: (String) -> T,
    unlock: (String, String) -> T,
): T = if (submitted == null) open(path) else unlock(path, submitted)
