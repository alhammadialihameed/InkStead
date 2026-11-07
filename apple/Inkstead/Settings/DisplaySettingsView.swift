// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Customize toolbar (M9): add, take off and drag tools into order, pick
/// where the toolbar sits, or go back to the default. Kept on this device.
struct ToolbarCustomizeView: View {
    /// In the settings sheet, which has its own close button.
    var inSettings = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// A state, so it can be switched off and on again after a tool is
    /// added: a row inserted while the list is in edit mode shows neither
    /// the delete button nor the drag handle.
    @State private var editMode: EditMode = .active

    private var display: DisplaySettings { DisplaySettings.shared }
    private var choices: ToolbarChoices { DisplaySettings.toolbarChoices }

    private var offBar: [ToolbarTool] {
        choices.available.filter { !display.toolbar.tools.contains($0) }.map(ToolbarTool.init)
    }

    var body: some View {
        List {
            // A phone keeps the floating pen button (PhoneLayout), so the
            // position would do nothing here.
            if sizeClass == .compact {
                Section {
                    Text(display: "On a phone the toolbar floats at the bottom and shows its first six tools. The rest are under More tools.")
                        .foregroundStyle(.inkMuted)
                        .accessibilityIdentifier("toolbar.phoneNote")
                } header: {
                    Text(display: "Position")
                }
            } else {
            Section {
                Picker(DL.tr("Toolbar position"), selection: Binding(
                    get: { display.toolbar.placement }, set: { display.setToolbarPlacement($0) }
                )) {
                    ForEach(ToolbarPlacement.allCases) { place in
                        Text(verbatim: place.title).tag(place)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("toolbar.position")
            } header: {
                SettingsSectionHeader(Text(display: "Position"), scope: .thisDevice)
            }
            }
            Section {
                ForEach(display.toolbar.tools, id: \.self) { id in
                    let item = ToolbarTool(id: id)
                    row(item)
                        .deleteDisabled(choices.required.contains(id))
                        .accessibilityIdentifier("toolbar.on.\(id)")
                }
                .onMove { from, to in
                    var tools = display.toolbar.tools
                    tools.move(fromOffsets: from, toOffset: to)
                    display.setToolbar(ToolbarSetup(tools: tools, placement: display.toolbar.placement))
                }
                .onDelete { offsets in
                    var tools = display.toolbar.tools
                    tools.remove(atOffsets: offsets)
                    display.setToolbar(ToolbarSetup(tools: tools, placement: display.toolbar.placement))
                }
            } header: {
                SettingsSectionHeader(Text(display: "On the toolbar"), scope: .thisDevice)
            } footer: {
                Text(display: "Drag to change the order. More tools always stays, so every tool is still in reach.")
            }
            if !offBar.isEmpty {
                Section {
                    ForEach(offBar) { item in
                        Button {
                            var tools = display.toolbar.tools
                            // New tools go before More tools, which stays last.
                            let at = tools.firstIndex(of: ToolbarTool.more.id) ?? tools.endIndex
                            tools.insert(item.id, at: at)
                            display.setToolbar(ToolbarSetup(tools: tools, placement: display.toolbar.placement))
                            editMode = .inactive
                            Task { @MainActor in editMode = .active }
                        } label: {
                            HStack {
                                row(item)
                                Spacer()
                                Image(systemName: "plus.circle.fill")
                                    .foregroundStyle(.tint)
                            }
                        }
                        .accessibilityIdentifier("toolbar.add.\(item.id)")
                    }
                } header: {
                    Text(display: "Add a tool")
                }
            }
            Section {
                // In Settings the foot of the page restores the toolbar, as
                // on the other groups (flow 8).
                if !inSettings {
                    Button(role: .destructive) {
                        display.resetToolbar()
                    } label: {
                        Text(display: "Back to the default toolbar")
                    }
                    .accessibilityIdentifier("toolbar.reset")
                }
            } footer: {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    Text(display: "The toolbar is kept on this device only.")
                    if inSettings { RestoreDefaultsButton(group: .toolbar) }
                }
            }
        }
        .environment(\.editMode, $editMode)
        .navigationTitle(Text(display: "Toolbar"))
        .navigationBarTitleDisplayMode(inSettings ? .large : .inline)
        .toolbar {
            if !inSettings {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func row(_ item: ToolbarTool) -> some View {
        Label {
            Text(verbatim: item.title)
        } icon: {
            InkIconView(icon: item.icon, size: 22)
        }
        .foregroundStyle(.primary)
    }
}

/// Eye comfort (M9): a warm tint with less blue light over the app, with a
/// strength and an optional schedule. Follows you to your other devices.
struct EyeComfortSettingsView: View {
    private var settings: AppSettings { AppSettings.shared }

    private func update(_ change: (inout EyeComfortValue) -> Void) {
        var value = settings.eyeComfort
        change(&value)
        settings.setEyeComfort(value)
    }

    private func time(_ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date()
    }

    private func minute(_ date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    var body: some View {
        let value = settings.eyeComfort
        Form {
            Section {
                Toggle(isOn: Binding(get: { value.on }, set: { on in update { $0.on = on } })) {
                    Label { Text(display: "Eye comfort") } icon: { Image(systemName: "sun.haze") }
                }
                .accessibilityIdentifier("eyeComfort.on")
                VStack(alignment: .leading) {
                    HStack {
                        Text(display: "Strength")
                        Spacer()
                        Text(verbatim: "\(Int((value.strength * 100).rounded())) %")
                            .foregroundStyle(.inkMuted)
                            .monospacedDigit()
                    }
                    Slider(value: Binding(get: { value.strength }, set: { s in update { $0.strength = s } }), in: 0.1...1, step: 0.05)
                        .accessibilityLabel(Text(display: "Strength"))
                        .accessibilityIdentifier("eyeComfort.strength")
                }
                .disabled(!value.on)
            } footer: {
                Text(display: "A warm tint over the app with less blue light, easier on the eyes in the evening.")
            }
            Section {
                Toggle(isOn: Binding(get: { value.scheduled }, set: { on in update { $0.scheduled = on } })) {
                    Text(display: "On a schedule")
                }
                .accessibilityIdentifier("eyeComfort.scheduled")
                if value.scheduled {
                    DatePicker(
                        selection: Binding(get: { time(value.fromMinute) }, set: { d in update { $0.fromMinute = minute(d) } }),
                        displayedComponents: .hourAndMinute
                    ) { Text(display: "From") }
                    .accessibilityIdentifier("eyeComfort.from")
                    DatePicker(
                        selection: Binding(get: { time(value.toMinute) }, set: { d in update { $0.toMinute = minute(d) } }),
                        displayedComponents: .hourAndMinute
                    ) { Text(display: "To") }
                    .accessibilityIdentifier("eyeComfort.to")
                }
            } footer: {
                Text(display: "Eye comfort follows you to your other devices when sync is on.")
            }
            .disabled(!value.on)
        }
        .navigationTitle(Text(display: "Eye comfort"))
    }
}
