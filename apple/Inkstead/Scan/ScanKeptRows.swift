// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The scanning rows the owner kept (flow 10): the languages one scan is read in (`save-languages`), Pick another
// folder when saving failed (`save-error`), and recognition that waits while the battery is low (`scan-ocr-battery`).
// The system document camera's own Auto / Manual switch is the capture choice (HIG), so there is no Inkstead one.

// MARK: - Languages for one scan

/// Languages (Save A1 and the "looks like a scan" bar): Automatic, which reads in Settings' Recognition languages,
/// or the languages the on-device recognizer knows, several at once. Done closes; the choice is kept as it is made.
struct ScanLanguagesSheet: View {
    @Binding var selection: ScanLanguages

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    var body: some View {
        NavigationStack {
            List {
                Section {
                    InkChoiceRow(isSelected: selection.isAutomatic) {
                        selection = .automatic
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(scan: "Automatic")
                            Text(verbatim: ScanRowsL10n.format("Your recognition languages in Settings: %@", RecognitionLanguages.summary()))
                                .font(.footnote)
                                .foregroundStyle(colors.onSurfaceMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .accessibilityIdentifier("scan.languages.automatic")
                }
                Section {
                    ForEach(ScanLanguages.listed(keeping: selection.codes), id: \.self) { tag in
                        InkChoiceRow(isSelected: selection.codes.contains(tag)) {
                            selection = selection.toggling(tag)
                        } label: {
                            Text(verbatim: ScanLanguages.name(tag))
                        }
                        .accessibilityIdentifier("scan.languages.\(tag)")
                    }
                } header: {
                    Text(scanRow: "Only these languages")
                } footer: {
                    Text(scanRow: "Pick more than one when a page mixes languages. Each one makes recognition a little slower.")
                }
            }
            .navigationTitle(Text(scan: "Languages"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton { dismiss() } label: { Text(scanRow: "Done") }
                        .accessibilityIdentifier("scan.languages.done")
                }
            }
        }
        .inkThemed()
    }
}

/// The capsule that opens the languages sheet, in Save A1 and in the "looks like a scan" bar.
struct ScanLanguagesButton: View {
    @Binding var selection: ScanLanguages
    var fill: Color?

    @State private var picking = false
    @Environment(\.inkColors) private var colors

    var body: some View {
        InkTapArea { picking = true } label: {
            HStack(spacing: 6) {
                Image(systemName: "character.bubble").accessibilityHidden(true)
                Text(verbatim: selection.title)
                    .lineLimit(wrappingAtLargeSizes: 1)
                Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).accessibilityHidden(true)
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(colors.onSurface)
            .padding(.horizontal, 10)
            .frame(minHeight: 32)
            .background(Capsule().fill(fill ?? colors.surfaceRaised))
            .overlay(Capsule().strokeBorder(colors.outline))
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(verbatim: ScanL10n.tr("Languages") + ", " + selection.title))
        .sheet(isPresented: $picking) {
            ScanLanguagesSheet(selection: $selection)
        }
    }
}

// MARK: - Saving failed: Pick another folder

/// The library's folders, the scan's own marked; picking one saves the scan there.
struct ScanFolderPicker: View {
    let folders: [String]
    let current: String
    let onPick: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(folders, id: \.self) { folder in
                        InkChoiceRow(isSelected: folder == current) {
                            onPick(folder)
                        } label: {
                            Label {
                                Text(verbatim: ScanRules.folderName(folder))
                            } icon: {
                                Image(systemName: folder.isEmpty ? "books.vertical" : "folder")
                                    .foregroundStyle(colors.accent)
                            }
                            .padding(.leading, CGFloat(Self.depth(folder)) * Tokens.Spacing.s4)
                        }
                        .accessibilityIdentifier("scan.save.pickFolder.row")
                    }
                } footer: {
                    Text(scanRow: "The scan is saved again in the folder you pick.")
                }
            }
            .navigationTitle(Text(scanRow: "Pick another folder"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton { dismiss() } label: { Text(scan: "Cancel") }
                        .accessibilityIdentifier("scan.save.pickFolder.cancel")
                }
            }
        }
        .inkThemed()
    }

    /// The library's root and its folders sit at the left; each folder inside another one step in.
    static func depth(_ folder: String) -> Int {
        folder.isEmpty ? 0 : folder.split(separator: "/").count - 1
    }
}

// MARK: - Recognition paused on low battery

/// Recognition of a scan waits in Low Power Mode or below 20% battery, unless the device charges, as speech
/// transcription does (`SpeechQueue.mustHoldBack`, without the heat rule).
@MainActor
enum ScanBattery {
    static var isLow: Bool {
        if ScanRowTestHooks.lowBattery { return true }
        let device = UIDevice.current
        if !device.isBatteryMonitoringEnabled { device.isBatteryMonitoringEnabled = true }
        if device.batteryState == .charging || device.batteryState == .full { return false }
        if ProcessInfo.processInfo.isLowPowerModeEnabled { return true }
        let level = device.batteryLevel
        return level >= 0 && level < 0.2
    }

    /// The notifications after which `isLow` may have changed.
    static let changes: [Notification.Name] = [
        Notification.Name.NSProcessInfoPowerStateDidChange, UIDevice.batteryStateDidChangeNotification,
        UIDevice.batteryLevelDidChangeNotification,
    ]

    /// The bar's line under "Recognition paused to save battery".
    static func note(done: Int, total: Int) -> String {
        ScanRowsL10n.format("%lld of %lld pages ready. It goes on when this device charges or Low Power Mode is off.", done, total)
    }
}

// MARK: - UI test hooks

/// Launch arguments the flow 10 kept-row UI tests use; nothing in a Release build.
@MainActor
enum ScanRowTestHooks {
    #if DEBUG
    /// `-scan.lowBattery`: the battery reads as low, so recognition waits.
    static let lowBattery = ProcessInfo.processInfo.arguments.contains("-scan.lowBattery")
    /// `-scan.failFirstSave`: the first save fails as a folder that can't be written does.
    private static var failsNextSave = ProcessInfo.processInfo.arguments.contains("-scan.failFirstSave")
    #else
    static let lowBattery = false
    private static var failsNextSave = false
    #endif

    /// Whether this save is the one that fails; asked once per save.
    static func takeFailedSave() -> Bool {
        defer { failsNextSave = false }
        return failsNextSave
    }
}
