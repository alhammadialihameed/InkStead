// SPDX-License-Identifier: GPL-3.0-or-later

// The core's collaboration API (M8), adapted to CollabTypes.swift. Compiled
// only when the core framework is linked; otherwise StubCollab.swift
// stands in.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

extension CollabRole {
    init(_ role: MemberRole) {
        switch role {
        case .owner: self = .owner
        case .admin: self = .admin
        case .editor: self = .editor
        case .reader: self = .reader
        }
    }

    var core: MemberRole {
        switch self {
        case .owner: .owner
        case .admin: .admin
        case .editor: .editor
        case .reader: .reader
        }
    }
}

extension CollabInvite {
    init(_ i: Invite) {
        self.init(
            id: i.id, link: i.link, role: CollabRole(i.role),
            expires: Date(timeIntervalSince1970: TimeInterval(i.expiresMs) / 1000),
            maxUses: Int(i.maxUses), uses: Int(i.uses), needsConfirmation: i.confirm
        )
    }
}

extension CollabPeer {
    init(_ p: Peer) {
        self.init(
            personID: p.personId, name: p.name, color: p.color, item: p.item, page: p.page,
            cursor: p.cursor.map { (anchor: Int($0.anchor), head: Int($0.head)) },
            pointer: p.pointer.map { CGPoint(x: CGFloat($0.x), y: CGFloat($0.y)) },
            tool: p.tool,
            stroke: p.stroke.map { CollabLiveStroke(color: $0.color, width: $0.width, points: $0.points) },
            viewport: p.viewport.map(CGRect.init),
            top: p.top.map(Int.init),
            following: p.following
        )
    }
}

extension CGRect {
    init(_ r: PageRect) {
        self.init(x: CGFloat(r.x), y: CGFloat(r.y), width: CGFloat(r.width), height: CGFloat(r.height))
    }
}

extension CollabMount {
    init(_ m: Mount) {
        let kind: CollabMountKind = switch m.kind {
        case .library: .library
        case .folder: .folder
        case .note: .note
        case .notebook: .notebook
        }
        self.init(id: m.id, parent: m.parent, name: m.name, libraryID: m.libraryId, item: m.item, kind: kind)
    }
}

extension CoreLibraryBackend: CollabBackend {
    func isShared() -> Bool { library.isShared() }

    func displayName() -> String { library.displayName() }

    func setDisplayName(_ name: String) throws { try library.setDisplayName(name: name) }

    func members() -> [CollabMember] {
        library.members().map {
            CollabMember(
                personID: $0.personId, name: $0.name, color: $0.color, role: CollabRole($0.role),
                isMe: $0.thisPerson, isOnline: $0.online
            )
        }
    }

    func myRole() -> CollabRole? { library.myRole().map(CollabRole.init) }

    func refreshMembers() throws { try library.refreshMembers() }

    func createInvite(role: CollabRole, confirm: Bool, validHours: Int, maxUses: Int) throws -> CollabInvite {
        try CollabInvite(library.createInvite(
            role: role.core, confirm: confirm, validHours: UInt32(validHours), maxUses: UInt32(maxUses)
        ))
    }

    func invites() throws -> [CollabInvite] { try library.invites().map(CollabInvite.init) }

    func revokeInvite(id: String) throws { try library.revokeInvite(id: id) }

    func joinRequests() -> [CollabJoinRequest] {
        library.joinRequests().map {
            CollabJoinRequest(id: $0.id, name: $0.name, platform: $0.platform, role: CollabRole($0.role), confirmCode: $0.confirmCode)
        }
    }

    func checkJoinRequests() throws { try library.checkJoinRequests() }

    func answerJoinRequest(id: String, accept: Bool) throws { try library.answerJoinRequest(id: id, accept: accept) }

    func setMemberRole(personID: String, role: CollabRole) throws {
        try library.setMemberRole(personId: personID, role: role.core)
    }

    func removeMember(personID: String) throws { try library.removeMember(personId: personID) }

    func shareItem(path: String, targetPath: String, personName: String) throws -> LibraryBackend {
        let shared = try library.shareItem(path: path, targetDir: targetPath, personName: personName)
        let backend = CoreLibraryBackend(library: shared, path: targetPath)
        CoreBridge.register(backend, path: targetPath)
        return backend
    }

    func presenceView(item: String?, page: String?) { library.presenceView(item: item, page: page) }

    func presenceCursor(anchor: Int, head: Int) {
        library.presenceCursor(cursor: CursorRange(anchor: UInt32(max(anchor, 0)), head: UInt32(max(head, 0))))
    }

