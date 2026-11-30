// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// A window of the app (M9): its id for the core's per-window tabs and,
/// for a window just opened with "Open in New Window" or by dragging a tab
/// or an item out, the item to show first.
struct InksteadWindow: Equatable {
    /// The core's window id; `WorkspaceState.mainWindow` for the first window.
    var id: String
    var request: InksteadWindows.Request?

    static let main = InksteadWindow(id: WorkspaceState.mainWindow, request: nil)
}

extension EnvironmentValues {
    @Entry var inksteadWindow = InksteadWindow.main
}

/// More than one Inkstead window on iPad (M9). Each window is a scene with
/// its own tabs; the library, the app lock, the eye comfort tint and the
/// study timer are shared.
///
/// A window's id lives in its scene session's `userInfo`, which iPadOS
/// keeps across launches, so a window comes back with its own tabs. The
/// first window uses the core's main workspace, so the tabs from before
/// there were windows stay in it. A new window is asked for with an
/// `NSUserActivity` (from the menu, or dragged out of the app); the app
/// delegate copies the request into the new session before the window
/// appears.
@MainActor
enum InksteadWindows {
    static let activityType = "org.inkstead.app.window"
    /// `userInfo` keys of a scene session and of the activity.
    static let windowKey = "inkstead.window"
    static let requestKey = "inkstead.request"
    /// The session value of the main window (an empty string can't be told
    /// apart from a missing one in `userInfo`).
    private static let mainValue = "main"

    /// What a new window opens first.
    struct Request: Equatable {
        var window: String
        var path: String
        var page: String?
        /// The window a tab was dragged out of; that window closes the tab.
        var from: String?

        var userInfo: [String: String] {
            var info = ["window": window, "path": path]
            if let page { info["page"] = page }
            if let from { info["from"] = from }
            return info
        }

        init(window: String = UUID().uuidString, path: String, page: String? = nil, from: String? = nil) {
            self.window = window
            self.path = path
            self.page = page
            self.from = from
        }

        init?(userInfo: [AnyHashable: Any]?) {
            guard let info = userInfo, let window = info["window"] as? String, let path = info["path"] as? String,
                  !window.isEmpty, !path.isEmpty else { return nil }
            self.init(
                window: window, path: path, page: (info["page"] as? String).flatMap { $0.isEmpty ? nil : $0 },
                from: info["from"] as? String
            )
        }
    }

    /// Posted with `Request` in `object` when a tab was dragged into a new
    /// window: the window it came from closes it.
    static let tabMovedOut = Notification.Name("org.inkstead.windows.tabMovedOut")
    /// Posted with the core ids of windows the person closed (`[String]`).
    static let windowsClosed = Notification.Name("org.inkstead.windows.closed")

    /// The windows on screen now, by scene.
    private static var live: [ObjectIdentifier: String] = [:]
    private static var observesDisconnect = false

    /// Whether this device can show more than one window.
    static var canOpen: Bool {
        UIDevice.current.userInterfaceIdiom == .pad && UIApplication.shared.supportsMultipleScenes
    }

    // MARK: Opening

    /// Opens `path` in a new window. False when the device has one window.
    @discardableResult
    static func open(path: String, page: String? = nil) -> Bool {
        guard canOpen else { return false }
        let activity = activity(for: Request(path: path, page: page))
        UIApplication.shared.requestSceneSessionActivation(nil, userActivity: activity, options: nil)
        return true
    }

    static func activity(for request: Request) -> NSUserActivity {
        let activity = NSUserActivity(activityType: activityType)
        activity.userInfo = request.userInfo
        activity.title = LibraryPath.stem(request.path)
        activity.targetContentIdentifier = activityType
        return activity
    }

    /// What a dragged tab or item carries: dropped outside the app's windows
    /// (on iPad, at the edge of the screen) it opens a new window. `text`
    /// adds the path as text for drops inside the library (moving into a
    /// folder).
    static func itemProvider(path: String, page: String? = nil, from: String? = nil, text: Bool) -> NSItemProvider {
        let provider = text ? NSItemProvider(object: path as NSString) : NSItemProvider()
        if canOpen {
            provider.registerObject(activity(for: Request(path: path, page: page, from: from)), visibility: .all)
        }
        provider.suggestedName = LibraryPath.stem(path)
        return provider
    }

