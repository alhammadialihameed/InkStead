// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.history

import org.inkstead.app.core.CoreBridge
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Collections
import java.util.UUID
import java.util.WeakHashMap

// Version history per note (M8, ORG-12) without Android imports. The versions, their texts and
// the word diff are the core's; NativeHistory adapts the bindings and StubHistory fakes them.

enum class VersionReason {
    /** The note as it was when version history first saw it. */
    FIRST,

    /** After a stretch of editing, or when the note was closed. */
    EDITED,

    /** Just before a restore, a large paste or delete, or a change made outside Inkstead. */
    BEFORE_CHANGE,

    /** Right after an older version was restored. */
    RESTORED,

    /** The file was changed outside Inkstead. */
    EXTERNAL,
}

data class NoteVersion(
    val id: String,
    val timeMs: Long,
    /** The device's sync name; empty when it had none. */
    val deviceName: String,
    val thisDevice: Boolean,
    val reason: VersionReason,
    val name: String?,
    val restoredFromMs: Long?,
    /** Length in UTF-16 code units. */
    val length: Int,
    /** What the version is of, in a notebook or document. */
    val part: VersionPart = VersionPart.Note,
)

/** What a version is of: a note, a notebook page (or the ink on a PDF page), or a document's annotations. */
sealed interface VersionPart {
    data object Note : VersionPart

    /** [number] is the page's position, from 0. */
    data class Page(val id: String, val number: Int?) : VersionPart

    data object Annotations : VersionPart
}

val VersionPart.pageId: String? get() = (this as? VersionPart.Page)?.id

enum class DiffKind { SAME, ADDED, REMOVED }

data class DiffSpan(val kind: DiffKind, val text: String)

/** One day of the timeline, newest first. */
data class VersionDay(val day: LocalDate, val versions: List<NoteVersion>)

/** Groups versions by local day, newest day and newest version first. */
fun groupByDay(versions: List<NoteVersion>, zone: ZoneId = ZoneId.systemDefault()): List<VersionDay> =
    versions.sortedByDescending { it.timeMs }
        .groupBy { Instant.ofEpochMilli(it.timeMs).atZone(zone).toLocalDate() }
        .map { (day, list) -> VersionDay(day, list) }

/** The version history calls of one library. Every call may block; run them off the main thread. */
interface HistoryApi {
    /** Newest first. */
    fun noteVersions(path: String): List<NoteVersion>

    fun versionText(path: String, version: String): String

    /** What changed against the version before it, word by word. */
    fun versionChanges(path: String, version: String): List<DiffSpan>

    /** A normal edit that syncs and can be undone; an open editor takes the note's text again. */
    fun restoreVersion(path: String, version: String)

    /** Creates a new Markdown note next to [path] holding the text of [version]. */
    fun copyVersion(path: String, version: String): LibraryItem

    /** Creates a new notebook next to [path] with [pageId] set to [version]. */
    fun copyNotebookVersion(path: String, pageId: String, version: String): LibraryItem =
        throw UnsupportedOperationException("Copying notebook versions is not supported.")

    /** An empty name clears it. Named versions are never pruned. */
    fun nameVersion(path: String, version: String, name: String)

    /** Call when a note is closed. True when a version was saved. */
    fun checkpointNote(path: String): Boolean
}

/** Makes the [HistoryApi] of a library handle. */
interface HistoryFactory {
    /** The history of [library], or null for a library this factory doesn't know (a stub next to a native core). */
    fun forLibrary(library: InkLibraryHandle): HistoryApi?
}

/**
 * Picks the native version history when the bindings carry it (NativeHistory in
 * `src/nativehistory/kotlin`, see app/build.gradle.kts), otherwise [StubHistory].
 */
object HistoryBridge {
    internal const val NATIVE_HISTORY_CLASS = "org.inkstead.app.history.NativeHistory"

    private val factory: HistoryFactory? by lazy { load() }

    private val libraries: MutableMap<InkLibraryHandle, HistoryApi> = Collections.synchronizedMap(WeakHashMap())

    fun of(library: InkLibraryHandle): HistoryApi =
        libraries.getOrPut(library) { factory?.forLibrary(library) ?: StubHistory(library) }

    private val worker = java.util.concurrent.Executors.newSingleThreadExecutor { r -> Thread(r, "history").apply { isDaemon = true } }

    /** Saves a version of a note that was closed, off the main thread. */
    fun checkpointLater(library: InkLibraryHandle, path: String) {
        worker.execute { runCatching { of(library).checkpointNote(path) } }
    }

    internal fun load(className: String = NATIVE_HISTORY_CLASS, coreIsNative: Boolean = CoreBridge.core.isNative): HistoryFactory? {
        if (!coreIsNative) return null
        return try {
            Class.forName(className).getField("INSTANCE").get(null) as HistoryFactory
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: ClassCastException) {
            null
        }
    }
}

/**
 * Version history without the core: versions kept in memory per note path, saved when the app
 * asks (closing a note) and when the list is asked for a note with none.
 */
