// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// What a share button shares.
enum ShareContent: Sendable {
    case text(String)
    case file(URL)
    /// A file made only when the chosen app or action asks for it, so a share sheet that is closed leaves none.
    case made(name: String, type: UTType, make: @Sendable () throws -> URL)
    /// An invite link. It never waits and is never saved.
    case secretText(String)
    /// The recovery code's file, which its own screen made and takes away. It never waits, and no copy of it is made.
    case secretFile(URL)

    var isSecret: Bool {
        switch self {
        case .secretText, .secretFile: true
        case .text, .file, .made: false
        }
    }

    /// The system's share sheet; nil when the file has gone.
    @MainActor
    func sheet() -> UIActivityViewController? {
        switch self {
        case .text(let text), .secretText(let text):
            return UIActivityViewController(activityItems: [text], applicationActivities: nil) // ink-share: opened only by UnlockedShare.run, after its lock check
        case .file(let url), .secretFile(let url):
            guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return nil }
            return UIActivityViewController(activityItems: [url], applicationActivities: nil) // ink-share: opened only by UnlockedShare.run, after its lock check
        case .made(let name, let type, let make):
            let configuration = UIActivityItemsConfiguration(itemProviders: [Self.provider(name: name, type: type, make: make)])
            configuration.metadataProvider = { key in key == .title ? name : nil }
            return UIActivityViewController(activityItemsConfiguration: configuration) // ink-share: opened only by UnlockedShare.run, after its lock check
        }
    }

    /// Makes the file away from the main thread, each time it is asked for, and not before.
    static func provider(name: String, type: UTType, make: @escaping @Sendable () throws -> URL) -> NSItemProvider {
        let provider = NSItemProvider() // ink-share: only for the share sheet, which UnlockedShare opens after its lock check
        provider.suggestedName = (name as NSString).deletingPathExtension
        provider.registerFileRepresentation(forTypeIdentifier: type.identifier, fileOptions: [], visibility: .all) { done in
            let done = UncheckedSendable(done)
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    done.value(try make(), false, nil)
                } catch {
                    done.value(nil, false, error)
                }
            }
            return nil
        }
        return provider
    }
}

/// Opens what the app shares, and never over the app lock (UI-26).
@MainActor
enum UnlockedShare {
    /// Calls `open` now, or after the unlock when the lock of `window` is on or due, also when it came on since the
    /// tap. The lock is checked right before `open`, with nothing in between. `lost` says that it didn't happen: for a
    /// secret, which never waits; without a window, whose lock can't be known; and when `open` is false, because its
    /// screen or file has gone.
    /// - Parameter settled: false while something in the window, such as a menu, still closes.
    static func run(
        in window: String?, secret: Bool = false, lock: AppLockController = .shared, defaults: UserDefaults = .standard,
        settled: @escaping @MainActor () -> Bool = { true },
        lost: @escaping @MainActor () -> Void = { ToastCenter.post(WaitingExports.lostText) },
        open: @escaping @MainActor () -> Bool
    ) {
        guard let window, !(secret && lock.isLocked(in: window)) else {
            lost()
            return
        }
        if !lock.isLocked(in: window), settled() {
            if !open() { lost() }
            return
        }
        Task {
            let id = UUID().uuidString
            var tries = 0
            while true {
                if lock.isLocked(in: window) {
                    if secret { return lost() }
                    // Only that something waits is kept, never what.
                    WaitingExports.mark(id, waits: true, in: defaults)
                    await lock.unlocked(in: window)
                    WaitingExports.mark(id, waits: false, in: defaults)
                } else if !settled(), tries < 60 {
                    tries += 1
                    try? await Task.sleep(for: .milliseconds(50))
                } else {
                    if !settled() || !open() { lost() }
                    return
                }
            }
        }
    }
}

/// Where a share button is. Its share sheet opens there, once, and in the same window.
@MainActor
final class ShareAnchor {
    fileprivate weak var button: UIView?
    /// A place on the same screen, for a button in a toolbar: the system can leave out the button's own.
    fileprivate weak var backup: UIView?
    private var isOpening = false
    private weak var sheet: UIActivityViewController?

    private var view: UIView? {
        if let button, button.window != nil { return button }
        return backup?.window == nil ? nil : backup
    }

    func share(
        _ content: ShareContent, lock: AppLockController = .shared, defaults: UserDefaults = .standard,
        lost: @escaping @MainActor () -> Void = { ToastCenter.post(WaitingExports.lostText) }
    ) {
        // A second tap while one waits or is open.
        guard !isOpening, sheet?.presentingViewController == nil else { return }
        isOpening = true
        let window = lock.windowID(of: view?.window?.windowScene)
        UnlockedShare.run(in: window, secret: content.isSecret, lock: lock, defaults: defaults, settled: { [weak self] in
            guard let top = self?.top else { return true }
            return !top.isBeingDismissed && !top.isBeingPresented
        }, lost: { [weak self] in
            self?.isOpening = false
            lost()
        }, open: { [weak self] in
            guard let self, let view = self.view, let top = self.top, window == lock.windowID(of: view.window?.windowScene),
                  let sheet = content.sheet() else { return false }
            sheet.popoverPresentationController?.sourceView = view
            sheet.popoverPresentationController?.sourceRect = view.bounds
            top.present(sheet, animated: true)
            self.sheet = sheet
            self.isOpening = false
            return true
        })
    }

    /// The screen in front, from the one that holds the button.
    private var top: UIViewController? {
        guard let view,
              var top = sequence(first: view as UIResponder, next: { $0.next }).first(where: { $0 is UIViewController }) as? UIViewController
        else { return nil }
        while let next = top.presentedViewController { top = next }
        return top
    }
}

/// The anchors of a list's items, by path: each item's menu shares from its own tile.
@MainActor
final class ShareAnchors {
    private var anchors: [String: ShareAnchor] = [:]

    func anchor(for path: String) -> ShareAnchor {
        if let anchor = anchors[path] { return anchor }
        let anchor = ShareAnchor()
        anchors[path] = anchor
        return anchor
    }
}

private struct ShareAnchorView: UIViewRepresentable {
    let anchor: ShareAnchor
    let isBackup: Bool

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        if isBackup { anchor.backup = view } else { anchor.button = view }
    }
}

extension View {
    /// The share sheet points at this view: the button, or the button of the menu it is in.
    func shareAnchor(_ anchor: ShareAnchor) -> some View {
        background(ShareAnchorView(anchor: anchor, isBackup: false).accessibilityHidden(true))
    }

    /// On the screen of a toolbar's share button: the top corner the toolbar's buttons are in, if the button's own
    /// place can't be used.
    func shareAnchorBackup(_ anchor: ShareAnchor) -> some View {
        overlay(alignment: .topTrailing) {
            ShareAnchorView(anchor: anchor, isBackup: true)
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
