// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// Group 2 Containers, the last six: Toolbar, Tab bar, Sidebar, Split view, Document tabs and Floating window
// (design/elements/*.json). The system's bars where the pages keep them (toolbar, tab bar, sidebar list) with our
// colors through their APIs; our own views where the system has nothing that fits (two equal documents side by side,
// tabs of open documents, a window floating inside the workspace).

// MARK: Toolbar

public extension View {
    /// The design system's Toolbar: the system's bar (iOS 26 glass groups) with `toolbar-bar` behind it on iOS 18 and
    /// actions in `toolbar-action`. Put the title and its context line in `InkToolbarTitle`. HIG: Toolbars.
    func inkToolbar() -> some View {
        modifier(InkToolbarModifier())
    }
}

private struct InkToolbarModifier: ViewModifier {
    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 26, *) {
            // iOS 26: the system's Liquid Glass bar; a background here would flatten it (HIG: Toolbars, Materials).
            content.tint(ToolbarTokens.action(colors))
        } else {
            content
                .toolbarBackground(ToolbarTokens.bar(colors), for: .navigationBar)
                .tint(ToolbarTokens.action(colors))
        }
        #else
        content.tint(ToolbarTokens.action(colors))
        #endif
    }
}

/// The title with its context line above it ("Physics, Notebook"), in one principal item.
public struct InkToolbarTitle: View {
    private let title: Text
    private let context: Text?

    @Environment(\.inkColors) private var colors

    public init(_ title: Text, context: Text? = nil) {
        self.title = title
        self.context = context
    }

    public var body: some View {
        VStack(spacing: 0) {
            if let context {
                context.font(.caption).foregroundStyle(ToolbarTokens.context(colors))
            }
            title.font(.headline).foregroundStyle(ToolbarTokens.title(colors)).accessibilityAddTraits(.isHeader)
        }
        .lineLimit(1)
    }
}

/// A tool in the bar that stays on (Draw with finger): `toolbar-on-fill` with its edge while on; a toggle for VoiceOver.
public struct InkToolbarToggle: View {
    @Binding private var isOn: Bool
    private let label: Text
    private let systemImage: String

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.inkEInk) private var eink

    public init(_ label: Text, systemImage: String, isOn: Binding<Bool>) {
        _isOn = isOn
        self.label = label
        self.systemImage = systemImage
    }

    public var body: some View {
        let shape = Capsule()
        let side = eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget
        Button { isOn.toggle() } label: {
            Image(systemName: systemImage)
                .foregroundStyle(!isEnabled ? ToolbarTokens.iconDisabled(colors) : isOn ? ToolbarTokens.onIcon(colors) : ToolbarTokens.icon(colors))
                .frame(width: side, height: side)
                .background { if isOn { shape.fill(ToolbarTokens.onFill(colors)) } }
                .overlay { if isOn { shape.strokeBorder(ToolbarTokens.onEdge(colors), lineWidth: 1.5) } }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(isOn ? Text("on") : Text("off"))
    }
}

// MARK: Tab bar

/// The design system's Tab bar is the system's TabView; SwiftUI colors only the chosen item, so the bar, its edge and
/// the labels are set through UITabBarAppearance. Call `.inkTabBar()` on the TabView. HIG: Tab bars.
public extension View {
    func inkTabBar() -> some View {
        modifier(InkTabBarModifier())
    }
}

private struct InkTabBarModifier: ViewModifier {
    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        content
            .tint(TabBarTokens.selected(colors))
            .onAppear { InkTabBarAppearance.apply(colors) }
            .onChange(of: InkTabBarAppearance.key(colors)) { _, _ in InkTabBarAppearance.apply(colors) }
    }
}

enum InkTabBarAppearance {
    static func key(_ colors: Tokens.Color) -> String {
        "\(TabBarTokens.bar(colors))\(TabBarTokens.label(colors))"
    }

    @MainActor
    static func apply(_ colors: Tokens.Color) {
        #if os(iOS)
        // iOS 26: the system draws the glass tab bar and picks each icon's variant; only the tint (the chosen tab)
        // is ours. An opaque appearance here would turn the glass into a flat bar (HIG: Tab bars, Materials).
        if #available(iOS 26, *) { return }
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(TabBarTokens.bar(colors))
        appearance.shadowColor = UIColor(TabBarTokens.edge(colors))
        for item in [appearance.stackedLayoutAppearance, appearance.inlineLayoutAppearance, appearance.compactInlineLayoutAppearance] {
            item.normal.iconColor = UIColor(TabBarTokens.label(colors))
            item.normal.titleTextAttributes = [.foregroundColor: UIColor(TabBarTokens.label(colors))]
            item.selected.iconColor = UIColor(TabBarTokens.selected(colors))
            item.selected.titleTextAttributes = [.foregroundColor: UIColor(TabBarTokens.selected(colors))]
            item.disabled.iconColor = UIColor(TabBarTokens.labelDisabled(colors))
        }
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
        #endif
    }
}

// MARK: Sidebar

