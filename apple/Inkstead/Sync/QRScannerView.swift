// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import SwiftUI
import UIKit
import VisionKit

/// The camera, reading QR codes (SYN-06 platform notes): VisionKit's data
/// scanner where the device supports it, otherwise AVFoundation's metadata
/// output. Reports each new code once, until `resetToken` changes: then
/// the code in front of the camera is reported again (after a failed join,
/// or once the device has a name). The camera is used for nothing else.
struct QRScannerView: View {
    var resetToken = 0
    let onCode: (String) -> Void

    @State private var access = CameraAccess.current
    @Environment(\.openURL) private var openURL
    @Environment(\.inkColors) private var colors

    var body: some View {
        Group {
            switch access {
            case .granted:
                if DataScannerViewController.isSupported, DataScannerViewController.isAvailable {
                    DataScannerRepresentable(resetToken: resetToken, onCode: onCode)
                } else {
                    MetadataScannerRepresentable(resetToken: resetToken, onCode: onCode)
                }
            case .undetermined:
                ProgressView()
                    .task {
                        let granted = await AVCaptureDevice.requestAccess(for: .video)
                        access = granted ? .granted : .denied
                    }
            case .denied:
                VStack(spacing: Tokens.Spacing.s3) {
                    Image(systemName: "camera")
                        .font(.largeTitle)
                        .foregroundStyle(colors.onSurfaceMuted)
                    Text("Inkstead may not use the camera")
                        .font(.headline)
                    Text("Allow it in iOS Settings, or type the code instead.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .multilineTextAlignment(.center)
                    InkButton("Open iOS Settings", variant: .secondary) {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
                .padding()
            case .unavailable:
                VStack(spacing: Tokens.Spacing.s3) {
                    Image(systemName: "camera")
                        .font(.largeTitle)
                        .foregroundStyle(colors.onSurfaceMuted)
                    Text("This device has no camera to scan with. Type the code instead.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .multilineTextAlignment(.center)
                }
                .padding()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(access == .granted ? 1 : 0)) // ink-content: the camera's black frame behind the live picture
    }
}

enum CameraAccess: Equatable {
    case granted, undetermined, denied, unavailable

    static var current: CameraAccess {
        guard AVCaptureDevice.default(for: .video) != nil else { return .unavailable }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return .granted
        case .notDetermined: return .undetermined
        default: return .denied
        }
    }

    static var hasCamera: Bool {
        AVCaptureDevice.default(for: .video) != nil
    }
}

// MARK: - VisionKit

private struct DataScannerRepresentable: UIViewControllerRepresentable {
    let resetToken: Int
    let onCode: (String) -> Void

    func makeCoordinator() -> Coordinator {
        let coordinator = Coordinator(onCode: onCode)
        coordinator.resetToken = resetToken
        return coordinator
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: false,
            // The screen draws its own finder corners; one highlight for one code.
            isHighlightingEnabled: false
        )
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.onCode = onCode
        if context.coordinator.resetToken != resetToken {
            context.coordinator.resetToken = resetToken
            context.coordinator.forget()
            // A code still in view is only added again after a restart.
            if scanner.isScanning { scanner.stopScanning() }
        }
        if !scanner.isScanning {
            try? scanner.startScanning()
        }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onCode: (String) -> Void
        var resetToken = 0
        private var last: String?

        init(onCode: @escaping (String) -> Void) {
            self.onCode = onCode
        }

        func forget() { last = nil }

        func dataScanner(_ scanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in addedItems {
                if case .barcode(let barcode) = item, let value = barcode.payloadStringValue, value != last {
                    last = value
                    onCode(value)
                }
            }
        }
    }
}

// MARK: - AVFoundation

private struct MetadataScannerRepresentable: UIViewRepresentable {
    let resetToken: Int
    let onCode: (String) -> Void

    func makeUIView(context: Context) -> MetadataScannerView {
        let view = MetadataScannerView()
        view.onCode = onCode
        view.resetToken = resetToken
        view.start()
        return view
    }

    func updateUIView(_ view: MetadataScannerView, context: Context) {
        view.onCode = onCode
        view.resetToken = resetToken
    }

    static func dismantleUIView(_ view: MetadataScannerView, coordinator: ()) {
        view.stop()
    }
}

/// A camera preview that reads QR codes with `AVCaptureMetadataOutput`.
final class MetadataScannerView: UIView, AVCaptureMetadataOutputObjectsDelegate {
    var onCode: ((String) -> Void)?
    /// A new token forgets the last code, so the same one is reported again.
    var resetToken = 0 {
        didSet { if resetToken != oldValue { last = nil } }
    }

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "org.inkstead.camera")
    private var last: String?

    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    private var previewLayer: AVCaptureVideoPreviewLayer {
        // swiftlint:disable:next force_cast
        layer as! AVCaptureVideoPreviewLayer
    }

    func start() {
        previewLayer.session = session
        previewLayer.videoGravity = .resizeAspectFill
        let session = session
        let output = AVCaptureMetadataOutput()
        output.setMetadataObjectsDelegate(self, queue: .main)
        sessionQueue.async {
            guard let device = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device) else { return }
            session.beginConfiguration()
            if session.canAddInput(input) { session.addInput(input) }
            if session.canAddOutput(output) {
                session.addOutput(output)
                if output.availableMetadataObjectTypes.contains(.qr) {
                    output.metadataObjectTypes = [.qr]
                }
            }
            session.commitConfiguration()
            session.startRunning()
        }
    }

    func stop() {
        let session = session
        sessionQueue.async { session.stopRunning() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let connection = previewLayer.connection, let scene = window?.windowScene {
            let angle: CGFloat
            switch scene.interfaceOrientation {
            case .landscapeLeft: angle = 180
            case .landscapeRight: angle = 0
            case .portraitUpsideDown: angle = 270
            default: angle = 90
            }
            if connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }
        }
    }

    nonisolated func metadataOutput(
        _ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection
    ) {
        let values = objects.compactMap { ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }
        MainActor.assumeIsolated {
            for value in values where value != last {
                last = value
                onCode?(value)
            }
        }
    }
}
