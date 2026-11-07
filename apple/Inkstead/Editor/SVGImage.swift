// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation
import UIKit

/// A small SVG reader for the page previews the core writes next to each page
/// (`p-<id>.svg`): paths, lines, rects, circles, polylines and groups with
/// fill, stroke, opacity and simple transforms, and `<image>` where the
/// caller gives the picture (a page's scan or photo). Text, gradients and
/// filters are ignored; the previews do not use them.
struct SVGImage {
    struct Shape {
        var path: CGPath
        var fill: CGColor?
        var stroke: CGColor?
        var strokeWidth: CGFloat
        var opacity: CGFloat
        /// An `<image>`: its `href` and box, drawn with `transform`.
        var picture: Picture?
    }

    struct Picture {
        var href: String
        var rect: CGRect
        var transform: CGAffineTransform
    }

    var viewBox: CGRect
    var shapes: [Shape]

    init?(_ text: String) {
        guard let data = text.data(using: .utf8) else { return nil }
        let reader = Reader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        guard parser.parse() || !reader.shapes.isEmpty, let box = reader.viewBox else { return nil }
        viewBox = box
        shapes = reader.shapes
    }

    /// The pictures it shows, by `href`.
    var pictureRefs: [String] { shapes.compactMap(\.picture?.href) }

