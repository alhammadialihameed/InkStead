// SPDX-License-Identifier: GPL-3.0-or-later

import AppIntents
import Foundation

#if canImport(VisualIntelligence)
import Vision
import VisualIntelligence
#endif

// ORG-20 step 3: "Search with Inkstead" in Visual Intelligence (iOS 26). What the camera or a
// screenshot shows arrives as labels and a picture; the picture's text is recognized on the
// device (Vision), and both are matched with Find notes, so encrypted notes and locked notebooks
// stay out and "Show notes to the system assistant" applies. Nothing leaves the device.

/// The search words from what Visual Intelligence saw; pure, so the tests run it.
enum VisualSearchTerms {
    /// Labels first, then the longest lines of recognized text; short, repeated and number-only
    /// terms are left out. At most `limit` queries.
    static func queries(labels: [String], text: [String], limit: Int = 6) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        let lines = text.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .sorted { $0.count > $1.count }
        for raw in labels + lines {
            let term = raw.split(whereSeparator: \.isWhitespace).prefix(6).joined(separator: " ")
            let key = term.lowercased()
            guard term.count >= 3, term.contains(where: \.isLetter), seen.insert(key).inserted else { continue }
            out.append(term)
            if out.count == limit { break }
        }
        return out
    }

    /// Notes for the queries, best first and without repeats.
    static func notes(
        for queries: [String], in library: AssistantBackend, appLocked: Bool, limit: Int = 20
    ) throws -> [AssistantNoteInfo] {
        var seen = Set<String>()
        var out: [AssistantNoteInfo] = []
        for q in queries {
            for note in try library.assistantFindNotes(q, limit: 10, appLocked: appLocked) where seen.insert(note.path).inserted {
                out.append(note)
                if out.count == limit { return out }
            }
        }
        return out
    }
}

#if canImport(VisualIntelligence)
@available(iOS 26.0, *)
struct NoteVisualSearch: IntentValueQuery {
    func values(for input: SemanticContentDescriptor) async throws -> [NoteEntity] {
        let library = try AssistantLibrary.require()
        let locked = await AssistantLock.now.appLocked
        var text: [String] = []
        if let picture = input.pixelBuffer {
            text = picture.withUnsafeBuffer { buffer in
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .fast
                try? VNImageRequestHandler(cvPixelBuffer: buffer).perform([request])
                return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            }
        }
        let queries = VisualSearchTerms.queries(labels: input.labels, text: text)
        return try VisualSearchTerms.notes(for: queries, in: library, appLocked: locked).map(NoteEntity.init)
    }
}
#endif
