// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The controls screens use instead of the system's (#240): thin views over Button, Toggle, Picker, Menu and DatePicker
// with the design system's styles already on them, so a screen never writes a raw control. The same role as Android's
// InkButton, InkSwitch and the like. Each keeps the system control's behavior (traits, keyboard, pointer, VoiceOver).

// MARK: Buttons

/// A button in one of the Button element's variants (primary, secondary, quiet, quiet danger, danger, icon).
/// `InkButton("Save") { … }`, `InkButton("Delete", variant: .danger, role: .destructive) { … }`.
public struct InkButton<Label: View>: View {
    private let variant: InkButtonStyle.Variant
    private let role: ButtonRole?
    private let action: () -> Void
    private let label: Label

    public init(variant: InkButtonStyle.Variant = .primary, role: ButtonRole? = nil, action: @escaping () -> Void,
                @ViewBuilder label: () -> Label) {
        self.variant = variant
        self.role = role
        self.action = action
        self.label = label()
    }

    public var body: some View {
        Button(role: role, action: action) { label }
            .buttonStyle(InkButtonStyle(variant))
    }
}

public extension InkButton where Label == Text {
    init(_ titleKey: LocalizedStringKey, variant: InkButtonStyle.Variant = .primary, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(variant: variant, role: role, action: action) { Text(titleKey) }
    }

    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, variant: InkButtonStyle.Variant = .primary, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(variant: variant, role: role, action: action) { Text(title) }
    }

    init(_ title: Text, variant: InkButtonStyle.Variant = .primary, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(variant: variant, role: role, action: action) { title }
    }
}

public extension InkButton where Label == SwiftUI.Label<Text, Image> {
    init(_ titleKey: LocalizedStringKey, systemImage: String, variant: InkButtonStyle.Variant = .primary, role: ButtonRole? = nil,
         action: @escaping () -> Void) {
        self.init(variant: variant, role: role, action: action) { SwiftUI.Label(titleKey, systemImage: systemImage) }
    }

    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, systemImage: String, variant: InkButtonStyle.Variant = .primary, role: ButtonRole? = nil,
                            action: @escaping () -> Void) {
        self.init(variant: variant, role: role, action: action) { SwiftUI.Label(title, systemImage: systemImage) }
    }
}

/// An icon-only button (the Button element's icon variant): the symbol shows, the title is what VoiceOver and the
/// Large Content Viewer say. `InkIconButton("More", systemImage: "ellipsis") { … }`.
public struct InkIconButton: View {
    private let title: Text
    private let systemImage: String
    private let role: ButtonRole?
    private let action: () -> Void

    public init(_ title: Text, systemImage: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.role = role
        self.action = action
    }

    public init(_ titleKey: LocalizedStringKey, systemImage: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(Text(titleKey), systemImage: systemImage, role: role, action: action)
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, systemImage: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(Text(title), systemImage: systemImage, role: role, action: action)
    }

    public var body: some View {
        Button(role: role, action: action) { Label { title } icon: { Image(systemName: systemImage) } }
            .buttonStyle(InkButtonStyle(.icon))
            .accessibilityShowsLargeContentViewer { Label { title } icon: { Image(systemName: systemImage) } }
    }
}

/// A tap target around content of its own (a row, a tile, a card): the content draws itself from its element's
/// tokens; this adds the button trait, keyboard focus and the press scale, and never fades a disabled one.
/// `InkTapArea { open(item) } label: { InkListRow(…) }`.
public struct InkTapArea<Label: View>: View {
    private let role: ButtonRole?
    private let inList: Bool
    private let pressedFill: Bool
    private let action: () -> Void
    private let label: Label

    /// - Parameter inList: a row of a List or Form. There the system's plain style keeps the row a button for
    ///   VoiceOver and UI tests (a row whose button has a style of its own becomes the cell, and its identifier is
    ///   lost); the row's content draws its own disabled colors.
    /// - Parameter pressedFill: a bar button: the pressed highlight fills behind the label while it is pressed.
    public init(role: ButtonRole? = nil, inList: Bool = false, pressedFill: Bool = false, action: @escaping () -> Void,
                @ViewBuilder label: () -> Label) {
        self.role = role
        self.inList = inList
        self.pressedFill = pressedFill
        self.action = action
        self.label = label()
    }

