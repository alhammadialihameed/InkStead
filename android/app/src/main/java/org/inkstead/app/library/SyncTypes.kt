// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

/*
 * The app's copy of the sync types in the core API (inkstead-ffi, M2b). Like LibraryTypes, the
 * UI only uses these so that it compiles with or without the generated bindings, and NativeCore
 * maps them one to one. No Android imports: the helpers below are tested on the JVM.
 */

enum class SyncState { Off, Connecting, Online, Offline, Error }

data class SyncStatus(
    val state: SyncState,
    val server: String?,
    /** Local updates the server has not acknowledged yet. */
    val pending: Int,
    /** 0 when this device has never synced. */
    val lastSyncedMs: Long,
    val deviceCount: Int,
    /** A human-readable error from the core, in English. */
    val message: String?,
    /** The ways this library syncs right now (M2b part 2): server, LAN, own cloud. */
    val transports: List<Transport> = emptyList(),
    /**
     * The ways this device is set up to sync through, connected or not (the core's `configured_transports`).
     * Same Wi-Fi with no other device nearby, or a cloud that has not answered yet after a launch, is here but
     * not in [transports]. Settings lists these, so a chosen way stays after a restart.
     */
    val configured: List<Transport> = emptyList(),
    /** Devices of this library found on the local network (SYN-09). */
    val lanPeers: Int = 0,
    /**
     * The device whose change arrived last ("Last change from …", flow 7 Status A2): its id, as in
     * [DeviceInfo.id]; null until one arrived.
     */
    val lastChangeDevice: String? = null,
    /** When that change arrived, Unix ms; 0 when never. */
    val lastChangeMs: Long = 0,
    /**
     * Set up to sync, but this device's keys are gone from the Keystore (it was reset): Sync
     * settings offers the recovery code (ADR 0002). The core never makes new keys here.
     */
    val secretsMissing: Boolean = false,
    /** Set up to sync, but the keys cannot be read until the device is unlocked: sync starts at the next resume. */
    val secretsUnavailable: Boolean = false,
) {
    val isOn: Boolean get() = state != SyncState.Off

    companion object {
        val Off = SyncStatus(SyncState.Off, server = null, pending = 0, lastSyncedMs = 0, deviceCount = 1, message = null)
    }
}

data class DeviceInfo(
    val id: String,
    val name: String,
    /** "ipados", "ios", "android" or "harmonyos". */
    val platform: String,
    val lastSeenMs: Long,
    val thisDevice: Boolean,
    /** Deterministic cryptographic fingerprint: 6 groups of 4 uppercase hex characters (SYN-07). */
    val fingerprint: String = "",
    /** Unix milliseconds when this device joined sync; 0 when unknown. */
    val joinedMs: Long = 0L,
)

/** Detailed view of one paired device (SYN-07). */
data class DeviceDetails(
    val id: String,
    val name: String,
    val platform: String,
    val lastSeenMs: Long,
    val thisDevice: Boolean,
    val fingerprint: String,
    val joinedMs: Long,
    val transports: List<Transport>,
    val pending: Int,
    val online: Boolean,
)

/** Outcome of moving a synced library to another inkstead-sync server (SYN-27). */
data class MoveServerResult(
    val previousServer: String?,
    val newServer: String,
    val unmovableFiles: List<String>,
    val oldServerDeleted: Boolean,
    val oldServerDeleteError: String?,
    val status: SyncStatus,
)

/** Severity of a recent sync notice shown in Diagnostics. */
enum class SyncNoticeLevel { Info, Warning, Error }

/** One recent sync notice shown in Diagnostics › Recent notices. */
data class SyncNotice(
    val id: Long,
    val timestampMs: Long,
    val level: SyncNoticeLevel,
    val code: String,
    val message: String,
    val detail: String? = null,
)

/** What "Add a device" shows: [qrPayload] goes into the QR code as is, [code] is for typing. */
data class PairingOffer(
    val qrPayload: String,
    val code: String,
    val expiresMs: Long,
    /** Six words for a device without a camera (SYN-06 step 10), in order; empty without a server. */
    val words: List<String> = emptyList(),
)

/**
 * A new device that answered the offer and waits to be added (SYN-06). Its screen shows the same
 * [confirmCode], 6 digits; the user adds it only when both match.
 */
data class PairingRequest(val id: String, val deviceName: String, val platform: String, val confirmCode: String)

