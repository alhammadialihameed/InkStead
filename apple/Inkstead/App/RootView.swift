// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Picks the shell for the window: the sidebar layout on an iPad window of regular width (and on a Mac running
/// the iPad app) and on the open iPhone Duo; the tab bar on iPhone, on the Duo's cover, and on an iPad window of
/// compact width (Slide Over, a third of Split View) (FoldLayout; HIG: Layout).
struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    /// M9: which window this is; the shell waits until it is known.
    @State private var window: InksteadWindow?
    /// The window's full width, safe areas included; the shell waits until it is known.
    @State private var windowWidth: CGFloat = 0
    /// The window's own size class: compact for an iPad in Slide Over or a third of Split View.
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let idiom = UIDevice.current.userInterfaceIdiom
        Group {
            if let window, windowWidth > 0 {
                Group {
                    if FoldLayout.usesTabletShell(idiom: idiom, windowWidth: windowWidth, sizeClass: sizeClass) {
                        TabletRootView()
                            .environment(\.foldOffset, FoldLayout.foldOffset(idiom: idiom, windowWidth: windowWidth))
                    } else {
                        PhoneRootView()
                    }
                }
                .environment(\.inksteadWindow, window)
            } else {
                Color.clear
            }
        }
        .background {
            Color.clear
                .ignoresSafeArea()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { windowWidth = $0 }
        }
        .background(WindowSceneReader { scene in
            if window == nil { window = InksteadWindows.attach(scene) }
        }.allowsHitTesting(false))
        .inkThemed()
        // M9: the eye comfort tint over the whole scene.
        .background(EyeComfortHost().allowsHitTesting(false))
        // M9: last run's crash, asked about once, in the main window (PLT-14).
        .sheet(isPresented: Binding(
            get: { window?.id == WorkspaceState.mainWindow && CrashCenter.shared.promptDue },
            set: { if !$0 { CrashCenter.shared.closePrompt() } }
        )) {
            CrashPromptView()
        }
        // UI-15: the first run, once, in the main window. Over the library, which
        // is already usable underneath.
        .fullScreenCover(isPresented: Binding(
            get: { window?.id == WorkspaceState.mainWindow && FirstRun.shared.isShown },
            // Only when the system closed it: a finish that chose a page has already closed it.
            set: { if !$0, FirstRun.shared.isShown { FirstRun.shared.finish(opening: nil) } }
        ), onDismiss: {
            // The page the first run ended with opens once the cover has gone, not while it is going.
            FirstRun.shared.coverClosed()
        }) {
            FirstRunView { page in FirstRun.shared.finish(opening: page) }
                .inkThemed()
        }
        // M9: the app lock's window over the whole scene (UI-26).
        .background(AppLockHost().allowsHitTesting(false))
        // The handwriting queue waits while the screen is touched.
        .background(TouchWatcherHost().allowsHitTesting(false))
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                EyeComfortOverlay.shared.refresh()
                AppLockController.shared.didBecomeActive()
            case .inactive:
                AppLockController.shared.willResignActive()
            case .background:
                AppLockController.shared.didEnterBackground()
            @unknown default:
                break
            }
        }
    }
}

#Preview {
    RootView()
}
