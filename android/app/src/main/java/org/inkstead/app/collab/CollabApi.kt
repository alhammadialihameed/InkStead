// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.collab

import org.inkstead.app.core.CoreBridge
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.SyncStatus
import org.inkstead.app.library.TransportText

/*
 * Real-time collaboration (M8, SYN-24 to SYN-26), as in docs/collaboration.md. The app's copy of
 * the core's types: NativeCollab maps them to the bindings. No Android imports, so the logic is
 * tested on the JVM.
 */

/** What a person may do in a shared library (SYN-25). */
enum class MemberRole {
    Owner,
    Admin,
    Editor,
    Reader,
    ;

    val canWrite: Boolean get() = this != Reader

    /** Invites, changes roles and removes people. */
    val canManage: Boolean get() = this == Owner || this == Admin

    companion object {
        /** The roles an invite can give, in the order of the picker. */
        val INVITABLE = listOf(Editor, Reader, Admin)
    }
}

data class Member(
    val personId: String,
    val name: String,
    /** ARGB. */
    val color: Int,
    val role: MemberRole,
    val thisPerson: Boolean,
    val online: Boolean,
)

data class Invite(
    val id: String,
    /** The link to send; empty when this device does not know it. */
    val link: String,
    val role: MemberRole,
    val expiresMs: Long,
    val maxUses: Int,
    val uses: Int,
    val confirm: Boolean,
)

/** Someone who asks to join. Both screens show the same 6-digit [confirmCode]. */
data class JoinRequest(
    val id: String,
    val name: String,
    val platform: String,
    val role: MemberRole,
    val confirmCode: String,
)

/** A Markdown cursor and selection in UTF-16 offsets. */
data class CursorRange(val anchor: Int, val head: Int)

/** A point on a notebook page, in page points. */
data class PagePoint(val x: Float, val y: Float)

/** A stroke someone is writing right now: x, y, pressure, ... in page points. */
data class LiveStroke(val color: Int, val width: Float, val points: FloatArray) {
    override fun equals(other: Any?): Boolean =
        other is LiveStroke && other.color == color && other.width == width && other.points.contentEquals(points)

    override fun hashCode(): Int = (color * 31 + width.hashCode()) * 31 + points.contentHashCode()
}

/** Another person in the open library right now (SYN-26); their own devices count as one. */
data class Peer(
    val personId: String,
    val name: String,
    /** ARGB. */
    val color: Int,
    /** The library path of the note or notebook they have open. */
    val item: String?,
    /** The notebook page. */
    val page: String?,
    val cursor: CursorRange?,
    val pointer: PagePoint?,
    val tool: String,
    val stroke: LiveStroke?,
    val lastSeenMs: Long,
    /** The part of the notebook page on their screen, in page points. */
    val viewport: PageRect? = null,
    /** The first visible place of a Markdown note, UTF-16. */
    val top: Int? = null,
    /** The person they follow. */
    val following: String? = null,
)

/** A rectangle on a notebook page, in page points. */
data class PageRect(val x: Float, val y: Float, val width: Float, val height: Float)

/** What the person followed shows (Follow). */
data class FollowTarget(
    val personId: String,
    val name: String,
    val color: Int,
    val item: String?,
    val page: String?,
    val viewport: PageRect?,
    val top: Int?,
)

/** A run of a note's text by one person, UTF-16 offsets [start] until [end]. */
data class AuthorSpan(val start: Int, val end: Int, val personId: String, val name: String, val color: Int)

/** What a mount shows. */
enum class MountKind { Library, Folder, Note, Notebook }

/** A shared item shown in a folder of this library (docs/collaboration.md 2.1). */
data class Mount(
    val id: String,
    /** The folder it is in, "" for the root. */
    val parent: String,
    val name: String,
    val libraryId: String,
    /** The item inside the shared library, "" for all of it. */
    val item: String,
    val kind: MountKind,
)

/** A library in the app's folder of shared libraries. */
data class SharedLibrary(val path: String, val id: String, val name: String)

/** What an invite link names. */
/** [overLan]: a library without a server, joined over the local network (docs/collaboration.md 3.3). */
data class InviteLinkInfo(val serverUrl: String, val libraryName: String, val overLan: Boolean = false)

/** A join through an invite link: show [confirmCode], then call [wait] until it gives the library. */
interface InviteJoin {
    val confirmCode: String
    val libraryName: String
    val role: MemberRole

