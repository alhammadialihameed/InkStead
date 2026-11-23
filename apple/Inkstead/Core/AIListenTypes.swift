// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// AUD-26: what "Listen" reads, from the core. NoteSpeaker reads it with the
// device's voices. Reading aloud is not an AI feature; "Listen as a
// conversation" needs the AI switch and its own ("listen").

protocol AIListenService: AnyObject {
    /// Blocking: the script of a note, notebook or PDF.
    func listenScript(_ path: String) throws -> [ListenUtterance]
    /// "Listen as a conversation": run the plan, then `conversationScript`.
    func prepareListenConversation(path: String, key: String?) throws -> AIPlanBackend
    func conversationScript(_ plan: AIPlanBackend, noteLang: String) -> [ListenUtterance]
}
