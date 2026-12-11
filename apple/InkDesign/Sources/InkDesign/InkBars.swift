// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Group 2 Containers, the next five: List menu, Edit bar, Find bar, Page position pill and Quick switcher
// (design/elements/*.json). Each is our own view because the system's (UIMenu, UIEditMenuInteraction,
// UIFindInteraction, the scroll indicator, no command palette at all) draws its own colors or can't hold what the page
// asks for; everything from the element tokens.

// MARK: List menu

/// The design system's List menu, opened from a button: `.inkMenu(isPresented: $open) { InkMenuSection … }`. The iOS 26
/// menu shape in `list-menu-container`, with our rows (SwiftUI Menu draws its rows in system colors and its red is under
/// 4.5:1). VoiceOver: "Sort by. Name, button. Date edited, selected, button". HIG: Menus.
public extension View {
    func inkMenu<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(InkMenuPresenter(isPresented: isPresented, menu: content))
    }
}

private struct InkMenuPresenter<Menu: View>: ViewModifier {
    @Binding var isPresented: Bool
    let menu: () -> Menu

    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        content.popover(isPresented: $isPresented) {
            InkMenuPanel { menu() }
                .environment(\.inkMenuDismiss, InkMenuDismiss { isPresented = false })
                .presentationCompactAdaptation(.popover)
                .presentationBackground(ListMenuTokens.container(colors))
        }
    }
}

struct InkMenuDismiss: @unchecked Sendable {
    let run: () -> Void
}

private struct InkMenuDismissKey: EnvironmentKey {
    static let defaultValue: InkMenuDismiss? = nil
}

extension EnvironmentValues {
    var inkMenuDismiss: InkMenuDismiss? {
        get { self[InkMenuDismissKey.self] }
        set { self[InkMenuDismissKey.self] = newValue }
    }
}

/// The menu's card: `list-menu-container` with its hairline edge.
public struct InkMenuPanel<Content: View>: View {
    private let content: Content

    @Environment(\.inkColors) private var colors

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.vertical, Tokens.Spacing.s1)
            .frame(minWidth: 240, alignment: .leading)
            .background(shape.fill(ListMenuTokens.container(colors)))
            .overlay(shape.strokeBorder(ListMenuTokens.edge(colors), lineWidth: 1))
            .accessibilityElement(children: .contain)
    }
}

/// A group of items, with an optional title and a separator above it.
public struct InkMenuSection<Content: View>: View {
    private let title: Text?
    private let separated: Bool
    private let content: Content

    @Environment(\.inkColors) private var colors

    public init(_ title: Text? = nil, separated: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.separated = separated
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if separated {
                Rectangle().fill(ListMenuTokens.separator(colors)).frame(height: 1).padding(.vertical, Tokens.Spacing.s1)
                    .accessibilityHidden(true)
            }
            if let title {
                title.font(.footnote.weight(.semibold)).foregroundStyle(ListMenuTokens.title(colors))
                    .padding(.horizontal, Tokens.Spacing.s4).padding(.top, Tokens.Spacing.s2)
                    .accessibilityAddTraits(.isHeader)
            }
            content
        }
    }
}

/// One item: its label, an icon, a count, and a tick (one choice) or a tick box (several). Destructive items are in
/// `list-menu-danger`. Choosing an item closes the menu.
public struct InkMenuItem: View {
    public enum Mark: Sendable { case none, tick(Bool), box(Bool) }

