// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Group 4 Lists and collections, the first five: List row, Settings rows, Notebook tile, Cover picker and Folder look
// picker (design/elements/*.json). Rows sit in the system's List and Form (selection, swipe, reorder and VoiceOver
// row traits stay the system's); the tile and the pickers are our own Buttons in a LazyVGrid.

// MARK: List row

/// One item in a list: icon, title, one line of metadata, a color dot, and what sits at the end (a count, a state, an
/// action of its own, keys, a handle). Put it in a List row (a Button or a selection row) with
/// `.listRowBackground(InkListRowBackground(isSelected:))`. VoiceOver: "Organic chemistry, notebook, yesterday, 24 pages".
public struct InkListRow<Leading: View, Trailing: View>: View {
    private let title: Text
    private let meta: Text?
    private let dot: (color: Color, name: Text)?
    private let isSelected: Bool
    private let minHeight: CGFloat
    private let leading: Leading
    private let trailing: Trailing

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    /// - Parameters:
    ///   - dot: a folder's stored color with its spoken name, or nil.
    ///   - minHeight: 44 pt, or 64 pt in the library list.
    public init(
        _ title: Text, meta: Text? = nil, dot: (color: Color, name: Text)? = nil, isSelected: Bool = false, minHeight: CGFloat = 44,
        @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.meta = meta
        self.dot = dot
        self.isSelected = isSelected
        self.minHeight = minHeight
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        let text = !isEnabled ? ListRowTokens.disabled(colors) : isSelected ? ListRowTokens.selectedText(colors) : ListRowTokens.title(colors)
        HStack(spacing: Tokens.Spacing.s3) {
            HStack(spacing: Tokens.Spacing.s3) {
                leading
                    .foregroundStyle(isEnabled ? ListRowTokens.icon(colors) : ListRowTokens.disabled(colors))
                    .frame(minWidth: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    title.foregroundStyle(text).lineLimit(1).truncationMode(.tail)
                    if let meta {
                        meta.font(.footnote).foregroundStyle(isEnabled ? ListRowTokens.meta(colors) : ListRowTokens.disabled(colors))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: Tokens.Spacing.s2)
                if let dot {
                    Circle().fill(dot.color).frame(width: 10, height: 10)
                        .accessibilityLabel(dot.name)
                }
            }
            .accessibilityElement(children: .combine)
            trailing
        }
        .frame(minHeight: minHeight)
        .contentShape(Rectangle())
    }
}

public extension InkListRow where Leading == InkListIcon {
    init(
        _ title: Text, systemImage: String, meta: Text? = nil, dot: (color: Color, name: Text)? = nil, isSelected: Bool = false,
        minHeight: CGFloat = 44, @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(title, meta: meta, dot: dot, isSelected: isSelected, minHeight: minHeight, leading: { InkListIcon(systemImage) },
                  trailing: trailing)
    }
}

public extension InkListRow where Leading == InkListIcon, Trailing == EmptyView {
    init(_ title: Text, systemImage: String, meta: Text? = nil, dot: (color: Color, name: Text)? = nil, isSelected: Bool = false, minHeight: CGFloat = 44) {
        self.init(title, systemImage: systemImage, meta: meta, dot: dot, isSelected: isSelected, minHeight: minHeight) { EmptyView() }
    }
}

/// The leading symbol of a row.
public struct InkListIcon: View {
    private let systemImage: String

    public init(_ systemImage: String) {
        self.systemImage = systemImage
    }

    public var body: some View {
        Image(systemName: systemImage).font(.body)
    }
}

/// The count at the end of a sidebar row.
public struct InkListCount: View {
    private let count: Text

    @Environment(\.inkColors) private var colors

    public init(_ count: Text) {
        self.count = count
    }

    public var body: some View {
        count.font(.subheadline).monospacedDigit().foregroundStyle(ListRowTokens.meta(colors))
    }
}

/// The ··· at the end of a row: its own 44 pt target that opens the item's menu.
public struct InkListMore<MenuContent: View>: View {
    private let label: Text
    private let menu: MenuContent