    public var body: some View {
        if inList {
            Button(role: role, action: action) { label }
                .buttonStyle(.plain)
        } else {
            Button(role: role, action: action) { label }
                .buttonStyle(InkPressButtonStyle(pressedFill: pressedFill))
        }
    }
}

// MARK: Toggle

/// How a toggle is drawn.
public enum InkToggleKind: Sendable {
    /// The Switch element, for a setting that applies at once.
    case `switch`
    /// The Checkbox element, for a task (only the box toggles).
    case checkbox
    /// A tool button that is on or off (Draw with finger, the presenter's pen).
    case tool
    /// A format tool (Bold, Italic).
    case format
    /// Inside a Menu, where the system draws it as an item with a check and no style applies.
    case menuItem
}

/// A toggle drawn as one of the design system's elements. `InkToggle("Show streak", isOn: $streak)`.
public struct InkToggle<Label: View>: View {
    @Binding private var isOn: Bool
    private let kind: InkToggleKind
    private let label: Label

    public init(isOn: Binding<Bool>, kind: InkToggleKind = .switch, @ViewBuilder label: () -> Label) {
        _isOn = isOn
        self.kind = kind
        self.label = label()
    }

    public var body: some View {
        let toggle = Toggle(isOn: $isOn) { label }
        switch kind {
        case .switch: toggle.toggleStyle(.inkSwitch)
        case .checkbox: toggle.toggleStyle(.inkCheckbox)
        case .tool: toggle.toggleStyle(.inkToolToggle)
        case .format: toggle.toggleStyle(.inkFormatTool)
        case .menuItem: toggle
        }
    }
}

public extension InkToggle where Label == Text {
    init(_ titleKey: LocalizedStringKey, isOn: Binding<Bool>, kind: InkToggleKind = .switch) {
        self.init(isOn: isOn, kind: kind) { Text(titleKey) }
    }

    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, isOn: Binding<Bool>, kind: InkToggleKind = .switch) {
        self.init(isOn: isOn, kind: kind) { Text(title) }
    }
}

public extension InkToggle where Label == SwiftUI.Label<Text, Image> {
    init(_ titleKey: LocalizedStringKey, systemImage: String, isOn: Binding<Bool>, kind: InkToggleKind = .switch) {
        self.init(isOn: isOn, kind: kind) { SwiftUI.Label(titleKey, systemImage: systemImage) }
    }
}

// MARK: Picker

/// How a picker is drawn.
public enum InkPickerKind: Sendable {
    /// A pop-up menu with the value (a settings row's value).
    case menu
    /// The choices as rows with a check (a pushed choice list).
    case inline
    /// The Segmented control element, for two to five short choices.
    case segmented
}

/// A picker over tagged choices, in the design system's look: the accent from the tokens, the Segmented control
/// element's colors for `.segmented`. `InkPicker("Sort", selection: $sort, kind: .menu) { ForEach … .tag(…) }`.
public struct InkPicker<Selection: Hashable, Label: View, Content: View>: View {
    @Binding private var selection: Selection
    private let kind: InkPickerKind
    private let label: Label
    private let content: Content

    @Environment(\.inkColors) private var colors

    public init(selection: Binding<Selection>, kind: InkPickerKind = .menu, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        _selection = selection
        self.kind = kind
        self.content = content()
        self.label = label()
    }

    public var body: some View {
        let picker = Picker(selection: $selection) { content } label: { label }
        Group {
            switch kind {
            case .menu: picker.pickerStyle(.menu)
            case .inline: picker.pickerStyle(.inline)
            case .segmented: picker.pickerStyle(.segmented)
            }
        }
        .tint(colors.accent)
    }
}

public extension InkPicker where Label == Text {
    init(_ titleKey: LocalizedStringKey, selection: Binding<Selection>, kind: InkPickerKind = .menu, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, kind: kind, content: content) { Text(titleKey) }
    }

    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, selection: Binding<Selection>, kind: InkPickerKind = .menu, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, kind: kind, content: content) { Text(title) }
    }
}

// MARK: Menu

/// A button that opens a menu (the List menu element's trigger): any label, the menu's items as content.
/// `InkMenuButton { Button … } label: { Label("Sort", systemImage: "arrow.up.arrow.down") }`.
public struct InkMenuButton<Label: View, Content: View>: View {
    private let content: Content
    private let label: Label
    private let primaryAction: (() -> Void)?

    @Environment(\.inkColors) private var colors

