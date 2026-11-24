// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Every element of the library in every state of its element page, in a chosen theme and direction: what the snapshot
/// and UI tests look at on iPhone, iPad and iPhone Duo, and what a designer compares with the design system. The app
/// opens it with the `-design.gallery` launch argument (Debug builds only).
public struct InkGallery: View {
    @State private var theme: Tokens.Theme
    @State private var rightToLeft: Bool
    @State private var liveSwitch = true
    @State private var liveSwitchOff = false

    public init(theme: Tokens.Theme = .light, rightToLeft: Bool = false) {
        _theme = State(initialValue: theme)
        _rightToLeft = State(initialValue: rightToLeft)
    }

    public var body: some View {
        let colors = theme.colors
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                controls
                section("Switch") { switches }
                section("Button") { buttons }
            }
            .padding(Tokens.Spacing.s4)
        }
        .background(colors.surface)
        .foregroundStyle(colors.onSurface)
        .environment(\.inkColors, colors)
        .environment(\.inkEInk, theme == .eink)
        .environment(\.layoutDirection, rightToLeft ? .rightToLeft : .leftToRight)
        .tint(colors.accent)
        .accessibilityIdentifier("gallery")
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Picker("Theme", selection: $theme) {
                ForEach(Tokens.Theme.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("gallery.theme")
            Toggle("Right to left", isOn: $rightToLeft)
                .toggleStyle(.inkSwitch)
                .accessibilityIdentifier("gallery.rtl")
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private var switches: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Toggle(isOn: $liveSwitch) {
                VStack(alignment: .leading) {
                    Text("Show streak")
                    Text("On the Study screen").font(.footnote).foregroundStyle(theme.colors.onSurfaceMuted)
                }
            }
            .toggleStyle(.inkSwitch)
            .accessibilityIdentifier("gallery.switch.live")
            Toggle("Reminders", isOn: $liveSwitchOff)
                .toggleStyle(.inkSwitch)
                .accessibilityIdentifier("gallery.switch.liveOff")
            Toggle("Dimmed, off", isOn: .constant(false)).toggleStyle(.inkSwitch).disabled(true)
                .accessibilityIdentifier("gallery.switch.disabledOff")
            Toggle("Dimmed, on", isOn: .constant(true)).toggleStyle(.inkSwitch).disabled(true)
                .accessibilityIdentifier("gallery.switch.disabledOn")
            stateRow {
                state("off") { InkSwitchTrack(on: false) }
                state("on") { InkSwitchTrack(on: true) }
                state("pressed-on") { InkSwitchTrack(on: true, pressed: true) }
                state("focused-off") { InkSwitchTrack(on: false, focused: true) }
                state("disabled-off") { InkSwitchTrack(on: false, enabled: false) }
                state("disabled-on") { InkSwitchTrack(on: true, enabled: false) }
            }
        }
    }

    private var buttons: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkButtonRow {
                Button("Import PDF") {}.buttonStyle(.inkPrimary).accessibilityIdentifier("gallery.button.primary")
            } others: {
                Button("Choose folder") {}.buttonStyle(.inkSecondary).accessibilityIdentifier("gallery.button.secondary")
                Button("Cancel") {}.buttonStyle(.inkQuiet).accessibilityIdentifier("gallery.button.quiet")
            }
            HStack(spacing: Tokens.Spacing.s2) {
                Button("Delete forever") {}.buttonStyle(.inkDanger).accessibilityIdentifier("gallery.button.danger")
                Button("More", systemImage: "ellipsis") {}.buttonStyle(.inkIcon).accessibilityIdentifier("gallery.button.icon")
                Button("Import PDF") {}.buttonStyle(.inkPrimary).disabled(true).accessibilityIdentifier("gallery.button.disabled")
            }
            ForEach(InkButtonStyle.Variant.allCases, id: \.self) { variant in
                stateRow {
                    state("\(variant.rawValue)") { sample(variant) }
                    state("\(variant.rawValue)-pressed") { sample(variant, pressed: true) }
                    state("\(variant.rawValue)-focused") { sample(variant, focused: true) }
                    state("\(variant.rawValue)-disabled") { sample(variant, enabled: false) }
                }
            }
        }
    }

    private func sample(_ variant: InkButtonStyle.Variant, pressed: Bool = false, focused: Bool = false, enabled: Bool = true) -> some View {
        let label = variant == .icon ? AnyView(Label("More", systemImage: "ellipsis")) : AnyView(Text(variant.rawValue.capitalized))
        return InkButtonBody(label: label, variant: variant, pressed: pressed, enabledOverride: enabled, focusedOverride: focused)
    }

    private func stateRow<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: Tokens.Spacing.s4) { content() }
                .padding(Tokens.Spacing.s2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(true)
    }

    private func state<Content: View>(_ name: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: Tokens.Spacing.s2) {
            content()
            Text(name).font(.caption2).foregroundStyle(theme.colors.onSurfaceMuted)
        }
    }
}

#Preview("Light") { InkGallery() }
#Preview("Dark, Arabic") { InkGallery(theme: .dark, rightToLeft: true) }