    @Environment(\.inkColors) private var colors

    public init(_ label: Text, @ViewBuilder menu: () -> MenuContent) {
        self.label = label
        self.menu = menu()
    }

    public var body: some View {
        Menu { menu } label: {
            Image(systemName: "ellipsis")
                .foregroundStyle(ListRowTokens.action(colors))
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// A shortcut's keys, in their Latin order in Arabic too.
public struct InkListKeys: View {
    private let keys: [String]

    @Environment(\.inkColors) private var colors

    public init(_ keys: [String]) {
        self.keys = keys
    }

    public var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(verbatim: key)
                    .font(.footnote.monospaced().weight(.semibold))
                    .foregroundStyle(ListRowTokens.key(colors))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(ListRowTokens.track(colors)))
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: keys.joined(separator: " ")))
    }
}

/// A model row's end: Get, the download ring with its percent, or In use with a check.
public struct InkListModelState: View {
    public enum State: Equatable, Sendable {
        case get
        /// Downloading, 0…1.
        case downloading(Double)
        case inUse
    }

    private let state: State
    private let getLabel: Text
    private let inUseLabel: Text
    private let onGet: () -> Void

    @Environment(\.inkColors) private var colors

    public init(_ state: State, getLabel: Text, inUseLabel: Text, onGet: @escaping () -> Void) {
        self.state = state
        self.getLabel = getLabel
        self.inUseLabel = inUseLabel
        self.onGet = onGet
    }

    public var body: some View {
        switch state {
        case .get:
            Button(action: onGet) { getLabel }
                .buttonStyle(InkTokenButtonStyle(fill: ListRowTokens.action(colors), label: ListRowTokens.onAction(colors),
                                                 disabledFill: ListRowTokens.track(colors), disabledLabel: ListRowTokens.disabled(colors),
                                                 focus: ListRowTokens.focus(colors)))
        case .downloading(let value):
            HStack(spacing: Tokens.Spacing.s2) {
                ZStack {
                    Circle().stroke(ListRowTokens.track(colors), lineWidth: 3)
                    Circle().trim(from: 0, to: min(max(value, 0), 1))
                        .stroke(ListRowTokens.action(colors), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 22, height: 22)
                Text(value, format: .percent.precision(.fractionLength(0))).font(.footnote).monospacedDigit()
                    .foregroundStyle(ListRowTokens.meta(colors))
            }
            .accessibilityElement(children: .combine)
        case .inUse:
            Label { inUseLabel } icon: { Image(systemName: "checkmark") }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(ListRowTokens.action(colors))
        }
    }
}

/// The background of a list row: nothing, or the selected fill with its 1.5 pt accent edge (the selection mark).
public struct InkListRowBackground: View {
    private let isSelected: Bool

    @Environment(\.inkColors) private var colors

    public init(isSelected: Bool) {
        self.isSelected = isSelected
    }

    static func look(isSelected: Bool, _ c: Tokens.Color) -> (fill: Color, edge: Color)? {
        isSelected ? (ListRowTokens.selectedFill(c), ListRowTokens.selectedEdge(c)) : nil
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        ZStack {
            if let look = Self.look(isSelected: isSelected, colors) {
                shape.fill(look.fill)
                shape.strokeBorder(look.edge, lineWidth: 1.5)
            } else {
                Color.clear
            }
        }
        .padding(.horizontal, Tokens.Spacing.s1)
    }
}

// MARK: Settings rows

/// Where a group of settings lives, said at the end of its header.
public enum InkSettingsWhere: Sendable {
    case followsYou, thisDevice
}

/// A settings group's header with where its settings live: "Privacy, heading, This device only".
public struct InkSettingsHeader: View {
    private let title: Text
    private let place: InkSettingsWhere
    private let placeLabel: Text

