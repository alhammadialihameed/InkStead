// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation

// Signing in to a WebDAV server or Nextcloud (SYN-19), for backups and for
// folder sync: Nextcloud through Login Flow v2, any other server with an
// address, a user name and an app password.

/// A WebDAV folder and the app password for it.
struct WebDavCredentials: Equatable, Sendable {
    var url: String
    var user: String
    var password: String
}

/// A started Nextcloud login: the page to open, and what to poll.
struct NextcloudSignInStep: Equatable, Sendable {
    var loginURL: URL
    var endpoint: String
    var token: String
}

/// Nextcloud Login Flow v2 on the app's side: the core starts the login,
/// the browser shows Nextcloud's own sign-in, and the app asks every few
/// seconds whether access was granted. The person never types a password
/// into Inkstead; the app password the server hands over is passed on once
/// and not kept here. The steps are passed in, so tests drive it without a
/// server or a browser.
@MainActor
@Observable
final class NextcloudSignIn {
    enum Phase: Equatable {
        case idle, starting, browser, done, failed(String)
    }

    /// How often the app asks; the server forgets the login after 20 minutes.
    static let pollInterval: Duration = .seconds(3)
    static let timeout: TimeInterval = 20 * 60

    private(set) var phase = Phase.idle
    /// The app password, until `take()`.
    private var credentials: WebDavCredentials?
    private var step: NextcloudSignInStep?
    private var started = Date.distantPast
    private var generation = 0

    @ObservationIgnored let begin: @Sendable (String) async throws -> NextcloudSignInStep
    @ObservationIgnored let poll: @Sendable (NextcloudSignInStep) async throws -> WebDavCredentials?
    @ObservationIgnored let open: @MainActor (URL) async -> Bool

    init(begin: @escaping @Sendable (String) async throws -> NextcloudSignInStep,
         poll: @escaping @Sendable (NextcloudSignInStep) async throws -> WebDavCredentials?,
         open: @escaping @MainActor (URL) async -> Bool) {
        self.begin = begin
        self.poll = poll
        self.open = open
    }

    /// A Nextcloud address: something with a dot or a port, no spaces.
    nonisolated static func canStart(_ server: String) -> Bool {
        let s = server.trimmingCharacters(in: .whitespaces)
        return s.count > 3 && (s.contains(".") || s.contains(":")) && !s.contains(" ")
    }

    /// Starts a login and opens its page in the browser.
    func start(server: String, now: Date = Date()) async {
        generation += 1
        let mine = generation
        phase = .starting
        credentials = nil
        step = nil
        do {
            let step = try await begin(server.trimmingCharacters(in: .whitespaces))
            guard mine == generation else { return }
            self.step = step
            started = now
            guard await open(step.loginURL) else {
                guard mine == generation else { return }
                self.step = nil
                phase = .failed(L10n.tr("The browser did not open."))
                return
            }
            guard mine == generation else { return }
            phase = .browser
        } catch {
            guard mine == generation else { return }
            phase = .failed(error.userMessage)
        }
    }

    /// One poll; true once the app password is here.
    @discardableResult
    func tick(now: Date = Date()) async -> Bool {
        guard phase == .browser, let step else { return false }
        if now.timeIntervalSince(started) >= Self.timeout {
            self.step = nil
            phase = .failed(L10n.tr("The sign-in took longer than 20 minutes. Start it again."))
            return false
        }
        let mine = generation
        do {
            let answer = try await poll(step)
            guard mine == generation, let answer else { return false }
            self.step = nil
            credentials = answer
            phase = .done
            return true
        } catch {
            guard mine == generation else { return false }
            self.step = nil
            phase = .failed(error.userMessage)
            return false
        }
    }

    /// Polls until the person is done, gave up, or the time ran out.
    func waitForAccess() async {
        while phase == .browser, !Task.isCancelled {
            try? await Task.sleep(for: Self.pollInterval)
            await tick()
        }
    }

    /// The person gave up; a late answer is dropped.
    func cancel() {
        generation += 1
        step = nil
        phase = .idle
    }

    /// Hands the app password over once and forgets it.
    func take() -> WebDavCredentials? {
        defer {
            credentials = nil
            if phase == .done { phase = .idle }
        }
        return credentials
    }
}
