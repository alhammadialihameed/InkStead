// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.collab.AuthorSpan
import org.inkstead.app.collab.CollabService
import org.inkstead.app.collab.FollowTarget
import org.inkstead.app.collab.Mount
import org.inkstead.app.collab.MountKind
import org.inkstead.app.collab.PageRect
import org.inkstead.app.collab.CollabSupport
import org.inkstead.app.collab.CursorRange
import org.inkstead.app.collab.Invite
import org.inkstead.app.collab.InviteJoin
import org.inkstead.app.collab.InviteLinkInfo
import org.inkstead.app.collab.JoinRequest
import org.inkstead.app.collab.LiveStroke
import org.inkstead.app.collab.Member
import org.inkstead.app.collab.MemberRole
import org.inkstead.app.collab.PagePoint
import org.inkstead.app.collab.Peer
import org.inkstead.app.collab.SharedLibrary
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.SyncErrors
import org.inkstead.core.InkLibrary
import org.inkstead.core.InksteadException
import org.inkstead.core.CursorRange as FfiCursorRange
import org.inkstead.core.Invite as FfiInvite
import org.inkstead.core.InviteJoin as FfiInviteJoin
import org.inkstead.core.JoinRequest as FfiJoinRequest
import org.inkstead.core.Member as FfiMember
import org.inkstead.core.MountKind as FfiMountKind
import org.inkstead.core.PageRect as FfiPageRect
import org.inkstead.core.MemberRole as FfiMemberRole
import org.inkstead.core.PagePoint as FfiPagePoint
import org.inkstead.core.Peer as FfiPeer
import org.inkstead.core.librariesIn as ffiLibrariesIn
import org.inkstead.core.parseInviteLink as ffiParseInviteLink
import org.inkstead.core.startInviteJoin as ffiStartInviteJoin

/**
 * The M8 collaboration API of the bindings (SYN-24 to SYN-26) adapted to [CollabSupport].
 * Compiled only when the bindings have it; CollabBridge loads it by name.
 */
object NativeCollab : CollabSupport {
    override fun service(library: InkLibraryHandle): CollabService? =
        (library as? NativeLibrary)?.lib?.let { NativeCollabService(it) }

    override fun librariesIn(dir: String): List<SharedLibrary> =
        ffiLibrariesIn(dir).map { SharedLibrary(path = it.path, id = it.id, name = it.name) }

    override fun parseInviteLink(link: String): InviteLinkInfo? =
        ffiParseInviteLink(link)?.let { InviteLinkInfo(serverUrl = it.serverUrl, libraryName = it.libraryName, overLan = it.overLan) }

    override fun startInviteJoin(
        link: String,
        targetDir: String,
        appDataDir: String,
        personName: String,
        deviceName: String,
        platform: String,
    ): InviteJoin = mapped { NativeInviteJoin(ffiStartInviteJoin(link, targetDir, appDataDir, personName, deviceName, platform)) }
}

private class NativeInviteJoin(private val join: FfiInviteJoin) : InviteJoin {
    override val confirmCode: String = join.confirmCode()
    override val libraryName: String = join.libraryName()
    override val role: MemberRole = join.role().toApp()

    override fun wait(timeoutMs: Long): InkLibraryHandle? =
        mapped { join.wait(timeoutMs.coerceAtLeast(0).toULong())?.let { NativeLibrary(it) } }

    override fun cancel() = join.cancel()
}

private class NativeCollabService(private val lib: InkLibrary) : CollabService {
    override fun isShared(): Boolean = lib.isShared()

    override fun displayName(): String = lib.displayName()

    override fun setDisplayName(name: String) = mapped { lib.setDisplayName(name) }

    override fun members(): List<Member> = lib.members().map { it.toApp() }

    override fun myRole(): MemberRole? = lib.myRole()?.toApp()

    override fun refreshMembers() = mapped { lib.refreshMembers() }

    override fun createInvite(role: MemberRole, confirm: Boolean, validHours: Int, maxUses: Int): Invite =
        mapped { lib.createInvite(role.toFfi(), confirm, validHours.coerceAtLeast(1).toUInt(), maxUses.coerceAtLeast(1).toUInt()).toApp() }

    override fun invites(): List<Invite> = mapped { lib.invites().map { it.toApp() } }

    override fun revokeInvite(id: String) = mapped { lib.revokeInvite(id) }

    override fun joinRequests(): List<JoinRequest> = lib.joinRequests().map { it.toApp() }

    override fun checkJoinRequests() = mapped { lib.checkJoinRequests() }

    override fun answerJoinRequest(id: String, accept: Boolean) = mapped { lib.answerJoinRequest(id, accept) }

    override fun setMemberRole(personId: String, role: MemberRole) = mapped { lib.setMemberRole(personId, role.toFfi()) }

    override fun removeMember(personId: String) = mapped { lib.removeMember(personId) }

    override fun shareItem(path: String, targetDir: String, personName: String): InkLibraryHandle =
        mapped { NativeLibrary(lib.shareItem(path, targetDir, personName)) }

    override fun presenceView(item: String?, page: String?) = lib.presenceView(item, page)

    override fun presenceCursor(cursor: CursorRange?) =
        lib.presenceCursor(cursor?.let { FfiCursorRange(anchor = it.anchor.coerceAtLeast(0).toUInt(), head = it.head.coerceAtLeast(0).toUInt()) })

