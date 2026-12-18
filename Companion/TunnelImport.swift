// SPDX-License-Identifier: MIT

import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers
import Vision
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// A tunnel config that came from a file, an image, a drop or the clipboard.
struct ImportedTunnel: Equatable {
    /// Empty when the source has no useful name, as with photos and screenshots.
    var name: String
    var config: String
}

/// Reads tunnel configs from .conf files, and from images that contain a WireGuard QR code.
enum TunnelImport {
    enum ImportError: LocalizedError {
        case noQRCode
        case unreadable
        case nothingOnClipboard

        var errorDescription: String? {
            switch self {
            case .noQRCode: return String(localized: "There's no WireGuard QR code in that image.")
            case .unreadable: return String(localized: "That isn't a .conf file or an image with a QR code.")
            case .nothingOnClipboard: return String(localized: "The clipboard has no WireGuard config or QR code.")
            }
        }
    }

    static let confType = UTType(filenameExtension: "conf") ?? .plainText
    static let fileTypes: [UTType] = [confType, .plainText, .image]
    static let dropTypes: [UTType] = [.fileURL, .image, confType, .plainText]

    private static let maximumConfigSize = 64 * 1024

    static func read(_ url: URL) throws -> ImportedTunnel {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let type = try url.resourceValues(forKeys: [.contentTypeKey]).contentType ?? UTType(filenameExtension: url.pathExtension)
        if type?.conforms(to: .image) == true {
            return try read(image: Data(contentsOf: url))
        }
        guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= maximumConfigSize,
              let text = try? String(contentsOf: url, encoding: .utf8), isConfig(text) else { throw ImportError.unreadable }
        return ImportedTunnel(name: url.deletingPathExtension().lastPathComponent, config: text)
    }

    /// Finds the WireGuard QR code in an image, on the device, with Apple's Vision framework.
    static func read(image data: Data) throws -> ImportedTunnel {
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr]
        do {
            try VNImageRequestHandler(data: data).perform([request])
        } catch {
            throw ImportError.unreadable
        }
        guard let config = request.results?.compactMap(\.payloadStringValue).first(where: isConfig) else { throw ImportError.noQRCode }
        return ImportedTunnel(name: "", config: config)
    }

    static func readClipboard() throws -> ImportedTunnel {
        #if os(macOS)
        let pasteboard = NSPasteboard.general
        if let url = (pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.first { return try read(url) }
        let text = pasteboard.string(forType: .string)
        let image = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff)
        #else
        let pasteboard = UIPasteboard.general
        let text = pasteboard.hasStrings ? pasteboard.string : nil
        let image = pasteboard.hasImages ? pasteboard.image?.pngData() : nil
        #endif
        if let text, isConfig(text) { return ImportedTunnel(name: "", config: text) }
        if let image { return try read(image: image) }
        throw ImportError.nothingOnClipboard
    }

    /// Reads the first dropped item.
    static func read(dropped provider: NSItemProvider) async throws -> ImportedTunnel {
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier), let url = await fileURL(from: provider) {
            return try read(url)
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier), let data = await data(from: provider, type: .image) {
            return try read(image: data)
        }
        for type in [confType, .plainText] where provider.hasItemConformingToTypeIdentifier(type.identifier) {
            guard let data = await data(from: provider, type: type), data.count <= maximumConfigSize,
                  let text = String(data: data, encoding: .utf8), isConfig(text) else { continue }
            let file = (provider.suggestedName ?? "") as NSString
            return ImportedTunnel(name: file.pathExtension == "conf" ? file.deletingPathExtension : file as String, config: text)
        }
        throw ImportError.unreadable
    }

    static func isConfig(_ text: String) -> Bool { text.contains("[Interface]") }

    private static func fileURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: URL.self) { url, _ in continuation.resume(returning: url) }
        }
    }

    private static func data(from provider: NSItemProvider, type: UTType) async -> Data? {
        await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, _ in continuation.resume(returning: data) }
        }
    }
}

extension View {
    /// Accepts a dropped .conf file or image with a QR code, and shows that it can.
    func tunnelDrop(perform action: @escaping (Result<ImportedTunnel, Error>) -> Void) -> some View {
        modifier(TunnelDropModifier(action: action))
    }
}

private struct TunnelDropModifier: ViewModifier {
    let action: (Result<ImportedTunnel, Error>) -> Void
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        content
            .onDrop(of: TunnelImport.dropTypes, isTargeted: $isTargeted) { providers in
                guard let provider = providers.first else { return false }
                Task { @MainActor in
                    do { action(.success(try await TunnelImport.read(dropped: provider))) } catch { action(.failure(error)) }
                }
                return true
            }
            .overlay {
                if isTargeted {
                    ZStack {
                        Rectangle().fill(.ultraThinMaterial)
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .strokeBorder(Theme.glow, style: StrokeStyle(lineWidth: 3, dash: [10, 8]))
                            .padding(16)
                        Label("Drop a .conf file or a QR code image", systemImage: "qrcode.viewfinder")
                            .font(.headline)
                            .multilineTextAlignment(.center)
                            .padding(32)
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                }
            }
    }
}
