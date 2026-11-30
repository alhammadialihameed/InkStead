// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.app.KeyguardManager
import android.content.Context
import androidx.compose.runtime.mutableStateListOf
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.encryption.afterThisStep
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.StrokeView
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.library.LibraryItem

/** What quick capture may show. */
internal enum class CaptureAccess {
    /** Nothing is locked or about to lock: the usual editor. */
    Full,

    /** The device, Inkstead or both are locked, and the settings allow a quick note: only that new note. */
    Limited,

    /** The settings don't allow it, or a lock can't be read: nothing shows and nothing is made. */
    Refused,
}

/**
 * Both locks at one moment. Null means it couldn't be read. [appLocked] counts a lock that is due, before the lock
 * screen shows. [unlocks] counts how often Inkstead was unlocked since it started.
 */
internal data class CaptureLocks(
    val deviceLocked: Boolean?,
    val appLocked: Boolean?,
    val allowedOverDevice: Boolean = false,
    val allowedByApp: Boolean = false,
    val unlocks: Int = 0,
) {
    val access: CaptureAccess
        get() = when {
            deviceLocked == null || appLocked == null || !allowedByApp -> CaptureAccess.Refused
            deviceLocked && !allowedOverDevice -> CaptureAccess.Refused
            deviceLocked || appLocked -> CaptureAccess.Limited
            else -> CaptureAccess.Full
        }

    companion object {
        val UNREADABLE = CaptureLocks(deviceLocked = null, appLocked = null)

        /** [window] is the window that asks: what is due there counts. */
        fun read(context: Context, window: String?): CaptureLocks = runCatching {
            val keyguard = requireNotNull(context.getSystemService(KeyguardManager::class.java))
            val appLock = AppLockController.of(context)
            CaptureLocks(
                deviceLocked = keyguard.isKeyguardLocked || keyguard.isDeviceLocked,
                appLocked = appLock.isLockedNow(window),
                allowedOverDevice = KnowledgeSettings.forApp(context).bool(KnowledgeSettings.CAPTURE_LOCK_SCREEN),
                allowedByApp = appLock.capturesWhileLocked,
                unlocks = appLock.unlocks,
            )
        }.getOrDefault(UNREADABLE)
    }
}

/**
 * A capture, and what this app itself last put in it. While something is locked, it may only show as long as that is
 * still all there is: someone else, or another device, may have changed the note since, or another note may have
 * taken its place.
 */
internal class Captured(val item: LibraryItem) {
    /** The text as it was last typed here; null until it was opened. */
    @Volatile
    var text: String? = null

    /** The strokes written here, as they were drawn here; null until it was opened. */
    @Volatile
    var strokes: List<StrokeView>? = null

    /** Whether [found] is this note's own text: what was typed here, or before that a new note's. */
    fun isOwnText(found: String): Boolean = text?.let { it == found } ?: isNewText(found)

    /** Whether the notebook is still this one: its one page, with exactly the strokes from here, [found] by id. */
    fun isOwnInk(pages: Int, found: List<String>): Boolean =
        pages == 1 && found.sorted() == strokes.orEmpty().map { it.id }.sorted()

    /** Whether the library still has this capture just as it was left here. Reads files, so not on the main thread. */
    fun isUnchanged(library: InkLibraryHandle): Boolean {
        val now = library.item(item.path)
        if (now.kind != item.kind || now.notebookId != item.notebookId) return false
        if (item.notebookId == null) return isOwnText(library.openNote(item.path).text())
        val notebook = library.openNotebook(item.notebookId)
        val pages = notebook.pages()
        return pages.size == 1 && isOwnInk(pages.size, notebook.openPage(pages.single().id).strokes().map { it.id })
    }

    /** A new note has nothing in it, or only its own name as its title. The file's name may have a number after it. */
    private fun isNewText(found: String): Boolean {
        if (found.isBlank()) return true
        val title = found.removeSuffix("\n").removePrefix("# ")
        if (found.removeSuffix("\n") != "# $title" || '\n' in title) return false
        return title == item.name || Regex(Regex.escape(title) + " \\(?[0-9]+\\)?").matches(item.name)
    }
}

