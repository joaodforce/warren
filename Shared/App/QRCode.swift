// SPDX-License-Identifier: MIT

import CoreImage.CIFilterBuiltins

enum QRCode {
    static func image(for content: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(content.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }
}
