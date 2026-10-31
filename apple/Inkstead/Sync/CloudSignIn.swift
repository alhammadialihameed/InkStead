// SPDX-License-Identifier: GPL-3.0-or-later

import AuthenticationServices
import Foundation
import UIKit

enum CloudSignInError: LocalizedError {
    case badURL
    case notConfigured
    case cancelled
    case noWindow

    var errorDescription: String? {
        switch self {
        case .badURL: L10n.tr("The sign-in page could not be opened.")
        case .notConfigured: L10n.tr("Not configured in this build")
        case .cancelled: L10n.tr("Sign-in was cancelled.")
        case .noWindow: L10n.tr("The sign-in page could not be opened.")
        }
    }
}

/// Signs in to Google Drive, OneDrive or Dropbox (SYN-29). The core makes the sign-in
/// URL with PKCE and later exchanges the code; this only shows the
/// provider's page in a system browser sheet, which never shares its cookies
/// or the password with the app, and hands back the redirect.
@MainActor
final class CloudSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?
    private weak var anchor: UIWindow?

    /// Opens `url` and waits for the provider to redirect to `redirectURI`.
    /// Returns the full redirect URL, which carries the code and the state.
    func run(url: URL, redirectURI: String) async throws -> URL {
        guard let scheme = URL(string: redirectURI)?.scheme, !scheme.isEmpty else { throw CloudSignInError.notConfigured }
        guard let window = Self.keyWindow() else { throw CloudSignInError.noWindow }
        anchor = window
        defer { session = nil }
        return try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callback: .customScheme(scheme)) { callbackURL, error in
                if let callbackURL {
                    continuation.resume(returning: callbackURL)
                } else if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                    continuation.resume(throwing: CloudSignInError.cancelled)
                } else {
                    continuation.resume(throwing: error ?? CloudSignInError.cancelled)
                }
            }
            session.presentationContextProvider = self
            // Shares the browser's sign-in, so a person already signed in to
            // Google or Dropbox in Safari only has to allow access.
            session.prefersEphemeralWebBrowserSession = false
            self.session = session
            if !session.start() {
                continuation.resume(throwing: CloudSignInError.badURL)
            }
        }
    }

    func cancel() {
        session?.cancel()
        session = nil
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated { anchor ?? Self.keyWindow() ?? ASPresentationAnchor() }
    }

    private static func keyWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let active = scenes.filter { $0.activationState == .foregroundActive }
        for scene in active + scenes {
            if let window = scene.keyWindow ?? scene.windows.first { return window }
        }
        return nil
    }

    /// Whether `url` is the redirect for `redirectURI`, so a stray URL never reaches the core.
    nonisolated static func isRedirect(_ url: URL, for redirectURI: String) -> Bool {
        guard let expected = URL(string: redirectURI), let scheme = expected.scheme else { return false }
        return url.scheme?.lowercased() == scheme.lowercased()
    }
}