/**
 * The captures made during this one lock. Only these show while something is locked. They belong together only as long
 * as that is certain: a limited screen stayed on screen all the time, and every check saw the same lock. One that the
 * system makes again stays only in that one step ([hidden]). Otherwise the list starts empty. The system's message
 * that the device was unlocked can come late or never, so nothing depends on it. Only in memory. Main thread.
 *
 * Inkstead's lock coming on while the device stays locked is still the same lock.
 */
internal object LockedCaptures {
    val items = mutableStateListOf<Captured>()

    /** Names this lock. It changes when the list starts over, and after a restart. */
    var session: String = newName()
        private set

    private var last: CaptureLocks? = null

    /** The limited screens that are on screen. */
    private val screens = LinkedHashSet<String>()

    /** The ones of [screens] that are being made again. */
    private val turning = HashSet<String>()

    /** The last capture over the device's lock, and the screen it was made in, for "Open after unlocking". */
    private class ToOpen(val capture: Captured, val window: String, var unlocked: Boolean = false)

    private var toOpen: ToOpen? = null

    /** Told when the system says that the device was unlocked, so each screen checks. It only makes that quicker. */
    val onDeviceUnlocked = LinkedHashSet<() -> Unit>()

    private fun newName() = java.util.UUID.randomUUID().toString()

    private fun startOver() {
        items.clear()
        session = newName()
    }

    /** Called with the locks at each check, before anything shows. An unlock, a new lock or a gap starts the list over. */
    fun check(now: CaptureLocks) {
        val before = last
        last = now
        val same = now.access == CaptureAccess.Limited && before?.access == CaptureAccess.Limited &&
            before.deviceLocked == now.deviceLocked && before.unlocks == now.unlocks &&
            !(before.appLocked == true && now.appLocked == false)
        if (!same || screens.isEmpty()) startOver()
        when {
            now.deviceLocked == null || now.appLocked == null -> toOpen = null
            // A new lock: what waited for the unlock before it doesn't open any more.
            now.deviceLocked == true && before?.deviceLocked == false -> toOpen = null
            now.deviceLocked == false -> toOpen?.unlocked = true
        }
    }

    /** Limited screen [window] is there. */
    fun shown(window: String) {
        screens += window
        turning -= window
    }

    /**
     * Limited screen [window] left the screen. With [madeAgain], the system makes it again in this same step. If it
     * isn't back [afterStep], it left. There is no timer.
     */
    fun hidden(window: String, madeAgain: Boolean, afterStep: (() -> Unit) -> Unit = ::afterThisStep) {
        if (window !in screens) return
        if (madeAgain) {
            turning += window
            afterStep { if (window in turning) hidden(window, madeAgain = false) }
            return
        }
        turning -= window
        screens -= window
        if (screens.isEmpty()) startOver()
    }

    /** Adds a capture that screen [window] started in lock [from], if that is still this lock. False when it isn't. */
    fun add(capture: Captured, from: String, window: String): Boolean {
        if (from != session || last?.access != CaptureAccess.Limited) return false
        items.add(capture)
        toOpen = if (last?.deviceLocked == true) ToOpen(capture, window) else null
        return true
    }

    /** Whether [window] has a capture that may open after the device's unlock. */
    fun waitsToOpen(window: String): Boolean = toOpen?.window == window

    /** The capture that [window] may open, once, after the device's unlock was seen. Null before that. */
    fun takeUnlocked(window: String): Captured? {
        val found = toOpen?.takeIf { it.unlocked && it.window == window } ?: return null
        toOpen = null
        return found.capture
    }

    /** [window] closed: nothing opens by itself there any more. */
    fun forget(window: String) {
        if (toOpen?.window == window) toOpen = null
    }

    fun forgetAll() {
        toOpen = null
    }
}
