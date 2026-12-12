// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct LumenPDFSidebar: View {
    let model: PDFReaderModel
    @Binding var tab: DocumentSidebarTab
    let paper: String
    let expanded: Bool
    let onOpenNotesFile: (() -> Void)?
    let dismiss: () -> Void
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    private var tabs: [DocumentSidebarTab] {
        tab == .bookmarks ? DocumentSidebarTab.allCases : [.contents, .pages, .notes]
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Text(verbatim: LibraryPath.lastComponent(model.path))
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                InkIconButton("Close", systemImage: "xmark", action: dismiss)
                    .accessibilityIdentifier("pdf.sidebar.close")
            }
            .padding(.leading, 20)
            .padding(.trailing, 8)
            .padding(.top, 6)
            if typeSize.isAccessibilitySize || tab == .bookmarks {
                ScrollView(.horizontal, showsIndicators: false) { tabRow.fixedSize() }
                    .padding(.horizontal, 12)
            } else {
                tabRow.padding(.horizontal, 12)
            }
            Group {
                switch tab {
                case .contents: OutlineList(model: model)
                case .pages: PDFPageStrip(model: model, lumen: true, paper: paper, expanded: expanded)
                case .bookmarks: BookmarkList(model: model)
                case .notes: AnnotationList(model: model, onOpenNotesFile: onOpenNotesFile)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .foregroundStyle(colors.onSurface)
    }

    private var tabRow: some View {
        HStack(spacing: 0) {
            ForEach(tabs) { item in
                InkTapArea { tab = item } label: {
                    Text(item.title)
                        .font(.footnote.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .inkSelected(tab == item, in: Capsule())
                        .contentShape(Rectangle())
                }
                .accessibilityAddTraits(tab == item ? .isSelected : [])
                .accessibilityIdentifier("pdf.sidebar.\(item.rawValue)")
            }
        }
        .padding(3)
        .background(colors.surfaceSunken, in: Capsule())
    }
}
