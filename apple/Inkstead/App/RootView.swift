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

    /// UI tests only: an iPad window this wide, drawn in the middle of the screen with the size class such a window
    /// has (`-ui.windowWidth 375`: Slide Over or a third of Split View; 700: a narrow regular window). The sheets the
    /// app presents still come up as the screen's.
    static let testWindowWidth: CGFloat? = {
        #if DEBUG
        let width = UserDefaults.standard.double(forKey: "ui.windowWidth")
        return width > 0 && UIDevice.current.userInterfaceIdiom == .pad ? CGFloat(width) : nil
        #else
        return nil
        #endif
    }()

    var body: some View {
        let idiom = UIDevice.current.userInterfaceIdiom
        let width = Self.testWindowWidth ?? windowWidth
        let shownClass = Self.testWindowWidth.map { FoldLayout.iPadSizeClass(width: $0) } ?? sizeClass
        Group {
            if let window, windowWidth > 0 {
                Group {
                    if FoldLayout.usesTabletShell(idiom: idiom, windowWidth: width, sizeClass: shownClass) {
                        TabletRootView()
                            .environment(\.foldOffset, FoldLayout.foldOffset(idiom: idiom, windowWidth: width))
                    } else {
                        PhoneRootView()
                    }
                }
                .environment(\.inksteadWindow, window)
                .modifier(TestWindowWidth(width: Self.testWindowWidth, sizeClass: shownClass))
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
            set: { if !$0 { FirstRun.shared.finish(opening: nil) } }
        )) {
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

/// A test window's width and size class (`RootView.testWindowWidth`); nothing outside UI tests.
private struct TestWindowWidth: ViewModifier {
    let width: CGFloat?
    let sizeClass: UserInterfaceSizeClass?

    func body(content: Content) -> some View {
        if let width {
            content
                .environment(\.horizontalSizeClass, sizeClass)
                .frame(width: width)
                .frame(maxWidth: .infinity)
                .overlay { Rectangle().strokeBorder(.secondary, lineWidth: 1).frame(width: width).allowsHitTesting(false) }
        } else {
            content
        }
    }
}
