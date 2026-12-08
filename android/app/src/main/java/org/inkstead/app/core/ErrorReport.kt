// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import androidx.compose.runtime.mutableStateListOf
import java.util.UUID

/**
 * One user-facing error with sanitized diagnostic details and an optional real retry action
 * (Flow 13: "Copy details", "View list", "Try these again"). Pure Kotlin so it is tested on JVM.
 */
data class AppErrorEntry(
    val id: String = UUID.randomUUID().toString(),
    val title: String,
    val message: String,
    val details: String,
    val timestampMs: Long = System.currentTimeMillis(),
    val retry: (suspend () -> Boolean)? = null,
)

/** Outcome of retrying a batch of failed operations. */
data class RetryBatchResult(
    val attempted: Int,
    val succeeded: Int,
    val remaining: Int,
)

/**
 * Formats error details for clipboard export while scrubbing credentials, tokens, passwords and
 * authorization headers so no secret ever leaves the app through "Copy details".
 */
object ErrorTextFormatter {
    private val bearerPattern = Regex("""(?i)(Bearer|Basic)\s+[A-Za-z0-9._~+/=-]+""")
    private val keyValueSecret = Regex("""(?i)(password|passwd|pwd|secret|token|api[_-]?key|access[_-]?token|refresh[_-]?token|authorization)\s*[:=]\s*[^\s,;&"']+""")
    private val urlCredentials = Regex("""(https?://)([^:@/\s]+):([^@/\s]+)@""")

    fun sanitize(raw: String): String {
        var text = raw.trim()
        text = urlCredentials.replace(text, "$1[redacted]:[redacted]@")
        text = bearerPattern.replace(text, "$1 [redacted]")
        text = keyValueSecret.replace(text) { m -> "${m.groupValues[1]}=[redacted]" }
        return text
    }

    fun formatDetails(entry: AppErrorEntry): String = buildString {
        appendLine("Error: ${sanitize(entry.title)}")
        if (entry.message.isNotBlank()) appendLine("Message: ${sanitize(entry.message)}")
        val cleanDetails = sanitize(entry.details)
        if (cleanDetails.isNotBlank()) appendLine("Details: $cleanDetails")
    }.trim()

    fun formatBatch(entries: List<AppErrorEntry>): String =
        entries.mapIndexed { idx, entry ->
            "[${idx + 1}/${entries.size}]\n${formatDetails(entry)}"
        }.joinToString("\n\n")
}

/**
 * Tracks active errors in the app so a single failure offers "Copy details" and multiple failures
 * bundle into "View list" and "Try these again".
 */
class ErrorBatchController(
    private val now: () -> Long = System::currentTimeMillis,
) {
    val entries = mutableStateListOf<AppErrorEntry>()

    val hasErrors: Boolean get() = entries.isNotEmpty()
    val hasMultiple: Boolean get() = entries.size > 1
    val retryableCount: Int get() = entries.count { it.retry != null }

    fun report(
        title: String,
        message: String,
        rawDetails: String = message,
        retry: (suspend () -> Boolean)? = null,
    ): AppErrorEntry {
        val entry = AppErrorEntry(
            title = title,
            message = message,
            details = ErrorTextFormatter.sanitize(rawDetails),
            timestampMs = now(),
            retry = retry,
        )
        entries.add(entry)
        return entry
    }

    fun dismiss(id: String) {
        entries.removeAll { it.id == id }
    }

    fun dismissAll() {
        entries.clear()
    }

    /** Retries a single entry by [id]. Removes it when retry succeeds. */
    suspend fun retryOne(id: String): Boolean {
        val entry = entries.firstOrNull { it.id == id } ?: return false
        val action = entry.retry ?: return false
        val ok = runCatching { action() }.getOrDefault(false)
        if (ok) entries.removeAll { it.id == id }
        return ok
    }

    /** Retries all retryable entries in the current batch and removes every one that succeeds. */
    suspend fun retryAll(): RetryBatchResult {
        val snapshot = entries.filter { it.retry != null }
        var succeeded = 0
        for (entry in snapshot) {
            val ok = runCatching { entry.retry?.invoke() == true }.getOrDefault(false)
            if (ok) {
                succeeded++
                entries.removeAll { it.id == entry.id }
            }
        }
        return RetryBatchResult(
            attempted = snapshot.size,
            succeeded = succeeded,
            remaining = entries.size,
        )
    }
}