    @Environment(\.inkColors) private var colors

    /// - Parameter placeLabel: "Follows you" or "This device only".
    public init(_ title: Text, where place: InkSettingsWhere, placeLabel: Text) {
        self.title = title
        self.place = place
        self.placeLabel = placeLabel
    }

    public var body: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            title.font(.footnote.weight(.semibold)).foregroundStyle(SettingsRowsTokens.header(colors))
            Spacer(minLength: Tokens.Spacing.s2)
            Label { placeLabel } icon: { Image(systemName: place == .followsYou ? "arrow.triangle.2.circlepath.icloud" : "iphone") }
                .font(.caption)
                .foregroundStyle(SettingsRowsTokens.`where`(colors))
        }
        .textCase(nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The rounded square behind a setting's symbol.
public struct InkSettingsIconTile: View {
    private let systemImage: String

    @Environment(\.inkColors) private var colors

    public init(_ systemImage: String) {
        self.systemImage = systemImage
    }

    public var body: some View {
        Image(systemName: systemImage)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(SettingsRowsTokens.tileSymbol(colors))
            .frame(width: 28, height: 28)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(SettingsRowsTokens.tile(colors)))
            .accessibilityHidden(true)
    }
}

/// A setting with a few choices: its value and our chevron (the system's is under 4.5:1 and can't be colored); the
/// row is a Button that pushes the choice list. VoiceOver: "Lock after, Immediately, button".
public struct InkSettingsValueRow: View {
    private let title: Text
    private let value: Text
    private let hint: Text?
    private let systemImage: String?
    private let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(_ title: Text, value: Text, hint: Text? = nil, systemImage: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.value = value
        self.hint = hint
        self.systemImage = systemImage
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Spacing.s3) {
                if let systemImage { InkSettingsIconTile(systemImage) }
                VStack(alignment: .leading, spacing: 2) {
                    title.foregroundStyle(isEnabled ? SettingsRowsTokens.title(colors) : SettingsRowsTokens.disabled(colors))
                    if let hint { hint.font(.footnote).foregroundStyle(SettingsRowsTokens.hint(colors)) }
                }
                Spacer(minLength: Tokens.Spacing.s2)
                value.foregroundStyle(isEnabled ? SettingsRowsTokens.value(colors) : SettingsRowsTokens.disabled(colors))
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(isEnabled ? SettingsRowsTokens.chevron(colors) : SettingsRowsTokens.disabled(colors))
                    .accessibilityHidden(true)
            }
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .accessibilityHint(hint ?? Text(verbatim: ""))
        .accessibilityAddTraits(.isButton)
    }
}

/// A setting that applies at once: title, hint and the Switch; the whole row flips it.
public struct InkSettingsSwitchRow: View {
    private let title: Text
    private let hint: Text?
    private let systemImage: String?
    @Binding private var isOn: Bool

    @Environment(\.inkColors) private var colors

    public init(_ title: Text, hint: Text? = nil, systemImage: String? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.hint = hint
        self.systemImage = systemImage
        _isOn = isOn
    }

    public var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: Tokens.Spacing.s3) {
                if let systemImage { InkSettingsIconTile(systemImage) }
                VStack(alignment: .leading, spacing: 2) {
                    title.foregroundStyle(SettingsRowsTokens.title(colors))
                    if let hint { hint.font(.footnote).foregroundStyle(SettingsRowsTokens.hint(colors)) }
                }
            }
        }
        .toggleStyle(.inkSwitch)
        .frame(minHeight: Tokens.Size.hitTarget)
    }
}

