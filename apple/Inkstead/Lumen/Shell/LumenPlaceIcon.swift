// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The shell board uses the same 24-unit drawings in the sidebar and the tab bar.
/// Cache both weights so switching tabs never redraws the paths.
@MainActor
enum LumenPlaceIcon: String, CaseIterable {
    case today, notes, study, tasks, voice

    init?(_ section: LibrarySection) {
        switch section {
        case .today: self = .today
        case .allNotes: self = .notes
        case .study: self = .study
        case .tasks: self = .tasks
        case .voiceNotes: self = .voice
        default: return nil
        }
    }

    private static let normal = images(weight: 1.6)
    private static let active = images(weight: 1.9)
    private static let sidebar = images(weight: 1.7)

    func image(selected: Bool) -> Image {
        Image(uiImage: (selected ? Self.active : Self.normal)[self]!)
    }

    var sidebarImage: Image { Image(uiImage: Self.sidebar[self]!) }

    private static func images(weight: CGFloat) -> [Self: UIImage] {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24))
        return Dictionary(uniqueKeysWithValues: allCases.map { icon in
            let image = renderer.image { context in
                let pen = context.cgContext
                pen.setLineWidth(weight)
                pen.setLineCap(.round)
                pen.setLineJoin(.round)
                func line(_ points: (CGFloat, CGFloat)...) {
                    pen.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
                }
                switch icon {
                case .today:
                    pen.addRect(CGRect(x: 4.5, y: 6, width: 15, height: 14))
                    line((4.5, 10), (19.5, 10))
                    for x: CGFloat in [8.5, 15.5] { line((x, 3.5), (x, 7.5)) }
                case .notes:
                    line((6, 3.5), (14.5, 3.5), (19, 8), (19, 20.5), (6, 20.5))
                    pen.closePath()
                    line((14, 3.5), (14, 8.5), (19, 8.5))
                    line((9, 12.5), (16, 12.5))
                    line((9, 16), (14, 16))
                case .study:
                    pen.move(to: CGPoint(x: 7.5, y: 4.5))
                    pen.addArc(tangent1End: CGPoint(x: 20, y: 4.5), tangent2End: CGPoint(x: 20, y: 15), radius: 1.5)
                    pen.addLine(to: CGPoint(x: 20, y: 15))
                    pen.addPath(CGPath(roundedRect: CGRect(x: 2.5, y: 8.5, width: 15.5, height: 11.5),
                                       cornerWidth: 1.5, cornerHeight: 1.5, transform: nil))
                case .tasks:
                    for y: CGFloat in [6.5, 12.5] { line((4, y), (5.6, y + 1.6), (8.5, y - 1.5)) }
                    line((4.6, 18.5), (7.4, 18.5))
                    for y: CGFloat in [6.5, 12.5, 18.5] { line((11.5, y), (20, y)) }
                case .voice:
                    for (i, half) in [CGFloat(2), 5, 8, 4, 1.5].enumerated() {
                        let x = CGFloat(4 * (i + 1))
                        line((x, 12 - half), (x, 12 + half))
                    }
                }
                pen.strokePath()
            }
            return (icon, image.withRenderingMode(.alwaysTemplate))
        })
    }
}
