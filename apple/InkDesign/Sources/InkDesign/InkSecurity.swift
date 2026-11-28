// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Group 9 Security, devices, sharing and onboarding, the first four: Camera controls, Crop handles, QR pairing and
// Recovery code (design/elements/*.json). iOS has no control for them (VisionKit's document camera draws its own and
// these tokens don't apply there), so they are our own views from the element tokens. The camera screen is always
// dark: it puts the dark set (high contrast dark, e-ink) in the environment itself. The numbers (digit groups, the
// countdown's share) are plain functions, checked on the Mac too. The same names as on Android and HarmonyOS.

// MARK: Camera controls

/// Camera controls (group 9, element 1), a tool above the picture (Flash, Grid, Auto): its icon, on the accent while
/// on. VoiceOver: "Flash, switch button, off" (`isOn` gives the value).
public struct InkCameraTool: View {
    let systemImage: String
    let label: Text
    let isOn: Bool?
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @Environment(\.inkEInk) private var eink

    public init(systemImage: String, label: Text, isOn: Bool? = nil, action: @escaping () -> Void) {
        self.systemImage = systemImage
        self.label = label
        self.isOn = isOn
        self.action = action
    }

    public var body: some View {
        let side = eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget
        let on = isOn == true
        Button(action: action) {
            Image(systemName: systemImage).font(.title3)
                .foregroundStyle(!isEnabled ? CameraControlsTokens.disabled(colors)
                                 : on ? CameraControlsTokens.toolOnIcon(colors) : CameraControlsTokens.label(colors))
                .frame(width: side, height: side)
                .background(Circle().fill(on ? CameraControlsTokens.toolOn(colors) : .clear).padding(4))
                .contentShape(Rectangle())
        }
        .buttonStyle(InkPressButtonStyle())
        .modifier(InkFocusRing(shape: Circle(), color: CameraControlsTokens.focus(colors), isFocused: isFocused))
        .accessibilityLabel(label)
        .accessibilityValue(isOn.map { Text($0 ? "On" : "Off") } ?? Text(verbatim: ""))
        .accessibilityAddTraits(isOn == nil ? [] : .isToggle)
    }
}

/// The shutter: a ring with the inner disc, 72 pt. While no page is found it waits (dimmed), and `waitingHint` says why.
/// VoiceOver: "Take page, button."
public struct InkShutter: View {
    let label: Text
    let waitingHint: Text?
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    public static let side: CGFloat = 72

    public init(label: Text, waitingHint: Text? = nil, action: @escaping () -> Void) {
        self.label = label
        self.waitingHint = waitingHint
        self.action = action
    }

    public var body: some View {
        let color = isEnabled ? CameraControlsTokens.shutter(colors) : CameraControlsTokens.disabled(colors)
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(color, lineWidth: 4)
                Circle().fill(color).padding(9)
            }
            .frame(width: Self.side, height: Self.side)
        }
        .buttonStyle(InkPressButtonStyle())
        .modifier(InkFocusRing(shape: Circle(), color: CameraControlsTokens.focus(colors), isFocused: isFocused))
        .accessibilityLabel(label)
        .accessibilityHint(isEnabled ? Text(verbatim: "") : (waitingHint ?? Text(verbatim: "")))
    }
}

/// The last page taken with the count on the accent; a tap opens the review. VoiceOver: "4 pages, open review" (`label`).
public struct InkCameraLastPage: View {
    let thumbnail: Image?
    let count: Int
    let label: Text
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused

    public init(thumbnail: Image?, count: Int, label: Text, action: @escaping () -> Void) {
        self.thumbnail = thumbnail
        self.count = count
        self.label = label
        self.action = action
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let thumbnail { thumbnail.resizable().scaledToFill() } else { CameraControlsTokens.paper(colors) }
                }
                .frame(width: 44, height: 56)
                .clipShape(shape)
                .overlay(shape.strokeBorder(CameraControlsTokens.thumbEdge(colors), lineWidth: 1))
                if count > 0 {
                    Text(verbatim: "\(count)").font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(CameraControlsTokens.countLabel(colors))
                        .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18)
                        .background(Capsule().fill(CameraControlsTokens.countFill(colors)))
                        .offset(x: 6, y: -6)
                }
            }
            .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
        }
        .buttonStyle(InkPressButtonStyle())
        .modifier(InkFocusRing(shape: shape, color: CameraControlsTokens.focus(colors), isFocused: isFocused))
        .accessibilityLabel(label)
    }
}

