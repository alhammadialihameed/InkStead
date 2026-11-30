// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.a11y

import android.content.Context
import android.view.View
import android.view.accessibility.AccessibilityManager
import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalView
import org.inkstead.app.R
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.Json
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.PageRecognition
import org.inkstead.app.library.SyncStatus
import org.inkstead.app.library.SyncText

// What TalkBack hears beyond the labels on the controls (UI-20): the ink page's description and
// the announcements for saved, locked and sync. The rules are in design/accessibility.md.

/** The spoken description of an ink page: where it is, and what is on it. */
object PageDescription {
    /** Settings › Accessibility › Read recognized handwriting aloud (flow 8), set from the app's settings. */
    @Volatile
    var readHandwriting = true

    /** The [recognized] handwriting that goes into the description: none when it isn't read aloud. */
    fun heard(recognized: String?): String? = recognized?.takeIf { readHandwriting }

    /** "Page 2 of 5", or "Page 1" in a notebook of one page. */
    fun label(context: Context, number: Int, count: Int): String =
        if (count > 1) context.getString(R.string.a11y_page_of, number, count) else context.getString(R.string.a11y_page, number)

    /** "12 strokes" and, when the core recognized the handwriting, what it says. */
    fun state(context: Context, strokes: Int, recognized: String?): String {
        if (strokes == 0) return context.getString(R.string.a11y_page_empty)
        val count = context.resources.getQuantityString(R.plurals.a11y_strokes, strokes, strokes)
        val text = recognized?.let(::spoken).orEmpty()
        return if (text.isEmpty()) count else context.getString(R.string.a11y_page_handwriting, count, text)
    }

    /** What TalkBack says for "Recognize this page" (UI-20 item 8). */
    @StringRes
    fun recognitionMessage(event: PageRecognition): Int = when (event) {
        is PageRecognition.Started -> R.string.a11y_recognizing_page
        is PageRecognition.Finished -> if (event.text.isNullOrBlank()) R.string.a11y_no_handwriting else R.string.a11y_page_recognized
        is PageRecognition.Failed -> R.string.a11y_recognize_failed
    }

    fun recognition(context: Context, event: PageRecognition): String {
        val text = (event as? PageRecognition.Finished)?.text?.let(::spoken).orEmpty()
        return context.getString(recognitionMessage(event), text)
    }

    /** Lines become sentences; very long text is cut at a word, so the page doesn't read on for minutes. */
    fun spoken(text: String, limit: Int = 600): String {
        var joined = text.lines().map { it.trim() }.filter { it.isNotEmpty() }.joinToString(". ")
        if (joined.length > limit) {
            val cut = joined.take(limit)
            val space = cut.lastIndexOf(' ')
            joined = (if (space > 0) cut.take(space) else cut) + "…"
        }
        return joined
    }
}