/// A row of the sidebar: icon, label and count; the selected row has `sidebar-selected` with its accent edge (the
/// system's selected row is an accent fill with white text). Use it with `.listRowBackground(InkSidebarRowBackground(…))`.
public struct InkSidebarRow: View {
    private let label: Text
    private let systemImage: String
    private let count: Text?
    private let isSelected: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(_ label: Text, systemImage: String, count: Text? = nil, isSelected: Bool) {
        self.label = label
        self.systemImage = systemImage
        self.count = count
        self.isSelected = isSelected
    }

    public var body: some View {
        let text = !isEnabled ? SidebarTokens.rowDisabled(colors) : isSelected ? SidebarTokens.selectedLabel(colors) : SidebarTokens.row(colors)
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: systemImage)
                .foregroundStyle(isSelected ? text : SidebarTokens.rowIcon(colors))
                .frame(width: 24)
                .accessibilityHidden(true)
            label.foregroundStyle(text)
            Spacer(minLength: Tokens.Spacing.s2)
            if let count {
                count.font(.subheadline).foregroundStyle(isSelected ? text : SidebarTokens.subtitle(colors)).monospacedDigit()
            }
        }
        .frame(minHeight: Tokens.Size.hitTarget)
        // The row's own List(selection:) or Button reads it as one element with its selected trait; an element of
        // its own here kept that trait from the button.
    }
}

/// The background of a sidebar row: nothing, or the selected fill with its 1.5 pt accent edge.
public struct InkSidebarRowBackground: View {
    private let isSelected: Bool

    @Environment(\.inkColors) private var colors

    public init(isSelected: Bool) {
        self.isSelected = isSelected
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        ZStack {
            if isSelected {
                shape.fill(SidebarTokens.selected(colors))
                shape.strokeBorder(SidebarTokens.selectedEdge(colors), lineWidth: 1.5)
            } else {
                Color.clear
            }
        }
        .padding(.horizontal, Tokens.Spacing.s2)
    }
}

// MARK: Split view

/// Two equal documents side by side (or one above the other) with the divider and its grip between them. Drag the
/// grip, or for VoiceOver swipe up or down to the next stop (a third, half, two thirds).
public struct InkSplitView<Leading: View, Trailing: View>: View {
    @Binding private var fraction: Double
    private let vertical: Bool
    private let label: Text
    private let leading: Leading
    private let trailing: Trailing

    @Environment(\.inkColors) private var colors
    @State private var dragging = false
    @State private var startFraction = 0.5

    static var stops: [Double] { [1.0 / 3, 0.5, 2.0 / 3] }

    /// - Parameters:
    ///   - fraction: the leading (or top) pane's share, 0.25…0.75.
    ///   - vertical: top and bottom instead of side by side.
    ///   - label: what VoiceOver calls the divider ("Divider").
    public init(fraction: Binding<Double>, vertical: Bool = false, label: Text, @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        _fraction = fraction
        self.vertical = vertical
        self.label = label
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        GeometryReader { proxy in
            let total = vertical ? proxy.size.height : proxy.size.width
            let divider: CGFloat = 12
            let first = max(0, (total - divider) * fraction)
            let layout = vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
            layout {
                leading
                    .frame(width: vertical ? nil : first, height: vertical ? first : nil)
                    .clipped()
                grip(total: total)
                    .frame(width: vertical ? nil : divider, height: vertical ? divider : nil)
                trailing
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            }
        }
        .background(SplitViewTokens.pane(colors))
    }

    private func grip(total: CGFloat) -> some View {
        ZStack {
            Rectangle().fill(SplitViewTokens.divider(colors))
            Capsule()
                .fill(dragging ? SplitViewTokens.gripActive(colors) : SplitViewTokens.grip(colors))
                .frame(width: vertical ? 36 : 4, height: vertical ? 4 : 36)
        }
        .contentShape(Rectangle().inset(by: -16))
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { value in
                    if !dragging { dragging = true; startFraction = fraction }
                    let moved = vertical ? value.translation.height : value.translation.width
                    guard total > 0 else { return }
                    fraction = min(0.75, max(0.25, startFraction + Double(moved) / Double(total)))
                }
                .onEnded { _ in
                    dragging = false
                    // Settles on the nearest stop.
                    fraction = Self.stops.min { abs($0 - fraction) < abs($1 - fraction) } ?? fraction
                }
        )
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(Text(fraction, format: .percent.precision(.fractionLength(0))))
        .accessibilityAdjustableAction { direction in
            let stops = Self.stops
            let index = stops.firstIndex { abs($0 - fraction) < 0.01 } ?? 1
            switch direction {
            case .increment: fraction = stops[min(index + 1, stops.count - 1)]
            case .decrement: fraction = stops[max(index - 1, 0)]
            @unknown default: break
            }
        }
    }
}

// MARK: Document tabs

/// An open document: its title, an icon, and whether it is locked.
public struct InkDocumentTab: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let systemImage: String

    public init(id: String, title: String, systemImage: String) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
    }
}

/// The strip of open documents over the workspace: the open tab raised with its edge, a close button on each.
/// VoiceOver: "Lecture 4.pdf, tab, 2 of 3, selected. Close Lecture 4.pdf, button."
public struct InkDocumentTabs: View {
    private let tabs: [InkDocumentTab]
    @Binding private var selection: String?
    private let closeLabel: (InkDocumentTab) -> Text
    private let onClose: (InkDocumentTab) -> Void