/// One row of a pushed choice list: a check at the end of the chosen one. VoiceOver: "Immediately, selected, button".
public struct InkSettingsChoiceRow: View {
    private let title: Text
    private let detail: Text?
    private let isSelected: Bool
    private let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(_ title: Text, detail: Text? = nil, isSelected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.detail = detail
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Spacing.s3) {
                VStack(alignment: .leading, spacing: 2) {
                    title.foregroundStyle(isEnabled ? SettingsRowsTokens.title(colors) : SettingsRowsTokens.disabled(colors))
                    if let detail { detail.font(.footnote).foregroundStyle(SettingsRowsTokens.hint(colors)) }
                }
                Spacer(minLength: Tokens.Spacing.s2)
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(SettingsRowsTokens.check(colors))
                    .opacity(isSelected ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Restore … defaults, in its own group at the end: it asks first (the caller shows the Dialog).
public struct InkSettingsRestoreRow: View {
    private let title: Text
    private let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(_ title: Text, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            title.foregroundStyle(isEnabled ? SettingsRowsTokens.action(colors) : SettingsRowsTokens.disabled(colors))
                .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: Notebook tile

/// What a tile's badge says, always with its icon.
public struct InkTileBadge: Sendable {
    let systemImage: String
    let label: LocalizedStringResource
    let isNew: Bool

    public static func pinned(_ label: LocalizedStringResource) -> Self { .init(systemImage: "pin.fill", label: label, isNew: false) }
    public static func locked(_ label: LocalizedStringResource) -> Self { .init(systemImage: "lock.fill", label: label, isNew: false) }
    public static func sample(_ label: LocalizedStringResource) -> Self { .init(systemImage: "sparkles", label: label, isNew: false) }
    public static func new(_ label: LocalizedStringResource) -> Self { .init(systemImage: "circle.fill", label: label, isNew: true) }
}

/// One item in the library grid: its cover, the title on up to two lines and a status line (an icon and words). The
/// cover opens it; ··· is its menu. In Select mode it shows a check. VoiceOver reads one element:
/// "Organic chemistry, notebook, synced, 24 pages, button".
public struct InkNotebookTile<Cover: View, MenuContent: View>: View {
    private let title: Text
    private let kindWord: Text
    private let status: Text
    private let statusImage: String
    private let badge: InkTileBadge?
    private let kind: Text?
    private let selection: Bool?
    private let moreLabel: Text
    private let cover: Cover
    private let menu: MenuContent
    private let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameters:
    ///   - kindWord: what VoiceOver says after the title ("notebook", "PDF", "folder").
    ///   - kind: PDF, ePub or Board at the bottom of the cover; nil for a notebook.
    ///   - selection: nil outside Select mode, else whether it is chosen.
    public init(
        _ title: Text, kindWord: Text, status: Text, statusImage: String, badge: InkTileBadge? = nil, kind: Text? = nil,
        selection: Bool? = nil, moreLabel: Text, action: @escaping () -> Void,
        @ViewBuilder cover: () -> Cover, @ViewBuilder menu: () -> MenuContent
    ) {
        self.title = title
        self.kindWord = kindWord
        self.status = status
        self.statusImage = statusImage
        self.badge = badge
        self.kind = kind
        self.selection = selection
        self.moreLabel = moreLabel
        self.cover = cover()
        self.menu = menu()
        self.action = action
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Button(action: action) {
                InkTileCover(badge: badge, kind: kind, selection: selection) { cover }
            }
            .buttonStyle(InkTileButtonStyle())
            // The button itself carries the words (a wrapping element left the button reading its cover's label).
            .accessibilityLabel(title + Text(verbatim: ", ") + kindWord)
            .accessibilityValue(badge.map { Text($0.label) + Text(verbatim: ", ") + status } ?? status)
            .accessibilityAddTraits(selection == true ? .isSelected : [])
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    // Two lines, one for the status; at the accessibility sizes all their lines, and the tile grows
                    // (the iPad audit: clipped and "partially unsupported" tile titles and status).
                    title.font(.subheadline.weight(.semibold)).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(isEnabled ? NotebookTileTokens.title(colors) : NotebookTileTokens.disabled(colors))
                    Label { status } icon: { Image(systemName: statusImage) }
                        .font(.caption).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(isEnabled ? NotebookTileTokens.meta(colors) : NotebookTileTokens.disabled(colors))
                }
                .accessibilityHidden(true)
                Spacer(minLength: 0)
                if selection == nil {
                    InkListMore(moreLabel) { menu }
                        .padding(.top, -Tokens.Spacing.s3)
                        .padding(.trailing, -Tokens.Spacing.s3)
                }
            }
        }
    }
}

public extension InkNotebookTile where MenuContent == EmptyView {
    init(
        _ title: Text, kindWord: Text, status: Text, statusImage: String, badge: InkTileBadge? = nil, kind: Text? = nil,
        selection: Bool? = nil, action: @escaping () -> Void, @ViewBuilder cover: () -> Cover
    ) {
        self.init(title, kindWord: kindWord, status: status, statusImage: statusImage, badge: badge, kind: kind, selection: selection,
                  moreLabel: Text(verbatim: ""), action: action, cover: cover, menu: { EmptyView() })
    }
}

/// The cover of a tile with its edge, badge, kind and Select-mode check, 3:4.
struct InkTileCover<Cover: View>: View {
    let badge: InkTileBadge?
    let kind: Text?
    let selection: Bool?
    @ViewBuilder let cover: () -> Cover

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.inkColors) private var colors

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
        cover()
            .aspectRatio(3 / 4, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .clipShape(shape)
            .overlay(shape.strokeBorder(selection == true ? NotebookTileTokens.selectEdge(colors) : NotebookTileTokens.edge(colors),
                                        lineWidth: selection == true ? 2 : 1))
            .overlay(alignment: .topLeading) {
                if let badge {
                    // The cover keeps its size while text grows: at the accessibility sizes the badge shows its
                    // icon alone ("always icon or words"; VoiceOver reads the words). One Label whose style changes,
                    // not a ViewThatFits: the words stay the same view as they grow.
                    badgeView(badge, words: !typeSize.isAccessibilitySize).fixedSize()
                    .padding(6)
                }
            }
            .overlay(alignment: .bottom) {
                if let kind {
                    kind.font(.caption2.weight(.bold))
                        .foregroundStyle(NotebookTileTokens.kind(colors))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(NotebookTileTokens.kindFill(colors)))
                        .padding(6)
                }
            }
            .overlay(alignment: .topTrailing) {
                if let selection {
                    ZStack {
                        Circle().fill(selection ? NotebookTileTokens.selected(colors) : NotebookTileTokens.selectFill(colors))
                        Circle().strokeBorder(NotebookTileTokens.selectEdge(colors), lineWidth: 1.5)
                        if selection {
                            Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(NotebookTileTokens.check(colors))
                        }
                    }
                    .frame(width: 24, height: 24)
                    .padding(6)
                }
            }
    }
}