    public init(primaryAction: (() -> Void)? = nil, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.content = content()
        self.label = label()
        self.primaryAction = primaryAction
    }

    public var body: some View {
        Group {
            if let primaryAction {
                Menu { content } label: { label } primaryAction: { primaryAction() }
            } else {
                Menu { content } label: { label }
            }
        }
        .tint(colors.accent)
    }
}

public extension InkMenuButton where Label == SwiftUI.Label<Text, Image> {
    init(_ titleKey: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> Content) {
        self.init(content: content) { SwiftUI.Label(titleKey, systemImage: systemImage) }
    }

    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, systemImage: String, @ViewBuilder content: () -> Content) {
        self.init(content: content) { SwiftUI.Label(title, systemImage: systemImage) }
    }
}

/// An item inside a menu or a context menu: the system draws it, so it has no style of its own; given a name so screens
/// don't write Button in a menu either. `InkMenuItemButton("Rename", systemImage: "pencil") { … }`, or any label.
public struct InkMenuItemButton<Label: View>: View {
    private let role: ButtonRole?
    private let action: () -> Void
    private let label: Label

    public init(role: ButtonRole? = nil, action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        self.role = role
        self.action = action
        self.label = label()
    }

    public var body: some View {
        Button(role: role, action: action) { label }
    }
}

public extension InkMenuItemButton where Label == SwiftUI.Label<Text, Image> {
    init(_ title: Text, systemImage: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) { SwiftUI.Label { title } icon: { Image(systemName: systemImage) } }
    }

    init(_ titleKey: LocalizedStringKey, systemImage: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(Text(titleKey), systemImage: systemImage, role: role, action: action)
    }

    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, systemImage: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(Text(title), systemImage: systemImage, role: role, action: action)
    }
}

public extension InkMenuItemButton where Label == Text {
    init(_ title: Text, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) { title }
    }

    init(_ titleKey: LocalizedStringKey, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) { Text(titleKey) }
    }

    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) { Text(title) }
    }
}

/// A button the system draws in its place: a toolbar item (Liquid Glass on iOS 26), a swipe action, a breadcrumb.
/// No style of its own, so the bar or row decides its look. `InkBarButton("Quick switcher", systemImage: …) { … }`.
public typealias InkBarButton = InkMenuItemButton

// MARK: Date picker

/// How a date picker is drawn.
public enum InkDatePickerKind: Sendable {
    /// A field that opens the calendar (a row's date).
    case compact
    /// The month on the page (the Calendar element's plain Pick a date…).
    case graphical
    /// Hours and minutes (a reminder's time).
    case time
}

/// The system DatePicker, which the Calendar and Date quick picks pages name for a plain pick, with the accent from the
/// tokens. `InkDatePicker("Remind at", selection: $time, kind: .time)`.
public struct InkDatePicker<Label: View>: View {
    @Binding private var selection: Date
    private let range: ClosedRange<Date>?
    private let kind: InkDatePickerKind
    private let label: Label

    @Environment(\.inkColors) private var colors

    public init(selection: Binding<Date>, in range: ClosedRange<Date>? = nil, kind: InkDatePickerKind = .compact, @ViewBuilder label: () -> Label) {
        _selection = selection
        self.range = range
        self.kind = kind
        self.label = label()
    }

    public var body: some View {
        let components: DatePickerComponents = kind == .time ? .hourAndMinute : .date
        Group {
            if let range {
                styled(DatePicker(selection: $selection, in: range, displayedComponents: components) { label })
            } else {
                styled(DatePicker(selection: $selection, displayedComponents: components) { label })
            }
        }
        .tint(colors.accent)
    }

    @ViewBuilder
    private func styled(_ picker: DatePicker<Label>) -> some View {
        switch kind {
        case .compact, .time: picker.datePickerStyle(.compact)
        case .graphical: picker.datePickerStyle(.graphical)
        }
    }
}

public extension InkDatePicker where Label == Text {
    init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, in range: ClosedRange<Date>? = nil, kind: InkDatePickerKind = .compact) {
        self.init(selection: selection, in: range, kind: kind) { Text(titleKey) }
    }

    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, selection: Binding<Date>, in range: ClosedRange<Date>? = nil, kind: InkDatePickerKind = .compact) {
        self.init(selection: selection, in: range, kind: kind) { Text(title) }
    }
}
