// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Picks the shell for the window: the sidebar layout on an iPad window of regular width (and on a Mac running
/// the iPad app) and on the open iPhone Duo; the tab bar on iPhone, on the Duo's cover, and on an iPad window of
/// compact width (Slide Over, a third of Split View) (FoldLayout; HIG: Layout).
struct RootView: View {
    // A compact iPad changes shells. The importer and its pending choices belong to the window.
    @State private var importLibrary: LibraryStore? = LumenImport.isOn && UIDevice.current.userInterfaceIdiom == .pad
        ? LibraryStore() : nil
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    /// M9: which window this is; the shell waits until it is known.
    @State private var window: InksteadWindow?
    /// The window's full width, safe areas included; the shell waits until it is known.
    @State private var windowWidth: CGFloat = 0
    /// UI tests only: the scene whose windows `-ui.windowWidth` narrows.
    @State private var testScene: UIWindowScene?
    /// The window's own size class: compact for an iPad in Slide Over or a third of Split View.
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// UI tests only: an iPad window this wide, in the middle of the screen with the size class such a window has
    /// (`-ui.windowWidth 320`: Slide Over or a third of Split View; 700: a narrow regular window). The app's real
    /// windows are narrowed (`TestWindow`), so what they present stays inside.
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
                        TabletRootView(library: importLibrary, importInDetail: importLibrary != nil &&
                            LumenImport.usesColumns(width: width, pad: idiom == .pad, accessibilitySize: typeSize.isAccessibilitySize))
                            .environment(\.foldOffset, FoldLayout.foldOffset(idiom: idiom, windowWidth: width))
                    } else if LumenFlags.shared.shell {
                        // The Lumen tab bar (Today, Library, Search, Settings) behind its flag; the iPad shell
                        // switches its sidebar inside TabletRootView.
                        LumenPhoneRootView(library: importLibrary, showsExtraPlaces: LumenFlags.shared.showsExtraPlaces)
                    } else {
                        PhoneRootView(library: importLibrary)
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
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: {
                    windowWidth = $0
                    // The system set the window back to the screen (a rotation): narrow it again.
                    if let width = Self.testWindowWidth, let testScene, abs($0 - width) > 0.5 {
                        TestWindow.narrow(testScene, width: width)
                    }
                }
        }
        .background(WindowSceneReader { scene in
            if window == nil {
                AppLockController.shared.install(in: scene)
                window = InksteadWindows.attach(scene)
            }
            if let width = Self.testWindowWidth {
                testScene = scene
                TestWindow.narrow(scene, width: width)
            }
        }.allowsHitTesting(false))
        .inkThemed()
        // Debug builds, `-lumen.ai.fixtures`: the Ask layout with invented text for the Lumen AI pictures.
        .modifier(LumenAIFixtureHost())
        // M9: the eye comfort tint over the whole scene.
        .background(EyeComfortHost().allowsHitTesting(false))
        // M9: last run's crash, asked about once, in the main window (PLT-14).
        .sheet(isPresented: Binding(
            // Leave the report pending until the welcome has released the presenter.
            get: { window?.id == WorkspaceState.mainWindow && CrashCenter.shared.promptDue && !StartupRules.waitingForWelcome },
            set: { if !$0 { CrashCenter.shared.closePrompt() } }
        )) {
            CrashPromptView()
                .inkThemed()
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
        // The handwriting queue waits while the screen is touched.
        .background(TouchWatcherHost().allowsHitTesting(false))
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { EyeComfortOverlay.shared.refresh() }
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
        if width != nil {
            // The window itself is narrowed (TestWindow); this only gives the first frame the right size class.
            content.environment(\.horizontalSizeClass, sizeClass)
        } else {
            content
        }
    }
}

/// UI tests only: narrows the scene's real windows to the test width, in the middle of the screen, with the size
/// class such a window has. Presented screens (the editor is a full-screen cover) then stay inside the window as in
/// Slide Over or Split View; a SwiftUI frame alone let them cover the whole screen (IPadSizes, 28 Nov).
enum TestWindow {
    @MainActor
    static func narrow(_ scene: UIWindowScene, width: CGFloat) {
        let sizeClass: UIUserInterfaceSizeClass = FoldLayout.iPadSizeClass(width: width) == .compact ? .compact : .regular
        // Reading an override that was never set throws (iOS 18: "no override"), so ask first.
        let overrides = scene.traitOverrides
        if !overrides.contains(UITraitHorizontalSizeClass.self) || overrides.horizontalSizeClass != sizeClass {
            scene.traitOverrides.horizontalSizeClass = sizeClass
        }
        let screen = scene.coordinateSpace.bounds
        let frame = CGRect(x: ((screen.width - width) / 2).rounded(), y: 0, width: width, height: screen.height)
        for window in scene.windows where window.frame != frame {
            window.frame = frame
        }
    }
}