    private let label: Text
    private let systemImage: String?
    private let count: Text?
    private let mark: Mark
    private let destructive: Bool
    private let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.inkMenuDismiss) private var dismiss
    @Environment(\.inkEInk) private var eink

    public init(_ label: Text, systemImage: String? = nil, count: Text? = nil, mark: Mark = .none, destructive: Bool = false, action: @escaping () -> Void) {
        self.label = label
        self.systemImage = systemImage
        self.count = count
        self.mark = mark
        self.destructive = destructive
        self.action = action
    }

    public var body: some View {
        let labelColor = !isEnabled ? ListMenuTokens.disabled(colors) : destructive ? ListMenuTokens.danger(colors) : ListMenuTokens.label(colors)
        Button {
            if case .box = mark {} else { dismiss?.run() }
            action()
        } label: {
            HStack(spacing: Tokens.Spacing.s3) {
                markView
                label.foregroundStyle(labelColor).frame(maxWidth: .infinity, alignment: .leading)
                if let count { count.foregroundStyle(ListMenuTokens.count(colors)).monospacedDigit() }
                if let systemImage {
                    Image(systemName: systemImage)
                        .foregroundStyle(destructive && isEnabled ? ListMenuTokens.danger(colors) : isEnabled ? ListMenuTokens.icon(colors) : ListMenuTokens.disabled(colors))
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, Tokens.Spacing.s4)
            .frame(minHeight: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(InkMenuRowButton())
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private var isChosen: Bool {
        switch mark {
        case .none: false
        case .tick(let on), .box(let on): on
        }
    }

    @ViewBuilder
    private var markView: some View {
        switch mark {
        case .none:
            EmptyView()
        case .tick(let on):
            Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(ListMenuTokens.tick(colors))
                .opacity(on ? 1 : 0).frame(width: 16).accessibilityHidden(true)
        case .box(let on):
            ZStack {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(on ? ListMenuTokens.boxOn(colors) : .clear)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(on ? ListMenuTokens.boxOn(colors) : ListMenuTokens.box(colors), lineWidth: 1.5)
                if on {
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(ListMenuTokens.boxCheck(colors))
                }
            }
            .frame(width: 18, height: 18)
            .accessibilityHidden(true)
        }
    }
}

/// The highlight under the finger or the pointer (`list-menu-highlight`) and the focus ring.
private struct InkMenuRowButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        InkMenuRowBody(label: configuration.label, pressed: configuration.isPressed)
    }
}

private struct InkMenuRowBody<Label: View>: View {
    let label: Label
    let pressed: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    var body: some View {
        label
            .background { if pressed || hovering { Rectangle().fill(ListMenuTokens.highlight(colors)) } }
            .modifier(InkFocusRing(shape: Rectangle(), color: ListMenuTokens.focus(colors), isFocused: isFocused))
            .onHover { hovering = $0 }
    }
}

// MARK: Edit bar

/// The bar above the tray while something is selected: Cut, Copy, Color… with an icon over each label; the item whose
/// popover is open is marked. VoiceOver: "Selection actions, toolbar. Cut, button."
public struct InkEditBar<Content: View>: View {
    private let label: Text
    private let content: Content

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(_ label: Text, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    public var body: some View {
        // One capsule; when the items no longer fit across they wrap to a second row (edit-bar.json large_text), in a
        // rounded rectangle at the accessibility sizes. One flow layout, not a ViewThatFits: the items stay the same
        // views as they grow (the audit read the items a ViewThatFits rebuilt as text that can't grow).
        let shape = RoundedRectangle(cornerRadius: typeSize.isAccessibilitySize ? Tokens.Radius.l : 1000, style: .continuous)
        InkFlowLayout(spacing: 2, hugs: true) { content }
            .padding(.horizontal, Tokens.Spacing.s2)
            .background(shape.fill(EditBarTokens.bar(colors)))
            .overlay(shape.strokeBorder(EditBarTokens.edge(colors), lineWidth: 1))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(label)
    }
}

/// One item of the edit bar: an icon over its label; `isOpen` marks the item whose popover is open.
public struct InkEditBarItem: View {
    private let label: Text
    private let systemImage: String
    private let isOpen: Bool
    private let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.inkEInk) private var eink
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(_ label: Text, systemImage: String, isOpen: Bool = false, action: @escaping () -> Void) {
        self.label = label
        self.systemImage = systemImage
        self.isOpen = isOpen
        self.action = action
    }

    public var body: some View {
        let color = !isEnabled ? EditBarTokens.disabled(colors) : isOpen ? EditBarTokens.openLabel(colors) : EditBarTokens.label(colors)
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: systemImage).font(.body)
                // Labels grow and wrap to two lines; the item widens (edit-bar.json large_text).
                // At the accessibility sizes all its lines (the iPad audit: "partially unsupported" at two).
                label.font(.caption2).lineLimit(typeSize.isAccessibilitySize ? nil : 2).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(color)
            .padding(.horizontal, Tokens.Spacing.s2)
            .frame(minWidth: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget, minHeight: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget)
            .background { if isOpen { shape.fill(EditBarTokens.open(colors)) } }
            .overlay { if isOpen { shape.strokeBorder(EditBarTokens.openEdge(colors), lineWidth: 1.5) } }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityValue(isOpen ? Text("expanded") : Text(verbatim: ""))
    }
}

// MARK: Find bar

/// Find in a notebook, under the title bar: the field, "2 of 6", previous and next, Done; a line when nothing matches.
public struct InkFindBar: View {
    @Binding private var query: String
    private let prompt: Text
    private let count: Text?
    private let noMatch: Text?
    private let canStep: Bool
    private let labels: (previous: Text, next: Text, done: Text)
    private let onPrevious: () -> Void
    private let onNext: () -> Void
    private let onDone: () -> Void
    private let focusOnAppear: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @FocusState private var focused: Bool

