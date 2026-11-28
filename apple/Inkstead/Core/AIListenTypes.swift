// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// AUD-26: what "Listen" reads, from the core. NoteSpeaker reads it with the
// device's voices. Reading aloud is not an AI feature; "Listen as a
// conversation" needs the AI switch and its own ("listen").

protocol AIListenService: AnyObject {
    /// Blocking: the script of a note, notebook or PDF.
    func listenScript(_ path: String) throws -> [ListenUtterance]
    /// The script of a Markdown text (a note view, a summary).
    func listenScript(markdown: String, noteLang: String) -> [ListenUtterance]
    /// "Listen as a conversation": run the plan, then `conversationScript`.
    func prepareListenConversation(path: String, key: String?) throws -> AIPlanBackend
    func conversationScript(_ plan: AIPlanBackend, noteLang: String) -> [ListenUtterance]
    /// The voice for `lang` among this device's: the chosen one, else the best; nil when none is installed.
    func pickVoice(lang: String, voices: [ListenVoice], chosen: String?, region: String) -> String?
    /// Two voices for a conversation (the same one twice when there is one).
    func conversationVoices(lang: String, voices: [ListenVoice], region: String) -> [String]
}

extension AIListenService {
    /// The pick without the core: the chosen voice, else the best of `lang`'s (by quality), else one of its region.
    static func fallbackVoice(lang: String, voices: [ListenVoice], chosen: String?) -> String? {
        if let chosen, voices.contains(where: { $0.id == chosen }) { return chosen }
        let base = lang.lowercased().split(separator: "-").first.map(String.init) ?? lang.lowercased()
        let matching = voices.filter { ($0.lang.lowercased().split(separator: "-").first.map(String.init) ?? "") == base }
        return matching.max { $0.quality < $1.quality }?.id
    }
}
