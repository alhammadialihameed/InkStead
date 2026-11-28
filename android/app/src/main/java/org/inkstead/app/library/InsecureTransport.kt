// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

/**
 * A WebDAV or Nextcloud address with plain http:// to a server outside the person's own network
 * (#877). The native adapters throw it for the core's `InsecureTransport`; screens offer
 * "Edit address" on it (and on `webDavNeedsHttps()`), never on the core's sentence.
 */
class InsecureTransportException(detail: String) : Exception(detail)

/** Whether [this] (or what it wraps) is the plain-http refusal. */
fun Throwable.isInsecureTransport(): Boolean =
    generateSequence(this) { it.cause.takeIf { c -> c !== it } }.take(4).any { it is InsecureTransportException }
