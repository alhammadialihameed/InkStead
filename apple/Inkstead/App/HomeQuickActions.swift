// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import UIKit

/// Home-screen app icon quick actions (Flow 13): "New handwritten note" and "New voice note".
/// When App Lock is active, actions queue in `WaitingRequests` and run after unlock.
enum HomeQuickAction: String, CaseIterable {
    case newHandwrittenNote = "org.inkstead.app.action.newHandwrittenNote"
    case newVoiceNote = "org.inkstead.app.action.newVoiceNote"

    var title: String {
        switch self {
        case .newHandwrittenNote: L10n.tr("New handwritten note")
        case .newVoiceNote: L10n.tr("New voice note")
        }
    }

    var systemImage: String {
        switch self {
        case .newHandwrittenNote: "pencil.tip.crop.circle"
        case .newVoiceNote: "mic"
        }
    }

    var shortcutItem: UIApplicationShortcutItem {
        UIApplicationShortcutItem(
            type: rawValue,
            localizedTitle: title,
            localizedSubtitle: nil,
            icon: UIApplicationShortcutIcon(systemImageName: systemImage)
        )
    }
}

enum HomeQuickActions {
    static func shortcutItems() -> [UIApplicationShortcutItem] {
        HomeQuickAction.allCases.map(\.shortcutItem)
    }

    @MainActor
    static func install(on application: UIApplication = .shared) {
        application.shortcutItems = shortcutItems()
    }

    static func action(for item: UIApplicationShortcutItem) -> HomeQuickAction? {
        HomeQuickAction(rawValue: item.type)
    }

    /// Runs a home-screen quick action, or queues it behind App Lock when the app is locked.
    @MainActor
    @discardableResult
    static func handle(
        _ action: HomeQuickAction,
        lockedNow: Bool? = nil,
        waiting: WaitingRequests = .shared,
        actions: KnowledgeActions = .shared,
        postAssistant: (AssistantRequest) -> Void = AssistantRequests.post
    ) -> Bool {
        if lockedNow ?? AppLockController.shared.isLockedNow {
            switch action {
            case .newHandwrittenNote:
                waiting.add(.capture(kind: "notebook", via: "shortcut"))
            case .newVoiceNote:
                waiting.add(.record)
            }
            return true
        }
        switch action {
        case .newHandwrittenNote:
            actions.request = .capture(kind: "notebook", via: "shortcut")
        case .newVoiceNote:
            postAssistant(.record)
        }
        return true
    }

    @MainActor
    @discardableResult
    static func handle(
        _ item: UIApplicationShortcutItem,
        lockedNow: Bool? = nil,
        waiting: WaitingRequests = .shared,
        actions: KnowledgeActions = .shared,
        postAssistant: (AssistantRequest) -> Void = AssistantRequests.post
    ) -> Bool {
        guard let action = action(for: item) else { return false }
        return handle(action, lockedNow: lockedNow, waiting: waiting, actions: actions, postAssistant: postAssistant)
    }
}

/// Receives home-screen quick actions when the app is already running in a scene.
final class HomeQuickActionSceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        let handled = HomeQuickActions.handle(shortcutItem)
        completionHandler(handled)
    }
}
