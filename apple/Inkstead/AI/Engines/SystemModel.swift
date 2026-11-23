// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

#if canImport(FoundationModels)
import FoundationModels
#endif

// The system model of iPad and iPhone for note views and the other AI
// features (AUD-23, Q-AUD-6): Apple Foundation Models, on this device. The
// core calls it through `LanguageModelAdapter` (CoreAdapter+SystemModel.swift)
// as the "System model" engine. Nothing leaves the device.

/// A request for the system model: what goes into the session's
/// instructions and what is asked.
struct SystemModelPrompt: Equatable {
    var instructions: String
    var prompt: String

    /// System messages become the instructions; the rest the prompt, with
    /// earlier turns labelled so a follow-up keeps its context.
    init(messages: [(role: String, content: String)]) {
        instructions = messages.filter { $0.role == "system" }.map(\.content).joined(separator: "\n\n")
        let turns = messages.filter { $0.role != "system" }
        if turns.count == 1 {
            prompt = turns[0].content
        } else {
            prompt = turns.map { ($0.role == "assistant" ? "Answer: " : "Question: ") + $0.content }
                .joined(separator: "\n\n")
        }
    }
}

enum SystemModel {
    /// The context of the system model, in tokens.
    static let contextTokens: UInt32 = 4096

    /// Whether Foundation Models can answer on this device now (iOS 26 and
    /// later, Apple Intelligence on and the model ready).
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability { return true }
        }
        #endif
        return false
    }

    /// Answers `request`, blocking the calling thread (the core calls from
    /// a worker thread). Returns the text or the error's description.
    static func answer(_ request: SystemModelPrompt, temperature: Float, maxTokens: UInt32) -> Result<String, Error> {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let box = ResultBox()
            let done = DispatchSemaphore(value: 0)
            Task.detached(priority: .userInitiated) {
                do {
                    let session = LanguageModelSession(instructions: request.instructions)
                    let options = GenerationOptions(
                        temperature: Double(temperature), maximumResponseTokens: Int(maxTokens))
                    let response = try await session.respond(to: request.prompt, options: options)
                    box.value = .success(response.content)
                } catch {
                    box.value = .failure(error)
                }
                done.signal()
            }
            done.wait()
            return box.value ?? .failure(SystemModelError.unavailable)
        }
        #endif
        return .failure(SystemModelError.unavailable)
    }
}

enum SystemModelError: LocalizedError {
    case unavailable

    var errorDescription: String? { "this device has no system model" }
}

private final class ResultBox: @unchecked Sendable {
    var value: Result<String, Error>?
}
