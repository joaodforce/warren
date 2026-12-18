// SPDX-License-Identifier: MIT

import CryptoKit
import Foundation

/// The one-time code on the TV's web setup screen.
///
/// The page is plain http, so it encrypts the config with a key made from this code.
/// The code has 60 random bits and is never sent: opening the message proves the
/// sender saw the TV. `setup.html` has the other half of this.
struct SetupCode {
    enum OpenError: Error { case notForThisCode }

    /// No I, L, O or U, so the code is easy to read from across a room.
    private static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")

    let display: String
    private let key: SymmetricKey

    init() {
        self.init(characters: (0..<12).map { _ in Self.alphabet.randomElement()! })
    }

    init(characters: [Character]) {
        display = stride(from: 0, to: characters.count, by: 4)
            .map { String(characters[$0..<min($0 + 4, characters.count)]) }
            .joined(separator: "-")
        var digest = Data(SHA256.hash(data: Data(("warren-setup-v1|" + String(characters)).utf8)))
        for _ in 0..<20_000 { digest = Data(SHA256.hash(data: digest)) }
        key = SymmetricKey(data: digest)
    }

    struct Message: Decodable {
        let name: String
        let config: String
        let syncs: Bool?
    }

    func open(_ sealed: Data) throws -> Message {
        guard let box = try? ChaChaPoly.SealedBox(combined: sealed),
              let plain = try? ChaChaPoly.open(box, using: key, authenticating: Data("POST /tunnel".utf8)) else {
            throw OpenError.notForThisCode
        }
        return try JSONDecoder().decode(Message.self, from: plain)
    }
}
