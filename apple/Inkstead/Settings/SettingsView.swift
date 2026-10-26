// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// The settings sheet: language and theme, sync (later) and About.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private var settings: AppSettings { AppSettings.shared }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker(selection: Binding(get: { settings.language }, set: { settings.setLanguage($0) })) {
                        ForEach(AppLanguage.allCases) { language in
                            Text(language.title).tag(language)
                        }
                    } label: {
                        Label("Language", systemImage: "globe")
                    }
                    .accessibilityIdentifier("settings.language")
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: {
                        Label("Open iOS Settings", systemImage: "gear")
                    }
                } header: {
                    Text("General")
                } footer: {
                    Text("The app changes language at once. Menus from the system follow after the next launch.")
                }
                Section {
                    Picker(selection: Binding(get: { settings.theme }, set: { settings.setTheme($0) })) {
                        ForEach(AppTheme.allCases) { theme in
                            Text(theme.title).tag(theme)
                        }
                    } label: {
                        Label("Theme", systemImage: "circle.lefthalf.filled")
                    }
                    .accessibilityIdentifier("settings.theme")
                } header: {
                    Text("Appearance")
                }
                Section {
                    NavigationLink {
                        ContentUnavailableView(
                            "Sync and devices",
                            systemImage: "arrow.triangle.2.circlepath",
                            description: Text("Sync, pairing and your devices come in a later version.")
                        )
                        .navigationTitle("Sync and devices")
                    } label: {
                        Label("Sync and devices", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
                Section {
                    NavigationLink {
                        AboutView()
                    } label: {
                        Label("About", systemImage: "info.circle")
                    }
                    .accessibilityIdentifier("settings.about")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// Settings › About: app version and the version of the Rust core, which
/// proves the binding works.
struct AboutView: View {
    var body: some View {
        List {
            Section {
                row("Version", value: AppInfo.version, identifier: "about.appVersion")
                row("Core", value: CoreBridge.version(), identifier: "about.coreVersion")
            }
            Section {
                Text("Inkstead is free software, licensed under the GNU General Public License, version 3 or later.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("About")
    }

    private func row(_ title: LocalizedStringKey, value: String, identifier: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(verbatim: value)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .accessibilityIdentifier(identifier)
        }
    }
}

enum AppInfo {
    /// "0.1.0 (1)", from the bundle's version and build number.
    static var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let short = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}

#Preview {
    SettingsView()
        .inkThemed()
}
