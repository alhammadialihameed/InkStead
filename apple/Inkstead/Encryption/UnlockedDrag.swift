// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Says whether what was dragged may still be read (UI-26). A drag goes on while the person leaves the app, and another
/// app asks for what it holds only when it's dropped. Once the lock came on, or is due or the window has gone when
/// something is asked for, this drag is over for good, also after an unlock. Nothing can take back what was given before.
@MainActor
final class DragPass {
    private weak var lock: AppLockController?
    /// The cover of the window's scene: a new scene for the same window has another.
    private weak var cover: AppLockSceneCover?
    private let window: String?
    private let locks: Int
    private var isOver = false

    /// `window` is where the drag starts. Nothing is given when it isn't known.
    init(window: String?, lock: AppLockController = .shared) {
        self.window = window
        self.lock = lock
        cover = window.flatMap { lock.cover(showing: $0) }
        locks = lock.timesLocked
        _ = isValid
    }

    var isValid: Bool {
        guard !isOver, let lock, let window, let cover, lock.cover(showing: window) === cover,
              lock.timesLocked == locks, !lock.isLocked(in: window)
        else {
            isOver = true
            return false
        }
        return true
    }
}

/// The app was locked since the drag began, or its window has gone.
struct DragIsOver: Error {}

/// Makes everything that can be dragged. Each time something is asked for, the pass is checked on the main thread,
/// right before it's given. None has a name: other apps can see that without asking.
@MainActor
enum UnlockedDrag {
    static func text(_ text: String, in window: String?, lock: AppLockController = .shared) -> NSItemProvider {
        let provider = NSItemProvider() // ink-share: every type below checks its DragPass when it's asked for
        addText(text, to: provider, pass: DragPass(window: window, lock: lock))
        return provider
    }

    static func addText(_ text: String, to provider: NSItemProvider, pass: DragPass) {
        add(UTType.utf8PlainText, to: provider, pass: pass, data: Data(text.utf8))
    }

    static func add(
        _ type: UTType, to provider: NSItemProvider, visibility: NSItemProviderRepresentationVisibility = .all,
        pass: DragPass, data: Data
    ) {
        add(type.identifier, to: provider, visibility: visibility, pass: pass, data: data)
    }

    static func add(
        _ type: String, to provider: NSItemProvider, visibility: NSItemProviderRepresentationVisibility = .all,
        pass: DragPass, data: Data
    ) {
        provider.registerDataRepresentation(forTypeIdentifier: type, visibility: visibility) { done in
            let done = UncheckedSendable(done)
            Task { @MainActor in
                if pass.isValid { done.value(data, nil) } else { done.value(nil, DragIsOver()) }
            }
            return nil
        }
    }

    /// The file itself, under its own name; the system copies it when it's asked for.
    static func file(_ url: URL, in window: String?, lock: AppLockController = .shared) -> NSItemProvider? {
        guard let type = UTType(filenameExtension: url.pathExtension),
              FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return nil }
        let pass = DragPass(window: window, lock: lock)
        let provider = NSItemProvider() // ink-share: its file checks the DragPass when it's asked for
        provider.registerFileRepresentation(forTypeIdentifier: type.identifier, fileOptions: [], visibility: .all) { done in
            let done = UncheckedSendable(done)
            Task { @MainActor in
                if pass.isValid { done.value(url, false, nil) } else { done.value(nil, false, DragIsOver()) }
            }
            return nil
        }
        return provider
    }

    /// An item for a new window, when it's dropped at the edge of the screen.
    static func addActivity(for request: InksteadWindows.Request, to provider: NSItemProvider, pass: DragPass) {
        provider.registerObject(ofClass: NSUserActivity.self, visibility: .all) { done in
            let done = UncheckedSendable(done)
            Task { @MainActor in
                if pass.isValid {
                    done.value(InksteadWindows.activity(for: request), nil)
                } else {
                    done.value(nil, DragIsOver())
                }
            }
            return nil
        }
    }

    /// The only types of dragged text that other apps may see. iOS doesn't say which of its types were only for this
    /// app, so every other type, also one a later iOS adds, stays in it. A new one needs a security review.
    static let textTypesForOtherApps: Set<String> = [UTType.utf8PlainText.identifier, UTType.rtf.identifier]

    static func textVisibility(of type: String) -> NSItemProviderRepresentationVisibility {
        textTypesForOtherApps.contains(type) ? .all : .ownProcess
    }

    /// What the system made for a drag of text: the same types, each with the check. Other apps see only
    /// `textTypesForOtherApps`. It's checked again once the system has made the data.
    static func items(_ suggested: [UIDragItem], in window: String?, lock: AppLockController = .shared) -> [UIDragItem] {
        let pass = DragPass(window: window, lock: lock)
        return suggested.map { old in
            let provider = NSItemProvider() // ink-share: every type below checks its DragPass when it's asked for
            let source = UncheckedSendable(old.itemProvider)
            for type in old.itemProvider.registeredTypeIdentifiers {
                provider.registerDataRepresentation(forTypeIdentifier: type, visibility: textVisibility(of: type)) { done in
                    let done = UncheckedSendable(done)
                    Task { @MainActor in
                        guard pass.isValid else { return done.value(nil, DragIsOver()) }
                        _ = source.value.loadDataRepresentation(forTypeIdentifier: type) { data, error in
                            Task { @MainActor in
                                if pass.isValid { done.value(data, error) } else { done.value(nil, DragIsOver()) }
                            }
                        }
                    }
                    return nil
                }
            }
            let item = UIDragItem(itemProvider: provider) // ink-share: its provider checks the DragPass
            item.localObject = old.localObject
            item.previewProvider = old.previewProvider
            return item
        }
    }
}

/// Text dragged out of the app's text views and fields checks the lock. A move inside the same text is the system's
/// own and doesn't read the item.
@MainActor
final class UnlockedTextDrags: NSObject, UITextDragDelegate {
    static let shared = UnlockedTextDrags()
    private var observers: [NSObjectProtocol] = []

    /// Every text view and field, also SwiftUI's, when typing starts in it: its text can't be selected before that.
    /// One that has a drag delegate keeps it: the notes' checks the lock itself.
    func install() {
        guard observers.isEmpty else { return }
        for name in [UITextField.textDidBeginEditingNotification, UITextView.textDidBeginEditingNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { note in
                let view = note.object as? UIView
                MainActor.assumeIsolated { UnlockedTextDrags.shared.use(for: view) }
            })
        }
    }

    func use(for view: UIView?) {
        if let field = view as? UITextField, field.textDragDelegate == nil {
            field.textDragDelegate = self // ink-share: this delegate checks the lock
        } else if let text = view as? UITextView, text.textDragDelegate == nil {
            text.textDragDelegate = self // ink-share: this delegate checks the lock
        }
    }

    func textDraggableView(_ textDraggableView: UIView & UITextDraggable, itemsForDrag dragRequest: UITextDragRequest) -> [UIDragItem] {
        UnlockedDrag.items(dragRequest.suggestedItems,
                           in: AppLockController.shared.windowID(of: textDraggableView.window?.windowScene))
    }
}
