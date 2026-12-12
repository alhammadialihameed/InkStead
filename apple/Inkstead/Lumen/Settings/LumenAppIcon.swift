// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Catalog names match the five drawings in Logo-Concepts. UIKit uses nil for the primary icon.
enum LumenAppIcon: String, CaseIterable {
    case arch = "AppIcon"
    case paper = "PaperArch"
    case light = "LightOn"
    case nib = "NibArch"
    case stroke = "OneStroke"

    var alternateName: String? { self == .arch ? nil : rawValue }
    var preview: String { "Preview" + rawValue }

    @MainActor var title: String {
        switch self {
        case .arch: LumenSettingsStrings.tr("Lumen Arch")
        case .paper: LumenSettingsStrings.tr("Paper Arch")
        case .light: LumenSettingsStrings.tr("Light On")
        case .nib: LumenSettingsStrings.tr("Nib Arch")
        case .stroke: LumenSettingsStrings.tr("One Stroke")
        }
    }
}

@MainActor @Observable
final class LumenIconSelection {
    private(set) var current: String?
    private(set) var busy = false
    var failed = false

    init(current: String?) { self.current = current }

    func refresh() {
        if !busy { current = UIApplication.shared.alternateIconName }
    }

    func choose(_ icon: LumenAppIcon, apply: @MainActor (String?) async throws -> Void) async {
        guard !busy, icon.alternateName != current else { return }
        busy = true
        failed = false
        defer { busy = false }
        do {
            try await apply(icon.alternateName)
            current = icon.alternateName
        } catch {
            failed = true
        }
    }
}

struct LumenAppIconPicker: View {
    @Environment(\.inkColors) private var colors
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var selection = LumenIconSelection(current: UIApplication.shared.alternateIconName)
    @ScaledMetric(relativeTo: .caption) private var minimum: CGFloat = 84

    var body: some View {
        let columns = typeSize.isAccessibilitySize ? [GridItem(.flexible())] :
            [GridItem(.adaptive(minimum: minimum), spacing: 6, alignment: .top)]
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(LumenAppIcon.allCases, id: \.self) { icon in
                tile(icon)
            }
        }
        .padding(.vertical, 8)
        .disabled(selection.busy)
        .onAppear { selection.refresh() }
        .onChange(of: phase) { if phase == .active { selection.refresh() } }
        .inkAlert(
            Text(verbatim: LumenSettingsStrings.tr("Couldn’t change the app icon")),
            isPresented: $selection.failed,
            message: Text(verbatim: LumenSettingsStrings.tr("Your previous icon is still in use. Try again later.")),
            actions: [InkAlertAction(Text("OK"), role: .cancel)]
        )
    }

    private func tile(_ icon: LumenAppIcon) -> some View {
        let selected = selection.current == icon.alternateName
        let layout = typeSize.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 5))
        return InkTapArea(inList: true) {
            Task {
                await selection.choose(icon) { name in
                    try await UIApplication.shared.setAlternateIconName(name)
                }
            }
        } label: {
            layout {
                Image(icon.preview).resizable().frame(width: 60, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .padding(4)
                    .inkSelected(selected, in: RoundedRectangle(cornerRadius: 18), selectedFill: colors.surfaceRaised, edgeWidth: 2.5)
                    .overlay(alignment: .bottomTrailing) {
                        if selected {
                            Image(systemName: "checkmark").font(.caption.bold())
                                .foregroundStyle(colors.onAccent)
                                .frame(minWidth: 22, minHeight: 22)
                                .background(colors.accentFill, in: Circle())
                                .padding(2).background(colors.surfaceRaised, in: Circle())
                        }
                    }
                    .accessibilityHidden(true)
                VStack(spacing: 2) {
                    Text(verbatim: icon.title)
                        .font(.caption.weight(selected ? .semibold : .medium))
                        .foregroundStyle(selected ? colors.accent : colors.onSurface)
                    if icon == .arch {
                        Text(verbatim: LumenSettingsStrings.tr("Default"))
                            .font(.caption).foregroundStyle(colors.onSurfaceMuted)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 68)
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("settings.icon." + icon.rawValue)
    }
}