class StubHistory(private val library: InkLibraryHandle, private val clock: () -> Long = System::currentTimeMillis) : HistoryApi {
    private class Stored(var info: NoteVersion, val text: String)

    private val versions = mutableMapOf<String, MutableList<Stored>>()

    @Synchronized
    private fun save(path: String, text: String, reason: VersionReason, from: Long? = null) {
        val list = versions.getOrPut(path) { mutableListOf() }
        val time = maxOf(clock(), (list.lastOrNull()?.info?.timeMs ?: 0L) + 1)
        val info = NoteVersion(
            id = "v-${UUID.randomUUID()}", timeMs = time, deviceName = "", thisDevice = true,
            reason = if (list.isEmpty()) VersionReason.FIRST else reason, name = null, restoredFromMs = from, length = text.length,
        )
        list += Stored(info, text)
    }

    @Synchronized
    private fun stored(path: String): List<Stored> = versions[path].orEmpty().toList()

    private fun find(path: String, version: String): Stored =
        stored(path).firstOrNull { it.info.id == version } ?: throw NoSuchElementException("No version $version")

    override fun noteVersions(path: String): List<NoteVersion> {
        if (stored(path).isEmpty()) save(path, library.openNote(path).text(), VersionReason.FIRST)
        return stored(path).map { it.info }.reversed()
    }

    override fun versionText(path: String, version: String): String = find(path, version).text

    override fun versionChanges(path: String, version: String): List<DiffSpan> {
        val list = stored(path)
        val at = list.indexOfFirst { it.info.id == version }
        if (at < 0) throw NoSuchElementException("No version $version")
        val before = if (at > 0) list[at - 1].text else list[at].text
        return WordDiff.diff(before, list[at].text)
    }

    override fun restoreVersion(path: String, version: String) {
        val old = find(path, version)
        val note = library.openNote(path)
        val now = note.text()
        if (now == old.text) return
        if (stored(path).lastOrNull()?.text != now) save(path, now, VersionReason.BEFORE_CHANGE)
        note.setText(old.text)
        note.save()
        save(path, old.text, VersionReason.RESTORED, old.info.timeMs)
    }

    override fun copyVersion(path: String, version: String): LibraryItem {
        val old = find(path, version)
        val parent = LibraryPaths.parentOf(path)
        val title = LibraryPaths.fileName(path).removeSuffix(".md")
        val copy = library.createNote(parent, title)
        val note = library.openNote(copy.path)
        note.setText(old.text)
        note.save()
        return copy
    }

    override fun copyNotebookVersion(path: String, pageId: String, version: String): LibraryItem {
        val parent = LibraryPaths.parentOf(path)
        val title = LibraryPaths.fileName(path).removeSuffix(".ink")
        return library.createNotebookIn(parent, title)
    }

    @Synchronized
    override fun nameVersion(path: String, version: String, name: String) {
        val found = versions[path]?.firstOrNull { it.info.id == version } ?: throw NoSuchElementException("No version $version")
        found.info = found.info.copy(name = name.trim().ifEmpty { null })
    }

    override fun checkpointNote(path: String): Boolean {
        val text = library.openNote(path).text()
        if (stored(path).lastOrNull()?.text == text) return false
        save(path, text, VersionReason.EDITED)
        return true
    }
}

/** A word diff for the stub: longest common subsequence over words and the spaces between them. */
object WordDiff {
    fun tokens(text: String): List<String> {
        val out = mutableListOf<String>()
        val current = StringBuilder()
        var inSpace = false
        for (ch in text) {
            val space = ch.isWhitespace()
            if (current.isNotEmpty() && space != inSpace) {
                out += current.toString()
                current.clear()
            }
            inSpace = space
            current.append(ch)
        }
        if (current.isNotEmpty()) out += current.toString()
        return out
    }

    fun diff(old: String, new: String): List<DiffSpan> {
        val a = tokens(old)
        val b = tokens(new)
        val lcs = Array(a.size + 1) { IntArray(b.size + 1) }
        for (i in a.indices.reversed()) {
            for (j in b.indices.reversed()) {
                lcs[i][j] = if (a[i] == b[j]) lcs[i + 1][j + 1] + 1 else maxOf(lcs[i + 1][j], lcs[i][j + 1])
            }
        }
        val out = mutableListOf<DiffSpan>()
        fun push(kind: DiffKind, text: String) {
            val last = out.lastOrNull()
            if (last != null && last.kind == kind) out[out.size - 1] = last.copy(text = last.text + text) else out += DiffSpan(kind, text)
        }
        var i = 0
        var j = 0
        while (i < a.size || j < b.size) {
            when {
                i < a.size && j < b.size && a[i] == b[j] -> { push(DiffKind.SAME, a[i]); i++; j++ }
                // Removed text before added text, as the core orders them.
                i < a.size && (j == b.size || lcs[i + 1][j] >= lcs[i][j + 1]) -> { push(DiffKind.REMOVED, a[i]); i++ }
                else -> { push(DiffKind.ADDED, b[j]); j++ }
            }
        }
        return out
    }
}