    // MARK: Scenes

    /// Called by the app delegate for a new session: keeps the request the
    /// window was opened with.
    static func connecting(_ session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let activity = options.userActivities.first(where: { $0.activityType == activityType }),
              let info = activity.userInfo else { return }
        var userInfo = session.userInfo ?? [:]
        userInfo[requestKey] = info
        session.userInfo = userInfo
    }

    /// The window a scene shows. A scene seen for the first time takes the
    /// id of the request it came with, or becomes the main window when no
    /// other window is, or gets a new id; the id is kept in the session.
    static func attach(_ scene: UIWindowScene) -> InksteadWindow {
        observeDisconnect()
        let session = scene.session
        var userInfo = session.userInfo ?? [:]
        let request = Request(userInfo: userInfo[requestKey] as? [AnyHashable: Any])
        let value: String
        if let saved = userInfo[windowKey] as? String, !saved.isEmpty {
            value = saved
        } else if let request {
            value = request.window
        } else {
            value = live.values.contains(mainValue) ? UUID().uuidString : mainValue
        }
        userInfo[windowKey] = value
        userInfo[requestKey] = nil
        session.userInfo = userInfo
        live[ObjectIdentifier(scene)] = value
        let window = InksteadWindow(id: coreID(value), request: request)
        if let request, request.from != nil {
            NotificationCenter.default.post(name: tabMovedOut, object: request)
        }
        return window
    }

    static func coreID(_ value: String) -> String { value == mainValue ? WorkspaceState.mainWindow : value }

    /// Whether the window with this core id is in front now.
    static func isInFront(_ id: String) -> Bool {
        UIApplication.shared.connectedScenes.contains { scene in
            (scene.activationState == .foregroundActive || scene.activationState == .foregroundInactive)
                && live[ObjectIdentifier(scene)].map(coreID) == id
        }
    }

    /// The core ids of the windows this device still has (on screen or in
    /// the app switcher).
    static var sessionWindows: Set<String> {
        Set(UIApplication.shared.openSessions.compactMap { $0.userInfo?[windowKey] as? String }.map(coreID))
    }

    /// Called by the app delegate when the person closed windows.
    static func discarded(_ sessions: Set<UISceneSession>) {
        let closed = sessions.compactMap { $0.userInfo?[windowKey] as? String }.map(coreID)
            .filter { $0 != WorkspaceState.mainWindow }
        guard !closed.isEmpty else { return }
        NotificationCenter.default.post(name: windowsClosed, object: closed)
    }

    private static var pruned = false

    /// Once per launch: forgets the tabs of windows closed while the app
    /// was not running.
    static func prune(_ backend: WorkspaceBackend) {
        guard !pruned, canOpen else { return }
        pruned = true
        let open = sessionWindows
        for window in backend.workspaceWindows() where !open.contains(window) {
            backend.closeWorkspaceWindow(window)
        }
    }

    private static func observeDisconnect() {
        guard !observesDisconnect else { return }
        observesDisconnect = true
        NotificationCenter.default.addObserver(forName: UIScene.didDisconnectNotification, object: nil, queue: .main) { note in
            guard let scene = note.object as? UIScene else { return }
            let key = ObjectIdentifier(scene)
            MainActor.assumeIsolated {
                guard let closed = live.removeValue(forKey: key).map(coreID) else { return }
                let open = Set(live.values.map(coreID))
                if !open.contains(closed) { LoadedWindows.remove(closed) }
                KnowledgeActions.shared.windowClosed(closed, open: open)
            }
        }
    }
}

/// Finds the window scene of the view it sits in.
struct WindowSceneReader: UIViewRepresentable {
    let onScene: (UIWindowScene) -> Void

    func makeUIView(context: Context) -> Probe {
        let view = Probe()
        view.onScene = onScene
        return view
    }

    func updateUIView(_ view: Probe, context: Context) {}

    final class Probe: UIView {
        var onScene: ((UIWindowScene) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            isUserInteractionEnabled = false
            guard let scene = window?.windowScene else { return }
            let onScene = onScene
            Task { @MainActor in onScene?(scene) }
        }
    }
}
