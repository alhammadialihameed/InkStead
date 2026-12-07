// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import java.security.MessageDigest
import java.time.Instant

/**
 * Pure JVM-testable helpers for Flow 7 sync screens:
 * - Move to another server validation (SYN-27)
 * - Device fingerprint formatting & deterministic stub fingerprint (SYN-07)
 * - Diagnostics › Recent notices formatting
 */
object MoveSyncServerValidation {
    fun normalizedUrl(raw: String): String? = SyncText.normalizeServer(raw)

    fun isSameServer(raw: String, current: String?): Boolean {
        val currentNorm = current?.let { normalizedUrl(it) } ?: return false
        val targetNorm = normalizedUrl(raw) ?: return false
        return targetNorm.equals(currentNorm, ignoreCase = true)
    }

    fun canMove(server: String, current: String?, isMoving: Boolean, appLocked: Boolean): Boolean {
        if (isMoving || appLocked) return false
        val url = normalizedUrl(server) ?: return false
        return !isSameServer(url, current)
    }
}

object DeviceFingerprintFormat {
    /** Splits a formatted fingerprint into its whitespace-separated hex groups. */
    fun groups(fingerprint: String): List<String> =
        fingerprint.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }

    /** Deterministic 6x4 uppercase hex fingerprint for the stub core when native bindings are absent. */
    fun stubFingerprint(deviceId: String): String {
        val trimmed = deviceId.trim()
        require(trimmed.isNotEmpty()) { "Device id must not be empty." }
        val digest = MessageDigest.getInstance("SHA-256").digest(trimmed.toByteArray(Charsets.UTF_8))
        val hex = buildString(24) {
            for (i in 0 until 12) {
                append("%02X".format(digest[i].toInt() and 0xFF))
            }
        }
        return hex.chunked(4).joinToString(" ")
    }
}

object SyncNoticeFormatting {
    /** Plain-text export of recent sync notices (no note names, text or keys). */
    fun plainText(notices: List<SyncNotice>): String = buildString {
        if (notices.isEmpty()) {
            append("none")
            return@buildString
        }
        notices.forEachIndexed { index, n ->
            if (index > 0) appendLine()
            val time = if (n.timestampMs > 0) Instant.ofEpochMilli(n.timestampMs).toString() else "unknown"
            append("[${n.level.name.uppercase()}] $time ${n.code}: ${n.message}")
            n.detail?.takeIf { it.isNotBlank() }?.let { d ->
                appendLine()
                append("  detail: $d")
            }
        }
    }
}
