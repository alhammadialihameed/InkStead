// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Collaboration as the stub core fakes it: one person, nobody else, and
// invites with made-up links. Sharing and joining need the real core.

enum StubCollab {
    struct NotInStub: LocalizedError {
        var errorDescription: String? { CLB.tr("Sharing needs the Inkstead core.") }
    }

    static let notInStub = NotInStub()
}

extension StubLibraryBackend: CollabBackend {
    func isShared() -> Bool { false }

    func displayName() -> String { SyncIdentity.deviceName }

    func setDisplayName(_ name: String) throws {}

    func members() -> [CollabMember] {
        [CollabMember(personID: "me", name: displayName(), color: 0xff00_90ff, role: .owner, isMe: true, isOnline: true)]
    }

    func myRole() -> CollabRole? { .owner }

    func refreshMembers() throws {}

    func createInvite(role: CollabRole, confirm: Bool, validHours: Int, maxUses: Int) throws -> CollabInvite {
        CollabInvite(
            id: UUID().uuidString, link: "inkstead://join?v=1&s=stub&k=stub", role: role,
            expires: Date().addingTimeInterval(TimeInterval(validHours) * 3600), maxUses: maxUses, uses: 0,
            needsConfirmation: confirm
        )
    }

    func invites() throws -> [CollabInvite] { [] }

    func revokeInvite(id: String) throws {}

    func joinRequests() -> [CollabJoinRequest] { locked { syncState.joinRequests } }

    func checkJoinRequests() throws {}

    func answerJoinRequest(id: String, accept: Bool) throws {
        locked {
            guard syncState.joinRequests.contains(where: { $0.id == id }) else { return }
            syncState.joinRequests.removeAll { $0.id == id }
            if accept { syncState.letIn.append(id) }
        }
    }

    func setMemberRole(personID: String, role: CollabRole) throws {}

    func removeMember(personID: String) throws {}

    func shareItem(path: String, targetPath: String, personName: String) throws -> LibraryBackend {
        throw StubCollab.notInStub
    }

    func presenceView(item: String?, page: String?) {}
    func presenceCursor(anchor: Int, head: Int) {}
    func presenceClearCursor() {}
    func presencePointer(_ point: CGPoint?, tool: String?) {}
    func presenceStrokeBegin(color: UInt32, width: Float) {}
    func presenceStrokePoints(_ points: [Float]) {}
    func presenceStrokeEnd() {}
    func presenceLeave() {}
    func setPresenceVisible(_ visible: Bool) {}
    func peers() -> [CollabPeer] { [] }
    func presenceViewport(_ rect: CGRect?) {}
    func presenceScroll(top: Int?) {}
    func follow(personID: String) throws { throw StubCollab.notInStub }
    func unfollow() {}
    func followTarget() -> CollabFollowTarget? { nil }
    func followers() -> [CollabPeer] { [] }
    func textAuthors(path: String) -> [CollabAuthorSpan] { [] }
    func strokeAuthorColors(pageID: String) -> [String: UInt32] { [:] }
    func showAuthors() -> Bool { false }
    func setShowAuthors(_ show: Bool) {}
    func mounts(in folder: String) -> [CollabMount] { [] }
    func addLibraryMount(folder: String, libraryID: String, name: String) throws { throw StubCollab.notInStub }
    func removeMount(id: String) throws {}
}