    func presenceClearCursor() { library.presenceCursor(cursor: nil) }

    func presencePointer(_ point: CGPoint?, tool: String?) {
        library.presencePointer(point: point.map { PagePoint(x: Float($0.x), y: Float($0.y)) }, tool: tool)
    }

    func presenceStrokeBegin(color: UInt32, width: Float) { library.presenceStrokeBegin(color: color, width: width) }

    func presenceStrokePoints(_ points: [Float]) { library.presenceStrokePoints(points: points) }

    func presenceStrokeEnd() { library.presenceStrokeEnd() }

    func presenceLeave() { library.presenceLeave() }

    func setPresenceVisible(_ visible: Bool) { library.setPresenceVisible(visible: visible) }

    func peers() -> [CollabPeer] { library.peers().map(CollabPeer.init) }

    func presenceViewport(_ rect: CGRect?) {
        library.presenceViewport(viewport: rect.map {
            PageRect(x: Float($0.minX), y: Float($0.minY), width: Float($0.width), height: Float($0.height))
        })
    }

    func presenceScroll(top: Int?) { library.presenceScroll(top: top.map { UInt32(max($0, 0)) }) }

    func follow(personID: String) throws { try library.follow(personId: personID) }

    func unfollow() { library.unfollow() }

    func followTarget() -> CollabFollowTarget? {
        library.followTarget().map {
            CollabFollowTarget(
                personID: $0.personId, name: $0.name, color: $0.color, item: $0.item, page: $0.page,
                viewport: $0.viewport.map(CGRect.init), top: $0.top.map(Int.init)
            )
        }
    }

    func followers() -> [CollabPeer] { library.followers().map(CollabPeer.init) }

    func textAuthors(path: String) -> [CollabAuthorSpan] {
        ((try? library.textAuthors(path: path)) ?? []).map {
            CollabAuthorSpan(start: Int($0.start), end: Int($0.end), personID: $0.personId, name: $0.name, color: $0.color)
        }
    }

    func strokeAuthorColors(pageID: String) -> [String: UInt32] {
        Dictionary(((try? library.strokeAuthors(pageId: pageID)) ?? []).map { ($0.strokeId, $0.color) }) { a, _ in a }
    }

    func showAuthors() -> Bool { library.showAuthors() }

    func setShowAuthors(_ show: Bool) { try? library.setShowAuthors(show: show) }

    func mounts(in folder: String) -> [CollabMount] {
        ((try? library.mountsIn(folder: folder)) ?? []).map(CollabMount.init)
    }

    func addLibraryMount(folder: String, libraryID: String, name: String) throws {
        _ = try library.addLibraryMount(folder: folder, libraryId: libraryID, name: name)
    }

    func removeMount(id: String) throws { try library.removeMount(id: id) }
}

/// A join through an invite link, over the core's `InviteJoin`.
final class CoreInviteJoin: PendingInviteJoin, @unchecked Sendable {
    private let join: InviteJoin
    private let targetDir: String

    init(_ join: InviteJoin, targetDir: String) {
        self.join = join
        self.targetDir = targetDir
    }

    var confirmCode: String { join.confirmCode() }
    var libraryName: String { join.libraryName() }
    var role: CollabRole { CollabRole(join.role()) }

    func wait(timeoutMs: Int) throws -> LibraryBackend? {
        guard let library = try join.wait(timeoutMs: UInt64(timeoutMs)) else { return nil }
        let backend = CoreLibraryBackend(library: library, path: targetDir)
        CoreBridge.register(backend, path: targetDir)
        return backend
    }

    func cancel() { join.cancel() }
}

enum CoreCollab {
    static func startInviteJoin(
        link: String, targetDir: String, appDataDir: String, personName: String, deviceName: String, platform: String
    ) throws -> CoreInviteJoin {
        let join = try InksteadCore.startInviteJoin(
            link: link, targetDir: targetDir, appDataDir: appDataDir, personName: personName,
            deviceName: deviceName, platform: platform
        )
        return CoreInviteJoin(join, targetDir: targetDir)
    }

    static func librariesIn(_ dir: String) -> [SharedLibraryRef] {
        InksteadCore.librariesIn(dir: dir).map { SharedLibraryRef(path: $0.path, id: $0.id, name: $0.name) }
    }

    static func isLanInviteLink(_ link: String) -> Bool {
        InksteadCore.parseInviteLink(link: link)?.overLan ?? false
    }

    static func isInviteLink(_ link: String) -> Bool {
        InksteadCore.parseInviteLink(link: link) != nil
    }
}
#endif