    /// - Parameter focusOnAppear: takes the keyboard focus when it appears, as Find does (off in the gallery).
    public init(
        _ prompt: Text,
        query: Binding<String>,
        count: Text?,
        noMatch: Text? = nil,
        canStep: Bool,
        previousLabel: Text,
        nextLabel: Text,
        doneLabel: Text,
        onPrevious: @escaping () -> Void,
        onNext: @escaping () -> Void,
        onDone: @escaping () -> Void,
        focusOnAppear: Bool = true
    ) {
        self.focusOnAppear = focusOnAppear
        _query = query
        self.prompt = prompt
        self.count = count
        self.noMatch = noMatch
        self.canStep = canStep
        labels = (previousLabel, nextLabel, doneLabel)
        self.onPrevious = onPrevious
        self.onNext = onNext
        self.onDone = onDone
    }

    public var body: some View {
        let target = eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            HStack(spacing: Tokens.Spacing.s2) {
                HStack(spacing: Tokens.Spacing.s2) {
                    Image(systemName: "magnifyingglass").foregroundStyle(FindBarTokens.icon(colors)).accessibilityHidden(true)
                    TextField(text: $query, prompt: prompt.foregroundStyle(FindBarTokens.placeholder(colors))) { prompt }
                        .textFieldStyle(.plain)
                        .foregroundStyle(FindBarTokens.query(colors))
                        .focused($focused)
                        .submitLabel(.search)
                        .onSubmit(onNext)
                        .accessibilityLabel(prompt)
                        .accessibilityValue(count ?? Text(verbatim: ""))
                    if let count {
                        count.font(.footnote).foregroundStyle(FindBarTokens.count(colors)).monospacedDigit().accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, Tokens.Spacing.s3)
                .frame(minHeight: 36)
                .background(Capsule().fill(FindBarTokens.field(colors)))
                step("chevron.up", labels.previous, onPrevious, target)
                step("chevron.down", labels.next, onNext, target)
                Button(action: onDone) {
                    labels.done.font(.body.weight(.semibold)).foregroundStyle(FindBarTokens.done(colors))
                        .frame(minWidth: target, minHeight: target).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if let noMatch {
                noMatch.font(.footnote).foregroundStyle(FindBarTokens.message(colors))
            }
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .padding(.vertical, Tokens.Spacing.s1)
        .background(FindBarTokens.fill(colors))
        .overlay(alignment: .bottom) { Rectangle().fill(FindBarTokens.edge(colors)).frame(height: 1).accessibilityHidden(true) }
        .onAppear { if focusOnAppear { focused = true } }
    }

    private func step(_ systemImage: String, _ label: Text, _ action: @escaping () -> Void, _ target: CGFloat) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(canStep ? FindBarTokens.step(colors) : FindBarTokens.disabled(colors))
                .frame(width: target, height: target)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canStep)
        .accessibilityLabel(label)
    }
}

// MARK: Page position pill

/// The pill over the page view: "47 / 48" and the zoom while it isn't 100 %; a tap opens Go to page.
/// VoiceOver: "Page 47 of 48, button. Double-tap to go to a page."
public struct InkPagePill: View {
    private let page: Int
    private let count: Int
    private let zoom: Text?
    private let label: Text
    private let action: () -> Void
    /// Lumen's page-number roll: the number rolls up when the last change went forward, down when it went back
    /// (mirrored right to left), with `quick`; a fade with Reduce Motion, nothing in e-ink mode. Nil: no roll.
    private let rollsForward: Bool?

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff

    /// - Parameter label: what VoiceOver reads ("Page 47 of 48").
    public init(page: Int, of count: Int, zoom: Text? = nil, label: Text, rollsForward: Bool? = nil, action: @escaping () -> Void) {
        self.page = page
        self.count = count
        self.zoom = zoom
        self.label = label
        self.rollsForward = rollsForward
        self.action = action
    }

    private var motionMode: LumenMotionMode {
        LumenMotionMode(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff),
                        eink: eink)
    }