    /** The library once the other person let this one in; null while still waiting. Waits for the network. */
    fun wait(timeoutMs: Long): InkLibraryHandle?

    fun cancel()
}

/**
 * The collaboration calls on one open library. Calls marked "network" wait for the server:
 * call them off the main thread. The presence calls return at once and may be made for every
 * pen sample; the core rates them.
 */
interface CollabService {
    fun isShared(): Boolean

    /** The name others see. */
    fun displayName(): String

    fun setDisplayName(name: String)

    fun members(): List<Member>

    /** Null when this library is not shared. */
    fun myRole(): MemberRole?

    /** Network. */
    fun refreshMembers()

    /** Network. */
    fun createInvite(role: MemberRole, confirm: Boolean, validHours: Int, maxUses: Int): Invite

    /** Network. */
    fun invites(): List<Invite>

    /** Network. */
    fun revokeInvite(id: String)

    fun joinRequests(): List<JoinRequest>

    /** Network. */
    fun checkJoinRequests()

    /** Network. */
    fun answerJoinRequest(id: String, accept: Boolean)

    /** Network. */
    fun setMemberRole(personId: String, role: MemberRole)

    /** Network. Gives everyone else a new library key. */
    fun removeMember(personId: String)

    /**
     * Makes a shared library of a folder, note or notebook in the empty folder [targetDir];
     * the item goes to this library's trash. Network.
     */
    fun shareItem(path: String, targetDir: String, personName: String): InkLibraryHandle

    fun presenceView(item: String?, page: String?)

    fun presenceCursor(cursor: CursorRange?)

    fun presencePointer(point: PagePoint?, tool: String?)

    fun presenceStrokeBegin(color: Int, width: Float)

    fun presenceStrokePoints(points: FloatArray)

    fun presenceStrokeEnd()

    fun presenceLeave()

    fun setPresenceVisible(visible: Boolean)

    fun peers(): List<Peer>

    /** The part of the notebook page on screen, in page points. */
    fun presenceViewport(rect: PageRect?)

    /** The first visible place of the Markdown note on screen, UTF-16. */
    fun presenceScroll(top: Int?)

    /** Follows a person who is here now; throws for oneself or someone who is not here. */
    fun follow(personId: String)

    fun unfollow()

    /** Null when following nobody, or when the person left (which ends following). */
    fun followTarget(): FollowTarget?

    fun followers(): List<Peer>

    fun textAuthors(path: String): List<AuthorSpan>

    /** Stroke id to the color (ARGB) of the person who drew it. */
    fun strokeAuthorColors(pageId: String): Map<String, Int>

    /** "Show authors" on this device. */
    fun showAuthors(): Boolean

    fun setShowAuthors(show: Boolean)

    fun mountsIn(folder: String): List<Mount>

    /** Shows a whole shared library, by its id and name, in [folder]. */
    fun addLibraryMount(folder: String, libraryId: String, name: String)

    fun removeMount(id: String)
}

/** The collaboration side of the core. */
interface CollabSupport {
    /** The calls for [library], or null when it is not a library of this core. */
    fun service(library: InkLibraryHandle): CollabService?

    /** The libraries directly inside [dir], by name. */
    fun librariesIn(dir: String): List<SharedLibrary>

    /** What [link] names, or null when it is not an invite link. */
    fun parseInviteLink(link: String): InviteLinkInfo?

    /** Opens [link] into the empty folder [targetDir] and asks to join, as [personName]. Network. */
    fun startInviteJoin(
        link: String,
        targetDir: String,
        appDataDir: String,
        personName: String,
        deviceName: String,
        platform: String,
    ): InviteJoin
}

/**
 * Picks the collaboration side of the core like EncryptionBridge does: the adapter in
 * src/nativecollab when it was compiled and the library loads, and none otherwise (the stub core
 * has no server, so the app then offers no sharing).
 */
object CollabBridge {
    internal const val NATIVE_COLLAB_CLASS = "org.inkstead.app.core.NativeCollab"

    val support: CollabSupport? by lazy { if (CoreBridge.core.isNative) load(NATIVE_COLLAB_CLASS) else null }

    internal fun load(className: String): CollabSupport? =
        try {
            Class.forName(className).getField("INSTANCE").get(null) as CollabSupport
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }
}

