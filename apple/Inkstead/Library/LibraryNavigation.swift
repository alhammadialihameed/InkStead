// SPDX-License-Identifier: GPL-3.0-or-later

import Observation
import SwiftUI

/// A place in the library that can be pushed on a navigation stack.
enum LibraryRoute: Hashable {
    case folder(String)
    case tag(String)
    case section(LibrarySection)
    /// Sync and devices, from the phone's Notes list.
    case syncSettings
}

/// The navigation stack of one library column, so a breadcrumb can jump to
/// any folder above the current one.
@MainActor
@Observable
final class LibraryNavigator {
    var stack: [LibraryRoute] = []
    /// The folder at the root of this stack, or nil when the root is not a
    /// folder (the phone's Notes list, search, tags).
    let rootFolder: String?
    /// Called for a folder outside this stack; the iPad selects it in the sidebar.
    var showElsewhere: ((String) -> Void)?

    init(rootFolder: String?) {
        self.rootFolder = rootFolder
    }

    func goToFolder(_ target: String) {
        if let root = rootFolder {
            if LibraryPath.isInside(target, folder: root) {
                // The folders between the root (exclusive) and the target.
                stack = LibraryPath.ancestors(target).filter { $0.count > root.count }.map(LibraryRoute.folder)
            } else if let showElsewhere {
                stack = []
                showElsewhere(target)
            } else {
                stack = LibraryPath.ancestors(target).map(LibraryRoute.folder)
            }
        } else {
            stack = LibraryPath.ancestors(target).map(LibraryRoute.folder)
        }
    }

    func push(_ route: LibraryRoute) {
        stack.append(route)
    }
}

extension View {
    /// The screens a library stack can push. The navigator is passed to each
    /// screen here: inside a split view's detail column, pushed screens don't
    /// see what is set on the NavigationStack around them.
    func libraryDestinations(_ navigator: LibraryNavigator) -> some View {
        navigationDestination(for: LibraryRoute.self) { route in
            Group {
                switch route {
                case .folder(let path):
                    FolderScreen(path: path)
                case .tag(let tag):
                    TagItemsScreen(tag: tag)
                // Today is the iPhone's Today screen for now; the Lumen Today replaces it (A4).
                case .section(.today):
                    TodayView()
                case .section(let section):
                    SectionScreen(section: section)
                case .syncSettings:
                    SyncSettingsView()
                }
            }
            .environment(navigator)
        }
    }
}
