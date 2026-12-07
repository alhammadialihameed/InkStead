// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import SwiftUI
import UIKit
import VisionKit

// The camera of flow 10: the iPad's own document scanner (VisionKit), which
// finds the page's edges, straightens it and captures on its own. Inkstead's
// own camera screen in the prototype is for tablets without one; every iPad
// that runs Inkstead has it, so the iPad does not draw its own.

enum ScanCamera {
    /// Whether the system scanner can run here; false in the simulator.
    static var isAvailable: Bool { VNDocumentCameraViewController.isSupported }

    /// Whether a manual camera shutter capture can run here; false in the simulator.
    static var canCaptureManually: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    enum Access { case allowed, denied, notAsked }

    static var access: Access {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .allowed
        case .denied, .restricted: .denied
        case .notDetermined: .notAsked
        @unknown default: .denied
        }
    }

    static func requestAccess() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .video)
    }

    /// Settings › Inkstead, where the camera is turned on.
    static func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

/// VisionKit's document camera. Its pages arrive straightened and cropped.
struct DocumentScannerView: UIViewControllerRepresentable {
    var captureMode: ScanCaptureMode = .automatic
    let onFinish: ([UIImage]) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let parent: DocumentScannerView
        init(_ parent: DocumentScannerView) { self.parent = parent }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            let images = (0..<scan.pageCount).map { ScanImaging.upright(scan.imageOfPage(at: $0)) }
            parent.onFinish(images)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            parent.onCancel()
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            parent.onCancel()
        }
    }
}

/// Manual page capture using the system camera shutter: takes one page by hand,
/// then lets `ScanSession` find edges and straighten it in Review.
struct ManualDocumentCameraView: UIViewControllerRepresentable {
    let onFinish: ([UIImage]) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: ManualDocumentCameraView
        init(_ parent: ManualDocumentCameraView) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onFinish([ScanImaging.upright(image)])
            } else {
                parent.onCancel()
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onCancel()
        }
    }
}

// MARK: - Sample pages

/// Photos of paper on a dark table for the simulator and the UI tests,
/// which have no camera (`-scan.samples`): each page lies a little turned,
/// so finding its edges and straightening it do real work.
enum ScanSamples {
    static var requested: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-scan.samples")
        #else
        false
        #endif
    }

    static let texts: [(title: String, lines: [String])] = [
        ("Lab 4: the pendulum", ["Measure how the period of a simple", "pendulum depends on its length,", "and use the results to find g.",
                                 "Time ten full swings and divide by ten.", "Repeat for four lengths."]),
        ("Results", ["The period grows with the length,", "not with the mass of the bob.", "Slope of T squared against L",
                     "gives g close to 9.8."]),
        ("Questions", ["Why do we time ten swings?", "Reaction time matters less.", "Does the mass change the period?",
                       "No, the same period for both."]),
    ]

    static func photos() -> [UIImage] {
        texts.enumerated().map { index, page in photo(title: page.title, lines: page.lines, tilt: [-0.05, 0.04, -0.02][index % 3]) }
    }

    static func photo(title: String, lines: [String], tilt: CGFloat) -> UIImage {
        let size = CGSize(width: 1500, height: 2000)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            UIColor(red: 0.16, green: 0.17, blue: 0.18, alpha: 1).setFill() // ink-content: the table under the sample photo the simulator scans
            cg.fill(CGRect(origin: .zero, size: size))
            let paper = CGSize(width: 1100, height: 1556)
            cg.translateBy(x: size.width / 2, y: size.height / 2)
            cg.rotate(by: tilt)
            cg.translateBy(x: -paper.width / 2, y: -paper.height / 2)
            UIColor(red: 0.97, green: 0.95, blue: 0.90, alpha: 1).setFill() // ink-content: the paper of the sample photo the simulator scans
            cg.fill(CGRect(origin: .zero, size: paper))
            let ink = UIColor(red: 0.08, green: 0.1, blue: 0.12, alpha: 1) // ink-content: the printed ink on the sample photo
            (title as NSString).draw(at: CGPoint(x: 90, y: 110), withAttributes: [
                .font: UIFont.systemFont(ofSize: 64, weight: .bold), .foregroundColor: ink,
            ])
            for (i, line) in lines.enumerated() {
                (line as NSString).draw(at: CGPoint(x: 90, y: 260 + CGFloat(i) * 78), withAttributes: [
                    .font: UIFont.systemFont(ofSize: 44), .foregroundColor: ink,
                ])
            }
        }
    }
}