// MARK: Crop handles

/// Crop handles (group 9, element 2), one corner or edge handle: the page-colored disc with its lasso ring (a 4 pt
/// ring while focused or dragged). VoiceOver: "Top left corner, adjustable" (`label`); swiping up or down nudges it.
public struct InkCropHandle: View {
    let label: Text
    let isActive: Bool
    let onNudge: (_ up: Bool) -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused

    public static let side: CGFloat = 24

    public init(label: Text, isActive: Bool = false, onNudge: @escaping (_ up: Bool) -> Void) {
        self.label = label
        self.isActive = isActive
        self.onNudge = onNudge
    }

    public var body: some View {
        ZStack {
            Circle().fill(CropHandlesTokens.handleFill(colors))
            Circle().strokeBorder(isFocused || isActive ? CropHandlesTokens.handleFocus(colors) : CropHandlesTokens.handle(colors),
                                  lineWidth: isFocused || isActive ? 4 : 2)
        }
        .frame(width: Self.side, height: Self.side)
        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
        .contentShape(Rectangle())
        .focusable()
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onNudge(true)
            case .decrement: onNudge(false)
            @unknown default: break
            }
        }
    }
}

/// The crop ratios of an image (Free, Square, 4:3 …): the chosen one on the accent container with its edge.
/// VoiceOver: "Square, selected, button."
public struct InkCropRatios: View {
    let ratios: [String]
    let selected: Int
    let onChoose: (Int) -> Void

    @Environment(\.inkColors) private var colors

    public init(_ ratios: [String], selected: Int, onChoose: @escaping (Int) -> Void) {
        self.ratios = ratios
        self.selected = selected
        self.onChoose = onChoose
    }

    public var body: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            ForEach(Array(ratios.enumerated()), id: \.offset) { i, name in
                let chosen = i == selected
                Button { onChoose(i) } label: {
                    Text(verbatim: name).font(.subheadline.weight(chosen ? .semibold : .regular))
                        .foregroundStyle(chosen ? CropHandlesTokens.ratioLabel(colors) : CropHandlesTokens.ratio(colors))
                        .padding(.horizontal, Tokens.Spacing.s3).frame(minHeight: 32)
                        .background(Capsule().fill(chosen ? CropHandlesTokens.ratioFill(colors) : .clear))
                        .overlay { if chosen { Capsule().strokeBorder(CropHandlesTokens.ratioEdge(colors), lineWidth: 1.5) } }
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(InkPressButtonStyle())
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
    }
}

// MARK: QR pairing

/// The numbers of pairing: six digits read in two groups, and how much of the five minutes is left.
public enum InkPairing {
    /// "482913" as "482 913"; anything else as it is.
    public static func digits(_ code: String) -> String {
        guard code.count == 6 else { return code }
        return "\(code.prefix(3)) \(code.suffix(3))"
    }

    /// The share of the countdown ring still drawn, 0…1.
    public static func left(_ seconds: Int, of total: Int) -> Double {
        total <= 0 ? 0 : min(1, max(0, Double(seconds) / Double(total)))
    }
}

/// QR pairing (group 9, element 3), the code: the app's QR image on a page-colored card (always dark on light so any
/// camera reads it) with the five-minute countdown ring and the time left; faded when it ran out. VoiceOver: "Pairing
/// code, image" (`label`) and "Works for 4 minutes 12 seconds" (`timeLeft`).
public struct InkPairingCode: View {
    let code: Image
    let label: Text
    let secondsLeft: Int
    let total: Int
    let timeLeft: Text

    @Environment(\.inkColors) private var colors

