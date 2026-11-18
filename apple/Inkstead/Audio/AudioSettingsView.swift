// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Settings › Audio: recording, playback and the space recordings take
/// per notebook (AUD-01, AUD-02, AUD-04 to AUD-06).
struct AudioSettingsView: View {
    var body: some View {
        List {
            AudioSettingsSections()
            AudioStorageSection()
        }
            .navigationTitle(Text(audio: "Audio"))
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// The audio settings, on their own page and in Settings › Audio and AI
/// (flow 8 `set-audio`, `set-phone-audio`): Recording and Playback. They are
/// kept on this device. Storage comes after Speech and AI (`AudioStorageSection`).
struct AudioSettingsSections: View {
    @Bindable private var settings = AudioSettings.shared

    var body: some View {
        Section {
            SegmentedSettingRow(title: Text(audio: "Quality"), identifier: "audio.settings.quality") {
                Picker(selection: $settings.quality) {
                    ForEach(AudioSettings.qualityChoices) { Text(verbatim: $0.segmentTitle).tag($0) }
                } label: {
                    Text(audio: "Quality")
                }
            }
            SegmentedSettingRow(title: Text(audio: "Resume after a call"), identifier: "audio.settings.resume", stacked: true) {
                Picker(selection: $settings.resumeAfterCall) {
                    ForEach(ResumeChoice.allCases) { Text(verbatim: $0.title).tag($0) }
                } label: {
                    Text(audio: "Resume after a call")
                }
            }
            Toggle(isOn: $settings.longRecordings) {
                SettingLabel(Text(audio: "Long recordings"), detail: Text(audio: "Goes on in the background, up to 8 hours"))
            }
            .accessibilityIdentifier("audio.settings.long")
            .settingsRow("audio.settings.long")
        } header: {
            SettingsSectionHeader(Text(audio: "Recording"), scope: .thisDevice)
        } footer: {
            Text(audio: "Always mono, 48 kHz.")
        }

        Section {
            Picker(selection: $settings.defaultSpeed) {
                ForEach(AudioSettings.speeds, id: \.self) { Text(verbatim: AudioSettings.speedLabel($0)).tag($0) }
            } label: {
                Text(audio: "Default speed")
            }
            SegmentedSettingRow(title: Text(audio: "Skip step"), identifier: "audio.settings.skip") {
                Picker(selection: $settings.skipSeconds) {
                    ForEach(AudioSettings.skipChoices, id: \.self) { Text(verbatim: AudioL10n.format("%lld s", $0)).tag($0) }
                } label: {
                    Text(audio: "Skip step")
                }
            }
            Toggle(isOn: $settings.keepPlaying) { Text(audio: "Keep playing after leaving the notebook") }
        } header: {
            SettingsSectionHeader(Text(audio: "Playback"), scope: .thisDevice)
        }
    }
}

/// Settings › Audio and AI › Storage: how many recordings this device keeps.
/// They are deleted from a notebook's player.
struct AudioStorageSection: View {
    @Environment(LibraryStore.self) private var store: LibraryStore?
    @State private var count: Int?

    var body: some View {
        Section {
            LabeledContent {
                Text(verbatim: AudioL10n.format("%lld recordings", count ?? 0))
                    .monospacedDigit()
            } label: {
                Text(audio: UIDevice.current.userInterfaceIdiom == .pad ? "Recordings on this iPad" : "Recordings on this iPhone")
            }
            .accessibilityIdentifier("audio.settings.storage")
        } header: {
            SettingsSectionHeader(Text(audio: "Storage"))
        } footer: {
            Text(audio: "Delete recordings from the list in a notebook's player. They stay in the trash for 30 days.")
        }
        .task {
            guard let library = store?.backend as? AudioLibraryBackend else { count = 0; return }
            let usage = await Task.detached { library.audioUsage() }.value
            count = usage.reduce(0) { $0 + Int($1.recordings) }
        }
    }
}

/// A setting with segments (flow 8): beside its title where it fits, under
/// it on a phone or at large text sizes, or always when `stacked`.
struct SegmentedSettingRow<Control: View>: View {
    let title: Text
    let identifier: String
    var stacked = false
    @ViewBuilder let control: Control
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        Group {
            if stacked || sizeClass == .compact {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    SettingLabel(title)
                    control
                        .pickerStyle(.segmented)
                        .labelsHidden()
                }
                .padding(.vertical, Tokens.Spacing.s1)
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        SettingLabel(title)
                        Spacer(minLength: Tokens.Spacing.s3)
                        control
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .fixedSize()
                    }
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                        SettingLabel(title)
                        control
                            .pickerStyle(.segmented)
                            .labelsHidden()
                    }
                }
            }
        }
        .accessibilityIdentifier(identifier)
        .settingsRow(identifier)
    }
}