    public var body: some View {
        let shape = Capsule()
        Button(action: action) {
            HStack(spacing: Tokens.Spacing.s2) {
                Text(verbatim: "\(page.formatted()) / \(count.formatted())")
                    .foregroundStyle(PagePositionPillTokens.label(colors))
                    .modifier(PageRoll(page: page, forward: rollsForward, mode: motionMode,
                                       rightToLeft: layoutDirection == .rightToLeft))
                if let zoom {
                    zoom.foregroundStyle(PagePositionPillTokens.muted(colors))
                }
            }
            .font(.footnote.weight(.semibold))
            .monospacedDigit()
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(minHeight: 32)
            .background(shape.fill(PagePositionPillTokens.fill(colors)))
            .overlay(shape.strokeBorder(PagePositionPillTokens.edge(colors), lineWidth: 1))
            .frame(minHeight: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityHint(Text("Double-tap to go to a page."))
    }
}

/// The page-number roll of `InkPagePill`, when it rolls.
private struct PageRoll: ViewModifier {
    let page: Int
    let forward: Bool?
    let mode: LumenMotionMode
    let rightToLeft: Bool

    func body(content: Content) -> some View {
        if let forward {
            let down = LumenMotion.pageRollCountsDown(forward: forward, rightToLeft: rightToLeft)
            content
                .contentTransition(mode == .full ? .numericText(countsDown: down) : .opacity)
                .animation(LumenMotion.animation(LumenMotion.pageRoll, mode), value: page)
        } else {
            content
        }
    }
}

// MARK: Quick switcher

/// One result of the quick switcher: a name, where it is, and its shortcut (⌘1).
public struct InkSwitcherResult: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let place: String
    public let systemImage: String
    public let shortcut: String?

    public init(id: String, name: String, place: String, systemImage: String, shortcut: String? = nil) {
        self.id = id
        self.name = name
        self.place = place
        self.systemImage = systemImage
        self.shortcut = shortcut
    }
}

/// The command palette: a field and the results under it, the top result marked; Return opens it, Escape closes.
/// The app presents it over a scrim on iPad and as a sheet on iPhone. VoiceOver: "Go to, search field, phy. 3 results."
public struct InkQuickSwitcher: View {
    @Binding private var query: String
    private let prompt: Text
    private let results: [InkSwitcherResult]
    private let noMatch: Text
    private let onOpen: (InkSwitcherResult) -> Void
    private let focusOnAppear: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @FocusState private var focused: Bool

    /// - Parameter focusOnAppear: takes the keyboard focus when it appears, as ⌘O does (off in the gallery).
    public init(_ prompt: Text, query: Binding<String>, results: [InkSwitcherResult], noMatch: Text, focusOnAppear: Bool = true, onOpen: @escaping (InkSwitcherResult) -> Void) {
        self.focusOnAppear = focusOnAppear
        _query = query
        self.prompt = prompt
        self.results = results
        self.noMatch = noMatch
        self.onOpen = onOpen
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: "magnifyingglass").foregroundStyle(QuickSwitcherTokens.icon(colors)).accessibilityHidden(true)
                TextField(text: $query, prompt: prompt.foregroundStyle(QuickSwitcherTokens.placeholder(colors))) { prompt }
                    .textFieldStyle(.plain)
                    .foregroundStyle(QuickSwitcherTokens.query(colors))
                    .focused($focused)
                    .onSubmit { if let first = results.first { onOpen(first) } }
                    .accessibilityLabel(prompt)
                    .accessibilityAddTraits(.isSearchField)
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(minHeight: Tokens.Size.hitTarget)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(QuickSwitcherTokens.field(colors)))
            if results.isEmpty {
                noMatch.font(.subheadline).foregroundStyle(QuickSwitcherTokens.place(colors)).padding(Tokens.Spacing.s2)
            } else {
                ForEach(Array(results.enumerated()), id: \.element.id) { index, result in
                    row(result, top: index == 0)
                }
            }
        }
        .padding(Tokens.Spacing.s3)
        .frame(maxWidth: 560)
        .background(shape.fill(QuickSwitcherTokens.panel(colors)))
        .overlay(shape.strokeBorder(QuickSwitcherTokens.edge(colors), lineWidth: 1))
        .onAppear { if focusOnAppear { focused = true } }
        .accessibilityElement(children: .contain)
    }

    private func row(_ result: InkSwitcherResult, top: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        let text = top ? QuickSwitcherTokens.topText(colors) : QuickSwitcherTokens.name(colors)
        return Button { onOpen(result) } label: {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: result.systemImage).foregroundStyle(top ? text : QuickSwitcherTokens.icon(colors)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: result.name).foregroundStyle(text)
                    Text(verbatim: result.place).font(.footnote).foregroundStyle(top ? text : QuickSwitcherTokens.place(colors))
                }
                Spacer(minLength: Tokens.Spacing.s2)
                if let shortcut = result.shortcut {
                    Text(verbatim: shortcut).font(.footnote).foregroundStyle(top ? text : QuickSwitcherTokens.shortcut(colors))
                }
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(minHeight: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget)
            .background { if top { shape.fill(QuickSwitcherTokens.top(colors)) } }
            .overlay { if top { shape.strokeBorder(QuickSwitcherTokens.topEdge(colors), lineWidth: 1.5) } }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(top ? .isSelected : [])
    }
}
