// SPDX-License-Identifier: MIT

import Foundation

/// tvOS text fields are single-line, so a config pasted from an iPhone can arrive
/// with its line breaks turned into spaces. This puts them back before parsing.
enum WgQuickConfigNormalizer {
    private static let keys = [
        "PrivateKey", "ListenPort", "Address", "DNS", "MTU",
        "PublicKey", "PresharedKey", "AllowedIPs", "Endpoint", "PersistentKeepalive",
    ]

    static func normalize(_ text: String) -> String {
        let unified = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        guard !unified.contains("\n") else { return unified }

        var result = unified
        result = result.replacingOccurrences(of: #"\s*(\[(?:Interface|Peer)\])\s*"#, with: "\n$1\n", options: [.regularExpression, .caseInsensitive])
        let keyPattern = keys.joined(separator: "|")
        result = result.replacingOccurrences(of: #"\s+(\#(keyPattern))\s*="#, with: "\n$1 =", options: [.regularExpression, .caseInsensitive])
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
