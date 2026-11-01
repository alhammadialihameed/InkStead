// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import SwiftUI

// App-side types for real-time collaboration (M8, SYN-24 to SYN-26). They
// mirror the UniFFI records under their own names; only
// CoreAdapter+Collab.swift converts. Design: docs/collaboration.md.

/// What a person may do in a shared library (SYN-25).
enum CollabRole: String, CaseIterable, Identifiable, Hashable {
    case owner, admin, editor, reader

    var id: String { rawValue }

    var title: String {
        switch self {
        case .owner: CLB.tr("Owner")
        case .admin: CLB.tr("Admin")
        case .editor: CLB.tr("Can edit")
        case .reader: CLB.tr("Can view")
        }
    }

    var canWrite: Bool { self != .reader }
    var canManage: Bool { self == .owner || self == .admin }

    /// The roles an invite can give.
    static let invitable: [CollabRole] = [.editor, .reader, .admin]
}

struct CollabMember: Identifiable, Hashable {
    var personID: String
    var name: String
    var color: UInt32
    var role: CollabRole
    var isMe: Bool
    var isOnline: Bool

    var id: String { personID }
}

struct CollabInvite: Identifiable, Hashable {
    var id: String
    var link: String
    var role: CollabRole
    var expires: Date
    var maxUses: Int
    var uses: Int
    var needsConfirmation: Bool
}

struct CollabJoinRequest: Identifiable, Hashable {
    var id: String
    var name: String
    var platform: String
    var role: CollabRole
    var confirmCode: String
}

/// A stroke someone is drawing right now, in page coordinates.
struct CollabLiveStroke: Hashable {
    var color: UInt32
    var width: Float
    /// x, y, pressure, ...
    var points: [Float]
}

/// Another person in the library right now (SYN-26).
struct CollabPeer: Identifiable, Hashable {
    var personID: String
    var name: String
    var color: UInt32
    var item: String?
    var page: String?
    /// UTF-16 anchor and head.
    var cursor: (anchor: Int, head: Int)?
    var pointer: CGPoint?
    var tool: String
    var stroke: CollabLiveStroke?
    /// The part of the notebook page on their screen.
    var viewport: CGRect? = nil
    /// The first visible place of a Markdown note (UTF-16).
    var top: Int? = nil
    /// The person they follow.
    var following: String? = nil

    var id: String { personID }

    var initials: String {
        let words = name.split(separator: " ").prefix(2)
        let letters = words.compactMap(\.first).map(String.init).joined()
        return letters.isEmpty ? "?" : letters.uppercased()
    }

    static func == (a: CollabPeer, b: CollabPeer) -> Bool {
        a.personID == b.personID && a.name == b.name && a.color == b.color && a.item == b.item
            && a.page == b.page && a.cursor?.anchor == b.cursor?.anchor && a.cursor?.head == b.cursor?.head
            && a.pointer == b.pointer && a.tool == b.tool && a.stroke == b.stroke
            && a.viewport == b.viewport && a.top == b.top && a.following == b.following
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(personID)
    }
}

/// What the person followed shows (Follow).
struct CollabFollowTarget: Equatable {
    var personID: String
    var name: String
    var color: UInt32
    var item: String?
    var page: String?
    var viewport: CGRect?
    var top: Int?
}

/// A run of a note's text by one person, in UTF-16 units.
struct CollabAuthorSpan: Equatable {
    var start: Int
    var end: Int
    var personID: String
    var name: String
    var color: UInt32
}

/// What a mount shows.
enum CollabMountKind: String {
    case library, folder, note, notebook
}

/// A shared item shown in this library's tree.
struct CollabMount: Identifiable, Hashable {
    var id: String
    var parent: String
    var name: String
    var libraryID: String
    /// The item inside the shared library ("" for all of it).
    var item: String
    var kind: CollabMountKind
}