    @Environment(\.inkColors) private var colors

    public init(tabs: [InkDocumentTab], selection: Binding<String?>, closeLabel: @escaping (InkDocumentTab) -> Text, onClose: @escaping (InkDocumentTab) -> Void) {
        self.tabs = tabs
        _selection = selection
        self.closeLabel = closeLabel
        self.onClose = onClose
    }

    public var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.s1) {
                ForEach(Array(tabs.enumerated()), id: \.element.id) { index, tab in
                    tabView(tab, index: index)
                }
            }
            .padding(.horizontal, Tokens.Spacing.s2)
            .padding(.vertical, Tokens.Spacing.s1)
        }
        .background(DocumentTabsTokens.strip(colors))
    }

    private func tabView(_ tab: InkDocumentTab, index: Int) -> some View {
        let open = tab.id == selection
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        return HStack(spacing: 0) {
            Button { selection = tab.id } label: {
                HStack(spacing: Tokens.Spacing.s2) {
                    Image(systemName: tab.systemImage).accessibilityHidden(true)
                    Text(verbatim: tab.title).lineLimit(1)
                }
                .font(.subheadline)
                .foregroundStyle(open ? DocumentTabsTokens.openLabel(colors) : DocumentTabsTokens.label(colors))
                .padding(.leading, Tokens.Spacing.s3)
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(open ? [.isSelected] : [])
            .accessibilityValue(Text("\(index + 1) of \(tabs.count)"))
            Button { onClose(tab) } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(DocumentTabsTokens.close(colors))
                    .frame(width: Tokens.Size.hitTarget, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(closeLabel(tab))
        }
        .background { if open { shape.fill(DocumentTabsTokens.`open`(colors)) } }
        .overlay { if open { shape.strokeBorder(DocumentTabsTokens.openEdge(colors), lineWidth: 1) } }
        .frame(minHeight: Tokens.Size.hitTarget)
    }
}

// MARK: Floating window

/// A tab floating inside the workspace: a title bar to move it by, Dock beside and Close, and a corner to resize it.
/// VoiceOver: "Lecture 4.pdf, floating window. Move window, button. Dock beside, button. Close window, button."
public struct InkFloatingWindow<Content: View>: View {
    private let title: Text
    @Binding private var offset: CGSize
    @Binding private var size: CGSize
    private let labels: (dock: Text, close: Text, move: Text)
    private let onDock: () -> Void
    private let onClose: () -> Void
    private let content: Content

    @Environment(\.inkColors) private var colors
    @State private var moving = false
    @State private var start: CGSize = .zero
    @State private var startSize: CGSize = .zero

    public init(
        _ title: Text,
        offset: Binding<CGSize>,
        size: Binding<CGSize>,
        moveLabel: Text,
        dockLabel: Text,
        closeLabel: Text,
        onDock: @escaping () -> Void,
        onClose: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        _offset = offset
        _size = size
        labels = (dockLabel, closeLabel, moveLabel)
        self.onDock = onDock
        self.onClose = onClose
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        VStack(spacing: 0) {
            HStack(spacing: Tokens.Spacing.s1) {
                Capsule().fill(moving ? FloatingWindowTokens.grabActive(colors) : FloatingWindowTokens.grab(colors))
                    .frame(width: 36, height: 4)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .accessibilityElement()
                    .accessibilityLabel(labels.move)
                    .accessibilityAddTraits(.isButton)
                title.font(.subheadline.weight(.semibold)).foregroundStyle(FloatingWindowTokens.title(colors)).lineLimit(1)
                Spacer(minLength: 0)
                iconButton("sidebar.right", labels.dock, onDock)
                iconButton("xmark", labels.close, onClose)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture()
                    .onChanged { value in
                        if !moving { moving = true; start = offset }
                        offset = CGSize(width: start.width + value.translation.width, height: start.height + value.translation.height)
                    }
                    .onEnded { _ in moving = false }
            )
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        }
        .frame(width: size.width, height: size.height)
        .background(shape.fill(FloatingWindowTokens.fill(colors)))
        .overlay(shape.strokeBorder(FloatingWindowTokens.edge(colors), lineWidth: 1))
        .overlay(alignment: .bottomTrailing) { corner }
        .clipShape(shape)
        .offset(offset)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var corner: some View {
        Image(systemName: "arrow.up.left.and.arrow.down.right")
            .font(.caption2)
            .foregroundStyle(FloatingWindowTokens.corner(colors))
            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
            .gesture(
                DragGesture()
                    .onChanged { value in
                        if startSize == .zero { startSize = size }
                        size = CGSize(width: max(240, startSize.width + value.translation.width), height: max(180, startSize.height + value.translation.height))
                    }
                    .onEnded { _ in startSize = .zero }
            )
            .accessibilityHidden(true)
    }

    private func iconButton(_ systemImage: String, _ label: Text, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .foregroundStyle(FloatingWindowTokens.button(colors))
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
