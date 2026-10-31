// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Cloud folders without the core: the stub keeps its library in memory, so a
// picked folder only changes what Settings shows, and a rescan finds nothing.

extension StubLibraryBackend: CloudFolderBackend {
    var isCloudFolder: Bool { LibraryPlace.folder != nil }

    func rescan() throws -> CloudFolderInfo { .empty }
}
