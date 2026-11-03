// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Settings › Audio: recording, playback and the space recordings take
/// per notebook (AUD-01, AUD-02, AUD-04 to AUD-06).
struct AudioSettingsView: View {
    var body: some View {
        List { AudioSettingsSections() }
            .navigationTitle(Text(audio: "Audio"))
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// The audio settings, on their own page and in Settings › Audio and AI.
/// They are kept on this device.
struct AudioSettingsSections: View {
    @Bindable private var settings = AudioSettings.shared
    @Environment(LibraryStore.self) private var store: LibraryStore?
    @State private var usage: [InkAudioUsage] = []

    var body: some View {
            Section {
                Picker(selection: $settings.quality) {
                    ForEach(AudioQuality.allCases) { Text(verbatim: $0.title).tag($0) }
                } label: {
                    Text(audio: "Quality")
                }
                .accessibilityIdentifier("audio.settings.quality")
                Picker(selection: $settings.afterStop) {
                    ForEach(AfterStopChoice.allCases) { Text(verbatim: $0.title).tag($0) }
                } label: {
                    Text(audio: "After stop")
                }
                Toggle(isOn: $settings.showsNotice) { Text(audio: "“Let others know you are recording” notice") }
                    .onChange(of: settings.showsNotice) { _, on in if on { settings.noticeShown = false } }
            } header: {
                SettingsSectionHeader(Text(audio: "Recording"), scope: .thisDevice)
            } footer: {
                Text(audio: "Always mono, 48 kHz. Transcripts are made on this device; see Settings › Speech.")
            }

            Section {
                Toggle(isOn: $settings.autoResume) { Text(audio: "Resume after a call") }
                Picker(selection: $settings.askAfterHours) {
                    Text(audio: "2 hours").tag(2)
                    Text(audio: "4 hours").tag(4)
                    Text(audio: "Never").tag(0)
                } label: {
                    Text(audio: "Ask to continue after")
                }
            } header: {
                SettingsSectionHeader(Text(audio: "Long recordings"), scope: .thisDevice)
            } footer: {
                Text(audio: "Recording goes on in the background and with the screen off, up to 8 hours.")
            }

            Section {
                Picker(selection: $settings.leadInSeconds) {
                    ForEach(AudioSettings.leadIns, id: \.self) { Text(verbatim: AudioL10n.format("%lld s", $0)).tag($0) }
                } label: {
                    Text(audio: "Lead-in when you tap a stroke")
                }
                Picker(selection: $settings.defaultSpeed) {
                    ForEach(AudioSettings.speeds, id: \.self) { Text(verbatim: AudioSettings.speedLabel($0)).tag($0) }
                } label: {
                    Text(audio: "Default speed")
                }
                Picker(selection: $settings.skipSeconds) {
                    ForEach(AudioSettings.skipSteps, id: \.self) { Text(verbatim: AudioL10n.format("%lld s", $0)).tag($0) }
                } label: {
                    Text(audio: "Skip step")
                }
                Toggle(isOn: $settings.keepPlaying) { Text(audio: "Keep playing after leaving the notebook") }
            } header: {
                SettingsSectionHeader(Text(audio: "Playback"), scope: .thisDevice)
            }

            Section {
                if usage.isEmpty {
                    Text(audio: "No recordings on this device.")
                        .foregroundStyle(.inkMuted)
                }
                ForEach(usage) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: LibraryPath.stem(item.path))
                            Text(verbatim: AudioL10n.format("%lld recordings", Int(item.recordings)))
                                .font(.caption)
                                .foregroundStyle(.inkMuted)
                        }
                        Spacer()
                        Text(verbatim: ByteCountFormatter.string(fromByteCount: Int64(item.bytes), countStyle: .file))
                            .monospacedDigit()
                            .foregroundStyle(.inkMuted)
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text(audio: "Storage")
            } footer: {
                Text(audio: "Delete recordings from the list in a notebook's player. They stay in the trash for 30 days.")
            }
            // On one section: a modifier on all of them would run once per section.
            .task {
                guard let library = store?.backend as? AudioLibraryBackend else { return }
                usage = await Task.detached { library.audioUsage() }.value
            }
    }
}
