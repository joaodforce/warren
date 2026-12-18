// SPDX-License-Identifier: MIT

import SwiftUI
import VisionKit

/// Scans a WireGuard QR code with the camera. Like the official WireGuard apps,
/// the QR code holds the wg-quick config text itself.
struct QRScannerView: View {
    let onScan: (String) -> Void

    var body: some View {
        if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
            DataScanner(onScan: onScan)
                .overlay(alignment: .bottom) {
                    Text("Point the camera at a WireGuard QR code.")
                        .padding()
                        .background(.regularMaterial, in: Capsule())
                        .padding(.bottom, 40)
                }
        } else {
            ContentUnavailableView(
                "Can't Use the Camera",
                systemImage: "camera",
                description: Text("Scanning needs a device with a camera, and camera access for Warren in Settings.")
            )
        }
    }
}

private struct DataScanner: UIViewControllerRepresentable {
    let onScan: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        controller.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onScan: (String) -> Void
        private var done = false

        init(onScan: @escaping (String) -> Void) { self.onScan = onScan }

        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !done else { return }
            for case .barcode(let barcode) in items {
                if let text = barcode.payloadStringValue, text.contains("[Interface]") {
                    done = true
                    scanner.stopScanning()
                    onScan(text)
                    return
                }
            }
        }
    }
}
