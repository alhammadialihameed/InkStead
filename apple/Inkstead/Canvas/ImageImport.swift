// SPDX-License-Identifier: GPL-3.0-or-later

import ImageIO
import UIKit
import UniformTypeIdentifiers

/// Prepares a picked or pasted image for the notebook (PAG-17, Q-PAG-7):
/// HEIC becomes JPEG at quality 90, "Optimized" caps the long side at 4096
/// pixels, and the location is stripped unless the user turned that off.
enum ImageImport {
    struct Prepared {
        var data: Data
        var ext: String
        /// The size to place it at, in points.
        var size: CGSize
    }

    static let maxPixels: CGFloat = 4096

    static func prepare(_ data: Data, ext: String, original: Bool, stripLocation: Bool) -> Prepared? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0 else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        var width = CGFloat((properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue ?? 0)
        var height = CGFloat((properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue ?? 0)
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        if orientation >= 5 { swap(&width, &height) }
        let hasAlpha = (properties[kCGImagePropertyHasAlpha] as? NSNumber)?.boolValue ?? false
        let type = (CGImageSourceGetType(source) as String?).flatMap { UTType($0) }
        let isHEIC = type?.conforms(to: .heic) == true || type?.conforms(to: .heif) == true || ["heic", "heif"].contains(ext.lowercased())

        // Original and not HEIC: the same bytes, at most without the location.
        if original, !isHEIC, let type, type.conforms(to: .jpeg) || type.conforms(to: .png) {
            let out = stripLocation ? copyWithoutLocation(source, type: type) ?? data : data
            return Prepared(data: out, ext: type.conforms(to: .png) ? "png" : "jpg", size: pointSize(width, height))
        }

        let longSide = max(width, height)
        let limit = original ? longSide : min(longSide, maxPixels)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, limit),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let keepPNG = hasAlpha && !isHEIC
        let outType: UTType = keepPNG ? .png : .jpeg
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(out as CFMutableData, outType.identifier as CFString, 1, nil) else { return nil }
        // Written without the source metadata, so the location is gone too.
        let write: [CFString: Any] = keepPNG ? [:] : [kCGImageDestinationLossyCompressionQuality: 0.9]
        CGImageDestinationAddImage(destination, image, write as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return Prepared(data: out as Data, ext: keepPNG ? "png" : "jpg", size: pointSize(CGFloat(image.width), CGFloat(image.height)))
    }

    /// The same image data without GPS metadata, losslessly.
    private static func copyWithoutLocation(_ source: CGImageSource, type: UTType) -> Data? {
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(out as CFMutableData, type.identifier as CFString, 1, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageMetadataShouldExcludeGPS: true]
        var error: Unmanaged<CFError>?
        guard CGImageDestinationCopyImageSource(destination, source, options as CFDictionary, &error) else { return nil }
        return out as Data
    }

    /// Two pixels per point, so a photo lands at a sensible size.
    private static func pointSize(_ width: CGFloat, _ height: CGFloat) -> CGSize {
        CGSize(width: max(1, width / 2), height: max(1, height / 2))
    }
}