/** The latest position on another device (SYN-11). [pageId] is set for notebooks. */
data class Handoff(val path: String, val pageId: String?, val deviceName: String, val atMs: Long)

/** An edit another device made to an open note. UTF-16 offsets; apply in order. */
data class RemoteTextEdit(val start: Int, val len: Int, val text: String)

enum class ChangeKind {
    /** Folders or items changed: lists reload. */
    Tree,

    /** The content of [LibraryChange.path] changed. */
    Document,
    Status,
    Settings,
    Handoff,

    /** Someone else's presence changed (M8): read the peers. */
    Presence,

    /** People, invites or join requests of a shared library changed (M8). */
    Members,
}

data class LibraryChange(val kind: ChangeKind, val path: String?)

/** Called on a core thread; the app hops to the main thread. */
fun interface LibraryObserver {
    fun onChange(change: LibraryChange)
}

/** The sync-related calls on an open library (SYN-04 to SYN-12). */
interface LibrarySync {
    fun setObserver(observer: LibraryObserver?)

    fun syncStatus(): SyncStatus

    /** First device: creates the keys and the space, then uploads everything. */
    fun enableSync(serverUrl: String, deviceName: String, platform: String): SyncStatus

    /** Stops syncing on this device. The files stay. */
    fun disableSync()

    /** Moves a synced library to another inkstead-sync server (SYN-27). Blocks on the network. */
    fun moveSyncServer(serverUrl: String, inviteToken: String?, deleteFromOldServer: Boolean): MoveServerResult =
        throw UnsupportedOperationException("Moving sync server is not available in this build.")

    /** Deletes this library's data from a previous sync server after moving (SYN-27). Blocks on the network. */
    fun deleteOldSyncServer(oldServerUrl: String): Unit =
        throw UnsupportedOperationException("Deleting old sync server is not available in this build.")

    fun pairingOffer(): PairingOffer

    /** The device waiting to be added after [pairingOffer], or null. Status changes announce it. */
    fun pairingRequest(): PairingRequest?

    /** Adds the waiting device (only then it gets the keys) or turns it away. */
    fun answerPairing(id: String, accept: Boolean)

    fun devices(): List<DeviceInfo>

    /** Detailed information for one paired device (SYN-07). */
    fun deviceDetails(id: String): DeviceDetails? = null

    /** Recent sync notices for Diagnostics › Recent notices (newest first). */
    fun syncNotices(): List<SyncNotice> = emptyList()

    /** Clears all stored recent sync notices for this library. */
    fun clearSyncNotices() = Unit

    /** Removes the device and rotates the library key (SYN-08). */
    fun revokeDevice(id: String)

    fun recoveryCode(): String

    fun setOnline(online: Boolean)

    /** The app went to the background. */
    fun pause()

    /** The app came back. Also rescans the folder for outside changes (SYN-02). */
    fun resume()

    fun syncNow()

    /** A synced setting as a JSON string, or null when it was never set (SYN-10). */
    fun setting(key: String): String?

    fun setSetting(key: String, value: String)

    /** Where the user is: call on open and on every page change (SYN-11). */
    fun setPosition(path: String, pageId: String?)

    /** The latest position on another device, when it is newer than this one's. */
    fun handoff(): Handoff?
}

/** The platform name the core and the other devices use for this app. */
const val SYNC_PLATFORM = "android"

/** Keys of synced settings that the Android app reads and writes. Values are JSON. */
object SyncedSettings {
    const val THEME = "theme"
    const val LANGUAGE = "language"

    /** A JSON string literal for [value]. Only the characters settings can contain need escaping. */
    fun jsonString(value: String): String = buildString {
        append('"')
        value.forEach { c ->
            when (c) {
                '"' -> append("\\\"")
                '\\' -> append("\\\\")
                '\n' -> append("\\n")
                else -> if (c < ' ') append("\\u%04x".format(c.code)) else append(c)
            }
        }
        append('"')
    }

    /** The string inside a JSON string literal, or null when [json] is not one. */
    fun parseString(json: String?): String? {
        val s = json?.trim() ?: return null
        if (s.length < 2 || s.first() != '"' || s.last() != '"') return null
        val out = StringBuilder()
        var i = 1
        while (i < s.length - 1) {
            val c = s[i]
            if (c == '\\' && i + 1 < s.length - 1) {
                val n = s[i + 1]
                when (n) {
                    'n' -> out.append('\n')
                    't' -> out.append('\t')
                    'u' -> {
                        val hex = s.substring(i + 2, minOf(i + 6, s.length - 1))
                        out.append(hex.toIntOrNull(16)?.toChar() ?: return null)
                        i += 4
                    }
                    else -> out.append(n)
                }
                i += 2
            } else {
                out.append(c)
                i++
            }
        }
        return out.toString()
    }
}