extension InkTileCover {
    /// Words and icon, or the icon alone with the words kept for VoiceOver.
    @ViewBuilder
    private func badgeLabel(_ badge: InkTileBadge, words: Bool) -> some View {
        Label { Text(badge.label) } icon: { Image(systemName: badge.systemImage) }
            .labelStyle(InkTileBadgeLabelStyle(words: words))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(badge.label))
    }

    private func badgeView(_ badge: InkTileBadge, words: Bool) -> some View {
        badgeLabel(badge, words: words)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(badge.isNew ? NotebookTileTokens.new(colors) : NotebookTileTokens.badge(colors))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(badge.isNew ? NotebookTileTokens.newFill(colors) : NotebookTileTokens.badgeFill(colors)))
    }
}

/// The tile badge: icon and words, or the icon alone when the words no longer fit across the cover.
private struct InkTileBadgeLabelStyle: LabelStyle {
    let words: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            if words { configuration.title }
        }
    }
}

/// The tile's press scale (0.97), pointer lift and focus ring.
struct InkTileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        InkTileButtonBody(configuration: configuration)
    }
}

private struct InkTileButtonBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    var body: some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        configuration.label
            .scaleEffect(configuration.isPressed && motion.moves ? 0.97 : 1)
            .animation(motion.movement(Tokens.Motion.select), value: configuration.isPressed)
            #if os(iOS)
            .hoverEffect(.lift)
            #endif
            .modifier(InkFocusRing(shape: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous),
                                   color: NotebookTileTokens.focus(colors), isFocused: isFocused))
    }
}