/** A text box or an image on an ink page as its own element (UI-20 item 8). */
data class PageObjectA11y(
    val isImage: Boolean,
    val text: String,
    val tapeId: String? = null,
    val open: Boolean = false,
    /** A sticky note (PAG-26): [text] is its first line, [open] whether it is open. */
    val isSticky: Boolean = false,
    /** A video (PAG-27): [text] is its length, [title] its name. */
    val isVideo: Boolean = false,
    val title: String = "",
) {
    /** A tape strip (PEN-22): a button whose state says covered or revealed; its text is never read. */
    val isTape: Boolean get() = tapeId != null

    companion object {
        /** A tape strip, [open] or covered. */
        fun tape(id: String, open: Boolean) = PageObjectA11y(isImage = false, text = "", tapeId = id, open = open)

        /**
         * The touch area of an element of [top] to [bottom] (screen px): at least [minPx] tall,
         * around its middle, so a thin strip of tape is easy to reach (Tape: 48 dp).
         */
        fun touchSpan(top: Int, bottom: Int, minPx: Int): Pair<Int, Int> {
            val grow = minPx - (bottom - top)
            if (grow <= 0) return top to bottom
            return top - grow / 2 to bottom + (grow - grow / 2)
        }

        /** Text boxes read their text, images their alt text; other objects stay part of the page. */
        fun of(kind: ObjectKind, json: String): PageObjectA11y? {
            val fields = Json.obj(json)
            return when (kind) {
                ObjectKind.Text -> PageDescription.spoken(((fields["md"] as? String).orEmpty()).replace(MARKERS, ""))
                    .takeIf { it.isNotEmpty() }?.let { PageObjectA11y(isImage = false, text = it) }
                ObjectKind.Image, ObjectKind.Sticker -> PageObjectA11y(isImage = true, text = (fields["alt"] as? String).orEmpty().trim())
                ObjectKind.Unknown -> if (fields["type"] == "video") {
                    org.inkstead.app.ink.PageVideo.fromJson("", json)?.let {
                        PageObjectA11y(isImage = true, text = org.inkstead.app.ink.PageVideo.label(it.duration), isVideo = true, title = it.title)
                    }
                } else if (fields["type"] == "sticky") {
                    org.inkstead.app.ink.StickyNote.fromJson("", json)?.let { PageObjectA11y(isImage = false, text = it.firstLine, open = !it.folded, isSticky = true) }
                } else {
                    null
                }
                else -> null
            }
        }

        /**
         * Indexes of [rects] in reading order: by line from the top, then from the leading side. A
         * rect whose top is above the middle of the line's first rect joins that line.
         */
        fun readingOrder(rects: List<InkRect>, rightToLeft: Boolean): List<Int> {
            val lines = mutableListOf<MutableList<Int>>()
            var lineEnd = Float.NEGATIVE_INFINITY
            for (i in rects.indices.sortedBy { rects[it].y }) {
                if (rects[i].y < lineEnd && lines.isNotEmpty()) {
                    lines.last().add(i)
                } else {
                    lines.add(mutableListOf(i))
                    lineEnd = rects[i].y + rects[i].height / 2
                }
            }
            return lines.flatMap { line -> if (rightToLeft) line.sortedByDescending { rects[it].right } else line.sortedBy { rects[it].x } }
        }

        /** Markdown markers a text box shows as style, not as characters. */
        private val MARKERS = Regex("""[*_`]|^#+\s*|^>\s*""", RegexOption.MULTILINE)
    }
}

/** A library item's screen reader actions (UI-20 item 4), in the order of its menu. */
enum class ItemA11yAction(@StringRes val label: Int) {
    Open(R.string.action_open),
    Pin(R.string.looks_pin),
    Unpin(R.string.looks_unpin),
    Rename(R.string.action_rename),
    Move(R.string.action_move),
    Delete(R.string.action_trash),
    ;

    companion object {
        fun forItem(pinned: Boolean, canPin: Boolean): List<ItemA11yAction> = buildList {
            add(Open)
            if (canPin) add(if (pinned) Unpin else Pin)
            add(Rename)
            add(Move)
            add(Delete)
        }
    }
}

/** When a change is worth saying out loud. Pure, so the unit tests check it without TalkBack. */
object AnnouncementPolicy {
    /** "Saved" at most this often: autosave runs after every pause. */
    const val SAVED_INTERVAL_MS = 60_000L

    fun announcesSaved(lastMs: Long?, nowMs: Long): Boolean = lastMs == null || nowMs - lastMs >= SAVED_INTERVAL_MS

    /**
     * The tool is said when it changes (UI-20 item 11), also from a pen's button or a shortcut,
     * but not when the editor opens.
     */
    fun <T> announcesTool(previous: T?, next: T): Boolean = previous != null && previous != next

    /** "New content from …" at most this often while a page is on screen (UI-20, live changes). */
    const val REMOTE_INTERVAL_MS = 30_000L

    fun announcesRemote(lastMs: Long?, nowMs: Long): Boolean = lastMs == null || nowMs - lastMs >= REMOTE_INTERVAL_MS

    /**
     * Toolbar buttons stop growing at this font scale (UI-21 item 3); past it a long press shows
     * the button's name large, as a tooltip.
     */
    const val TOOLBAR_MAX_FONT_SCALE = 1.5f