    public init(code: Image, label: Text, secondsLeft: Int, total: Int = 300, timeLeft: Text) {
        self.code = code
        self.label = label
        self.secondsLeft = secondsLeft
        self.total = total
        self.timeLeft = timeLeft
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        let expired = secondsLeft <= 0
        VStack(spacing: Tokens.Spacing.s3) {
            code.resizable().interpolation(.none).scaledToFit()
                .foregroundStyle(expired ? QrPairingTokens.faded(colors) : QrPairingTokens.code(colors))
                .frame(width: 200, height: 200)
                .padding(Tokens.Spacing.s4)
                .background(shape.fill(QrPairingTokens.card(colors)))
                .overlay(shape.strokeBorder(QrPairingTokens.cardEdge(colors), lineWidth: 1))
                .accessibilityLabel(label)
                .accessibilityAddTraits(.isImage)
            HStack(spacing: Tokens.Spacing.s2) {
                ZStack {
                    Circle().stroke(QrPairingTokens.ringTrack(colors), lineWidth: 3)
                    Circle().trim(from: 0, to: InkPairing.left(secondsLeft, of: total))
                        .stroke(QrPairingTokens.ring(colors), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 20, height: 20)
                .accessibilityHidden(true)
                timeLeft.font(.footnote.monospacedDigit()).foregroundStyle(QrPairingTokens.time(colors))
            }
        }
    }
}

/// The same code as six numbered words. VoiceOver: "Word 1, harbor."
public struct InkPairingWords: View {
    let words: [String]
    let wordLabel: (Int) -> Text

    @Environment(\.inkColors) private var colors

    public init(_ words: [String], wordLabel: @escaping (Int) -> Text) {
        self.words = words
        self.wordLabel = wordLabel
    }

    public var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: Tokens.Spacing.s2) {
            ForEach(Array(words.enumerated()), id: \.offset) { i, word in
                HStack(spacing: Tokens.Spacing.s2) {
                    // Semibold: the thin caption digit read just under 4.5:1 in the iPad audit (light, paper: anti-aliasing),
                    // though on-surface-muted on the word fill is 6.0:1 or more.
                    Text(verbatim: "\(i + 1)").font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(QrPairingTokens.number(colors))
                    Text(verbatim: word).font(.body.weight(.semibold)).foregroundStyle(QrPairingTokens.text(colors))
                    Spacer(minLength: 0)
                }
                .padding(Tokens.Spacing.s3)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(QrPairingTokens.wordFill(colors)))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(wordLabel(i + 1) + Text(verbatim: ", \(word)"))
            }
        }
    }
}

/// The six digits to compare, in two groups of three. VoiceOver: "4 8 2, 9 1 3."
public struct InkPairingDigits: View {
    let code: String

    @Environment(\.inkColors) private var colors

    public init(_ code: String) {
        self.code = code
    }

    public var body: some View {
        Text(verbatim: InkPairing.digits(code))
            .font(.largeTitle.weight(.semibold).monospacedDigit())
            .foregroundStyle(QrPairingTokens.text(colors))
            .padding(.horizontal, Tokens.Spacing.s4).padding(.vertical, Tokens.Spacing.s2)
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                .strokeBorder(QrPairingTokens.digitEdge(colors), lineWidth: 1))
            .accessibilityLabel(Text(verbatim: InkPairing.digits(code).map { String($0) }.joined(separator: " ")
                .replacingOccurrences(of: "   ", with: ", ")))
    }
}

/// The camera frame on the new device: its corners while looking, in success with the check once the code is read.
/// The camera's picture (`content`) is the screen's.
public struct InkPairingCamera<Content: View>: View {
    let isRead: Bool
    let label: Text
    let content: Content

    @Environment(\.inkColors) private var colors

    public init(isRead: Bool, label: Text, @ViewBuilder content: () -> Content) {
        self.isRead = isRead
        self.label = label
        self.content = content()
    }

