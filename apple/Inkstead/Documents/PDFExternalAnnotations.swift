// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import SwiftUI
import UIKit

/// Pending prompt shown when a PDF page contains annotations created by another app
/// (`4:pdf-takeover`, `4:pdf-takeover-done`).
struct PDFExternalTakeoverPrompt: Equatable {
    var page: Int
    var count: Int
}

/// Detects and converts annotations created by other PDF apps into editable Inkstead marks and ink.
enum PDFExternalAnnotationDetector {
    static let askAgainDefaultsKey = "pdf.externalAnnotations.askAgain"

    /// Subtypes created by other apps that Inkstead can take over cleanly.
    private static let supportedSubtypes: Set<String> = [
        "Highlight",
        "Underline",
        "StrikeOut",
        "Text",
        "FreeText",
        "Ink",
        "Square",
        "Circle",
        "Line",
    ]

    /// Returns annotations on `page` that came from another app (excluding links, widgets/forms, and popups).
    static func externalAnnotations(on page: PDFPage) -> [PDFAnnotation] {
        page.annotations.filter { annotation in
            guard let raw = annotation.type else { return false }
            let normalized = raw.hasPrefix("/") ? String(raw.dropFirst()) : raw
            return supportedSubtypes.contains(normalized)
        }
    }

    static func normalizedSubtype(of annotation: PDFAnnotation) -> String {
        guard let raw = annotation.type else { return "" }
        return raw.hasPrefix("/") ? String(raw.dropFirst()) : raw
    }

    static func markKind(for annotation: PDFAnnotation) -> DocMarkKind {
        switch normalizedSubtype(of: annotation) {
        case "Underline": .underline
        case "StrikeOut": .strikethrough
        default: .highlight
        }
    }

    static func hexColor(from color: UIColor) -> String {
        var r: CGFloat = 1
        var g: CGFloat = 0.88
        var b: CGFloat = 0.3
        var a: CGFloat = 1
        if color.getRed(&r, green: &g, blue: &b, alpha: &a) {
            return String(
                format: "#%02X%02X%02X%02X",
                Int((min(max(r, 0), 1) * 255).rounded()),
                Int((min(max(g, 0), 1) * 255).rounded()),
                Int((min(max(b, 0), 1) * 255).rounded()),
                Int((min(max(a, 0), 1) * 255).rounded())
            )
        }
        return HighlightPalette.defaultHex
    }

    /// Extracts ink paths from a PDF `Ink` annotation and converts them into `InkSample` strokes in visible space.
    static func inkStrokes(from annotation: PDFAnnotation, in space: PageSpace) -> [[InkSample]] {
        guard let paths = annotation.paths, !paths.isEmpty else { return [] }
        let origin = annotation.bounds.origin
        var result: [[InkSample]] = []
        for bezier in paths {
            var points: [CGPoint] = []
            bezier.cgPath.applyWithBlock { elementPointer in
                let element = elementPointer.pointee
                switch element.type {
                case .moveToPoint, .addLineToPoint:
                    points.append(element.points[0])
                case .addQuadCurveToPoint:
                    points.append(element.points[1])
                case .addCurveToPoint:
                    points.append(element.points[2])
                case .closeSubpath:
                    if let first = points.first { points.append(first) }
                @unknown default:
                    break
                }
            }
            guard points.count >= 2 else { continue }
            let samples = points.enumerated().map { idx, pt -> InkSample in
                let pagePoint = CGPoint(x: origin.x + pt.x, y: origin.y + pt.y)
                let visible = space.toVisible(pagePoint)
                return InkSample(
                    x: Float(visible.x),
                    y: Float(visible.y),
                    pressure: 0.5,
                    altitude: Float.pi / 2,
                    azimuth: 0,
                    tMs: UInt32(idx * 10)
                )
            }
            result.append(samples)
        }
        return result
    }
}

/// Prompt card shown over the PDF when another app's annotations are detected (`4:pdf-takeover`).
struct PDFExternalTakeoverBanner: View {
    let prompt: PDFExternalTakeoverPrompt
    @Binding var askAgain: Bool
    let onTakeOver: () -> Void
    let onKeep: () -> Void
    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack(alignment: .top, spacing: Tokens.Spacing.s2) {
                Image(systemName: "doc.badge.gearshape")
                    .foregroundStyle(colors.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Another app's annotations")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                    Text(prompt.count == 1
                         ? "This page has 1 annotation from another app. Take it over to edit it in Inkstead."
                         : "This page has \(prompt.count) annotations from another app. Take them over to edit them in Inkstead.")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            InkToggle(isOn: $askAgain) {
                Text("Ask again for other pages")
            }
            .accessibilityIdentifier("pdf.takeover.askAgain")
            HStack(spacing: Tokens.Spacing.s2) {
                InkButton("Not now", variant: .secondary, action: onKeep)
                    .accessibilityIdentifier("pdf.takeover.keep")
                Spacer(minLength: Tokens.Spacing.s2)
                InkButton("Take over", variant: .primary, action: onTakeOver)
                    .accessibilityIdentifier("pdf.takeover.action")
            }
        }
        .padding(Tokens.Spacing.s4)
        .frame(maxWidth: 460, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                .fill(colors.surface)
                .shadow(radius: 12, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                .stroke(colors.outline, lineWidth: 1)
        )
        .accessibilityIdentifier("pdf.takeover.prompt")
    }
}