/** Reports the pen of the notebook editor to the core (SYN-26). Page points. */
interface PenPresence {
    fun pointer(x: Float, y: Float, tool: String)

    fun pointerGone()

    fun strokeBegin(color: Int, width: Float)

    /** x, y, pressure, ... */
    fun strokePoints(points: FloatArray)

    fun strokeEnd()
}

/** A page-to-view transform without Android types, for [CollabText]. */
data class ViewTransformLike(val scale: Float, val offsetX: Float, val offsetY: Float)

/** Pure helpers for the collaboration screens and overlays. */
object CollabText {
    /** How long a join waits per call before the screen asks again. */
    const val JOIN_WAIT_MS = 2_000L

    /** An invite's defaults (docs/collaboration.md 3.1): a week, one person. */
    const val INVITE_VALID_HOURS = 7 * 24
    const val INVITE_MAX_USES = 1

    /** The folder of libraries shared with this device, inside the app's files. */
    const val SHARED_DIR = "shared-libraries"

    /** "Sara Jansen" → "SJ", "sara" → "S", "" → "?". Letters only from the first two words. */
    fun initials(name: String): String {
        val words = name.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }.take(2)
        val letters = words.mapNotNull { w ->
            val i = w.indexOfFirst { it.isLetterOrDigit() }
            if (i < 0) null else w.substring(i, i + Character.charCount(w.codePointAt(i)))
        }
        return letters.joinToString("").uppercase().ifEmpty { "?" }
    }

    /**
     * True for `inkstead://join?…` and the hosted `https://inkstead.app/i/#…`, the two forms the
     * apps accept. The core's parser decides; this is for routing deep links before it runs.
     */
    fun looksLikeInvite(link: String): Boolean {
        val t = link.trim()
        return t.startsWith("inkstead://join?", ignoreCase = true) ||
            t.startsWith("inkstead://join/?", ignoreCase = true) ||
            t.startsWith("https://inkstead.app/i/#", ignoreCase = true) ||
            t.startsWith("https://inkstead.app/i#", ignoreCase = true)
    }

    /** The library name a link carries (`n=`), for the join screen before the core opened it. */
    fun nameInLink(link: String): String? {
        val query = link.trim().substringAfter('?', "").ifEmpty { link.trim().substringAfter('#', "") }
        return query.split('&').firstOrNull { it.startsWith("n=") }?.removePrefix("n=")
            ?.let { runCatching { java.net.URLDecoder.decode(it, "UTF-8") }.getOrNull() }
            ?.takeIf { it.isNotBlank() }
    }

    /**
     * True for an invite to a library without a server (`s=lan`), joined over the local network.
     * The core's parser decides; this reads the link as it is.
     */
    fun isLanInvite(link: String): Boolean {
        val query = link.trim().substringAfter('?', "").ifEmpty { link.trim().substringAfter('#', "") }
        return looksLikeInvite(link) && query.split('&').any { it.equals("s=lan", ignoreCase = true) }
    }

    /**
     * True when the open library syncs without a server: people join and work together over the
     * local network only, and an admin always lets them in by hand.
     */
    fun sharesOverLan(status: SyncStatus): Boolean = status.isOn && TransportText.serverOf(status) == null

    /** "Share with people…" is for folders, Markdown notes and notebooks, not plain files. */
    fun canShareItem(item: LibraryItem): Boolean =
        item.kind == ItemKind.Folder || item.kind == ItemKind.Note || item.kind == ItemKind.Notebook

    /** A name for a new folder under the shared-libraries folder that is not taken yet. */
    fun newFolderName(taken: Set<String>, nowMs: Long): String {
        var name = "lib-$nowMs"
        var n = 2
        while (name in taken) name = "lib-$nowMs-${n++}"
        return name
    }

    /** The peers who have [item] open, by name, for the avatar row. */
    fun peersOn(peers: List<Peer>, item: String?): List<Peer> =
        if (item == null) emptyList() else peers.filter { it.item == item }.sortedBy { it.name.lowercase() }

    /** The peers on [page] of the notebook [item]. */
    fun peersOnPage(peers: List<Peer>, item: String?, page: String?): List<Peer> =
        peersOn(peers, item).filter { page != null && it.page == page }

    /**
     * A peer's cursor in the text of length [length]: the caret at the head, and the selection
     * from the smaller to the larger offset when it is not empty. Offsets past the end (the text
     * changed and the cursor has not caught up) are clamped.
     */
    data class Caret(val head: Int, val start: Int, val end: Int) {
        val hasSelection: Boolean get() = end > start
    }

    fun caretOf(cursor: CursorRange?, length: Int): Caret? {
        if (cursor == null || length < 0) return null
        val a = cursor.anchor.coerceIn(0, length)
        val h = cursor.head.coerceIn(0, length)
        return Caret(h, minOf(a, h), maxOf(a, h))
    }

    /** x, y pairs of a live stroke in page points; a trailing incomplete triple is dropped. */
    fun strokeXY(points: FloatArray): FloatArray {
        val n = points.size / 3
        val out = FloatArray(n * 2)
        for (i in 0 until n) {
            out[i * 2] = points[i * 3]
            out[i * 2 + 1] = points[i * 3 + 1]
        }
        return out
    }

    /** x, y, pressure triples for the core; an unknown pressure (NaN) goes as 0.5. */
    fun strokeTriples(xs: FloatArray, ys: FloatArray, pressures: FloatArray): FloatArray {
        val n = minOf(xs.size, ys.size, pressures.size)
        val out = FloatArray(n * 3)
        for (i in 0 until n) {
            out[i * 3] = xs[i]
            out[i * 3 + 1] = ys[i]
            out[i * 3 + 2] = pressures[i].takeUnless { it.isNaN() } ?: 0.5f
        }
        return out
    }

    /** An ARGB color at [alpha] (0 to 1), for selection highlights and the live stroke. */
    fun withAlpha(argb: Int, alpha: Float): Int = (argb and 0x00FFFFFF) or (Math.round(alpha.coerceIn(0f, 1f) * 255) shl 24)

    /** The roles an owner or admin may give [member]: admins never change owners. */
    fun rolesFor(member: Member, mine: MemberRole?): List<MemberRole> = when {
        mine == null || !mine.canManage || member.thisPerson -> emptyList()
        member.role == MemberRole.Owner -> emptyList()
        else -> MemberRole.INVITABLE
    }

    /** The part of the page on a view of [viewW] by [viewH] pixels under [t], in page points. */
    fun viewportOf(t: ViewTransformLike, viewW: Float, viewH: Float): PageRect? {
        if (t.scale <= 0f || viewW <= 0f || viewH <= 0f) return null
        return PageRect(-t.offsetX / t.scale, -t.offsetY / t.scale, viewW / t.scale, viewH / t.scale)
    }

    /**
     * The scale and offsets that show [rect] in a view of [viewW] by [viewH] pixels: the whole
     * rect fits, centred, as on the other person's screen.
     */
    fun transformFor(rect: PageRect, viewW: Float, viewH: Float): ViewTransformLike? {
        if (rect.width <= 0f || rect.height <= 0f || viewW <= 0f || viewH <= 0f) return null
        val scale = minOf(viewW / rect.width, viewH / rect.height)
        val cx = rect.x + rect.width / 2f
        val cy = rect.y + rect.height / 2f
        return ViewTransformLike(scale, viewW / 2f - cx * scale, viewH / 2f - cy * scale)
    }

    /**
     * True when the view moved away from where following put it: the person scrolled or zoomed
     * by hand, which ends following. Small differences (clamping at the page edge) don't count.
     */
    fun movedByHand(applied: ViewTransformLike?, now: ViewTransformLike, slackPx: Float): Boolean {
        if (applied == null) return false
        val zoomed = kotlin.math.abs(now.scale - applied.scale) > applied.scale * 0.02f
        return zoomed || kotlin.math.abs(now.offsetX - applied.offsetX) > slackPx || kotlin.math.abs(now.offsetY - applied.offsetY) > slackPx
    }

    /** "Sara, Rami" for the "following you" line. */
    fun names(peers: List<Peer>): String = peers.joinToString(", ") { it.name }

    /** Author runs within a text of [length]: clamped, empty ones dropped. */
    fun clampSpans(spans: List<AuthorSpan>, length: Int): List<AuthorSpan> =
        spans.mapNotNull { s ->
            val a = s.start.coerceIn(0, length)
            val b = s.end.coerceIn(0, length)
            if (b > a) s.copy(start = a, end = b) else null
        }

    /** Whether [mine] may remove [member]. */
    fun canRemove(member: Member, mine: MemberRole?): Boolean =
        mine != null && mine.canManage && !member.thisPerson && member.role != MemberRole.Owner
}