    override fun presencePointer(point: PagePoint?, tool: String?) =
        lib.presencePointer(point?.let { FfiPagePoint(x = it.x, y = it.y) }, tool)

    override fun presenceStrokeBegin(color: Int, width: Float) = lib.presenceStrokeBegin(color.toUInt(), width)

    override fun presenceStrokePoints(points: FloatArray) = lib.presenceStrokePoints(points.toList())

    override fun presenceStrokeEnd() = lib.presenceStrokeEnd()

    override fun presenceLeave() = lib.presenceLeave()

    override fun setPresenceVisible(visible: Boolean) = lib.setPresenceVisible(visible)

    override fun peers(): List<Peer> = lib.peers().map { it.toApp() }

    override fun presenceViewport(rect: PageRect?) =
        lib.presenceViewport(rect?.let { FfiPageRect(x = it.x, y = it.y, width = it.width, height = it.height) })

    override fun presenceScroll(top: Int?) = lib.presenceScroll(top?.coerceAtLeast(0)?.toUInt())

    override fun follow(personId: String) = mapped { lib.follow(personId) }

    override fun unfollow() = lib.unfollow()

    override fun followTarget(): FollowTarget? = lib.followTarget()?.let {
        FollowTarget(
            personId = it.personId,
            name = it.name,
            color = it.color.toInt(),
            item = it.item,
            page = it.page,
            viewport = it.viewport?.toApp(),
            top = it.top?.toInt(),
        )
    }

    override fun followers(): List<Peer> = lib.followers().map { it.toApp() }

    override fun textAuthors(path: String): List<AuthorSpan> =
        runCatching { lib.textAuthors(path) }.getOrDefault(emptyList()).map {
            AuthorSpan(start = it.start.toInt(), end = it.end.toInt(), personId = it.personId, name = it.name, color = it.color.toInt())
        }

    override fun strokeAuthorColors(pageId: String): Map<String, Int> =
        runCatching { lib.strokeAuthors(pageId) }.getOrDefault(emptyList()).associate { it.strokeId to it.color.toInt() }

    override fun showAuthors(): Boolean = lib.showAuthors()

    override fun setShowAuthors(show: Boolean) = mapped { lib.setShowAuthors(show) }

    override fun mountsIn(folder: String): List<Mount> =
        runCatching { lib.mountsIn(folder) }.getOrDefault(emptyList()).map {
            Mount(
                id = it.id,
                parent = it.parent,
                name = it.name,
                libraryId = it.libraryId,
                item = it.item,
                kind = when (it.kind) {
                    FfiMountKind.LIBRARY -> MountKind.Library
                    FfiMountKind.FOLDER -> MountKind.Folder
                    FfiMountKind.NOTE -> MountKind.Note
                    FfiMountKind.NOTEBOOK -> MountKind.Notebook
                },
            )
        }

    override fun addLibraryMount(folder: String, libraryId: String, name: String) {
        mapped { lib.addLibraryMount(folder, libraryId, name) }
    }

    override fun removeMount(id: String) = mapped { lib.removeMount(id) }
}

private fun FfiPageRect.toApp() = PageRect(x = x, y = y, width = width, height = height)

/** The core's sentence for a failed call, in the form the sync screens show. */
private inline fun <T> mapped(block: () -> T): T =
    try {
        block()
    } catch (e: InksteadException) {
        throw IllegalStateException(SyncErrors.clean(e.message), e)
    }

private fun FfiMemberRole.toApp(): MemberRole = when (this) {
    FfiMemberRole.OWNER -> MemberRole.Owner
    FfiMemberRole.ADMIN -> MemberRole.Admin
    FfiMemberRole.EDITOR -> MemberRole.Editor
    FfiMemberRole.READER -> MemberRole.Reader
}

private fun MemberRole.toFfi(): FfiMemberRole = when (this) {
    MemberRole.Owner -> FfiMemberRole.OWNER
    MemberRole.Admin -> FfiMemberRole.ADMIN
    MemberRole.Editor -> FfiMemberRole.EDITOR
    MemberRole.Reader -> FfiMemberRole.READER
}

private fun FfiMember.toApp() = Member(
    personId = personId,
    name = name,
    color = color.toInt(),
    role = role.toApp(),
    thisPerson = thisPerson,
    online = online,
)

private fun FfiInvite.toApp() = Invite(
    id = id,
    link = link,
    role = role.toApp(),
    expiresMs = expiresMs,
    maxUses = maxUses.toInt(),
    uses = uses.toInt(),
    confirm = confirm,
)

private fun FfiJoinRequest.toApp() = JoinRequest(id = id, name = name, platform = platform, role = role.toApp(), confirmCode = confirmCode)

private fun FfiPeer.toApp() = Peer(
    personId = personId,
    name = name,
    color = color.toInt(),
    item = item,
    page = page,
    cursor = cursor?.let { CursorRange(anchor = it.anchor.toInt(), head = it.head.toInt()) },
    pointer = pointer?.let { PagePoint(x = it.x, y = it.y) },
    tool = tool,
    stroke = stroke?.let { LiveStroke(color = it.color.toInt(), width = it.width, points = it.points.toFloatArray()) },
    lastSeenMs = lastSeenMs,
    viewport = viewport?.toApp(),
    top = top?.toInt(),
    following = following,
)