    /// Draws the image scaled to fit `rect`, keeping its aspect ratio.
    /// `pictures` gives an `<image>`'s picture by its `href`; without it,
    /// pictures are left out.
    func draw(in ctx: CGContext, rect: CGRect, pictures: ((String) -> CGImage?)? = nil) {
        guard viewBox.width > 0, viewBox.height > 0 else { return }
        let scale = min(rect.width / viewBox.width, rect.height / viewBox.height)
        ctx.saveGState()
        ctx.translateBy(
            x: rect.midX - viewBox.width * scale / 2,
            y: rect.midY - viewBox.height * scale / 2
        )
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -viewBox.minX, y: -viewBox.minY)
        for shape in shapes {
            if let picture = shape.picture {
                if let image = pictures?(picture.href) { Self.draw(image, picture, opacity: shape.opacity, in: ctx) }
                continue
            }
            ctx.saveGState()
            ctx.setAlpha(shape.opacity)
            if let fill = shape.fill {
                ctx.addPath(shape.path)
                ctx.setFillColor(fill)
                ctx.fillPath()
            }
            if let stroke = shape.stroke, shape.strokeWidth > 0 {
                ctx.addPath(shape.path)
                ctx.setStrokeColor(stroke)
                ctx.setLineWidth(shape.strokeWidth)
                ctx.setLineCap(.round)
                ctx.setLineJoin(.round)
                ctx.strokePath()
            }
            ctx.restoreGState()
        }
        ctx.restoreGState()
    }

    /// A picture fitted into its box, centred, as `xMidYMid meet` does.
    private static func draw(_ image: CGImage, _ picture: Picture, opacity: CGFloat, in ctx: CGContext) {
        let box = picture.rect
        guard image.width > 0, image.height > 0, box.width > 0, box.height > 0 else { return }
        let scale = min(box.width / CGFloat(image.width), box.height / CGFloat(image.height))
        let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        let fitted = CGRect(x: box.midX - size.width / 2, y: box.midY - size.height / 2, width: size.width, height: size.height)
        ctx.saveGState()
        ctx.setAlpha(opacity)
        ctx.concatenate(picture.transform)
        // Core Graphics draws pictures bottom up; the page runs top down.
        ctx.translateBy(x: fitted.minX, y: fitted.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.interpolationQuality = .medium
        ctx.draw(image, in: CGRect(origin: .zero, size: fitted.size))
        ctx.restoreGState()
    }

    /// Renders to an image of `size` points on a `background` color.
    func image(size: CGSize, background: UIColor, scale: CGFloat = 2) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        // A clear background (sticker thumbnails) needs alpha; opaque turned it black.
        var alpha: CGFloat = 1
        background.getRed(nil, green: nil, blue: nil, alpha: &alpha)
        format.opaque = alpha >= 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            background.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            draw(in: context.cgContext, rect: CGRect(origin: .zero, size: size))
        }
    }

    // MARK: - Parsing

    private struct Style {
        var fill: CGColor? = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
        var fillOpacity: CGFloat = 1
        var stroke: CGColor?
        var strokeOpacity: CGFloat = 1
        var strokeWidth: CGFloat = 1
        var opacity: CGFloat = 1
        var transform: CGAffineTransform = .identity
    }

    private final class Reader: NSObject, XMLParserDelegate {
        var viewBox: CGRect?
        var shapes: [Shape] = []
        private var stack: [Style] = [Style()]

        func parser(
            _ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
            qualifiedName: String?, attributes: [String: String]
        ) {
            var attrs = attributes
            // Inline style="fill:#000;opacity:.5" overrides attributes.
            if let style = attributes["style"] {
                for item in style.split(separator: ";") {
                    let pair = item.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                    if pair.count == 2 { attrs[pair[0]] = pair[1] }
                }
            }
            var style = stack.last ?? Style()
            style.opacity = 1  // opacity applies per element, multiplied below
            apply(attrs, to: &style)
            let inherited = stack.last?.opacity ?? 1
            style.opacity *= inherited

            let local = name.split(separator: ":").last.map(String.init) ?? name
            switch local {
            case "svg":
                if let box = attrs["viewBox"].flatMap({ Self.numbers($0) }), box.count == 4 {
                    viewBox = CGRect(x: box[0], y: box[1], width: box[2], height: box[3])
                } else if let w = attrs["width"].flatMap({ Self.length($0) }), let h = attrs["height"].flatMap({ Self.length($0) }) {
                    viewBox = CGRect(x: 0, y: 0, width: w, height: h)
                }
            case "path":
                if let d = attrs["d"] { add(SVGPath.parse(d), style) }
            case "line":
                let p = CGMutablePath()
                p.move(to: CGPoint(x: value(attrs["x1"]), y: value(attrs["y1"])))
                p.addLine(to: CGPoint(x: value(attrs["x2"]), y: value(attrs["y2"])))
                add(p, style)
            case "rect":
                let rect = CGRect(x: value(attrs["x"]), y: value(attrs["y"]),
                                  width: value(attrs["width"]), height: value(attrs["height"]))
                add(CGPath(rect: rect, transform: nil), style)
            case "circle", "ellipse":
                let rx = value(attrs["r"] ?? attrs["rx"]), ry = value(attrs["r"] ?? attrs["ry"])
                let rect = CGRect(x: value(attrs["cx"]) - rx, y: value(attrs["cy"]) - ry, width: 2 * rx, height: 2 * ry)
                add(CGPath(ellipseIn: rect, transform: nil), style)
            case "polyline", "polygon":
                let pts = Self.numbers(attrs["points"] ?? "") ?? []
                let p = CGMutablePath()
                p.addLines(between: stride(from: 0, to: pts.count - 1, by: 2).map { CGPoint(x: pts[$0], y: pts[$0 + 1]) })
                if local == "polygon" { p.closeSubpath() }
                add(p, style)
            case "image":
                if let href = attrs["href"] ?? attrs["xlink:href"], !href.isEmpty {
                    let rect = CGRect(x: value(attrs["x"]), y: value(attrs["y"]), width: value(attrs["width"]), height: value(attrs["height"]))
                    shapes.append(Shape(
                        path: CGPath(rect: rect, transform: nil), fill: nil, stroke: nil, strokeWidth: 0, opacity: style.opacity,
                        picture: Picture(href: href, rect: rect, transform: style.transform)
                    ))
                }
            default:
                break
            }
            stack.append(style)
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            if stack.count > 1 { stack.removeLast() }
        }

        private func add(_ path: CGPath, _ style: Style) {
            var t = style.transform
            let transformed = path.copy(using: &t) ?? path
            shapes.append(Shape(
                path: transformed,
                fill: style.fill.flatMap { $0.copy(alpha: $0.alpha * style.fillOpacity) },
                stroke: style.stroke.flatMap { $0.copy(alpha: $0.alpha * style.strokeOpacity) },
                strokeWidth: style.strokeWidth * sqrt(abs(t.a * t.d - t.b * t.c)),
                opacity: style.opacity,
                picture: nil
            ))
        }

        private func apply(_ attrs: [String: String], to style: inout Style) {
            if let fill = attrs["fill"] { style.fill = Self.color(fill) }
            if let v = attrs["fill-opacity"].flatMap({ Double($0) }) { style.fillOpacity = CGFloat(v) }
            if let stroke = attrs["stroke"] { style.stroke = Self.color(stroke) }
            if let v = attrs["stroke-opacity"].flatMap({ Double($0) }) { style.strokeOpacity = CGFloat(v) }
            if let v = attrs["stroke-width"].flatMap({ Self.length($0) }) { style.strokeWidth = v }
            if let v = attrs["opacity"].flatMap({ Double($0) }) { style.opacity = CGFloat(v) }
            if let t = attrs["transform"] { style.transform = Self.transform(t).concatenating(style.transform) }
        }

        private func value(_ text: String?) -> CGFloat {
            text.flatMap { Self.length($0) } ?? 0
        }

        private static func length(_ text: String) -> CGFloat? {
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            let digits = trimmed.prefix { "0123456789.-+eE".contains($0) }
            return Double(digits).map { CGFloat($0) }
        }

        private static func numbers(_ text: String) -> [CGFloat]? {
            let parts = text.split(whereSeparator: { $0 == " " || $0 == "," || $0 == "\n" || $0 == "\t" })
            let values = parts.compactMap { Double($0) }.map { CGFloat($0) }
            return values.isEmpty ? nil : values
        }

        static func color(_ text: String) -> CGColor? {
            let value = text.trimmingCharacters(in: .whitespaces).lowercased()
            switch value {
            case "none", "transparent": return nil
            case "black": return CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
            case "white": return CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
            default: break
            }
            if value.hasPrefix("#"), value.count == 4 {
                // #rgb
                let chars = Array(value.dropFirst())
                return InkColor(hex: "#" + chars.map { "\($0)\($0)" }.joined())?.cgColor
            }
            return InkColor(hex: value)?.cgColor
        }

        static func transform(_ text: String) -> CGAffineTransform {
            var result = CGAffineTransform.identity
            let scanner = text.replacingOccurrences(of: ",", with: " ")
            var rest = Substring(scanner)
            while let open = rest.firstIndex(of: "("), let close = rest.firstIndex(of: ")") {
                let name = rest[..<open].trimmingCharacters(in: .whitespaces)
                let args = rest[rest.index(after: open)..<close].split(separator: " ").compactMap { Double($0) }.map { CGFloat($0) }
                var t = CGAffineTransform.identity
                switch name {
                case "matrix" where args.count == 6:
                    t = CGAffineTransform(a: args[0], b: args[1], c: args[2], d: args[3], tx: args[4], ty: args[5])
                case "translate" where !args.isEmpty:
                    t = CGAffineTransform(translationX: args[0], y: args.count > 1 ? args[1] : 0)
                case "scale" where !args.isEmpty:
                    t = CGAffineTransform(scaleX: args[0], y: args.count > 1 ? args[1] : args[0])
                case "rotate" where !args.isEmpty:
                    t = CGAffineTransform(rotationAngle: args[0] * .pi / 180)
                default:
                    break
                }
                // SVG applies the list right to left: later transforms act first.
                result = t.concatenating(result)
                rest = rest[rest.index(after: close)...]
            }
            return result
        }
    }
}