    public var body: some View {
        let corner = isRead ? QrPairingTokens.cornerRead(colors) : QrPairingTokens.corner(colors)
        ZStack {
            QrPairingTokens.camera(colors)
            content
            InkCornerMarks().stroke(corner, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .padding(Tokens.Spacing.s4)
            if isRead {
                Image(systemName: "checkmark.circle.fill").font(.largeTitle).foregroundStyle(QrPairingTokens.readIcon(colors))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}

/// The four corner marks of a camera frame.
struct InkCornerMarks: Shape {
    func path(in rect: CGRect) -> Path {
        let l = min(rect.width, rect.height) * 0.18
        var p = Path()
        for (x, y, dx, dy) in [(rect.minX, rect.minY, 1.0, 1.0), (rect.maxX, rect.minY, -1.0, 1.0),
                               (rect.minX, rect.maxY, 1.0, -1.0), (rect.maxX, rect.maxY, -1.0, -1.0)] {
            p.move(to: CGPoint(x: x, y: y + dy * l))
            p.addLine(to: CGPoint(x: x, y: y))
            p.addLine(to: CGPoint(x: x + dx * l, y: y))
        }
        return p
    }
}

// MARK: Recovery code

/// Recovery code (group 9, element 4): the twelve numbered words in a grid, each one element ("1, harbor").
public struct InkRecoveryWords: View {
    let words: [String]

    @Environment(\.inkColors) private var colors

    public init(_ words: [String]) {
        self.words = words
    }

    public var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: Tokens.Spacing.s2) {
            ForEach(Array(words.enumerated()), id: \.offset) { i, word in
                HStack(spacing: Tokens.Spacing.s1) {
                    Text(verbatim: "\(i + 1)").font(.caption.monospacedDigit()).foregroundStyle(RecoveryCodeTokens.number(colors))
                    Text(verbatim: word).font(.body.weight(.semibold).monospaced()).foregroundStyle(RecoveryCodeTokens.word(colors))
                    Spacer(minLength: 0)
                }
                .padding(Tokens.Spacing.s2)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).fill(RecoveryCodeTokens.wordFill(colors)))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(i + 1), \(word)"))
            }
        }
    }
}

/// The warning read before the buttons: keep the words somewhere other than this device.
public struct InkRecoveryWarning: View {
    let text: Text

    @Environment(\.inkColors) private var colors

    public init(_ text: Text) {
        self.text = text
    }

    public var body: some View {
        HStack(alignment: .top, spacing: Tokens.Spacing.s2) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(RecoveryCodeTokens.warningIcon(colors))
                .accessibilityHidden(true)
            text.font(.footnote).foregroundStyle(RecoveryCodeTokens.text(colors))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Tokens.Spacing.s3)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(RecoveryCodeTokens.warningFill(colors)))
        .accessibilityElement(children: .combine)
    }
}

/// A word typed back: "Word 9" with the field, its accent edge while typing and the error under a wrong word.
public struct InkRecoveryField: View {
    let label: Text
    @Binding var text: String
    let error: Text?

    @Environment(\.inkColors) private var colors
    @FocusState private var focused: Bool

    public init(_ label: Text, text: Binding<String>, error: Text? = nil) {
        self.label = label
        _text = text
        self.error = error
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        let edge = error != nil ? RecoveryCodeTokens.error(colors) : focused ? RecoveryCodeTokens.fieldFocus(colors)
            : RecoveryCodeTokens.fieldEdge(colors)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            label.font(.footnote).foregroundStyle(RecoveryCodeTokens.muted(colors))
            TextField(text: $text) { label }
                .focused($focused)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .foregroundStyle(RecoveryCodeTokens.text(colors))
                .padding(.horizontal, Tokens.Spacing.s3).frame(minHeight: Tokens.Size.hitTarget)
                .background(shape.fill(RecoveryCodeTokens.fieldFill(colors)))
                .overlay(shape.strokeBorder(edge, lineWidth: focused || error != nil ? 2 : 1))
            if let error {
                error.font(.footnote).foregroundStyle(RecoveryCodeTokens.error(colors))
            }
        }
    }
}