    fun showsLargeToolbarLabel(fontScale: Float): Boolean = fontScale > TOOLBAR_MAX_FONT_SCALE

    enum class SyncNews { UpToDate, Offline, Attention }

    /**
     * What the sync status says out loud, given the last one said. Only trouble and its end are
     * news: "Sending 3 changes" is not, and neither is the Syncing that every edit starts.
     */
    fun sync(lastSpoken: SyncText.Line?, now: SyncText.Line): SyncNews? {
        val troubled = lastSpoken != null && lastSpoken.isTrouble()
        return when (now) {
            SyncText.Line.Off, SyncText.Line.Syncing, SyncText.Line.Connecting -> null
            SyncText.Line.UpToDate -> if (troubled) SyncNews.UpToDate else null
            SyncText.Line.Offline, SyncText.Line.OfflineWaiting ->
                if (lastSpoken == SyncText.Line.Offline || lastSpoken == SyncText.Line.OfflineWaiting) null else SyncNews.Offline
            SyncText.Line.Attention -> if (lastSpoken == SyncText.Line.Attention) null else SyncNews.Attention
        }
    }

    private fun SyncText.Line.isTrouble() =
        this == SyncText.Line.Offline || this == SyncText.Line.OfflineWaiting || this == SyncText.Line.Attention
}

/** Says things to TalkBack. Quiet when no screen reader is on. */
object Announcer {
    private var lastSavedMs: Long? = null

    @Suppress("DEPRECATION") // Still the one way to speak without moving focus; live regions need a node.
    fun say(view: View, text: String) {
        val manager = view.context.getSystemService(AccessibilityManager::class.java)
        if (manager?.isEnabled != true || text.isEmpty()) return
        view.announceForAccessibility(text)
    }

    private var lastRemoteMs: Long? = null

    /**
     * Another device's strokes landed on the page on screen: "New content from Galaxy Tab", at
     * most every 30 seconds. [deviceName] looks the name up (null when it is not known).
     */
    suspend fun newContent(view: View, deviceName: suspend () -> String?, nowMs: Long = System.currentTimeMillis()) {
        val manager = view.context.getSystemService(AccessibilityManager::class.java)
        if (manager?.isEnabled != true || !AnnouncementPolicy.announcesRemote(lastRemoteMs, nowMs)) return
        lastRemoteMs = nowMs
        val name = runCatching { deviceName() }.getOrNull()?.trim().orEmpty()
        val context = view.context
        say(view, if (name.isEmpty()) context.getString(R.string.a11y_new_content_other) else context.getString(R.string.a11y_new_content_from, name))
    }

    /** An autosave finished. */
    fun saved(view: View, nowMs: Long = System.currentTimeMillis()) {
        if (!AnnouncementPolicy.announcesSaved(lastSavedMs, nowMs)) return
        lastSavedMs = nowMs
        say(view, view.context.getString(R.string.a11y_saved))
    }
}

/** Announces the library's sync status when it goes offline, needs attention, or recovers. */
@Composable
fun SyncAnnouncements(status: SyncStatus) {
    val view = LocalView.current
    val lastSpoken = remember { mutableStateOf<SyncText.Line?>(null) }
    val line = SyncText.line(status)
    LaunchedEffect(line, status.message) {
        val news = AnnouncementPolicy.sync(lastSpoken.value, line) ?: return@LaunchedEffect
        lastSpoken.value = line
        val context = view.context
        Announcer.say(
            view,
            when (news) {
                AnnouncementPolicy.SyncNews.UpToDate -> context.getString(R.string.a11y_sync_up_to_date)
                AnnouncementPolicy.SyncNews.Offline -> context.getString(R.string.a11y_sync_offline)
                AnnouncementPolicy.SyncNews.Attention -> status.message?.takeIf { it.isNotBlank() }
                    ?.let { context.getString(R.string.a11y_sync_attention_detail, it) }
                    ?: context.getString(R.string.a11y_sync_attention)
            },
        )
    }
}