/** Pure helpers for the sync screens. */
object SyncText {
    /** How long a handoff stays interesting (SYN-11). */
    const val HANDOFF_WINDOW_MS = 24L * 60 * 60 * 1000

    /** True when the banner should show [handoff] at [nowMs]: recent, and not dismissed. */
    fun showHandoff(handoff: Handoff?, nowMs: Long, dismissedAtMs: Long): Boolean =
        handoff != null && handoff.atMs > dismissedAtMs && nowMs - handoff.atMs in 0..HANDOFF_WINDOW_MS

    /** Seconds left before a pairing offer expires, never negative. */
    fun secondsLeft(expiresMs: Long, nowMs: Long): Long = ((expiresMs - nowMs + 999) / 1000).coerceAtLeast(0)

    /** "4:05" for a countdown. Digits only, so it reads the same in every language. */
    fun countdown(seconds: Long): String = "%d:%02d".format(seconds / 60, seconds % 60)

    /** A server address as the user typed it, with https:// added when the scheme is missing. */
    fun normalizeServer(input: String): String? {
        val s = input.trim()
        if (s.isEmpty() || s.any { it.isWhitespace() }) return null
        val withScheme = if ("://" in s) s else "https://$s"
        val scheme = withScheme.substringBefore("://").lowercase()
        if (scheme != "https" && scheme != "http") return null
        val rest = withScheme.substringAfter("://").trimEnd('/')
        if (rest.isEmpty()) return null
        return "$scheme://$rest"
    }

    /** True for a scanned or pasted QR payload, which carries its own server. */
    fun isQrPayload(offer: String): Boolean = offer.trim().startsWith("inkstead://pair?")

    /**
     * A typed pairing code as the core wants it: trimmed, upper case, groups joined with "-".
     * Spaces and other separators people type are tolerated. A QR payload is left alone.
     */
    fun normalizeCode(input: String): String {
        val s = input.trim()
        if (isQrPayload(s)) return s
        return s.split(Regex("[\\s\\-_.]+")).filter { it.isNotEmpty() }.joinToString("-") { it.uppercase() }
    }

    /** The words of pasted or typed text, without numbering and punctuation ("1. Bacon, 2. cider" is [bacon, cider]). */
    fun splitWords(text: String): List<String> =
        text.split(Regex("[^\\p{L}-]+")).map { it.trim('-').lowercase() }.filter { it.isNotEmpty() }

    /**
     * [words] after [typed] went into field [index]: several words at once (pasted, or a word and
     * a space) fill this field and the next ones; one word replaces the field.
     */
    fun typeWord(words: List<String>, index: Int, typed: String): List<String> {
        val parts = splitWords(typed)
        val out = words.toMutableList()
        if (parts.size > 1) {
            parts.take(words.size - index).forEachIndexed { i, w -> out[index + i] = w }
        } else {
            out[index] = typed.trim()
        }
        return out
    }

    /** The six words as the core takes them, one space apart. */
    fun joinedWords(words: List<String>): String = words.joinToString(" ") { it.trim().lowercase() }

    /** Whether a word could be a pairing word: what the stub accepts (3 to 5 letters). */
    fun looksLikePairingWord(word: String): Boolean {
        val w = word.trim()
        return w.count { it.isLetter() } in 3..5 && w.all { it.isLetter() || it == '-' }
    }

    /** The server named in a QR payload (`s=`), or null. */
    fun serverOf(qrPayload: String): String? {
        if (!isQrPayload(qrPayload)) return null
        return qrPayload.substringAfter('?').split('&')
            .firstOrNull { it.startsWith("s=") }
            ?.removePrefix("s=")
            ?.let { java.net.URLDecoder.decode(it, "UTF-8") }
            ?.takeIf { it.isNotEmpty() && it != "lan" }
    }

    /** A 6-digit confirmation code as "123 456", easier to compare at a glance. */
    fun confirmGroups(code: String): String {
        val digits = code.filter { !it.isWhitespace() }
        return if (digits.length == 6) digits.substring(0, 3) + " " + digits.substring(3) else digits
    }

    /** The groups of a recovery or pairing code, for showing them in rows. */
    fun groups(code: String): List<String> = code.split('-', ' ').filter { it.isNotEmpty() }

