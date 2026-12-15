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

    private var editableTools: [String] {
        display.toolbar.tools.filter { !choices.required.contains($0) }
    }

    private var offBar: [ToolbarTool] {
        choices.available.filter { !display.toolbar.tools.contains($0) }.map(ToolbarTool.init)
    }

    var body: some View {
        List {
            // A phone keeps the floating pen button (PhoneLayout), so the
            // position would do nothing here. Lumen (LumenFlags.notebook): the tray docks or floats on every device.
            if LumenFlags.shared.notebook {
                LumenTrayPositionSection()
            } else if sizeClass == .compact {
                Section {
                    // On an iPad this is a narrow window (Slide Over, Split View), not a phone.
                    Group {
                        if DeviceName.isPad {
                            Text(display: "At this window size the toolbar floats at the bottom and shows its first six tools. The rest are under More tools.")
                        } else {
                            Text(display: "On a phone the toolbar floats at the bottom and shows its first six tools. The rest are under More tools.")
                        }
                    }
                    .foregroundStyle(.inkMuted)
                    .accessibilityIdentifier("toolbar.phoneNote")
                } header: {
                    Text(display: "Position")
                }
            } else {
            Section {
                InkSegmentedControl(Text(verbatim: DL.tr("Toolbar position")), selection: Binding(
                    get: { display.toolbar.placement }, set: { display.setToolbarPlacement($0) }
                ), segments: ToolbarPlacement.allCases.map { InkSegment($0, Text(verbatim: $0.title)) })
                .accessibilityIdentifier("toolbar.position")
            } header: {
                SettingsSectionHeader(Text(display: "Position"), scope: .thisDevice)
            }
            }
            Section {
                let setup = display.toolbar
                let editable = editableTools
                ForEach(editable, id: \.self) { id in
                    let item = ToolbarTool(id: id)
                    row(item)
                        .deleteDisabled(editable.count == 1)
                        // Flow 8 (set-toolbar): the order without dragging, for VoiceOver.
                        .accessibilityAction(named: Text(verbatim: L10n.tr("Move up"))) { move(id, by: -1) }
                        .accessibilityAction(named: Text(verbatim: L10n.tr("Move down"))) { move(id, by: 1) }
                        .accessibilityIdentifier("toolbar.on.\(id)")
                }
                .onMove { from, to in
                    guard display.toolbar == setup,
                          from.allSatisfy(editable.indices.contains), (0...editable.count).contains(to) else { return }
                    var tools = editable
                    tools.move(fromOffsets: from, toOffset: to)
                    display.setToolbar(ToolbarSetup(tools: tools + choices.required, placement: setup.placement))
                }
                .onDelete { offsets in
                    guard display.toolbar == setup, offsets.allSatisfy(editable.indices.contains),
                          offsets.count < editable.count else { return }
                    var tools = editable
                    tools.remove(atOffsets: offsets)
                    display.setToolbar(ToolbarSetup(tools: tools + choices.required, placement: setup.placement))
                }
                // A fixed row cannot become either the source or a drop
                // destination of a List reorder, even with a legacy order.
                ForEach(choices.required, id: \.self) { id in
                    row(ToolbarTool(id: id))
                        .accessibilityIdentifier("toolbar.on.\(id)")
                }
            } header: {
                SettingsSectionHeader(Text(display: "On the toolbar"), scope: .thisDevice)
            } footer: {
                Text(display: "Drag a tool by its handle to change the order. With VoiceOver, use Move up and Move down. More tools always stays, so every tool is still in reach.")
            }
            if !offBar.isEmpty {
                Section {
                    ForEach(offBar) { item in
                        InkTapArea(inList: true) {
                            let tools = editableTools + [item.id] + choices.required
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
                    InkButton(variant: .quietDanger, role: .destructive) {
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
                    InkBarButton("Done") { dismiss() }
                }
            }
        }
    }

    private func move(_ id: String, by step: Int) {
        let tools = ToolbarOrder.move(editableTools, id, by: step) + choices.required
        guard tools != display.toolbar.tools else { return }
        display.setToolbar(ToolbarSetup(tools: tools, placement: display.toolbar.placement))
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
    private var display: DisplaySettings { DisplaySettings.shared }

    private func update(_ change: (inout EyeComfortValue) -> Void) {
        var value = settings.eyeComfort
        change(&value)
        settings.setEyeComfort(value)
    }

    private func time(_ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date()
    }

    private func clock(_ minute: Int) -> String {
        time(minute).formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(settings.locale))
    }

    private func minute(_ date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    var body: some View {
        let value = settings.eyeComfort
        Form {
            Section {
                InkToggle(isOn: Binding(get: { value.on }, set: { on in update { $0.on = on } })) {
                    Label { Text(display: "Eye comfort") } icon: { Image(systemName: "sun.haze") }
                }
                .accessibilityIdentifier("eyeComfort.on")
                InkSlider(Text(display: "Strength"), value: Binding(get: { value.strength }, set: { s in update { $0.strength = s } }),
                          in: 0.1...1, step: 0.05, valueText: Text(verbatim: "\(Int((value.strength * 100).rounded())) %"))
                    .accessibilityIdentifier("eyeComfort.strength")
                    .disabled(!value.on)
            } footer: {
                Text(display: "A warm tint over the app with less blue light, easier on the eyes in the evening.")
            }
            Section {
                InkToggle(isOn: Binding(get: { value.scheduled }, set: { on in update { $0.scheduled = on } })) {
                    Text(display: "On a schedule")
                }
                .accessibilityIdentifier("eyeComfort.scheduled")
                if value.scheduled {
                    // Flow 8 (pick-schedule): sunset to sunrise, estimated from the time zone.
                    InkPicker(selection: Binding(get: { display.eyeComfortSunset }, set: { display.setEyeComfortSunset($0) })) {
                        Text(verbatim: L10n.tr("Sunset to sunrise")).tag(true)
                        Text(verbatim: L10n.tr("Set times")).tag(false)
                    } label: {
                        Text(verbatim: L10n.tr("Schedule"))
                    }
                    .accessibilityIdentifier("eyeComfort.sunset")
                }
                if value.scheduled && display.eyeComfortSunset {
                    let sun = SunTimes.times(on: Date(), timeZone: .current)
                    Text(verbatim: L10n.tr("Today \(clock(sun.sunset)) to \(clock(sun.sunrise)), estimated from your time zone. Inkstead doesn't ask where you are."))
                        .font(.footnote)
                        .foregroundStyle(.inkMuted)
                        .accessibilityIdentifier("eyeComfort.sunTimes")
                } else if value.scheduled {
                    InkDatePicker(
                        selection: Binding(get: { time(value.fromMinute) }, set: { d in update { $0.fromMinute = minute(d) } }),
                        kind: .time
                    ) { Text(display: "From") }
                    .accessibilityIdentifier("eyeComfort.from")
                    InkDatePicker(
                        selection: Binding(get: { time(value.toMinute) }, set: { d in update { $0.toMinute = minute(d) } }),
                        kind: .time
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