/// A library in the app's folder of shared libraries.
struct SharedLibraryRef: Identifiable, Hashable {
    var path: String
    var id: String
    var name: String
}

/// A join through an invite link: show the code, then wait.
protocol PendingInviteJoin: AnyObject, Sendable {
    var confirmCode: String { get }
    var libraryName: String { get }
    var role: CollabRole { get }
    /// The library once the other person said yes, `nil` after `timeoutMs`
    /// without an answer. Waits for the network.
    func wait(timeoutMs: Int) throws -> LibraryBackend?
    func cancel()
}

/// Collaboration in the open library. Calls marked "network" wait for the
/// server: call them off the main thread.
protocol CollabBackend: AnyObject {
    func isShared() -> Bool
    func displayName() -> String
    func setDisplayName(_ name: String) throws
    func members() -> [CollabMember]
    func myRole() -> CollabRole?
    /// Network.
    func refreshMembers() throws
    /// Network.
    func createInvite(role: CollabRole, confirm: Bool, validHours: Int, maxUses: Int) throws -> CollabInvite
    /// Network.
    func invites() throws -> [CollabInvite]
    /// Network.
    func revokeInvite(id: String) throws
    func joinRequests() -> [CollabJoinRequest]
    /// Network.
    func checkJoinRequests() throws
    /// Network.
    func answerJoinRequest(id: String, accept: Bool) throws
    /// Network.
    func setMemberRole(personID: String, role: CollabRole) throws
    /// Network.
    func removeMember(personID: String) throws
    /// Makes a shared library of a folder or note in the empty folder
    /// `targetPath`. Network.
    func shareItem(path: String, targetPath: String, personName: String) throws -> LibraryBackend

    func presenceView(item: String?, page: String?)
    func presenceCursor(anchor: Int, head: Int)
    func presenceClearCursor()
    func presencePointer(_ point: CGPoint?, tool: String?)
    func presenceStrokeBegin(color: UInt32, width: Float)
    func presenceStrokePoints(_ points: [Float])
    func presenceStrokeEnd()
    func presenceLeave()
    func setPresenceVisible(_ visible: Bool)
    func peers() -> [CollabPeer]

    /// The part of the notebook page on screen, in page coordinates.
    func presenceViewport(_ rect: CGRect?)
    /// The first visible place of the Markdown note on screen (UTF-16).
    func presenceScroll(top: Int?)
    func follow(personID: String) throws
    func unfollow()
    func followTarget() -> CollabFollowTarget?
    func followers() -> [CollabPeer]
    func textAuthors(path: String) -> [CollabAuthorSpan]
    /// Stroke id to the author's color (ARGB).
    func strokeAuthorColors(pageID: String) -> [String: UInt32]
    func showAuthors() -> Bool
    func setShowAuthors(_ show: Bool)
    func mounts(in folder: String) -> [CollabMount]
    func addLibraryMount(folder: String, libraryID: String, name: String) throws
    func removeMount(id: String) throws
}

extension Color {
    /// An ARGB value from the core.
    init(argb: UInt32) {
        self.init(
            .sRGB,
            red: Double((argb >> 16) & 0xff) / 255,
            green: Double((argb >> 8) & 0xff) / 255,
            blue: Double(argb & 0xff) / 255,
            opacity: Double((argb >> 24) & 0xff) / 255
        )
    }
}

extension UIColor {
    convenience init(argb: UInt32) {
        self.init(
            red: CGFloat((argb >> 16) & 0xff) / 255,
            green: CGFloat((argb >> 8) & 0xff) / 255,
            blue: CGFloat(argb & 0xff) / 255,
            alpha: CGFloat((argb >> 24) & 0xff) / 255
        )
    }
}

/// Strings of collaboration (M8). They live in
/// Resources/Collaboration.xcstrings (en, nl, ar) and follow the in-app
/// language like `L10n`.
enum CLB {
    static let table = "Collaboration"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}