    /**
     * How long after start (or coming back to the foreground) the core's Offline is read as
     * "still connecting": the first connection takes a moment and saying Offline then is wrong.
     */
    const val CONNECT_WINDOW_MS = 15_000L

    /** True when the core reached the server, gave up with an error, or sync is off. */
    fun connected(status: SyncStatus): Boolean = status.state != SyncState.Offline && status.state != SyncState.Connecting

    /**
     * The status to show: Offline becomes Connecting while the first connection since
     * [connectingSince] is being made, unless the device has no network at all.
     */
    fun shown(status: SyncStatus, connectingSince: Long?, nowMs: Long, networkDown: Boolean): SyncStatus {
        // Waiting for the device to be unlocked is not a connection being made (ADR 0002).
        if (status.state != SyncState.Offline || connectingSince == null || networkDown || status.secretsUnavailable) return status
        return if (nowMs - connectingSince in 0 until CONNECT_WINDOW_MS) status.copy(state = SyncState.Connecting) else status
    }

    /** What the status line says, before translation. */
    enum class Line { Off, UpToDate, Syncing, Connecting, Offline, OfflineWaiting, NoDeviceNearby, Attention }

    /**
     * Same Wi-Fi is the only way set up and no other device is on this network. The core calls that offline (and
     * connecting in the first seconds after a launch), but nothing is wrong and nothing can be sent yet: the changes
     * go as soon as another device of the library shows up.
     */
    fun aloneOnWifi(status: SyncStatus): Boolean =
        (status.state == SyncState.Offline || status.state == SyncState.Connecting) && !status.secretsUnavailable &&
            status.lanPeers == 0 && TransportText.ways(status) == listOf(Transport.Lan)

    fun line(status: SyncStatus): Line = if (aloneOnWifi(status)) Line.NoDeviceNearby else when (status.state) {
        SyncState.Off -> Line.Off
        SyncState.Connecting -> Line.Connecting
        SyncState.Online -> if (status.pending > 0) Line.Syncing else Line.UpToDate
        SyncState.Offline -> if (status.pending > 0) Line.OfflineWaiting else Line.Offline
        SyncState.Error -> Line.Attention
    }
}

/** The name other devices show for this one. */
object DeviceNames {
    /**
     * The name the user gave the device in the system settings, or else manufacturer and model
     * ("Samsung SM-X710" for "samsung" and "SM-X710"), the manufacturer capitalized and left out
     * when the model already starts with it ("Lenovo TB-X606F", not "Lenovo Lenovo TB-X606F").
     */
    fun friendly(systemName: String?, manufacturer: String?, model: String?): String {
        systemName?.trim()?.takeIf { it.isNotEmpty() }?.let { return it }
        val m = model?.trim().orEmpty()
        val maker = manufacturer?.trim().orEmpty().replaceFirstChar { it.titlecase() }
        return when {
            m.isEmpty() && maker.isEmpty() -> "Android"
            maker.isEmpty() || m.startsWith(maker, ignoreCase = true) -> m
            m.isEmpty() -> maker
            else -> "$maker $m"
        }
    }
}

/** Applies remote edits to an open text and keeps the cursor on the same text. */
object RemoteEdits {
    data class Result(val text: String, val selStart: Int, val selEnd: Int)

    /**
     * Applies [edits] in order. A cursor after an edit moves with the text; a cursor inside a
     * replaced range ends up after the new text. Edits that do not fit the text are clamped.
     */
    fun apply(text: String, selStart: Int, selEnd: Int, edits: List<RemoteTextEdit>): Result {
        var t = text
        var a = selStart.coerceIn(0, t.length)
        var b = selEnd.coerceIn(0, t.length)
        for (e in edits) {
            val start = e.start.coerceIn(0, t.length)
            val end = (start + e.len.coerceAtLeast(0)).coerceAtMost(t.length)
            t = t.substring(0, start) + e.text + t.substring(end)
            a = shift(a, start, end, e.text.length)
            b = shift(b, start, end, e.text.length)
        }
        return Result(t, a, b)
    }

    private fun shift(pos: Int, start: Int, end: Int, inserted: Int): Int = when {
        pos < start -> pos
        // Text inserted exactly at the cursor goes after it, so the cursor does not jump.
        pos == start && end == start -> pos
        pos >= end -> pos + inserted - (end - start)
        else -> start + inserted
    }
}