/// A plain colored cover with its spine and, optionally, the title on a label.
public struct InkColorCover: View {
    private let color: Color
    private let title: Text?

    @Environment(\.inkColors) private var colors

    public init(_ color: Color, title: Text? = nil) {
        self.color = color
        self.title = title
    }

    public var body: some View {
        ZStack(alignment: .leading) {
            color
            Rectangle().fill(.black.opacity(0.14)).frame(width: 8)
            if let title {
                title.font(.caption.weight(.semibold)).lineLimit(2).multilineTextAlignment(.center)
                    .foregroundStyle(NotebookTileTokens.label(colors))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 3).fill(NotebookTileTokens.labelFill(colors)))
                    .padding(.horizontal, 18)
                    .frame(maxWidth: .infinity)
                    // The label printed on the cover is part of the picture, as on a paper notebook: it keeps the
                    // cover's scale, and the tile's own title (which grows) is what VoiceOver reads (the iPad audit
                    // read it as clipped text).
                    .dynamicTypeSize(...DynamicTypeSize.large)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// A folder in its stored color with its symbol.
public struct InkFolderCover: View {
    private let color: Color
    private let systemImage: String

    @Environment(\.inkColors) private var colors

    public init(_ color: Color, systemImage: String) {
        self.color = color
        self.systemImage = systemImage
    }

    public var body: some View {
        ZStack {
            NotebookTileTokens.page(colors)
            Image(systemName: "folder.fill").resizable().scaledToFit().foregroundStyle(color).padding(18)
            Image(systemName: systemImage).font(.title2.weight(.semibold)).foregroundStyle(NotebookTileTokens.folderSymbol(colors))
                .offset(y: 4)
        }
    }
}

/// 3:4 as a cover; when `grows`, the tile keeps that as its least height and may be taller.
private struct CoverShape: ViewModifier {
    let grows: Bool

    func body(content: Content) -> some View {
        if grows {
            // As tall as 3:4 or as the content, whichever is more.
            ZStack {
                Color.clear.aspectRatio(3 / 4, contentMode: .fit)
                content
            }
        } else {
            content.aspectRatio(3 / 4, contentMode: .fit)
        }
    }
}

/// The dashed "Write your first page" tile on a new library.
public struct InkNewNotebookTile: View {
    private let label: Text
    private let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(_ label: Text, action: @escaping () -> Void) {
        self.label = label
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            let shape = RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
            VStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: "plus").font(.title2.weight(.semibold))
                label.font(.footnote.weight(.semibold)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(NotebookTileTokens.add(colors))
            .padding(Tokens.Spacing.s2)
            .frame(maxWidth: .infinity)
            // 3:4 like a cover; at the accessibility sizes at least that, and taller where the words need it (the
            // iPad audit: "Write your first page" clipped).
            .modifier(CoverShape(grows: typeSize.isAccessibilitySize))
            .overlay(shape.strokeBorder(NotebookTileTokens.addEdge(colors), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
            .contentShape(shape)
        }
        .buttonStyle(InkTileButtonStyle())
    }
}

// MARK: Cover picker and Folder look picker

/// One choice in a picker: a swatch, a cover, a symbol.
public struct InkLookChoice<ID: Hashable>: Identifiable {
    public let id: ID
    let name: Text
    let look: AnyView

    public init(_ id: ID, name: Text, @ViewBuilder look: () -> some View) {
        self.id = id
        self.name = name
        self.look = AnyView(look())
    }
}

/// The chosen mark of a cover or color: a 2.5 pt accent ring with a 2 pt gap, and a check badge.
struct InkChosenMark<S: InsettableShape>: ViewModifier {
    let shape: S
    let isChosen: Bool
    let checkInMiddle: Bool
    let ring: Color
    let gap: Color
    let check: Color
    /// The check badge's fill; the ring's color when nil.
    var checkFill: Color? = nil

    func body(content: Content) -> some View {
        content
            .padding(4.5)
            .background {
                if isChosen {
                    shape.strokeBorder(ring, lineWidth: 2.5)
                }
            }
            .overlay(alignment: checkInMiddle ? .center : .bottomTrailing) {
                if isChosen {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(check)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(checkFill ?? ring))
                        .overlay(Circle().strokeBorder(gap, lineWidth: 1.5))
                }
            }
    }
}

/// Choosing a notebook's cover: one of the stored covers, with a ring and a check on the chosen one, and a last tile
/// that adds a photo of your own. VoiceOver: "Red, cover, selected, 2 of 5".
public struct InkCoverPicker<ID: Hashable>: View {
    @Binding private var selection: ID
    private let covers: [InkLookChoice<ID>]
    private let kindWord: Text
    private let position: (Int, Int) -> Text
    private let photoLabel: Text?
    private let onPhoto: (() -> Void)?

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    /// - Parameters:
    ///   - kindWord: "cover", said after each name.
    ///   - position: "2 of 5".
    public init(
        selection: Binding<ID>, covers: [InkLookChoice<ID>], kindWord: Text, position: @escaping (Int, Int) -> Text,
        photoLabel: Text? = nil, onPhoto: (() -> Void)? = nil
    ) {
        _selection = selection
        self.covers = covers
        self.kindWord = kindWord
        self.position = position
        self.photoLabel = photoLabel
        self.onPhoto = onPhoto
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.s + 4.5, style: .continuous)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: Tokens.Spacing.s3)], spacing: Tokens.Spacing.s3) {
            ForEach(Array(covers.enumerated()), id: \.element.id) { index, cover in
                Button { selection = cover.id } label: {
                    cover.look
                        .aspectRatio(3 / 4, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
                            .strokeBorder(CoverPickerTokens.edge(colors), lineWidth: 1))
                        .opacity(isEnabled ? 1 : 0.4)
                        .modifier(InkChosenMark(shape: shape, isChosen: selection == cover.id, checkInMiddle: false,
                                                ring: CoverPickerTokens.ring(colors), gap: CoverPickerTokens.gap(colors),
                                                check: CoverPickerTokens.check(colors)))
                }
                .buttonStyle(InkTileButtonStyle())
                .accessibilityLabel(cover.name + Text(verbatim: ", ") + kindWord)
                .accessibilityValue(position(index + 1, covers.count))
                .accessibilityAddTraits(selection == cover.id ? .isSelected : [])
            }
            if let photoLabel, let onPhoto {
                Button(action: onPhoto) {
                    Image(systemName: "photo.badge.plus")
                        .font(.title2)
                        .foregroundStyle(CoverPickerTokens.photoIcon(colors))
                        .frame(maxWidth: .infinity)
                        .aspectRatio(3 / 4, contentMode: .fit)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).fill(CoverPickerTokens.photoFill(colors)))
                        .padding(4.5)
                }
                .buttonStyle(InkTileButtonStyle())
                .accessibilityLabel(photoLabel)
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Choosing a folder's color (a row of swatches) and symbol (a grid), with the preview on top.
/// VoiceOver: "Blue, selected, 1 of 6"; "Atom, button, 2 of 10".
public struct InkFolderLookPicker<ColorID: Hashable>: View {
    @Binding private var color: ColorID
    @Binding private var symbol: String
    private let colorChoices: [InkLookChoice<ColorID>]
    private let symbolChoices: [(systemImage: String, name: Text)]
    private let colorLabel: Text
    private let symbolLabel: Text
    private let position: (Int, Int) -> Text

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(
        color: Binding<ColorID>, symbol: Binding<String>, colors colorChoices: [InkLookChoice<ColorID>],
        symbols: [(systemImage: String, name: Text)], colorLabel: Text, symbolLabel: Text, position: @escaping (Int, Int) -> Text
    ) {
        _color = color
        _symbol = symbol
        self.colorChoices = colorChoices
        self.symbolChoices = symbols
        self.colorLabel = colorLabel
        self.symbolLabel = symbolLabel
        self.position = position
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            colorLabel.font(.footnote.weight(.semibold)).foregroundStyle(FolderLookPickerTokens.label(colors))
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: Tokens.Spacing.s2)], spacing: Tokens.Spacing.s2) {
                ForEach(Array(colorChoices.enumerated()), id: \.element.id) { index, choice in
                    Button { color = choice.id } label: {
                        choice.look
                            .frame(width: 32, height: 32)
                            .clipShape(Circle())
                            .overlay(Circle().strokeBorder(FolderLookPickerTokens.edge(colors), lineWidth: 1))
                            .opacity(isEnabled ? 1 : 0.4)
                            .modifier(InkChosenMark(shape: Circle(), isChosen: color == choice.id, checkInMiddle: true,
                                                    ring: FolderLookPickerTokens.ring(colors), gap: FolderLookPickerTokens.gap(colors),
                                                    check: FolderLookPickerTokens.check(colors)))
                            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(choice.name)
                    .accessibilityValue(position(index + 1, colorChoices.count))
                    .accessibilityAddTraits(color == choice.id ? .isSelected : [])
                }
            }
            symbolLabel.font(.footnote.weight(.semibold)).foregroundStyle(FolderLookPickerTokens.label(colors))
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: Tokens.Spacing.s2)], spacing: Tokens.Spacing.s2) {
                ForEach(Array(symbolChoices.enumerated()), id: \.element.systemImage) { index, choice in
                    let chosen = symbol == choice.systemImage
                    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                    Button { symbol = choice.systemImage } label: {
                        Image(systemName: choice.systemImage)
                            .font(.title3)
                            .foregroundStyle(!isEnabled ? FolderLookPickerTokens.disabled(colors)
                                             : chosen ? FolderLookPickerTokens.selectedSymbol(colors) : FolderLookPickerTokens.symbol(colors))
                            .frame(width: 48, height: 48)
                            .background(shape.fill(chosen ? FolderLookPickerTokens.selectedFill(colors) : FolderLookPickerTokens.tile(colors)))
                            .overlay { if chosen { shape.strokeBorder(FolderLookPickerTokens.ring(colors), lineWidth: 2) } }
                            .contentShape(shape)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(choice.name)
                    .accessibilityValue(position(index + 1, symbolChoices.count))
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
        }
        .sensoryFeedback(.selection, trigger: color)
        .sensoryFeedback(.selection, trigger: symbol)
    }
}

/// The folder as it will look, with its name: the picker's preview. VoiceOver: "Physics folder, blue, atom".
public struct InkFolderPreview: View {
    private let color: Color
    private let systemImage: String
    private let name: Text
    private let spoken: Text

    @Environment(\.inkColors) private var colors

    public init(_ name: Text, color: Color, systemImage: String, spoken: Text) {
        self.name = name
        self.color = color
        self.systemImage = systemImage
        self.spoken = spoken
    }

    public var body: some View {
        VStack(spacing: Tokens.Spacing.s2) {
            ZStack {
                Image(systemName: "folder.fill").resizable().scaledToFit().foregroundStyle(color)
                Image(systemName: systemImage).font(.title.weight(.semibold)).foregroundStyle(FolderLookPickerTokens.previewSymbol(colors))
                    .offset(y: 5)
            }
            .frame(width: 96, height: 76)
            name.font(.headline).foregroundStyle(FolderLookPickerTokens.title(colors))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}
